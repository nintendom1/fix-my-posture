import XCTest
@testable import StoryProgress

/// Review fixes F1 (late saves credit an archived week), F2 (no overlapping week after a clock rollback),
/// F3 (a finished scene keeps its random picks).
final class FixRoundTests: XCTestCase {
    // MARK: F1

    func testWorkoutStartedBeforeArchivalButSavedAfterStillCreditsItsWeek() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.train(days: 10...15, s)
        XCTAssertEqual(s.currentCycle?.score, 6)
        let started = Fx.date(2027, 1, 16, 23, 59)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 17, 0, 1))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 6)
        XCTAssertFalse(s.daySevenUnlocked)

        let late = Fx.date(2027, 1, 17, 0, 20)
        s = Fx.save("late", startedAt: started, sets: 3, s, now: late)
        XCTAssertEqual(s.archivedCycles.count, 1, "one archive per absence")
        XCTAssertEqual(s.archivedCycles[0].score, 7)
        XCTAssertEqual(s.archivedCycles[0].creditedDayKeys.count, 7)
        XCTAssertEqual(s.archivedCycles[0].finishedSets, 6 + 3)
        XCTAssertEqual(s.archivedCycles[0].grade, Fx.config.grade(forScore: 7, finishedSets: 9, poorFinishedSets: 0))
        XCTAssertEqual(s.lastScore, 7)
        XCTAssertTrue(s.daySevenUnlocked)
        XCTAssertTrue(s.creditedWorkoutIDs.contains("late"))
        XCTAssertNil(s.currentCycle)

        // Saving it again, or reconciling, credits nothing twice.
        let again = Fx.save("late", startedAt: started, sets: 3, s, now: late)
        XCTAssertEqual(again, Fx.apply(.workoutSaved(Fx.record("late", startedAt: started, sets: 3)), s, late))
        XCTAssertEqual(again.archivedCycles[0].finishedSets, 9)
        XCTAssertEqual(again.totalCreditedDays, s.totalCreditedDays)
        let reconciled = StoryProgress.reconcile(workouts: [Fx.record("late", startedAt: started, sets: 3)], state: again, now: late, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(reconciled.archivedCycles, again.archivedCycles)
        XCTAssertEqual(reconciled.storyWorkoutCount, again.storyWorkoutCount)
    }

    func testWorkoutThatStartedBeforeTheArchivedWeekIsIgnored() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 17, 0, 1))
        let before = s
        s = Fx.save("old", startedAt: Fx.date(2027, 1, 9, 18), s, now: Fx.date(2027, 1, 17, 0, 20))
        XCTAssertEqual(s.archivedCycles, before.archivedCycles)
        XCTAssertFalse(s.creditedWorkoutIDs.contains("old"))
        XCTAssertEqual(s.totalCreditedDays, before.totalCreditedDays)
    }

    // MARK: F2

    func testStoryVisitAfterClockRollbackDoesNotStartAnOverlappingWeek() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertNil(s.currentCycle)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, Fx.date(2027, 1, 12))
        XCTAssertNil(s.currentCycle, "a week starting Jan 12 would overlap archived Jan 10-16")
        XCTAssertNil(s.activeVisit?.cycleNumber)

        // Past the archived week, a visit starts the next one as before.
        let later = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20)), Fx.date(2027, 1, 21))
        XCTAssertEqual(later.currentCycle?.startDayKey, "2027-01-21")
    }

    // MARK: F3

    func testCompletedSceneKeepsItsRandomPicksAcrossReload() throws {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 11))
        s = Fx.apply(.visitProgressed(node: "greet", randomPicks: ["greet": 2]), s, Fx.date(2027, 1, 11))
        s = Fx.apply(.visitProgressed(node: "close", randomPicks: ["close": 1]), s, Fx.date(2027, 1, 11))
        s = Fx.apply(.notToday, s, Fx.date(2027, 1, 11))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daily), s, Fx.date(2027, 1, 11))
        XCTAssertNil(s.activeVisit)

        let reloaded = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(reloaded.savedPicks[StorySceneID.daily], ["greet": 2, "close": 1])
        XCTAssertEqual(reloaded.savedResults[StorySceneID.daily], .rough)
    }

    func testStateWithoutSavedPicksStillDecodes() throws {
        let decoded = try JSONDecoder().decode(StoryState.self, from: Data("{}".utf8))
        XCTAssertEqual(decoded.savedPicks, [:])
    }
}
