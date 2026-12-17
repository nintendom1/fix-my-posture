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
    /// Called when a playback was dropped or the engine failed to start after the call had returned, so whoever
    /// asked for it believes it is sounding.
    var onPlaybackLost: (() -> Void)? { get set }
    /// Called when the last buffer of a fanfare has played out.
    var onFanfareFinished: (() -> Void)? { get set }
    /// Called when a fanfare's audio has really begun, after any decode.
    var onFanfareStarted: (() -> Void)? { get set }
    /// Builds the graph if needed and starts the engine.
    func start() throws
    /// Drops the whole graph and starts it again.
    func rebuild() throws
    func stop()
    /// Decodes these looping tracks in the background, one at a time, so their first play does not wait.
    func preload(keys: [String])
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
    /// How fast music leaves when the app stops being active.
    static let inactiveFade = 0.3
    /// The waits between retries after the engine failed or dropped playback. After the last one the director waits
    /// for something new: a screen change, the app becoming active, a setting, or the end of a call or workout.
    static let recoveryDelays: [Double] = [0.25, 0.5, 1, 2, 4]

    private let preferences: any AppPreferencesStoring
    private let session: any AmbientAudioSession
    private let backend: any AudioBackend
    private let clock: () -> Double
    private let notificationCenter: NotificationCenter
    private let workoutHandover: WorkoutHandoverCoordinator
    private let afterDelay: (Double, @escaping @MainActor () -> Void) -> Void
    private var recoveryAttempts = 0
    private var isRecoveryScheduled = false
    /// Playback was dropped and has not been started again.
    private var isPlaybackLost = false
    private let usesTimer: Bool

    private var scheduler: MusicScheduler?
    private var gate = AudioGate()
    private var wasAudible = false
    private var area: MusicArea?
    private var started = false
    private var hasPreloaded = false
    private var wakeTask: Task<Void, Never>?
    private var observers: [NSObjectProtocol] = []
    private var lastError: String?
    /// Set once at construction and never cleared, so a missing map stays visible after the engine starts.
    private let mapError: String?
    private var sessionActive = false
    /// A configuration change or media-services reset arrived while the workout owned the session, so the graph must
    /// be rebuilt, not just restarted, before the next ambient start.
    private var graphNeedsRebuild = false

    /// Scales both music and effects on top of the user's volumes. 1 in the app; the developer bridge lowers it for a
    /// launch. Never persisted, and applied on every path that sets a level, so rebuilds and preference changes keep it.
    var outputGain: Float = 1 {
        didSet {
            outputGain = max(0, min(1, outputGain))
            if started || backend.isRunning { evaluate() }
        }
    }

    private var scaledMusicVolume: Float { gate.musicVolume * outputGain }

    /// `afterDelay` runs work after a delay; tests replace it to fire by hand.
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
        let delayed: (Double, @escaping @MainActor () -> Void) -> Void = afterDelay ?? { seconds, work in
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                work()
            }
        }
        self.afterDelay = delayed
        workoutHandover = WorkoutHandoverCoordinator(afterDelay: delayed)
        // Starts suspended: nothing plays until the gate says music is audible.
        scheduler = map.map { MusicScheduler(map: $0, suspended: true) }
        mapError = map == nil ? "Music map missing" : nil
        lastError = mapError
        backend.onNeedsRebuild = { [weak self] in self?.rebuildEngine() }
        backend.onError = { [weak self] message in self?.lastError = message }
        backend.onPlaybackLost = { [weak self] in self?.playbackLost() }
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
        gate.isInactive = UIApplication.shared.applicationState == .inactive
        observe(UIApplication.willResignActiveNotification) { director, _ in
            director.gate.isInactive = true
            director.evaluate()
        }
        observe(UIApplication.didBecomeActiveNotification) { director, _ in
            director.gate.isBackground = false
            director.gate.isInactive = false
            director.recoveryAttempts = 0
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
        recoveryAttempts = 0
        // Restarts the music first if the engine turns out to have stopped.
        if wasAudible { ensureEngineIfAudible() }
        guard var scheduler else { return }
        let actions = scheduler.setArea(newArea, now: clock())
        self.scheduler = scheduler
        apply(actions)
        // A navigation is also a chance to recover from a failed start or lost playback.
        if gate.engineFailed || isPlaybackLost { evaluate() }
        scheduleWake()
    }

    func setStoryMood(_ mood: String?) {
        guard let mood else { return }
        if wasAudible { ensureEngineIfAudible() }
        guard var scheduler else { return }
        let actions = scheduler.setStoryMood(scheduler.map.target(forMood: mood), now: clock())
        self.scheduler = scheduler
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
        ensureEngineIfAudible()
        guard gate.isMusicAudible, var scheduler else { return }
        let actions = scheduler.playFanfare(fanfare.rawValue, now: clock())
        self.scheduler = scheduler
        apply(actions)
        scheduleWake()
    }

    func preferencesChanged() {
        recoveryAttempts = 0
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
        workoutHandover.begin(
            fadeOut: { fadeOutForWorkout() },
            release: { [weak self] in self?.releaseForWorkout() },
            completion: completion
        )
    }

    func workoutDidEnd() {
        guard workoutHandover.end() else { return }
        gate.isInWorkout = false
        recoveryAttempts = 0
        evaluate()
    }

    // MARK: - Private

    /// Silences music for a workout. True when something is fading out.
    private func fadeOutForWorkout() -> Bool {
        gate.isInWorkout = true
        var fading = false
        if var scheduler {
            let actions = scheduler.suspend(now: clock(), fade: MusicTiming.workoutFade)
            self.scheduler = scheduler
            fading = !actions.isEmpty
            apply(actions)
        }
        wasAudible = false
        wakeTask?.cancel()
        return fading
    }

    private func releaseForWorkout() {
        backend.stop()
        // Always: after lost playback `sessionActive` is false while the ambient session is still active.
        session.deactivate()
        sessionActive = false
    }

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
                isPlaybackLost = false
                if var scheduler {
                    let actions = scheduler.resume(now: clock())
                    self.scheduler = scheduler
                    apply(actions)
                }
            } else if var scheduler {
                let fade = gate.isInactive ? Self.inactiveFade : MusicTiming.crossfade
                let actions = scheduler.suspend(now: clock(), fade: fade)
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

    /// Activates the ambient session and starts the engine. False in a workout or when either fails. The first time
    /// this succeeds with music audible, the menu loops start decoding.
    @discardableResult
    private func ensureEngine() -> Bool {
        let wasStopped = !backend.isRunning
        guard startEngineIfNeeded() else { return false }
        // A stopped engine dropped whatever the scheduler believes is playing.
        if wasStopped, wasAudible, gate.isMusicAudible { restartMusic() }
        if !hasPreloaded, gate.isMusicAudible, let map = scheduler?.map {
            hasPreloaded = true
            backend.preload(keys: map.preloadKeys)
        }
        return true
    }

    private func startEngineIfNeeded() -> Bool {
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
            scheduleRecovery()
            return false
        }
    }

    // MARK: - Recovery

    private func restartMusic() {
        guard var scheduler else { return }
        var actions = scheduler.suspend(now: clock(), fade: 0)
        actions += scheduler.resume(now: clock())
        self.scheduler = scheduler
        apply(actions)
        scheduleWake()
    }

    /// The backend dropped what it was asked to play: forget that it plays, and try again shortly.
    private func playbackLost() {
        guard !gate.isInWorkout else { return }
        // The session may be the reason, so the next start activates it again.
        sessionActive = false
        isPlaybackLost = true
        if wasAudible, var scheduler {
            let actions = scheduler.suspend(now: clock(), fade: 0)
            self.scheduler = scheduler
            wasAudible = false
            apply(actions)
        }
        scheduleRecovery()
    }

    /// One retry at a time, and only while music is wanted; `evaluate` applies every silence rule again.
    private func scheduleRecovery() {
        var wanted = gate
        wanted.engineFailed = false
        guard wanted.isMusicAudible, !isRecoveryScheduled, recoveryAttempts < Self.recoveryDelays.count else { return }
        let delay = Self.recoveryDelays[recoveryAttempts]
        recoveryAttempts += 1
        isRecoveryScheduled = true
        afterDelay(delay) { [weak self] in
            self?.isRecoveryScheduled = false
            self?.evaluate()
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
            scheduleRecovery()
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
            recoveryAttempts = 0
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
