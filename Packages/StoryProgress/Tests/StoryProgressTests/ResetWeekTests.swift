import XCTest
@testable import StoryProgress

/// `.resetWeek`: a normal week end, done early.
final class ResetWeekTests: XCTestCase {
    private func reset(_ state: StoryState, _ now: Date) -> StoryState {
        Fx.apply(.resetWeek, state, now)
    }

    /// Week one started on 4 January, with workouts on the 4th, 5th and 6th.
    private var threeDays: StoryState {
        Fx.train(days: 4...6, Fx.started(2027, 1, 4))
    }

    private let evening = Fx.date(2027, 1, 6, 20)

    func testAWeekWithDaysIsArchivedWithItsGradeAndRatedBeforeDayOne() {
        let s = reset(threeDays, evening)

        XCTAssertNil(s.currentCycle)
        XCTAssertEqual(s.archivedCycles.map(\.score), [3])
        XCTAssertEqual(s.archivedCycles.first?.grade, "B")
        XCTAssertTrue(s.pendingWipe)
        XCTAssertEqual(Fx.plan(s, evening), [.rating(cycleNumber: 1), .scene(StorySceneID.wipeFirst)])
    }

    func testTheNextWeekStartsAtDayOneOnTheSameDayFromAStoryVisit() {
        var s = reset(threeDays, evening)
        let home = StoryProgress.homeSnapshot(state: s, now: evening, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertTrue(home.isBetweenWeeks)

        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, evening)

        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-06")
        XCTAssertEqual(s.currentCycle?.score, 0)
    }

    func testAWeekWithNoFinishedDaysGetsNoRating() {
        let s = reset(Fx.started(2027, 1, 4), evening)

        XCTAssertEqual(s.archivedCycles.map(\.score), [0])
        XCTAssertNil(s.archivedCycles.first?.grade)
        XCTAssertEqual(Fx.plan(s, evening), [.scene(StorySceneID.wipeFirst)])
    }

    func testDaySevenUnlockedOwesNoWipe() {
        var s = Fx.train(days: 4...10, Fx.started(2027, 1, 4))
        XCTAssertTrue(s.daySevenUnlocked)
        s = reset(s, Fx.date(2027, 1, 10, 20))

        XCTAssertFalse(Fx.plan(s, Fx.date(2027, 1, 10, 21)).contains(.scene(StorySceneID.wipeFirst)))
    }

    func testAnOpenVisitIsClosedAsARolloverClosesIt() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), threeDays, evening)
        s = reset(s, evening)

        XCTAssertEqual(s.activeVisit?.result, .rough)
        XCTAssertNil(s.activeVisit?.workoutID)
    }

    func testASecondResetChangesNothing() {
        let once = reset(threeDays, evening)

        XCTAssertEqual(reset(once, evening), once)
    }

    func testResetBeforeTheStoryBeginsDoesNothing() {
        let s = reset(StoryState(), evening)

        XCTAssertNil(s.currentCycle)
        XCTAssertTrue(s.archivedCycles.isEmpty)
        XCTAssertFalse(s.pendingWipe)
    }

    func testTodaysWorkoutsAreNotCreditedAgain() {
        var s = reset(threeDays, evening)
        let old = Fx.record("w1-6", startedAt: Fx.date(2027, 1, 6, 18))

        s = StoryProgress.reconcile(workouts: [old], state: s, now: evening, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertNil(s.currentCycle, "reconcile must not start a week from a spent workout")

        s = Fx.apply(.workoutSaved(old), s, evening)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, evening)
        s = StoryProgress.reconcile(workouts: [old], state: s, now: evening, calendar: Fx.calendar(), config: Fx.config)

        XCTAssertEqual(s.currentCycle?.score, 0)
        XCTAssertEqual(s.currentCycle?.finishedSets, 0)
        XCTAssertEqual(s.archivedCycles.first?.score, 3)
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: "2027-01-06", state: s), [])
    }

    func testAWorkoutAfterTheResetIsDayOneOfTheNewWeek() {
        var s = reset(threeDays, evening)
        s = Fx.save("new", startedAt: Fx.date(2027, 1, 6, 21), s)

        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.archivedCycles.first?.finishedSets, 3)
    }

    func testAWorkoutFromBeforeTheResetSavedLateStaysWithTheOldWeek() {
        var s = reset(threeDays, evening)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, evening)
        s = Fx.save("late", startedAt: Fx.date(2027, 1, 6, 19), s, now: Fx.date(2027, 1, 6, 21))

        XCTAssertEqual(s.currentCycle?.finishedSets, 0)
        XCTAssertEqual(s.archivedCycles.first?.finishedSets, 4)
    }

    func testALateWorkoutOfTheNewWeekIsNotTakenByTheResetOne() {
        var s = reset(threeDays, evening)
        s = Fx.save("new", startedAt: Fx.date(2027, 1, 6, 21), s)
        // Saved after week two (6–12 January) was archived; 7 January is inside both weeks' day keys.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 14))
        s = Fx.save("late", startedAt: Fx.date(2027, 1, 7, 9), s, now: Fx.date(2027, 1, 14))

        XCTAssertEqual(s.archivedCycles.map(\.finishedSets), [3, 2])
    }

    func testTodaysCheckmarkClearsAtTheReset() {
        var s = Fx.visit(StorySceneID.daily, workout: "v", startedAt: evening, threeDays)
        XCTAssertTrue(StoryProgress.isTodayDone(state: s, now: evening, calendar: Fx.calendar()))
        s = reset(s, evening)

        XCTAssertFalse(StoryProgress.isTodayDone(state: s, now: evening, calendar: Fx.calendar()))
    }

    func testTheEarlyEndSurvivesEncoding() throws {
        let s = reset(threeDays, evening)

        let decoded = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))

        XCTAssertEqual(decoded, s)
        XCTAssertEqual(decoded.archivedCycles.first?.endedEarlyDayKey, "2027-01-06")
    }
}
