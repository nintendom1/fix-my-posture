import AVFoundation
import Foundation
import UIKit

/// The two fanfares of the music map.
enum MusicFanfare: String, CaseIterable {
    case workoutResults
    case gradeReveal
}

/// What the director reports for the developer bridge. Plain values only.
struct AudioDirectorSnapshot: Equatable {
    var currentTrack: String?
    var area: String?
    /// Linear gain the playing track is aiming for (track gain times the user's music volume); 0 when silent.
    var level: Float
    var sessionCategory: String
    var silenceReasons: [String]
    var isEngineRunning: Bool
    var isInWorkout: Bool
    var lastError: String?
}

/// The app-facing surface of the director.
@MainActor
protocol AudioDirecting: AnyObject {
    func setArea(_ area: MusicArea)
    /// A story scene's music node. `nil` keeps the track; `silence` fades out; other moods map through the music
    /// map's `storyMoods` and crossfade at once. Only audible while the story area is up.
    func setStoryMood(_ mood: String?)
    func play(_ cue: SynthCue)
    func playFanfare(_ fanfare: MusicFanfare)
    func preferencesChanged()
    var snapshot: AudioDirectorSnapshot { get }
}

/// What the workout audio session needs from the director around a workout.
@MainActor
protocol WorkoutAudioHandover: AnyObject {
    /// Fades music out over 0.4 s, stops the engine and releases the session, then calls `completion`.
    func prepareForWorkout(completion: @escaping @MainActor () -> Void)
    /// Call after the workout session has deactivated. The ambient session and music come back.
    func workoutDidEnd()
}

/// The audible side of the director: an engine with two music nodes and six effect nodes. Tests use a fake.
@MainActor
protocol AudioBackend: AnyObject {
    var isRunning: Bool { get }
    /// Called when the engine's configuration changed or the media services were reset; the graph must be rebuilt.
    var onNeedsRebuild: (() -> Void)? { get set }
    /// Called with a description of a failure that left something silent.
    var onError: ((String) -> Void)? { get set }
    /// Called when the last buffer of a fanfare has played out.
    var onFanfareFinished: (() -> Void)? { get set }
    /// Called when a fanfare's audio has really begun, after any decode.
    var onFanfareStarted: (() -> Void)? { get set }
    /// Builds the graph if needed and starts the engine.
    func start() throws
    /// Drops the whole graph and starts it again.
    func rebuild() throws
    func stop()
    func startMusic(_ action: MusicScheduler.Action, userVolume: Float)
    func fadeOutMusic(node: MusicNode, duration: Double)
    func setMusicVolume(_ volume: Float)
    func setEffectsGain(_ gain: Float)
    func play(_ cue: SynthCue, gain: Float)
}

/// The audio session as the director uses it outside workouts: `.ambient`, which mixes with other apps and follows
/// the silent switch.
@MainActor
protocol AmbientAudioSession: AnyObject {
    var category: String { get }
    var isOtherAudioPlaying: Bool { get }
    var secondaryAudioShouldBeSilenced: Bool { get }
    func activateAmbient() throws
    func deactivate()
}

@MainActor
final class SystemAmbientAudioSession: AmbientAudioSession {
    private let session: AVAudioSession

    init(session: AVAudioSession = .sharedInstance()) {
        self.session = session
    }

    var category: String { session.category.rawValue }
    var isOtherAudioPlaying: Bool { session.isOtherAudioPlaying }
    var secondaryAudioShouldBeSilenced: Bool { session.secondaryAudioShouldBeSilencedHint }

    func activateAmbient() throws {
        try session.setCategory(.ambient, mode: .default, options: [])
        try session.setActive(true)
    }

