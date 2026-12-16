import Foundation

/// Why music is silent right now. Silence is deliberate only for these reasons; any other silence is a bug.
struct AudioSilenceReasons: OptionSet, Equatable {
    let rawValue: Int

    static let musicOff = AudioSilenceReasons(rawValue: 1 << 0)
    static let volumeZero = AudioSilenceReasons(rawValue: 1 << 1)
    static let otherAudio = AudioSilenceReasons(rawValue: 1 << 2)
    static let background = AudioSilenceReasons(rawValue: 1 << 3)
    static let interruption = AudioSilenceReasons(rawValue: 1 << 4)
    static let workout = AudioSilenceReasons(rawValue: 1 << 5)
    static let engineFailure = AudioSilenceReasons(rawValue: 1 << 6)
    static let inactive = AudioSilenceReasons(rawValue: 1 << 7)

    /// Short names for the debug snapshot.
    var names: [String] {
        let all: [(AudioSilenceReasons, String)] = [
            (.musicOff, "musicOff"), (.volumeZero, "volumeZero"), (.otherAudio, "otherAudio"),
            (.background, "background"), (.interruption, "interruption"), (.workout, "workout"),
            (.engineFailure, "engineFailure"), (.inactive, "inactive")
        ]
        return all.compactMap { contains($0.0) ? $0.1 : nil }
    }
}

/// Pure rules for when music and effects may sound.
struct AudioGate: Equatable {
    var musicEnabled = true
    var effectsEnabled = true
    var musicDuringWorkouts = true
    var musicVolume: Float = 0.6
    var effectsVolume: Float = 0.6
    var otherAudioPlaying = false
    var isBackground = false
    /// On screen but not active: Control Center, the app switcher, Siri, a permission prompt.
    var isInactive = false
    var isInterrupted = false
    var isInWorkout = false
    var engineFailed = false

    /// Package 10 (workout music) may not ship. Until it does, workouts are silent whatever the toggle says.
    static var workoutMusicShips = false

    /// Effects are this much quieter while another app plays audio.
    static let otherAudioEffectsFactor: Float = 0.35

    var musicSilence: AudioSilenceReasons {
        var reasons: AudioSilenceReasons = []
        if !musicEnabled { reasons.insert(.musicOff) }
        if musicVolume <= 0 { reasons.insert(.volumeZero) }
        if otherAudioPlaying { reasons.insert(.otherAudio) }
        if isBackground { reasons.insert(.background) }
        if isInactive { reasons.insert(.inactive) }
        if isInterrupted { reasons.insert(.interruption) }
        if isInWorkout && !(Self.workoutMusicShips && musicDuringWorkouts) { reasons.insert(.workout) }
        if engineFailed { reasons.insert(.engineFailure) }
        return reasons
    }

    var isMusicAudible: Bool { musicSilence.isEmpty }

    /// Linear gain for effects, or 0 when they must not sound at all.
    var effectsGain: Float {
        guard effectsEnabled, !isBackground, !isInactive, !isInterrupted, !isInWorkout, !engineFailed else { return 0 }
        let factor: Float = otherAudioPlaying ? Self.otherAudioEffectsFactor : 1
        return max(0, min(1, effectsVolume)) * factor
    }
}

/// Converts the fixed decibel gains of the music map to linear amplitude, scaled by the user's volume.
enum AudioLevel {
    static func linear(fromDb db: Double) -> Float {
        Float(pow(10, db / 20))
    }

    static func musicLevel(gainDb: Double, userVolume: Float) -> Float {
        linear(fromDb: gainDb) * max(0, min(1, userVolume))
    }
}
