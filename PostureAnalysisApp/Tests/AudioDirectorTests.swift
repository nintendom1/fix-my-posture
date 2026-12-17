import AVFoundation
import UIKit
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

    private func makeDirector(map: MusicMap? = nil,
                              notificationCenter: NotificationCenter = NotificationCenter()) throws -> AudioDirector {
        AudioDirector(
            preferences: preferences, session: session, backend: backend,
            map: try map ?? AudioTestMap.load(),
            clock: { [unowned self] in self.now },
            notificationCenter: notificationCenter,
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
        now = 10.29
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])
        now = 10.31
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "loading"])
        XCTAssertEqual(director.snapshot.currentTrack, "loading")
    }

    // MARK: - Preload

    private let menuLoops = ["hopeful-flute", "loading", "loading-2", "low-fi", "rom-hack", "try-to-rebuild"]

    func testTheMenuLoopsArePreloadedOnceWhenMusicFirstBecomesAudible() throws {
        let director = try makeDirector()
        director.setArea(.home)
        XCTAssertTrue(backend.preloads.isEmpty)
        director.refreshExternalAudio()
        XCTAssertEqual(backend.preloads, [menuLoops])

        director.setArea(.routines)
        now = 1
        director.tick()
        backend.onNeedsRebuild?()
        director.prepareForWorkout {}
        fireDelayed()
        director.workoutDidEnd()
        XCTAssertEqual(backend.preloads.count, 1)
    }

    func testAnEngineStartedOnlyForEffectsPreloadsNothingUntilMusicIsAudible() throws {
        preferences.musicEnabled = false
        let director = try makeDirector()
        director.refreshExternalAudio()
        director.play(.menuSelect)
        XCTAssertTrue(backend.isRunning)
        XCTAssertTrue(backend.preloads.isEmpty)

        preferences.musicEnabled = true
        director.preferencesChanged()
        XCTAssertEqual(backend.preloads, [menuLoops])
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
        XCTAssertTrue(backend.log.contains("fadeOut a 0.5"))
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
        XCTAssertTrue(backend.log.contains("fadeOut a 0.5"))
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

    func testTheLaunchOutputGainScalesMusicAndEffectsAndSurvivesPreferenceChangesAndRebuilds() throws {
        let director = try makeDirector()
        director.outputGain = 0.5
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertEqual(backend.startVolumes.last ?? -1, 0.3, accuracy: 1e-6, "0.6 music volume times 0.5")
        XCTAssertEqual(try XCTUnwrap(backend.musicVolume), 0.3, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(backend.effectsGain), 0.3, accuracy: 1e-6)
        XCTAssertEqual(director.snapshot.level, AudioLevel.linear(fromDb: -5.6) * 0.3, accuracy: 1e-6)
        director.play(.menuSelect)
        XCTAssertEqual(backend.played[0].gain, 0.3, accuracy: 1e-6)

        preferences.musicVolume = 0.5
        preferences.effectsVolume = 0.4
        director.preferencesChanged()
        XCTAssertEqual(try XCTUnwrap(backend.musicVolume), 0.25, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(backend.effectsGain), 0.2, accuracy: 1e-6)

        backend.onNeedsRebuild?()
        XCTAssertEqual(backend.rebuildCount, 1)
        XCTAssertEqual(try XCTUnwrap(backend.musicVolume), 0.25, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(backend.effectsGain), 0.2, accuracy: 1e-6)
        XCTAssertEqual(backend.startVolumes.last ?? -1, 0.25, accuracy: 1e-6)
    }

    func testAnOutputGainOfZeroIsSilentForMusicAndEffects() throws {
        let director = try makeDirector()
        director.outputGain = 0
        director.setArea(.home)
        director.refreshExternalAudio()
        director.play(.menuSelect)
        XCTAssertTrue(backend.played.isEmpty)
        XCTAssertEqual(backend.startVolumes.last ?? -1, 0, accuracy: 1e-9)
        XCTAssertEqual(backend.musicVolume, 0)
        XCTAssertEqual(director.snapshot.level, 0, accuracy: 1e-9)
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
        XCTAssertEqual(backend.log.last, "start sparkling-twilight a offset=42.0 fadeIn=0.5")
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
        XCTAssertEqual(backend.log.last, "start sparkling-twilight a offset=20.0 fadeIn=0.5")
        XCTAssertEqual(session.activateCount, 2)
    }

    func testBackToBackWorkoutsHandOverOnce() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        var firstCompleted = false
        director.prepareForWorkout { firstCompleted = true }
        var secondCompleted = false
        director.prepareForWorkout { secondCompleted = true }
        XCTAssertFalse(secondCompleted, "the second workout waits for the same fade, stop and deactivation")
        XCTAssertEqual(delays, [0.4], "one handover, one fade")
        fireDelayed()
        XCTAssertTrue(firstCompleted)
        XCTAssertTrue(secondCompleted)
        XCTAssertEqual(session.deactivateCount, 1)
        director.workoutDidEnd()
        XCTAssertTrue(director.snapshot.isInWorkout, "one workout is still open")
        director.workoutDidEnd()
        XCTAssertFalse(director.snapshot.isInWorkout)
    }

    func testTwoWorkoutSessionsPreparedWithinTheFadeConfigureNothingBeforeTheEngineStops() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        let firstOwner = FakeAudioSession()
        let secondOwner = FakeAudioSession()
        let first = DirectedWorkoutAudioSession(owner: firstOwner, handover: director)
        let second = DirectedWorkoutAudioSession(owner: secondOwner, handover: director)

        first.configureBaseCategory()
        second.configureBaseCategory()
        XCTAssertTrue(backend.isRunning, "the ambient engine is still fading out")
        XCTAssertTrue(firstOwner.calls.isEmpty)
        XCTAssertTrue(secondOwner.calls.isEmpty, "the second session must not configure while the engine runs")

        fireDelayed()
        XCTAssertFalse(backend.isRunning)
        XCTAssertEqual(firstOwner.calls, [.configureBaseCategory])
        XCTAssertEqual(secondOwner.calls, [.configureBaseCategory])
    }

    // MARK: - Recovery

    func testAFailedStartIsRetriedWhenTheAppReturnsToTheForeground() throws {
        backend.failsToStart = true
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertEqual(director.snapshot.silenceReasons, ["engineFailure"])
        XCTAssertTrue(backend.startedKeys.isEmpty)

        backend.failsToStart = false
        director.refreshExternalAudio()
        XCTAssertEqual(director.snapshot.silenceReasons, [])
        XCTAssertNil(director.snapshot.lastError)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])
        director.play(.menuSelect)
        XCTAssertEqual(backend.played.count, 1, "effects come back with the engine")
    }

    func testAFailedStartIsAlsoRetriedByAPreferenceChangeAnAreaChangeAndAnEffect() throws {
        backend.failsToStart = true
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        backend.failsToStart = false
        preferences.musicVolume = 0.5
        director.preferencesChanged()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])

        // An effect alone retries too.
        let effectsOnly = try makeDirector()
        backend.failsToStart = true
        preferences.musicEnabled = false
        effectsOnly.preferencesChanged()
        effectsOnly.play(.menuSelect)
        XCTAssertTrue(backend.played.isEmpty)
        backend.failsToStart = false
        effectsOnly.play(.menuSelect)
        XCTAssertEqual(backend.played.count, 1)
    }

    func testAnEffectThatRecoversTheEngineAlsoBringsMusicBackAndNavigationThenWorks() throws {
        backend.failsToStart = true
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        XCTAssertEqual(director.snapshot.silenceReasons, ["engineFailure"])
        XCTAssertTrue(backend.startedKeys.isEmpty)

        // Startup succeeds again, and only an effect notices.
        backend.failsToStart = false
        director.play(.menuSelect)
        XCTAssertEqual(backend.played.count, 1)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"], "recovery resumes the selected music")
        XCTAssertEqual(director.snapshot.silenceReasons, [])
        XCTAssertEqual(director.snapshot.currentTrack, "sparkling-twilight")

        // Navigation afterwards behaves normally.
        director.setArea(.routines)
        now = 2
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "loading"])
    }

    // MARK: - Fanfare timing through the director

    private func playFanfareWithDelayedDecode() throws -> AudioDirector {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.playFanfare(.workoutResults)   // requested at time 0; the decode finishes at time 2
        now = 2
        backend.onFanfareStarted?()
        return director
    }

    func testADelayedDecodeDoesNotLetTheTimeoutCutTheFanfareShortAndTheReportEndsIt() throws {
        let director = try playFanfareWithDelayedDecode()
        // Castle Grounds really ends at 2 + 14.775556 = 16.776; the request-time deadline was 15.776.
        now = 15.9
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "castle-grounds"])
        XCTAssertFalse(backend.log.contains("fadeOut b 0.0"))

        now = 16.78
        backend.onFanfareFinished?()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "castle-grounds", "sparkling-twilight"])
        XCTAssertFalse(backend.log.contains("fadeOut b 0.0"), "a reported finish needs no explicit stop")
    }

    func testALostFanfareReportEndsAfterTheExactEndPlusGraceAndStopsItsNodeFirst() throws {
        let director = try playFanfareWithDelayedDecode()
        now = 2 + 2.0 * 325_801 / 44_100 + MusicTiming.fanfareGrace - 0.01
        director.tick()
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "castle-grounds"])
        now += 0.02
        director.tick()
        XCTAssertEqual(backend.startedKeys.last, "sparkling-twilight")
        let stop = try XCTUnwrap(backend.log.firstIndex(of: "fadeOut b 0.0"))
        let follow = try XCTUnwrap(backend.log.lastIndex { $0.hasPrefix("start sparkling-twilight") })
        XCTAssertLessThan(stop, follow)
    }

    func testAResetDuringAWorkoutRebuildsTheGraphBeforeTheNextAmbientStart() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.prepareForWorkout {}
        fireDelayed()
        backend.onNeedsRebuild?()
        XCTAssertEqual(backend.rebuildCount, 0, "the workout owns the session; nothing is touched now")
        director.workoutDidEnd()
        XCTAssertEqual(backend.rebuildCount, 1)
        XCTAssertEqual(backend.startedKeys.count, 2)
        XCTAssertEqual(director.snapshot.silenceReasons, [])
    }

    func testAResetDuringTheHandoverFadeAlsoRebuildsAfterDeactivation() throws {
        let director = try makeDirector()
        director.setArea(.home)
        director.refreshExternalAudio()
        director.prepareForWorkout {}
        backend.onNeedsRebuild?()
        fireDelayed()
        director.workoutDidEnd()
        XCTAssertEqual(backend.rebuildCount, 1)
        // The flag is spent: a later ordinary workout cycle only starts the engine.
        director.prepareForWorkout {}
        fireDelayed()
        director.workoutDidEnd()
        XCTAssertEqual(backend.rebuildCount, 1)
    }

    func testAnInactiveGateSilencesMusicAndEffects() {
        var gate = AudioGate()
        gate.isInactive = true
        XCTAssertEqual(gate.musicSilence, .inactive)
        XCTAssertEqual(gate.effectsGain, 0)
    }

    func testResigningActiveFadesMusicQuicklyAndBlocksEffectsUntilActiveAgain() throws {
        let center = NotificationCenter()
        let director = AudioDirector(preferences: preferences, session: session, backend: backend,
                                     map: try AudioTestMap.load(), clock: { [unowned self] in self.now },
                                     notificationCenter: center, usesTimer: false)
        director.start()
        director.setArea(.home)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight"])

        now = 20
        center.post(name: UIApplication.willResignActiveNotification, object: nil)
        XCTAssertTrue(backend.log.contains("fadeOut a \(AudioDirector.inactiveFade)"))
        XCTAssertEqual(director.snapshot.silenceReasons, ["inactive"])
        director.play(.menuSelect)
        director.playFanfare(.gradeReveal)
        XCTAssertTrue(backend.played.isEmpty)
        XCTAssertEqual(backend.startedKeys.count, 1)

        now = 30
        center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(director.snapshot.silenceReasons, [])
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "sparkling-twilight"])
        guard case let .start(_, _, _, offset, _, _) = backend.started.last else { return XCTFail("no restart") }
        XCTAssertEqual(offset, 20, accuracy: 1e-6, "Music resumes where it was.")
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

    // MARK: - Playback lost after the hand-back

    private func audibleDirector(_ area: MusicArea = .home,
                                 notificationCenter: NotificationCenter = NotificationCenter()) throws -> AudioDirector {
        let director = try makeDirector(notificationCenter: notificationCenter)
        director.setArea(area)
        director.refreshExternalAudio()
        return director
    }

    private func returnFromWorkout(_ director: AudioDirector) {
        director.prepareForWorkout {}
        fireDelayed()
        director.workoutDidEnd()
    }

    func testDroppedPlaybackAfterAWorkoutRestartsTheMusicByItself() throws {
        let director = try audibleDirector()
        now = 20
        returnFromWorkout(director)
        delays = []
        backend.losePlayback()
        XCTAssertEqual(delays, [0.25])
        fireDelayed()
        XCTAssertEqual(backend.log.last, "start sparkling-twilight a offset=20.0 fadeIn=0.5")
        XCTAssertTrue(backend.isRunning)
        XCTAssertEqual(session.activateCount, 3, "the session is activated again, not assumed")
    }

    func testAStartThatKeepsFailingIsRetriedAFewTimesWithGrowingDelaysAndThenLeftAlone() throws {
        let director = try audibleDirector()
        backend.failsToStart = true
        returnFromWorkout(director)
        delays = [delays.last!]
        for _ in 0..<10 where !delayed.isEmpty { fireDelayed() }
        XCTAssertEqual(delays, [0.25, 0.5, 1, 2, 4])
        XCTAssertTrue(delayed.isEmpty)

        // Something new happening allows another round, and it can succeed.
        backend.failsToStart = false
        director.setArea(.routines)
        XCTAssertEqual(director.snapshot.currentTrack, "loading")
    }

    func testPlaybackThatKeepsBeingDroppedIsNotRestartedForever() throws {
        let director = try audibleDirector()
        delays = []
        for _ in 0..<10 {
            backend.losePlayback()
            fireDelayed()
        }
        XCTAssertEqual(delays, [0.25, 0.5, 1, 2, 4])
        XCTAssertEqual(director.snapshot.area, "home")
    }

    func testAnEffectThatRestartsAStoppedEngineRestartsTheMusicToo() throws {
        let director = try audibleDirector()
        backend.isRunning = false
        now = 3
        director.play(.menuSelect)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "sparkling-twilight"])
        XCTAssertEqual(backend.played.count, 1)
    }

    func testAnAreaChangeThatRestartsAStoppedEngineRestartsTheMusicThenFollowsTheArea() throws {
        let director = try audibleDirector()
        backend.isRunning = false
        director.setArea(.routines)
        XCTAssertEqual(backend.startedKeys, ["sparkling-twilight", "sparkling-twilight"])
        now = 2
        director.tick()
        XCTAssertEqual(backend.startedKeys.last, "loading")
    }

    func testStoryMusicComesBackAtItsSavedPosition() throws {
        let director = try audibleDirector(.story)
        let track = try XCTUnwrap(director.snapshot.currentTrack)
        now = 7
        returnFromWorkout(director)
        let starts = backend.startedKeys.count
        backend.losePlayback()
        fireDelayed()
        XCTAssertEqual(backend.startedKeys.count, starts + 1)
        XCTAssertEqual(director.snapshot.currentTrack, track)
        XCTAssertTrue(try XCTUnwrap(backend.log.last).hasPrefix("start \(track) "))
        XCTAssertTrue(try XCTUnwrap(backend.log.last).contains("offset=7.0"))
    }

    func testARetryStartsNothingWhileMusicMustStaySilent() throws {
        let center = NotificationCenter()
        let interruption = Notification(
            name: AVAudioSession.interruptionNotification, object: nil,
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
        let blockers: [(String, (AudioDirector) -> Void)] = [
            ("inactive", { _ in center.post(name: UIApplication.willResignActiveNotification, object: nil) }),
            ("background", { _ in center.post(name: UIApplication.didEnterBackgroundNotification, object: nil) }),
            ("interruption", { $0.handleInterruption(interruption) }),
            ("music off", { [preferences] director in
                preferences.musicEnabled = false
                director.preferencesChanged()
            }),
            ("other audio", { [session] director in
                session.isOtherAudioPlaying = true
                director.refreshExternalAudio()
            }),
            ("workout", { $0.prepareForWorkout {} })
        ]
        for (name, block) in blockers {
            preferences.musicEnabled = true
            session.isOtherAudioPlaying = false
            delayed = []
            let director = try audibleDirector(notificationCenter: center)
            // Observes the notifications, and clears what the previous blocker left in the gate.
            director.start()
            center.post(name: UIApplication.didBecomeActiveNotification, object: nil)
            backend.losePlayback()
            block(director)
            let started = backend.startedKeys.count
            for _ in 0..<10 where !delayed.isEmpty { fireDelayed() }
            XCTAssertEqual(backend.startedKeys.count, started, name)
        }
    }

    /// Lost playback with no retry wanted: the ambient session is still active and must be released.
    func testAWorkoutReleasesTheAmbientSessionAfterPlaybackWasLostWithMusicOff() throws {
        preferences.musicEnabled = false
        let director = try audibleDirector()
        director.play(.toggle)
        backend.losePlayback()
        XCTAssertTrue(delays.isEmpty)
        director.prepareForWorkout {}
        XCTAssertEqual(session.deactivateCount, 1)
    }

    func testLossReportedDuringAWorkoutIsIgnored() throws {
        let director = try audibleDirector()
        director.prepareForWorkout {}
        fireDelayed()
        delays = []
        backend.onPlaybackLost?()
        XCTAssertTrue(delays.isEmpty)
    }
}
