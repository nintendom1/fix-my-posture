import AVFoundation
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class AudioDirectorTests: XCTestCase {
    private var preferences = InMemoryPreferences()
    private var session = FakeAmbientSession()
    private var backend = FakeAudioBackend()
    private var now = 0.0
    private var delayed: [@MainActor () -> Void] = []
    private var delays: [Double] = []

    override func setUp() async throws {
        preferences = InMemoryPreferences()
        session = FakeAmbientSession()
        backend = FakeAudioBackend()
        now = 0
        delayed = []
        delays = []
    }

    private func makeDirector(map: MusicMap? = nil) throws -> AudioDirector {
        AudioDirector(
            preferences: preferences, session: session, backend: backend,
            map: try map ?? AudioTestMap.load(),
            clock: { [unowned self] in self.now },
            notificationCenter: NotificationCenter(),
            usesTimer: false,
            afterDelay: { [unowned self] seconds, work in
                self.delays.append(seconds)
                self.delayed.append(work)
            }
        )
    }

    private func fireDelayed() {
        let work = delayed
        delayed = []
        work.forEach { $0() }
    }

    func testMusicStartsOnTheAreaOnceTheSessionIsReady() throws {
        let director = try makeDirector()
        director.setArea(.home)
        XCTAssertTrue(backend.log.isEmpty, "nothing plays before the first check")
        director.refreshExternalAudio()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])
        XCTAssertEqual(session.activateCount, 1)
        let snapshot = director.snapshot
        XCTAssertEqual(snapshot.currentTrack, "sparkling-twilight")
        XCTAssertEqual(snapshot.area, "home")
        XCTAssertEqual(snapshot.sessionCategory, "AVAudioSessionCategoryAmbient")
        XCTAssertEqual(snapshot.silenceReasons, [])
        XCTAssertEqual(snapshot.level, AudioLevel.linear(fromDb: -5.6) * 0.6, accuracy: 1e-6)
        XCTAssertNil(snapshot.lastError)
    }

    func testAreaChangesGoThroughTheDwellRule() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        now = 10
        director.setArea(.routines)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])
        now = 11.5
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "loading"])
        XCTAssertEqual(director.snapshot.currentTrack, "loading")
    }

    func testMusicStaysSilentWhileAnotherAppPlaysAudio() throws {
        session.isOtherAudioPlaying = true
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertTrue(backend.startedKeys.isEmpty)
        XCTAssertEqual(director.snapshot.silenceReasons, ["otherAudio"])
        XCTAssertEqual(director.snapshot.level, 0)

        session.isOtherAudioPlaying = false
        director.refreshExternalAudio()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])
    }

    func testTheSilenceHintAloneSilencesMusic() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        session.secondaryAudioShouldBeSilenced = true
        director.refreshExternalAudio()
        XCTAssertEqual(director.snapshot.silenceReasons, ["otherAudio"])
        XCTAssertTrue(backend.log.contains("fadeOut a 0.8"))
        session.secondaryAudioShouldBeSilenced = false
        director.refreshExternalAudio()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "sparkling-twilight"])
    }

    func testTurningMusicOffAndOnAppliesAtOnce() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        preferences.musicEnabled = false
        director.preferencesChanged()
        XCTAssertEqual(director.snapshot.silenceReasons, ["musicOff"])
        XCTAssertTrue(backend.log.contains("fadeOut a 0.8"))
        preferences.musicEnabled = true
        director.preferencesChanged()
        XCTAssertEqual(backend.startedKeys.count, 2)
        XCTAssertEqual(director.snapshot.silenceReasons, [])
    }

    func testZeroMusicVolumeIsSilenceAndAVolumeChangeReachesTheEngine() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        preferences.musicVolume = 0.25
        director.preferencesChanged()
        XCTAssertEqual(backend.musicVolume, 0.25)
        preferences.musicVolume = 0
        director.preferencesChanged()
        XCTAssertEqual(director.snapshot.silenceReasons, ["volumeZero"])
    }

    func testEffectsPlayAtTheUserVolumeAndQuieterWhileAnotherAppPlays() throws {
        let director = try makeDirector()
        director.refreshExternalAudio()
        director.play(.menuSelect)
        XCTAssertEqual(backend.played.map(\.cue), [.menuSelect])
        XCTAssertEqual(backend.played[0].gain, 0.6, accuracy: 1e-6)

        session.isOtherAudioPlaying = true
        director.refreshExternalAudio()
        director.play(.menuBack)
        XCTAssertEqual(backend.played[1].gain, 0.6 * AudioGate.otherAudioEffectsFactor, accuracy: 1e-6)
    }

    func testEffectsOffMeansNoEffects() throws {
        preferences.effectsEnabled = false
        let director = try makeDirector()
        director.refreshExternalAudio()
        director.play(.menuSelect)
        XCTAssertTrue(backend.played.isEmpty)
    }

    func testAnEngineThatCannotStartIsReportedNotHidden() throws {
        backend.failsToStart = true
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertNotNil(director.snapshot.lastError)
        XCTAssertEqual(director.snapshot.silenceReasons, ["engineFailure"])
    }

    func testAMissingMusicMapIsReported() throws {
        let director = AudioDirector(preferences: preferences, session: session, backend: backend, map: nil,
                                     usesTimer: false)
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertEqual(director.snapshot.lastError, "Music map missing")
        XCTAssertNil(director.snapshot.currentTrack)
    }

    func testRebuildingTheEngineBringsTheSameTrackBackWhereItWas() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        now = 42
        backend.onNeedsRebuild?()
        XCTAssertEqual(backend.rebuildCount, 1)
        XCTAssertEqual(backend.log.last, "start sparkling-twilight a offset=42.0 fadeIn=0.8")
        XCTAssertEqual(director.snapshot.currentTrack, "sparkling-twilight")
    }

    func testInterruptionsSilenceMusicUntilTheyEnd() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.handleInterruption(Notification(
            name: AVAudioSession.interruptionNotification, object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]))
        XCTAssertEqual(director.snapshot.silenceReasons, ["interruption"])
        director.handleInterruption(Notification(
            name: AVAudioSession.interruptionNotification, object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue]))
        XCTAssertEqual(director.snapshot.silenceReasons, [])
        XCTAssertEqual(backend.startedKeys.count, 2)
    }

    func testFanfaresPlayOnlyWhileMusicIsAudible() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.playFanfare(.workoutResults)
        XCTAssertTrue(backend.startedKeys.isEmpty)
        director.refreshExternalAudio()
        director.playFanfare(.workoutResults)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "castle-grounds"])
    }

    // MARK: - Workout handover

    func testWorkoutHandoverFadesOverFourTenthsThenStopsTheEngineThenReleasesTheSession() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        var order: [String] = []
        director.prepareForWorkout { order.append("completion") }
        XCTAssertTrue(order.isEmpty, "the workout session must wait for the fade")
        XCTAssertEqual(delays, [0.4])
        XCTAssertTrue(backend.log.contains("fadeOut a 0.4"))
        XCTAssertFalse(backend.log.contains("stop"))
        XCTAssertTrue(director.snapshot.isInWorkout)

        fireDelayed()
        XCTAssertEqual(backend.log.last, "stop")
        XCTAssertEqual(session.deactivateCount, 1)
        XCTAssertEqual(order, ["completion"])
        XCTAssertEqual(director.snapshot.silenceReasons, ["workout"])
    }

    func testWorkoutHandoverWithSilentMusicStopsTheEngineAtOnce() throws {
        preferences.musicEnabled = false
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.play(.toggle)
        var completed = false
        director.prepareForWorkout { completed = true }
        XCTAssertTrue(completed)
        XCTAssertTrue(delays.isEmpty)
        XCTAssertEqual(backend.log.last, "stop")
    }

    func testWorkoutsAreSilentEvenWithMusicDuringWorkoutsOn() throws {
        XCTAssertTrue(preferences.musicDuringWorkouts)
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.prepareForWorkout {}
        fireDelayed()
        let started = backend.startedKeys.count
        director.setArea(.workout)
        director.play(.setCompleted)
        director.playFanfare(.workoutResults)
        XCTAssertEqual(backend.startedKeys.count, started)
        XCTAssertTrue(backend.played.isEmpty)
        XCTAssertEqual(director.snapshot.area, "workout")
    }

    func testMusicComesBackWhereItWasAfterTheWorkoutSessionDeactivates() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        now = 20
        director.prepareForWorkout {}
        fireDelayed()
        now = 620
        director.workoutDidEnd()
        XCTAssertFalse(director.snapshot.isInWorkout)
        XCTAssertEqual(backend.log.last, "start sparkling-twilight a offset=20.0 fadeIn=0.8")
        XCTAssertEqual(session.activateCount, 2)
    }

    func testBackToBackWorkoutsHandOverOnce() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.prepareForWorkout {}
        var secondCompleted = false
        director.prepareForWorkout { secondCompleted = true }
        XCTAssertTrue(secondCompleted)
        director.workoutDidEnd()
        XCTAssertTrue(director.snapshot.isInWorkout, "one workout is still open")
        fireDelayed()
        director.workoutDidEnd()
        XCTAssertFalse(director.snapshot.isInWorkout)
    }

    func testEndingAWorkoutBeforeTheFadeFinishesStillCompletes() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        var completed = false
        director.prepareForWorkout { completed = true }
        director.workoutDidEnd()
        fireDelayed()
        XCTAssertTrue(completed)
        XCTAssertFalse(director.snapshot.isInWorkout)
    }
}
