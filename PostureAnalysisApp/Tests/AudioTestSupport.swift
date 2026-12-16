import Foundation
import XCTest
@testable import PostureAnalysisApp

/// Shared fakes for the AudioDirector tests.
@MainActor
final class FakeAudioBackend: AudioBackend {
    var isRunning = false
    var onNeedsRebuild: (() -> Void)?
    var onError: ((String) -> Void)?
    var onFanfareFinished: (() -> Void)?
    var onFanfareStarted: (() -> Void)?
    var onPlaybackLost: (() -> Void)?
    var failsToStart = false
    /// Everything the director asked for, in order, as short strings.
    private(set) var log: [String] = []
    private(set) var started: [MusicScheduler.Action] = []
    private(set) var played: [(cue: SynthCue, gain: Float)] = []
    private(set) var musicVolume: Float?
    private(set) var rebuildCount = 0

    struct StartFailure: Error {}

    /// The engine stopped and dropped what it was playing, as the real backend reports it.
    func losePlayback() {
        isRunning = false
        onPlaybackLost?()
    }

    func start() throws {
        if failsToStart { throw StartFailure() }
        isRunning = true
        log.append("start")
    }

    func rebuild() throws {
        rebuildCount += 1
        isRunning = true
        log.append("rebuild")
    }

    func stop() {
        isRunning = false
        log.append("stop")
    }

    private(set) var effectsGain: Float?
    private(set) var startVolumes: [Float] = []

    private(set) var preloads: [[String]] = []

    func preload(keys: [String]) { preloads.append(keys) }

    func startMusic(_ action: MusicScheduler.Action, userVolume: Float) {
        started.append(action)
        startVolumes.append(userVolume)
        if case let .start(key, node, _, offset, fadeIn, _) = action {
            log.append("start \(key) \(node) offset=\(offset) fadeIn=\(fadeIn)")
        }
    }

    func fadeOutMusic(node: MusicNode, duration: Double) {
        log.append("fadeOut \(node) \(duration)")
    }

    func setMusicVolume(_ volume: Float) { musicVolume = volume }
    func setEffectsGain(_ gain: Float) { effectsGain = gain }

    func play(_ cue: SynthCue, gain: Float) {
        played.append((cue, gain))
    }

    var startedKeys: [String] {
        started.compactMap { if case let .start(key, _, _, _, _, _) = $0 { return key } else { return nil } }
    }
}

@MainActor
final class FakeAmbientSession: AmbientAudioSession {
    var category = "AVAudioSessionCategoryAmbient"
    var isOtherAudioPlaying = false
    var secondaryAudioShouldBeSilenced = false
    private(set) var activateCount = 0
    private(set) var deactivateCount = 0

    func activateAmbient() throws { activateCount += 1 }
    func deactivate() { deactivateCount += 1 }
}

/// Holds the workout handover open until the test lets it finish.
@MainActor
final class FakeWorkoutHandover: WorkoutAudioHandover {
    private(set) var log: [String] = []
    private var pending: [@MainActor () -> Void] = []
    var completesImmediately = false

    func prepareForWorkout(completion: @escaping @MainActor () -> Void) {
        log.append("prepare")
        if completesImmediately { completion(); log.append("prepared") } else { pending.append(completion) }
    }

    func workoutDidEnd() { log.append("end") }

    func finishPrepare() {
        let completions = pending
        pending = []
        completions.forEach { $0(); log.append("prepared") }
    }
}

enum AudioTestMap {
    @MainActor
    static func load() throws -> MusicMap {
        try MusicMap.load(bundle: .main)
    }
}