    func deactivate() {
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// App-wide music and effects. Owns the engine through an `AudioBackend`, the pure `MusicScheduler`, and the rules of
/// `AudioGate`. Other apps' audio always wins, and the workout audio session takes over from it cleanly.
@MainActor
final class AudioDirector: AudioDirecting, WorkoutAudioHandover {
    private let preferences: any AppPreferencesStoring
    private let session: any AmbientAudioSession
    private let backend: any AudioBackend
    private let clock: () -> Double
    private let notificationCenter: NotificationCenter
    /// Runs `work` after the delay. Tests replace it to fire by hand.
    private let afterDelay: (Double, @escaping @MainActor () -> Void) -> Void
    private let usesTimer: Bool

    private var scheduler: MusicScheduler?
    private var gate = AudioGate()
    private var wasAudible = false
    private var area: MusicArea?
    private var started = false
    private var workoutDepth = 0
    private var handoverToken = 0
    private var wakeTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var lastError: String?
    /// Set once at construction and never cleared, so a missing map stays visible after the engine starts.
    private let mapError: String?
    private var sessionActive = false
    /// A configuration change or media-services reset arrived while the workout owned the session, so the graph must
    /// be rebuilt, not just restarted, before the next ambient start.
    private var graphNeedsRebuild = false
    private var handover: Handover?

    /// Scales both music and effects on top of the user's volumes. 1 in the app; the developer bridge lowers it for a
    /// launch. Never persisted, and applied on every path that sets a level, so rebuilds and preference changes keep it.
    var outputGain: Float = 1 {
        didSet {
            outputGain = max(0, min(1, outputGain))
            if started || backend.isRunning { evaluate() }
        }
    }

    private var scaledMusicVolume: Float { gate.musicVolume * outputGain }

    /// One workout handover: every `prepareForWorkout` caller waits on the same stop and deactivation.
    private final class Handover {
        var completions: [@MainActor () -> Void] = []
        var isFinished = false
    }

    init(preferences: any AppPreferencesStoring,
         session: any AmbientAudioSession,
         backend: any AudioBackend,
         map: MusicMap?,
         clock: @escaping () -> Double = { ProcessInfo.processInfo.systemUptime },
         notificationCenter: NotificationCenter = .default,
         usesTimer: Bool = true,
         afterDelay: ((Double, @escaping @MainActor () -> Void) -> Void)? = nil) {
        self.preferences = preferences
        self.session = session
        self.backend = backend
        self.clock = clock
        self.notificationCenter = notificationCenter
        self.usesTimer = usesTimer
        self.afterDelay = afterDelay ?? { seconds, work in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                work()
            }
        }
        // Starts suspended: nothing plays until the gate says music is audible.
        scheduler = map.map { MusicScheduler(map: $0, suspended: true) }
        mapError = map == nil ? "Music map missing" : nil
        lastError = mapError
        backend.onNeedsRebuild = { [weak self] in self?.rebuildEngine() }
        backend.onError = { [weak self] message in self?.lastError = message }
        backend.onFanfareFinished = { [weak self] in self?.fanfareFinished() }
        backend.onFanfareStarted = { [weak self] in self?.fanfareStarted() }
        readPreferences()
    }

    deinit {
        wakeTask?.cancel()
        observers.forEach { notificationCenter.removeObserver($0) }
    }

    // MARK: - Lifecycle

    /// Begins observing the system and applies the current settings. Safe to call twice.
    func start() {
        guard !started else { return }
        started = true
        gate.isBackground = UIApplication.shared.applicationState == .background
        observe(UIApplication.didBecomeActiveNotification) { director, _ in
            director.gate.isBackground = false
            director.refreshExternalAudio()
        }
        observe(UIApplication.didEnterBackgroundNotification) { director, _ in
            director.gate.isBackground = true
            director.evaluate()
        }
        observe(AVAudioSession.silenceSecondaryAudioHintNotification) { director, _ in
            director.refreshExternalAudio()
        }
        observe(AVAudioSession.interruptionNotification) { director, notification in
            director.handleInterruption(notification)
        }
        observe(AVAudioSession.mediaServicesWereResetNotification) { director, _ in
            director.rebuildEngine()
        }
        refreshExternalAudio()
    }

    /// Re-reads whether another app is playing audio. Called on foreground and on the silence hint.
    func refreshExternalAudio() {
        gate.otherAudioPlaying = session.isOtherAudioPlaying || session.secondaryAudioShouldBeSilenced
        evaluate()
    }

    // MARK: - AudioDirecting

    func setArea(_ newArea: MusicArea) {
        area = newArea
        guard var scheduler else { return }
        let actions = scheduler.setArea(newArea, now: clock())
        self.scheduler = scheduler
        if !actions.isEmpty { ensureEngineIfAudible() }
        apply(actions)
        // A navigation is also a chance to recover from a failed start.
        if gate.engineFailed { evaluate() }
        scheduleWake()
    }

    func setStoryMood(_ mood: String?) {
        guard let mood, var scheduler else { return }
        let actions = scheduler.setStoryMood(scheduler.map.target(forMood: mood), now: clock())
        self.scheduler = scheduler
        if !actions.isEmpty { ensureEngineIfAudible() }
        apply(actions)
        scheduleWake()
    }

    func play(_ cue: SynthCue) {
        // A failed start must not silence effects for good: try again before reading the gain.
        // A successful retry also reconciles music, which stayed suspended while the engine was down.
        if gate.engineFailed, ensureEngine() { evaluate() }
        let gain = gate.effectsGain * outputGain
        guard gain > 0 else { return }
        guard ensureEngine() else { return }
        backend.play(cue, gain: gain)
    }

    func playFanfare(_ fanfare: MusicFanfare) {
        guard gate.isMusicAudible, var scheduler else { return }
        ensureEngineIfAudible()
        let actions = scheduler.playFanfare(fanfare.rawValue, now: clock())
        self.scheduler = scheduler
        apply(actions)
        scheduleWake()
    }

    func preferencesChanged() {
        readPreferences()
        evaluate()
    }

    var snapshot: AudioDirectorSnapshot {
        let track = scheduler?.currentTrackKey
        let gainDb = track.flatMap { scheduler?.map.tracks[$0]?.gainDb }
        let audible = gate.isMusicAudible
        return AudioDirectorSnapshot(
            currentTrack: track,
            area: (scheduler?.committedArea ?? area)?.rawValue,
            level: audible ? gainDb.map { AudioLevel.musicLevel(gainDb: $0, userVolume: scaledMusicVolume) } ?? 0 : 0,
            sessionCategory: session.category,
            silenceReasons: gate.musicSilence.names,
            isEngineRunning: backend.isRunning,
            isInWorkout: gate.isInWorkout,
            lastError: lastError
        )
    }

    // MARK: - Workout handover

    func prepareForWorkout(completion: @escaping @MainActor () -> Void) {
        workoutDepth += 1
        guard workoutDepth == 1 else {
            // A later workout waits for the same stop and deactivation as the first.
            if let handover, !handover.isFinished {
                handover.completions.append(completion)
            } else {
                completion()
            }
            return
        }
        let handover = Handover()
        handover.completions = [completion]
        self.handover = handover
        gate.isInWorkout = true
        handoverToken += 1
        let token = handoverToken
        var fading = false
        if var scheduler {
            let actions = scheduler.suspend(now: clock(), fade: MusicTiming.workoutFade)
            self.scheduler = scheduler
            fading = !actions.isEmpty
            apply(actions)
        }
        wasAudible = false
        wakeTask?.cancel()
        let release: @MainActor () -> Void = { [weak self] in
            if let self, token == self.handoverToken, self.workoutDepth > 0 {
                self.backend.stop()
                if self.sessionActive {
                    self.session.deactivate()
                    self.sessionActive = false
                }
            }
            // Whether or not the workout is still open, everyone who asked for this handover is released together.
            handover.isFinished = true
            let waiting = handover.completions
            handover.completions = []
            waiting.forEach { $0() }
        }
        if fading {
            afterDelay(MusicTiming.workoutFade, release)
        } else {
            release()
        }
    }

    func workoutDidEnd() {
        workoutDepth = max(0, workoutDepth - 1)
        guard workoutDepth == 0 else { return }
        handoverToken += 1
        gate.isInWorkout = false
        evaluate()
    }

    // MARK: - Private

    private func readPreferences() {
        gate.musicEnabled = preferences.musicEnabled
        gate.effectsEnabled = preferences.effectsEnabled
        gate.musicDuringWorkouts = preferences.musicDuringWorkouts
        gate.musicVolume = Float(preferences.musicVolume)
        gate.effectsVolume = Float(preferences.effectsVolume)
    }

    /// Starts or silences music to match the gate, and pushes volumes to the engine.
    private func evaluate() {
        // Whether music is wanted is separate from whether the engine is healthy: a failed start is retried here, on
        // every foreground check, preference change and area change, and cleared once it succeeds.
        var wanted = gate
        wanted.engineFailed = false
        if wanted.isMusicAudible { ensureEngine() }
        let audible = gate.isMusicAudible
        if audible != wasAudible {
            wasAudible = audible
            if audible {
                if var scheduler {
                    let actions = scheduler.resume(now: clock())
                    self.scheduler = scheduler
                    apply(actions)
                }
            } else if var scheduler {
                let actions = scheduler.suspend(now: clock(), fade: MusicTiming.crossfade)
                self.scheduler = scheduler
                apply(actions)
            }
        }
        if backend.isRunning {
            backend.setMusicVolume(scaledMusicVolume)
            backend.setEffectsGain(gate.effectsGain * outputGain)
        }
        scheduleWake()
    }

    private func ensureEngineIfAudible() {
        if gate.isMusicAudible { _ = ensureEngine() }
    }

    /// Activates the ambient session and starts the engine. False in a workout or when either fails.
    @discardableResult
    private func ensureEngine() -> Bool {
        guard !gate.isInWorkout else { return false }
        if backend.isRunning, sessionActive, !graphNeedsRebuild, !gate.engineFailed { return true }
        do {
            try session.activateAmbient()
            sessionActive = true
            if graphNeedsRebuild {
                try backend.rebuild()
                graphNeedsRebuild = false
            } else {
                try backend.start()
            }
            gate.engineFailed = false
            lastError = mapError
            return true
        } catch {
            gate.engineFailed = true
            lastError = String(describing: error)
            return false
        }
    }

    private func rebuildEngine() {
        guard !gate.isInWorkout else {
            // The workout owns the session. Rebuild before the next ambient start rather than losing the reset.
            graphNeedsRebuild = true
            return
        }
        if var scheduler, wasAudible {
            _ = scheduler.suspend(now: clock(), fade: 0)
            self.scheduler = scheduler
        }
        do {
            try session.activateAmbient()
            sessionActive = true
            try backend.rebuild()
            graphNeedsRebuild = false
            gate.engineFailed = false
        } catch {
            graphNeedsRebuild = true
            gate.engineFailed = true
            lastError = String(describing: error)
        }
        wasAudible = false
        evaluate()
    }

    private func apply(_ actions: [MusicScheduler.Action]) {
        for action in actions {
            switch action {
            case .start:
                backend.startMusic(action, userVolume: scaledMusicVolume)
            case .fadeOut(let node, let duration):
                backend.fadeOutMusic(node: node, duration: duration)
            }
        }
    }

    private func scheduleWake() {
        wakeTask?.cancel()
        wakeTask = nil
        guard usesTimer, let scheduler, let at = scheduler.nextWakeup(now: clock()) else { return }
        let delay = max(0, at - clock())
        wakeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.tick()
        }
    }

