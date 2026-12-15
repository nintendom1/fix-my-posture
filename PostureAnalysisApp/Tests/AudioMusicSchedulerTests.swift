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
                                        fadeIn: 0.8, gainDb: -5.6)])
        XCTAssertEqual(scheduler.currentTrackKey, "sparkling-twilight")
    }

    func testANewAreaTakesOverOnlyAfterItHeldForOnePointFiveSeconds() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(scheduler.setArea(.routines, now: 10), [])
        XCTAssertEqual(scheduler.nextWakeup(now: 10), 11.5)
        XCTAssertEqual(scheduler.tick(now: 11.4), [])
        let actions = scheduler.tick(now: 11.5)
        XCTAssertEqual(actions, [
            .fadeOut(node: .a, duration: 0.8),
            .start(key: "loading", node: .b, mode: .loop, offset: 0, fadeIn: 0.8, gainDb: -11.2)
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
            .fadeOut(node: .b, duration: 0.8),
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 101.5, fadeIn: 0.8, gainDb: -5.6)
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
        XCTAssertTrue(actions.contains(.fadeOut(node: .b, duration: 0.8)))
        XCTAssertEqual(startKeys(actions), ["loading"])
        XCTAssertTrue(scheduler.tails.isEmpty)
    }

    func testWorkoutResultsFanfarePlaysTwiceThenReturnsToHome() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        let actions = scheduler.playFanfare("workoutResults", now: 50)
        XCTAssertEqual(actions, [
            .fadeOut(node: .a, duration: 0.8),
            .start(key: "castle-grounds", node: .b, mode: .fanfare(plays: 2), offset: 0, fadeIn: 0.8, gainDb: -6.9)
        ])
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 50)), 64, accuracy: 1e-9)
        XCTAssertEqual(scheduler.tick(now: 63.9), [])
        let after = scheduler.tick(now: 64)
        XCTAssertEqual(after, [
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 50, fadeIn: 0.8, gainDb: -5.6)
        ])
        XCTAssertNil(scheduler.fanfare)
    }

    func testGradeRevealFanfarePlaysTwiceThenReturnsToProgress() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.progress, now: 0)
        _ = scheduler.playFanfare("gradeReveal", now: 5)
        XCTAssertEqual(try XCTUnwrap(scheduler.nextWakeup(now: 5)), 21, accuracy: 1e-9)
        let after = scheduler.tick(now: 21)
        XCTAssertEqual(startKeys(after), ["loading-2"])
    }

    func testAnAreaChosenDuringAFanfareWinsWhenItEnds() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        _ = scheduler.playFanfare("workoutResults", now: 10)
        XCTAssertEqual(scheduler.setArea(.routines, now: 12), [])
        XCTAssertEqual(startKeys(scheduler.tick(now: 24)), ["loading"])
    }

    func testSuspendFadesOutAndResumeContinuesFromTheSamePlace() throws {
        var scheduler = try makeScheduler()
        _ = scheduler.setArea(.home, now: 0)
        XCTAssertEqual(scheduler.suspend(now: 30, fade: 0.4), [.fadeOut(node: .a, duration: 0.4)])
        XCTAssertNil(scheduler.currentTrackKey)
        XCTAssertEqual(scheduler.setArea(.settings, now: 31), [])
        XCTAssertEqual(scheduler.tick(now: 40), [])
        XCTAssertEqual(scheduler.resume(now: 40), [
            .start(key: "sparkling-twilight", node: .a, mode: .stream, offset: 30, fadeIn: 0.8, gainDb: -5.6)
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
