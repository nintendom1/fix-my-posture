import AudioToolbox
import AVFoundation

/// Plays button taps during a workout, where the app's cue player is silent. It uses System Sound Services, which
/// never activates or configures the shared audio session, so it cannot disturb the coach's ducking. The system
/// leaves these sounds out while the microphone is recording and while the silent switch is on.
@MainActor
final class WorkoutTapCuePlayer {
    /// Shared, so each sound is registered once.
    static let shared = WorkoutTapCuePlayer()

    private static let sampleRate = 44_100
    private var sounds: [String: SystemSoundID] = [:]

    /// Effects volume, quieter over other audio, and silent while the coach is speaking.
    nonisolated static func gain(isCoachSpeaking: Bool, effectsEnabled: Bool, effectsVolume: Float,
                                 otherAudioPlaying: Bool) -> Float {
        guard !isCoachSpeaking else { return 0 }
        return AudioGate(effectsEnabled: effectsEnabled, effectsVolume: effectsVolume,
                         otherAudioPlaying: otherAudioPlaying).effectsGain
    }

    func play(_ cue: SynthCue, isCoachSpeaking: Bool, preferences: any AppPreferencesStoring) {
        let gain = Self.gain(isCoachSpeaking: isCoachSpeaking,
                             effectsEnabled: preferences.effectsEnabled,
                             effectsVolume: Float(preferences.effectsVolume),
                             otherAudioPlaying: AVAudioSession.sharedInstance().isOtherAudioPlaying)
        guard gain > 0, let sound = sound(for: cue, gain: gain) else { return }
        AudioServicesPlaySystemSound(sound)
    }

    /// A system sound has no volume of its own, so the gain is written into its samples, in steps of 5%.
    private func sound(for cue: SynthCue, gain: Float) -> SystemSoundID? {
        let level = max(1, Int((gain * 20).rounded()))
        let name = "tap-\(cue)-\(level).wav"
        if let sound = sounds[name] { return sound }
        let samples = SynthEffects.render(cue: cue, sampleRate: Double(Self.sampleRate)).map { $0 * Float(level) / 20 }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        var sound: SystemSoundID = 0
        guard (try? Self.wav(samples, sampleRate: Self.sampleRate).write(to: url, options: .atomic)) != nil,
              AudioServicesCreateSystemSoundID(url as CFURL, &sound) == kAudioServicesNoError else { return nil }
        sounds[name] = sound
        return sound
    }

    /// Mono 16-bit PCM in a WAV container.
    nonisolated static func wav(_ samples: [Float], sampleRate: Int) -> Data {
        var data = Data()
        func append<Value: FixedWidthInteger>(_ value: Value) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        let byteCount = samples.count * 2
        data.append(contentsOf: Array("RIFF".utf8))
        append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8))
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(sampleRate))
        append(UInt32(sampleRate * 2))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: Array("data".utf8))
        append(UInt32(byteCount))
        for sample in samples {
            append(Int16(max(-1, min(1, sample)) * Float(Int16.max)))
        }
        return data
    }
}

/// Semantic sound cue identifiers for future game audio (#132 phase 2). No sounds play.
enum SoundCueID: String, CaseIterable, Sendable {
    case repCounted = "rep.counted"
    case setCompleted = "set.completed"
    case restStarted = "rest.started"
    case restEnding = "rest.ending"
    case workoutCompleted = "workout.completed"
    case menuSelect = "menu.select"
    case dialogueAdvance = "dialogue.advance"
}

/// Policy labels for future shared audio playback; they do not change current mixing.
enum AudioDuckingPolicy: String, CaseIterable, Sendable {
    case pauseDuringRecognition
    case duckForSpeech
    case unaffected
}

/// Relative future playback priority: speech above sound effects above background music.
enum AudioPriority: Int, CaseIterable, Sendable {
    case backgroundMusic = 0
    case soundEffect = 1
    case speech = 2

    var recognitionPolicy: AudioDuckingPolicy {
        switch self {
        case .backgroundMusic, .soundEffect: .pauseDuringRecognition
        case .speech: .unaffected
        }
    }

    var speechPolicy: AudioDuckingPolicy {
        switch self {
        case .backgroundMusic, .soundEffect: .duckForSpeech
        case .speech: .unaffected
        }
    }
}

/// Future background-music playback contract. No implementation or production caller exists in this phase.
protocol BackgroundMusicPlaying: AnyObject {
    func play(trackID: String)
    func pause()
    func resume()
    func stop()
}

/// Future sound-effect playback contract. No implementation or production caller exists in this phase.
protocol SoundEffectPlaying: AnyObject {
    func play(_ cue: SoundCueID)
}
