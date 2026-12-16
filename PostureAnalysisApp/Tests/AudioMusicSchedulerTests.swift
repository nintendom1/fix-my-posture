import XCTest
@testable import PostureAnalysisApp

/// The scheduling rules, driven by a fake clock (the `now` argument).
@MainActor
final class AudioMusicSchedulerTests: XCTestCase {
    private func makeScheduler() throws -> MusicScheduler {
        MusicScheduler(map: try AudioTestMap.load())
    }

    private func startKeys(_ actions: [MusicScheduler.Action]) -> [String] {
        actions.compactMap { if case let .start(key, _, _, _, _, _) = $0 { return key } else { return nil } }
    }

    func testEveryAreaNamesATrackThatShips() throws {
        let map = try AudioTestMap.load()
        for area in MusicArea.allCases {
            let track = try XCTUnwrap(map.track(for: area), "no track for \(area)")
            XCTAssertNotNil(MusicLibrary.url(for: track, bundle: .main), "\(track.file) does not ship")
        }
    }

    func testTheFirstAreaStartsAtOnceOnNodeA() throws {
        var scheduler = try makeScheduler()
        let actions = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(actions, [.start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 0,
                                        fadeIn: 0.5, gainDb: -5.6)])
        XCTAssertEqual(scheduler.currentTrackKey, "sparkling-twilight")
    }

    func testANewAreaTakesOverOnlyAfterItHeldForThreeTenthsOfASecond() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(scheduler.setArea(.routines, now: 10), [])
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 10)), 10.3, accuracy: 1e-9)
        XCTAssertEqual(scheduler.tick(now: 10.29), [])
        let actions = scheduler.tick(now: 10.31)
        XCTAssertEqual(actions, [
            .fadeOut(node: .a, duration: 0.5),
            .start(key: "loading", node: .b, mode: .loop, offset: 0, fadeIn: 0.5, gainDb: -11.2)
        ])
        XCTAssertEqual(scheduler.committedArea, .routines)
    }

    func testReturningBeforeTheDwellKeepsTheCurrentTrackUntouched() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.setArea(.routines, now: 10)
        XCTAssertEqual(scheduler.setArea(.home, now: 11), [])
        XCTAssertNil(scheduler.pending)
        XCTAssertEqual(scheduler.tick(now: 30), [])
        XCTAssertEqual(scheduler.currentTrackKey, "sparkling-twilight")
    }

    func testStayingInOneTrackAcrossAreasNeverRestartsIt() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.opening, now: 0)
        XCTAssertEqual(scheduler.setArea(.home, now: 5), [])
        XCTAssertEqual(scheduler.setArea(.settings, now: 6), [])
        XCTAssertEqual(scheduler.tick(now: 8), [])
        XCTAssertEqual(scheduler.committedArea, .settings)
        XCTAssertNil(scheduler.nextWakeup(now: 8).flatMap { $0 < 100 ? $0 : nil })
    }

    func testReturningToAnAreaResumesItsTrackWhereItLeftOff() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.setArea(.routines, now: 100)
        _ = scheduler.tick(now: 101.5)
        _ = scheduler.setArea(.home, now: 110)
        let actions = scheduler.tick(now: 111.5)
        XCTAssertEqual(actions, [
            .fadeOut(node: .b, duration: 0.5),
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 101.5, fadeIn: 0.5, gainDb: -5.6)
        ])
    }

    func testALoopResumesInsideItsLength() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.routines, now: 0)           // loading, 27 s loop
        _ = scheduler.setArea(.progress, now: 70)
        _ = scheduler.tick(now: 71.5)                        // left at 71.5 s: 71.5 mod 27 = 17.5
        _ = scheduler.setArea(.routines, now: 80)
        let actions = scheduler.tick(now: 81.5)
        guard case let .start(key, _, mode, offset, _, _)? = actions.last else { return XCTFail("no start") }
        XCTAssertEqual(key, "loading")
        XCTAssertEqual(mode, .loop)
        XCTAssertEqual(offset, 17.5, accuracy: 1e-9)
    }

    func testTheSecondPlaybackOfSparklingTwilightStartsAt178Point8() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(MusicTiming.restartPoint(trackSeconds: 182), 178.8, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 1)), 178.8, accuracy: 1e-9)
        XCTAssertEqual(scheduler.tick(now: 178.7), [])
        let actions = scheduler.tick(now: 178.81)
        XCTAssertEqual(actions, [
            .start(key: "sparkling-twilight", node: .b, mode: .stream, offset: 0, fadeIn: 0, gainDb: -5.6)
        ])
        XCTAssertEqual(scheduler.foreground?.node, .b)
        XCTAssertEqual(scheduler.tails.count, 1)
        // The first playback runs out at 182 s and is forgotten.
        _ = scheduler.tick(now: 182.1)
        XCTAssertTrue(scheduler.tails.isEmpty)
        // The second one hands over to the first node in turn.
        let again = scheduler.tick(now: 178.81 + 178.8 + 0.01)
        XCTAssertEqual(startKeys(again), ["sparkling-twilight"])
        XCTAssertEqual(scheduler.foreground?.node, .a)
    }

    func testStreamedTrackIsNeverGivenAGapOrAnEditedStart() throws {
        var scheduler = try makeScheduler()
        let first = scheduler.setArea(.home, now: 0)
        guard case let .start(_, _, mode, offset, _, _)? = first.first else { return XCTFail("no start") }
        XCTAssertEqual(mode, .stream)
        XCTAssertEqual(offset, 0)
    }

    func testAreaChangesNeverRestartTheStreamedTrackWhileItsTailRunsOut() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.tick(now: 178.81)               // second playback on node B, tail on node A
        _ = scheduler.setArea(.routines, now: 179)
        let actions = scheduler.tick(now: 180.5)
        XCTAssertTrue(actions.contains(.fadeOut(node: .b, duration: 0.5)))
        XCTAssertEqual(startKeys(actions), ["loading"])
        XCTAssertTrue(scheduler.tails.isEmpty)
    }

    func testWorkoutResultsFanfarePlaysTwiceThenReturnsToHome() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        let actions = scheduler.playFanfare("workoutResults", now: 50)
        XCTAssertEqual(actions, [
            .fadeOut(node: .a, duration: 0.5),
            .start(key: "castle-grounds", node: .b, mode: .fanfare(plays: 2), offset: 0, fadeIn: 0.5, gainDb: -6.9)
        ])
        // Until the engine confirms playback, only the start timeout is scheduled.
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 50)), 50 + MusicTiming.fanfareStartTimeout)
        scheduler.fanfareDidStart(now: 50)
        // Two plays of the exact decoded length (325,801 frames at 44.1 kHz), not the rounded 7 seconds.
        let ends = 50 + 2.0 * 325_801 / 44_100
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 50)), ends + MusicTiming.fanfareGrace, accuracy: 1e-9)
        XCTAssertEqual(scheduler.tick(now: ends + MusicTiming.fanfareGrace - 0.05), [])
        let after = scheduler.tick(now: ends + MusicTiming.fanfareGrace)
        XCTAssertEqual(after, [
            .fadeOut(node: .b, duration: 0),
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 50, fadeIn: 0.5, gainDb: -5.6)
        ])
        XCTAssertNil(scheduler.fanfare)
    }

    func testGradeRevealFanfarePlaysTwiceThenReturnsToTheStory() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.progress, now: 0)
        _ = scheduler.playFanfare("gradeReveal", now: 5)
        scheduler.fanfareDidStart(now: 5)
        // 333,865 frames at 44.1 kHz twice is 15.141 s, not the 16 s the rounded manifest implies.
        let ends = 5 + 2.0 * 333_865 / 44_100
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 5)), ends + MusicTiming.fanfareGrace, accuracy: 1e-9)
        XCTAssertEqual(startKeys(scheduler.fanfareDidFinish(now: ends)), ["hopeful-flute"])
        XCTAssertNil(scheduler.fanfare)
    }

    func testAMoodChosenDuringTheGradeFanfarePlaysWhenItEnds() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.story, now: 0)
        _ = scheduler.playFanfare("gradeReveal", now: 5)
        scheduler.fanfareDidStart(now: 5)
        XCTAssertEqual(scheduler.setStoryMood(.track("low-fi"), now: 6), [])
        XCTAssertEqual(startKeys(scheduler.fanfareDidFinish(now: 30)), ["low-fi"])
    }

    func testFanfareDurationsAreTheExactDecodedLengthsNotTheRoundedSeconds() throws {
        let map = try AudioTestMap.load()
        let castle = try XCTUnwrap(map.tracks["castle-grounds"])
        let house = try XCTUnwrap(map.tracks["random-house-joint"])
        XCTAssertEqual(castle.playbackSeconds, 7.387778, accuracy: 1e-6)
        XCTAssertEqual(house.playbackSeconds, 7.570635, accuracy: 1e-6)
        XCTAssertEqual(castle.playbackSeconds, 325_801.0 / 44_100.0)
        XCTAssertEqual(house.playbackSeconds, 333_865.0 / 44_100.0)
        // Tracks without exact frames keep their manifest seconds.
        XCTAssertEqual(try XCTUnwrap(map.tracks["loading"]).playbackSeconds, 27)
    }

    func testTheScheduledFanfareNeverEndsEarlierThanItsAudio() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.progress, now: 0)
        _ = scheduler.playFanfare("gradeReveal", now: 0)
        XCTAssertNil(try XCTUnwrap(scheduler.fanfare).endsAt, "no end is known before playback is confirmed")
        scheduler.fanfareDidStart(now: 2)   // the decode took two seconds
        let ends = try XCTUnwrap(try XCTUnwrap(scheduler.fanfare).endsAt)
        XCTAssertEqual(ends, 2 + 2 * 333_865.0 / 44_100.0, accuracy: 1e-9)
        // The engine's completion report moves on at once, well inside the 0.5 s allowed gap.
        XCTAssertEqual(startKeys(scheduler.fanfareDidFinish(now: ends + 0.01)), ["hopeful-flute"])
    }

    func testADelayedDecodeNeverLetsTheTimeoutCutTheFanfareShort() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 0)   // castle-grounds on node B
        // The old request-time deadline would have fired here: 2 * 7.387778 + grace, from request time.
        XCTAssertEqual(scheduler.tick(now: 1.0), [])
        scheduler.fanfareDidStart(now: 2)
        let ends = 2 + 2.0 * 325_801 / 44_100
        XCTAssertEqual(scheduler.tick(now: 15.9), [], "still playing at the old deadline")
        XCTAssertNotNil(scheduler.fanfare)
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 15.9)), ends + MusicTiming.fanfareGrace, accuracy: 1e-9)
        // The completion report arrives first and ends the run with no explicit stop.
        let finished = scheduler.fanfareDidFinish(now: ends)
        XCTAssertEqual(startKeys(finished), ["sparkling-twilight"])
        XCTAssertFalse(finished.contains(.fadeOut(node: .b, duration: 0)))
        // A timeout after that finds nothing left to end.
        XCTAssertEqual(scheduler.tick(now: ends + 1), [])
    }

    func testALostCompletionReportEndsWithinTheAllowedGapAndStopsTheFanfareNode() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 0)
        scheduler.fanfareDidStart(now: 0)
        let ends = 2.0 * 325_801 / 44_100
        XCTAssertLessThanOrEqual(MusicTiming.fanfareGrace, 0.5)
        XCTAssertEqual(scheduler.tick(now: ends + MusicTiming.fanfareGrace - 0.01), [])
        let actions = scheduler.tick(now: ends + MusicTiming.fanfareGrace)
        // The fanfare's node is stopped explicitly before the follow-up starts.
        XCTAssertEqual(actions.first, .fadeOut(node: .b, duration: 0))
        XCTAssertEqual(startKeys(actions), ["sparkling-twilight"])
    }

    func testAFanfareThatNeverStartsIsAbandonedAfterTheStartTimeout() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 0)
        XCTAssertEqual(scheduler.tick(now: MusicTiming.fanfareStartTimeout - 0.1), [])
        let actions = scheduler.tick(now: MusicTiming.fanfareStartTimeout)
        XCTAssertEqual(actions.first, .fadeOut(node: .b, duration: 0))
        XCTAssertEqual(startKeys(actions), ["sparkling-twilight"])
    }

    func testAnAreaChosenDuringAFanfareWinsWhenItEnds() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 10)
        XCTAssertEqual(scheduler.setArea(.routines, now: 12), [])
        scheduler.fanfareDidStart(now: 10)
        XCTAssertEqual(startKeys(scheduler.tick(now: 10 + 14.775556 + MusicTiming.fanfareGrace + 0.01)), ["loading"])
    }

    func testAFanfareStartedFromAnotherAreaReturnsToItsOwnFollowUp() throws {
        // The results fanfare belongs to Home even when it starts while Routines is the current area.
        var results = try makeScheduler()
        _ = results.setArea(.routines, now: 0)
        _ = results.playFanfare("workoutResults", now: 10)
        XCTAssertEqual(startKeys(results.fanfareDidFinish(now: 25)), ["sparkling-twilight"])
        XCTAssertEqual(results.committedArea, .home)

        // The grade fanfare belongs to the story even when it starts on Home.
        var grade = try makeScheduler()
        _ = grade.setArea(.home, now: 0)
        _ = grade.playFanfare("gradeReveal", now: 10)
        grade.fanfareDidStart(now: 10)
        XCTAssertEqual(startKeys(grade.tick(now: 10 + 15.141270 + MusicTiming.fanfareGrace + 0.01)), ["hopeful-flute"])
        XCTAssertEqual(grade.committedArea, .story)
    }

    func testNavigationAfterTheFanfareBeganStillOverridesItsFollowUp() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.routines, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 10)
        _ = scheduler.setArea(.progress, now: 12)
        XCTAssertEqual(startKeys(scheduler.fanfareDidFinish(now: 25)), ["loading-2"])
    }

    func testSuspendingAFanfareReturnsToItsFollowUpUnlessNavigationOverrides() throws {
        var fromRoutines = try makeScheduler()
        _ = fromRoutines.setArea(.routines, now: 0)
        _ = fromRoutines.playFanfare("workoutResults", now: 10)
        _ = fromRoutines.suspend(now: 12, fade: 0.4)
        XCTAssertEqual(fromRoutines.committedArea, .home)
        XCTAssertEqual(startKeys(fromRoutines.resume(now: 20)), ["sparkling-twilight"])

        var navigated = try makeScheduler()
        _ = navigated.setArea(.routines, now: 0)
        _ = navigated.playFanfare("workoutResults", now: 10)
        _ = navigated.setArea(.progress, now: 11)
        _ = navigated.suspend(now: 12, fade: 0.4)
        XCTAssertEqual(startKeys(navigated.resume(now: 20)), ["loading-2"])
    }

    func testSuspendFadesOutAndResumeContinuesFromTheSamePlace() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(scheduler.suspend(now: 30, fade: 0.4), [.fadeOut(node: .a, duration: 0.4)])
        XCTAssertNil(scheduler.currentTrackKey)
        XCTAssertEqual(scheduler.setArea(.settings, now: 31), [])
        XCTAssertEqual(scheduler.tick(now: 40), [])
        XCTAssertEqual(scheduler.resume(now: 40), [
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 30, fadeIn: 0.5, gainDb: -5.6)
        ])
    }

    func testASuspendedSchedulerStartsNothingUntilResumed() throws {
        var scheduler = MusicScheduler(map: try AudioTestMap.load(), suspended: true)
        XCTAssertEqual(scheduler.setArea(.home, now: 0), [])
        XCTAssertEqual(startKeys(scheduler.resume(now: 5)), ["sparkling-twilight"])
    }

    func testFanfareIsIgnoredWhileSuspended() throws {
        var scheduler = MusicScheduler(map: try AudioTestMap.load(), suspended: true)
        XCTAssertEqual(scheduler.playFanfare("workoutResults", now: 0), [])
    }

    func testLoopTrimDropsOnlyTheThirtyOneMillisecondEncoderSilence() {
        XCTAssertEqual(MusicLoopTiming.firstFrame(sampleRate: 44_100), 1_367)
        XCTAssertEqual(MusicLoopTiming.keptFrames(totalFrames: 44_100, sampleRate: 44_100), 42_733)
        XCTAssertEqual(MusicLoopTiming.keptFrames(totalFrames: 10, sampleRate: 44_100), 0)
        XCTAssertEqual(MusicLoopTiming.startFrame(offsetSeconds: 0, keptFrames: 42_733, sampleRate: 44_100), 0)
        XCTAssertEqual(MusicLoopTiming.startFrame(offsetSeconds: 1, keptFrames: 42_733, sampleRate: 44_100),
                       44_100 % 42_733)
    }
}