    /// The engine says the fanfare's audio began: its exact end now counts from this moment.
    private func fanfareStarted() {
        guard var scheduler else { return }
        scheduler.fanfareDidStart(now: clock())
        self.scheduler = scheduler
        scheduleWake()
    }

    /// The engine says the fanfare's last buffer has played out: return to the follow-up music now.
    private func fanfareFinished() {
        guard var scheduler else { return }
        let actions = scheduler.fanfareDidFinish(now: clock())
        self.scheduler = scheduler
        apply(actions)
        scheduleWake()
    }

    /// Advances the scheduler to the current time. The timer calls this; tests call it directly.
    func tick() {
        guard var scheduler else { return }
        let actions = scheduler.tick(now: clock())
        self.scheduler = scheduler
        apply(actions)
        scheduleWake()
    }

    func handleInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            gate.isInterrupted = true
            // The system has already stopped the session; the engine will need a fresh start.
            sessionActive = false
            evaluate()
        case .ended:
            gate.isInterrupted = false
            refreshExternalAudio()
        @unknown default:
            break
        }
    }

    private func observe(_ name: Notification.Name,
                         handler: @escaping @MainActor (AudioDirector, Notification) -> Void) {
        observers.append(notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated {
                guard let self else { return }
                handler(self, note)
            }
        })
    }
}
