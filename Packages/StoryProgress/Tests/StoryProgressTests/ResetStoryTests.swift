import XCTest
@testable import StoryProgress

/// `.newPlaythrough` ("Reset story"): the story starts over and earlier workouts no longer count.
final class ResetStoryTests: XCTestCase {
    private let resetAt = Fx.date(2027, 1, 8, 12)

    private func reset() -> StoryState {
        let played = Fx.train(days: 4...6, Fx.started(2027, 1, 4))
        return Fx.apply(.newPlaythrough, played, resetAt)
    }

    private func reconcile(_ s: StoryState, _ records: [StoryWorkoutRecord], _ now: Date) -> StoryState {
        StoryProgress.reconcile(workouts: records, state: s, now: now, calendar: Fx.calendar(), config: Fx.config)
    }

    func testResetClearsTheStoryAndRemembersWhenItStarted() {
        let s = reset()
        XCTAssertEqual(s.playthroughStartedAt, resetAt)
        XCTAssertFalse(s.introDone)
        XCTAssertNil(s.currentCycle)
        XCTAssertTrue(s.creditedWorkoutIDs.isEmpty)
        XCTAssertEqual(Fx.plan(s, resetAt), [.scene(StorySceneID.firstRun)])
    }

    func testAWorkoutFromBeforeTheResetIsNotCreditedAndOneAfterIsStashed() {
        var s = reset()
        let before = Fx.record("old", startedAt: Fx.date(2027, 1, 7, 18))
        let after = Fx.record("new", startedAt: Fx.date(2027, 1, 9, 18))
        s = reconcile(s, [before, after], Fx.date(2027, 1, 9, 20))
        XCTAssertEqual(s.preIntroWorkouts.map(\.id), ["new"])
        XCTAssertNil(s.workoutDayKeys["old"])
    }

    func testAfterTheIntroOnlyWorkoutsFromAfterTheResetCredit() {
        var s = reset()
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), s, Fx.date(2027, 1, 9, 9))
        s = Fx.apply(.visitWorkoutReached, s, Fx.date(2027, 1, 9, 9))
        let records = [
            Fx.record("old", startedAt: Fx.date(2027, 1, 7, 18)),
            Fx.record("new", startedAt: Fx.date(2027, 1, 9, 18)),
        ]
        s = reconcile(s, records, Fx.date(2027, 1, 9, 20))
        XCTAssertFalse(s.creditedWorkoutIDs.contains("old"))
        XCTAssertTrue(s.creditedWorkoutIDs.contains("new"))
    }

    func testASaveWithoutTheNewFieldStillLoads() throws {
        let data = try JSONEncoder().encode(StoryState())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "playthroughStartedAt")
        let old = try JSONSerialization.data(withJSONObject: object)
        let loaded = try JSONDecoder().decode(StoryState.self, from: old)
        XCTAssertNil(loaded.playthroughStartedAt)
    }

    func testTheStartRoundTrips() throws {
        let s = reset()
        let back = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.playthroughStartedAt, resetAt)
    }
}
