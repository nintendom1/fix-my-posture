import XCTest
@testable import PostureAnalysisApp

@MainActor
final class AudioSoundPreferencesTests: XCTestCase {
    private func makeDefaults() -> (UserDefaults, String) {
        let suite = "AudioSoundPreferencesTests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: suite)!, suite)
    }

    func testDefaultsAreMusicOnEffectsOnWorkoutMusicOnAtSixtyPercent() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let stores: [any AppPreferencesStoring] = [UserDefaultsPreferences(defaults: defaults), InMemoryPreferences()]
        for preferences in stores {
            XCTAssertTrue(preferences.musicEnabled)
            XCTAssertTrue(preferences.effectsEnabled)
            XCTAssertTrue(preferences.musicDuringWorkouts)
            XCTAssertEqual(preferences.musicVolume, 0.6)
            XCTAssertEqual(preferences.effectsVolume, 0.6)
        }
    }

    func testStableKeys() {
        XCTAssertEqual(PreferenceKey.soundMusicEnabled, "settings.sound.musicEnabled")
        XCTAssertEqual(PreferenceKey.soundEffectsEnabled, "settings.sound.effectsEnabled")
        XCTAssertEqual(PreferenceKey.soundMusicDuringWorkouts, "settings.sound.musicDuringWorkouts")
        XCTAssertEqual(PreferenceKey.soundMusicVolume, "settings.sound.musicVolume")
        XCTAssertEqual(PreferenceKey.soundEffectsVolume, "settings.sound.effectsVolume")
    }

    func testValuesPersistUnderTheirKeys() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = UserDefaultsPreferences(defaults: defaults)
        preferences.musicEnabled = false
        preferences.effectsEnabled = false
        preferences.musicDuringWorkouts = false
        preferences.musicVolume = 0.3
        preferences.effectsVolume = 0.9

        let reloaded = UserDefaultsPreferences(defaults: defaults)
        XCTAssertFalse(reloaded.musicEnabled)
        XCTAssertFalse(reloaded.effectsEnabled)
        XCTAssertFalse(reloaded.musicDuringWorkouts)
        XCTAssertEqual(reloaded.musicVolume, 0.3)
        XCTAssertEqual(reloaded.effectsVolume, 0.9)
        XCTAssertEqual(defaults.object(forKey: "settings.sound.musicEnabled") as? Bool, false)
        XCTAssertEqual(defaults.object(forKey: "settings.sound.musicVolume") as? Double, 0.3)
    }

    func testVolumesAreClamped() {
        let (defaults, suite) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let stored = UserDefaultsPreferences(defaults: defaults)
        stored.musicVolume = 4
        stored.effectsVolume = -2
        XCTAssertEqual(stored.musicVolume, 1)
        XCTAssertEqual(stored.effectsVolume, 0)

        let memory = InMemoryPreferences()
        memory.musicVolume = .nan
        memory.effectsVolume = 7
        XCTAssertEqual(memory.musicVolume, 0.6)
        XCTAssertEqual(memory.effectsVolume, 1)
    }

    func testSettingsViewModelWritesThroughAndNotifiesTheDirector() {
        let preferences = InMemoryPreferences()
        var notified = 0
        let model = SettingsViewModel(preferences: preferences, router: AppRouter(),
                                      soundDidChange: { notified += 1 })
        XCTAssertTrue(model.musicEnabled)
        XCTAssertEqual(model.musicVolume, 0.6)

        model.musicEnabled = false
        model.effectsEnabled = false
        model.musicDuringWorkouts = false
        model.musicVolume = 0.2
        model.effectsVolume = 0.4
        XCTAssertFalse(preferences.musicEnabled)
        XCTAssertFalse(preferences.effectsEnabled)
        XCTAssertFalse(preferences.musicDuringWorkouts)
        XCTAssertEqual(preferences.musicVolume, 0.2)
        XCTAssertEqual(preferences.effectsVolume, 0.4)
        XCTAssertEqual(notified, 5)
    }

    func testGateSilencesWorkoutsUntilWorkoutMusicShips() {
        XCTAssertFalse(AudioGate.workoutMusicShips)
        var gate = AudioGate()
        XCTAssertTrue(gate.isMusicAudible)
        gate.isInWorkout = true
        XCTAssertEqual(gate.musicSilence, .workout)
        XCTAssertEqual(gate.effectsGain, 0)
    }

    func testGateNamesEveryDeliberateSilence() {
        var gate = AudioGate()
        gate.musicEnabled = false
        gate.musicVolume = 0
        gate.otherAudioPlaying = true
        gate.isBackground = true
        gate.isInterrupted = true
        gate.engineFailed = true
        XCTAssertEqual(gate.musicSilence.names,
                       ["musicOff", "volumeZero", "otherAudio", "background", "interruption", "engineFailure"])
    }

    func testTrackGainsAreFixedDecibelsScaledByTheUserVolume() {
        XCTAssertEqual(AudioLevel.linear(fromDb: 0), 1, accuracy: 1e-6)
        XCTAssertEqual(AudioLevel.linear(fromDb: -6.0206), 0.5, accuracy: 1e-4)
        XCTAssertEqual(AudioLevel.musicLevel(gainDb: 0, userVolume: 0.6), 0.6, accuracy: 1e-6)
        XCTAssertEqual(AudioLevel.musicLevel(gainDb: 0, userVolume: 5), 1, accuracy: 1e-6)
    }
}
