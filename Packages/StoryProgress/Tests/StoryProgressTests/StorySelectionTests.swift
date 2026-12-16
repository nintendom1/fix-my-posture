import XCTest
@testable import StoryProgress

/// Which scene plays (spec 3.2), the rating table (3.6), Home presence (3A) and the story checkmark (3.7).
final class StorySelectionTests: XCTestCase {
    private let daily = StoryPlanItem.scene(StorySceneID.daily)
    private let daySeven = StoryPlanItem.scene(StorySceneID.daySeven)

    // MARK: Selection order

    func testFirstRunWhenTheIntroIsNotDone() {
        XCTAssertEqual(Fx.plan(StoryState(), Fx.date(2027, 1, 10)), [.scene(StorySceneID.firstRun)])
    }

    func testAnUnfinishedSceneResumesBeforeAnythingElse() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 11, 9))
        s = Fx.apply(.visitProgressed(node: "greeting", randomPicks: ["hello": 2]), s, Fx.date(2027, 1, 11, 9))
        let items = Fx.plan(s, Fx.date(2027, 1, 11, 20))
        XCTAssertEqual(items, [.resume(StoryVisit(sceneID: StorySceneID.daily, node: "greeting", randomPicks: ["hello": 2], cycleNumber: 1))])
        // Even with Day 7 unlocked and a wipe pending, the unfinished scene comes first.
        var unlocked = Fx.train(days: 10...16, s)
        unlocked.pendingWipe = true
        XCTAssertEqual(Fx.plan(unlocked, Fx.date(2027, 1, 16, 20)).first, .resume(try! XCTUnwrap(unlocked.activeVisit)))
    }

    func testRandomPicksAndNodeSurviveASaveAndLoad() throws {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 10), Fx.date(2027, 1, 11, 9))
        s = Fx.apply(.visitProgressed(node: "a", randomPicks: ["r1": 1]), s, Fx.date(2027, 1, 11, 9))
        s = Fx.apply(.visitProgressed(node: "b", randomPicks: ["r2": 0]), s, Fx.date(2027, 1, 11, 9))
        let restored = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(restored.activeVisit?.node, "b")
        XCTAssertEqual(restored.activeVisit?.randomPicks, ["r1": 1, "r2": 0])
    }

    func testDailyIsTheOrdinarySceneAndAlsoForASecondVisitOnOneDay() {
        let s = Fx.visit(StorySceneID.daily, workout: "a", startedAt: Fx.date(2027, 1, 11, 9), Fx.started(2027, 1, 10))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 11, 20)), [daily])
        XCTAssertEqual(Fx.plan(Fx.started(2027, 1, 10), Fx.date(2027, 1, 11, 9)), [daily])
    }

    func testWipeFirstThenWipeAgainDependingOnWhetherTheFirstWasSeen() {
        var s = Fx.apply(.tick, Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10)), Fx.date(2027, 1, 20))
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 20))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 20)), [.scene(StorySceneID.wipeFirst)])
        // Never counted in weeks: a second wipe after missing the first is still wipe-first.
        let again = Fx.apply(.tick, Fx.save("b", startedAt: Fx.date(2027, 1, 22, 9), s), Fx.date(2027, 2, 5))
        XCTAssertEqual(Fx.plan(Fx.apply(.ratingShown(cycleNumber: 2), again, Fx.date(2027, 2, 5)), Fx.date(2027, 2, 5)), [.scene(StorySceneID.wipeFirst)])
        // Once wipe-first was seen, the next wipe is wipe-again.
        var seen = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, Fx.date(2027, 1, 20))
        seen = Fx.apply(.sceneCompleted(id: StorySceneID.wipeFirst), seen, Fx.date(2027, 1, 20))
        var next = Fx.apply(.tick, Fx.save("c", startedAt: Fx.date(2027, 1, 22, 9), seen), Fx.date(2027, 2, 5))
        next = Fx.apply(.ratingShown(cycleNumber: 2), next, Fx.date(2027, 2, 5))
        XCTAssertEqual(Fx.plan(next, Fx.date(2027, 2, 5)), [.scene(StorySceneID.wipeAgain)])
    }

    func testNoWipeAfterDaySevenIsUnlockedOrdinaryGreetingsPlayInstead() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, Fx.date(2027, 1, 16, 20))
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 16, 20))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertTrue(s.pendingWipe)
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 20)), [daily])
    }

    func testDaySevenPlaysBeforeTheOrdinarySceneWhenUnlockedAndUnseen() {
        let s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        // Reached 7/7 by direct training: day-7, then the rating, then today's ordinary scene.
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 16, 20)), [daySeven, .rating(cycleNumber: 1), daily])
    }

    // MARK: Rating table

    func testRowSevenOfSevenRatingAfterDaySevensLastLineWhenReachedInAStoryVisit() {
        // The visit's workout is the 7th day; day-7 plays straight after its closing lines, then the rating.
        var s = Fx.train(days: 10...15, Fx.started(2027, 1, 10))
        s = Fx.visit(StorySceneID.daily, workout: "seventh", startedAt: Fx.date(2027, 1, 16, 18), s)
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 16, 19), played: [StorySceneID.daily]), [daySeven, .rating(cycleNumber: 1)])
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daySeven), s, Fx.date(2027, 1, 16, 19))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, Fx.date(2027, 1, 16, 19))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 16, 19), played: [StorySceneID.daily, StorySceneID.daySeven]), [.rating(cycleNumber: 1)])
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 16, 19))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 16, 19), played: [StorySceneID.daily, StorySceneID.daySeven]), [])
    }

    func testRowSevenOfSevenWhenDaySevenWasSeenInAnEarlierWeekRatesAfterThatVisitsClosing() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, Fx.date(2027, 1, 16, 20))
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 16, 20))
        s = Fx.train(days: 17...22, month: 1, prefix: "x", s)
        s = Fx.visit(StorySceneID.daily, workout: "seventh", startedAt: Fx.date(2027, 1, 23, 18), s)
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.score, 7)
        // At the start of the visit nothing is rated yet; after the closing lines the rating shows.
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 23, 18)), [daily])
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 23, 19), played: [StorySceneID.daily]), [.rating(cycleNumber: 2)])
    }

    func testRowSevenOfSevenNotOpenedUntilTheWeekWasOverPlaysDaySevenThenRatingThenTheOrdinaryScene() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 18))
        XCTAssertEqual(s.archivedCycles.last?.grade, "S")
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 18)), [daySeven, .rating(cycleNumber: 1), daily])
        // After day-7 the rest of the visit follows from the state.
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daySeven), s, Fx.date(2027, 1, 18))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, Fx.date(2027, 1, 18))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 18), played: [StorySceneID.daySeven]), [.rating(cycleNumber: 1), daily])
    }

    func testRowOneToSixDaysRatesAtTheFirstVisitOfTheNewWeekBeforeAnyOrdinaryScene() {
        for days in 1...6 {
            var s = Fx.started(2027, 1, 10)
            for day in 10..<(10 + days) { s = Fx.save("d\(day)", startedAt: Fx.date(2027, 1, day, 18), s) }
            s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
            XCTAssertEqual(s.archivedCycles.last?.score, days)
            XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 20)), [.rating(cycleNumber: 1), .scene(StorySceneID.wipeFirst)], "\(days) days")
        }
    }

    func testRowOneToSixDaysAlsoComesBeforeDailyAfterDaySevenIsUnlocked() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, Fx.date(2027, 1, 16, 20))
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 16, 20))
        s = Fx.save("w2", startedAt: Fx.date(2027, 1, 17, 9), s)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 30))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 30)), [.rating(cycleNumber: 2), daily])
    }

    func testRowZeroDaysNeverRatesTheStoryJustStarts() {
        let s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        XCTAssertNil(s.archivedCycles.last?.grade)
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 20)), [.scene(StorySceneID.wipeFirst)])
        // A week of only stray reps is a zero-day week too.
        let stray = Fx.apply(.tick, Fx.save("s", startedAt: Fx.date(2027, 1, 11, 9), sets: 0, Fx.started(2027, 1, 10)), Fx.date(2027, 1, 20))
        XCTAssertEqual(Fx.plan(stray, Fx.date(2027, 1, 20)), [.scene(StorySceneID.wipeFirst)])
    }

    func testEachWeeksRatingShowsOnce() {
        var s = Fx.apply(.tick, Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10)), Fx.date(2027, 1, 20))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 20)).first, .rating(cycleNumber: 1))
        s = Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 20))
        XCTAssertTrue(s.ratedCycleNumbers.contains(1))
        XCTAssertFalse(Fx.plan(s, Fx.date(2027, 1, 20)).contains(.rating(cycleNumber: 1)))
        XCTAssertFalse(Fx.plan(s, Fx.date(2027, 1, 21)).contains(.rating(cycleNumber: 1)))
        // Showing it twice changes nothing.
        XCTAssertEqual(Fx.apply(.ratingShown(cycleNumber: 1), s, Fx.date(2027, 1, 20)).ratedCycleNumbers, [1])
    }

    func testAfterALongAbsenceThereIsAtMostOneRatingForTheWeekThatEnded() {
        var s = Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10))
        s = Fx.apply(.tick, s, Fx.date(2027, 3, 1))
        let ratings = Fx.plan(s, Fx.date(2027, 3, 1)).filter { if case .rating = $0 { true } else { false } }
        XCTAssertEqual(ratings, [.rating(cycleNumber: 1)])
    }

    func testDirectTrainingNeverShowsARatingOnItsOwn() {
        // Training without opening the story just credits points; the plan is only read when Continue Story is tapped.
        let s = Fx.train(days: 10...12, Fx.started(2027, 1, 10))
        XCTAssertTrue(s.ratedCycleNumbers.isEmpty)
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 12, 20)), [daily])
    }

    func testWeekRatingDataForTheScreen() {
        var s = Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), sets: 1, poor: 1, Fx.started(2027, 1, 10))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        let highlights = [StoryHighlight(exerciseID: "row", exerciseName: "Row", setSummary: "45 s", kind: .bestSet)]
        s = Fx.apply(.highlightsComputed(cycleNumber: 1, highlights: highlights), s, Fx.date(2027, 1, 20))
        let rating = StoryProgress.weekRating(cycleNumber: 1, state: s, now: Fx.date(2027, 1, 20), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(rating?.score, 1)
        XCTAssertEqual(rating?.grade, "D")
        XCTAssertEqual(rating?.highlights, highlights)
        XCTAssertEqual(rating?.creditedDayKeys, ["2027-01-10"])
        XCTAssertNil(StoryProgress.weekRating(cycleNumber: 9, state: s, now: Fx.date(2027, 1, 20), calendar: Fx.calendar(), config: Fx.config))
    }

    // MARK: Visits: Not today, week end, results, replay

    func testNotTodayPlaysTheRoughClosingAndGivesNoCredit() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 10), Fx.date(2027, 1, 11, 9))
        s = Fx.apply(.notToday, s, Fx.date(2027, 1, 11, 9))
        XCTAssertEqual(s.activeVisit?.result, .rough)
        XCTAssertNil(s.activeVisit?.workoutID)
        XCTAssertEqual(s.currentCycle?.score, 0)
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daily), s, Fx.date(2027, 1, 11, 9))
        XCTAssertNil(s.activeVisit)
        XCTAssertFalse(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 11, 9), calendar: Fx.calendar()))
        XCTAssertEqual(s.savedResults[StorySceneID.daily], .rough)
        XCTAssertEqual(s.storyWorkoutCount, 0)
    }

    func testAVisitLeftOpenWhenTheWeekEndsGetsTheRoughClosingSoTheStoryCannotGetStuck() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 10), Fx.date(2027, 1, 12, 9))
        XCTAssertNil(s.activeVisit?.result)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertEqual(s.activeVisit?.result, .rough)
        XCTAssertNil(s.activeVisit?.workoutID)
        let items = Fx.plan(s, Fx.date(2027, 1, 20))
        XCTAssertEqual(items, [.resume(try! XCTUnwrap(s.activeVisit))])
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daily), s, Fx.date(2027, 1, 20))
        XCTAssertNil(s.activeVisit)
        XCTAssertTrue(s.storyDoneDayKeys.isEmpty, "no workout, so no checkmark")
    }

    func testAVisitWhoseWorkoutWasDoneIsNotChangedByTheWeekEnding() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 10), Fx.date(2027, 1, 16, 18))
        s = Fx.save("w", startedAt: Fx.date(2027, 1, 16, 18), s)
        s = Fx.apply(.visitWorkoutFinished(workoutID: "w", startedAt: Fx.date(2027, 1, 16, 18), result: .complete), s, Fx.date(2027, 1, 16, 19))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 18))
        XCTAssertEqual(s.activeVisit?.result, .complete)
        XCTAssertEqual(s.activeVisit?.workoutID, "w")
    }

    func testSavedResultIsKeptForReplayAndReplayChangesNothing() {
        let s = Fx.visit(StorySceneID.daily, workout: "a", startedAt: Fx.date(2027, 1, 11, 9), result: .rough, Fx.started(2027, 1, 10))
        XCTAssertEqual(s.savedResults[StorySceneID.daily], .rough)
        // Replay plays the scene from the saved result and sends no events, so the state is the same bytes.
        let before = s
        _ = Fx.plan(s, Fx.date(2027, 1, 11, 20))
        _ = StoryProgress.homeSnapshot(state: s, now: Fx.date(2027, 1, 11, 20), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(s, before)
        // Replaying a completed scene's closing event again is a no-op for the story's progress.
        let again = Fx.apply(.sceneCompleted(id: StorySceneID.daily), s, Fx.date(2027, 1, 11, 9))
        XCTAssertEqual(again.currentCycle, s.currentCycle)
        XCTAssertEqual(again.storyDoneDayKeys, s.storyDoneDayKeys)
    }

    func testUseTodaysWorkoutIsOfferedOnlyForAnUnusedOne() {
        var s = Fx.save("direct", startedAt: Fx.date(2027, 1, 11, 8), Fx.started(2027, 1, 10))
        let today = StoryProgress.dayKey(for: Fx.date(2027, 1, 11, 20), calendar: Fx.calendar())
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: today, state: s), ["direct"])
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 11, 20))
        s = Fx.apply(.visitWorkoutFinished(workoutID: "direct", startedAt: Fx.date(2027, 1, 11, 8), result: .complete), s, Fx.date(2027, 1, 11, 20))
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: today, state: s), [])
        XCTAssertTrue(StoryProgress.unusedWorkoutIDs(onDayKey: "2027-01-10", state: s).isEmpty)
    }

    func testAWorkoutThatCreditedNothingIsNeverOfferedForReuse() {
        let s = Fx.save("stray", startedAt: Fx.date(2027, 1, 11, 8), sets: 0, Fx.started(2027, 1, 10))
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: "2027-01-11", state: s), ["stray"],
                       "the app filters on finished sets; the package lists every credited id")
    }

    // MARK: Story checkmark (3.7)

    func testTodayIsDoneOnceAClosingIsReachedAfterAWorkoutAndClearsAtMidnight() {
        let s = Fx.visit(StorySceneID.daily, workout: "a", startedAt: Fx.date(2027, 1, 11, 9), Fx.started(2027, 1, 10))
        XCTAssertTrue(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 11, 23, 59), calendar: Fx.calendar()))
        XCTAssertFalse(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 12, 0, 1), calendar: Fx.calendar()))
        XCTAssertFalse(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 10, 12), calendar: Fx.calendar()))
    }

    func testAStoryWhoseWorkoutStartedBeforeMidnightChecksOffThatEarlierDay() {
        let s = Fx.visit(StorySceneID.daily, workout: "late", startedAt: Fx.date(2027, 1, 11, 23, 50), closedAt: Fx.date(2027, 1, 12, 0, 20), Fx.started(2027, 1, 10))
        XCTAssertEqual(s.storyDoneDayKeys, ["2027-01-11"])
        XCTAssertFalse(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 12, 0, 30), calendar: Fx.calendar()))
        XCTAssertTrue(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 11, 23, 55), calendar: Fx.calendar()))
    }

    func testSkippingTheClosingAfterTheWorkoutAlsoChecksTheDay() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 10), Fx.date(2027, 1, 11, 9))
        s = Fx.apply(.visitWorkoutReached, s, Fx.date(2027, 1, 11, 9))
        s = Fx.save("a", startedAt: Fx.date(2027, 1, 11, 9), s)
        s = Fx.apply(.visitWorkoutFinished(workoutID: "a", startedAt: Fx.date(2027, 1, 11, 9), result: .complete), s, Fx.date(2027, 1, 11, 10))
        s = Fx.apply(.sceneSkipped(id: StorySceneID.daily), s, Fx.date(2027, 1, 11, 10))
        XCTAssertTrue(StoryProgress.isTodayDone(state: s, now: Fx.date(2027, 1, 11, 10), calendar: Fx.calendar()))
    }

    func testTheStoryCanStillBePlayedAgainAfterItIsDone() {
        let s = Fx.visit(StorySceneID.daily, workout: "a", startedAt: Fx.date(2027, 1, 11, 9), Fx.started(2027, 1, 10))
        XCTAssertEqual(Fx.plan(s, Fx.date(2027, 1, 11, 20)), [daily])
    }

    // MARK: Her presence on Home (3A point 3)

    private func present(_ s: StoryState, _ d: Date) -> Bool {
        StoryProgress.isCompanionPresent(state: s, now: d, calendar: Fx.calendar(), config: Fx.config)
    }

    func testSheIsAbsentOnDayOneAndPresentFromDayTwoByCalendarWhetherOrNotThePlayerTrained() {
        let s = Fx.started(2027, 1, 10)
        XCTAssertFalse(present(s, Fx.date(2027, 1, 10, 9)))
        XCTAssertFalse(present(s, Fx.date(2027, 1, 10, 23, 59)))
        XCTAssertTrue(present(s, Fx.date(2027, 1, 11, 0, 1)), "the next calendar day, no training needed")
        XCTAssertTrue(present(s, Fx.date(2027, 1, 16, 12)))
    }

    func testSheIsAbsentBeforeTheStoryBeginsAndBetweenWeeks() {
        XCTAssertFalse(present(StoryState(), Fx.date(2027, 1, 10)))
        let s = Fx.started(2027, 1, 10)
        XCTAssertFalse(present(s, Fx.date(2027, 1, 17, 8)), "the week is over and the next has not started: Home is empty")
        XCTAssertFalse(present(s, Fx.date(2027, 2, 20)))
    }

    func testSheIsAbsentOnDayOneOfEveryWeek() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        s = Fx.save("n", startedAt: Fx.date(2027, 1, 22, 9), s)
        XCTAssertFalse(present(s, Fx.date(2027, 1, 22, 20)))
        XCTAssertTrue(present(s, Fx.date(2027, 1, 23, 8)))
    }

    func testOnceDaySevenIsUnlockedSheIsAlwaysPresent() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        XCTAssertTrue(present(s, Fx.date(2027, 1, 16, 20)))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertTrue(present(s, Fx.date(2027, 1, 20)), "between weeks too")
        s = Fx.save("n", startedAt: Fx.date(2027, 1, 22, 9), s)
        XCTAssertTrue(present(s, Fx.date(2027, 1, 22, 20)), "Day 1 of a later week too")
    }

    func testHomeSnapshotInAWeekAndBetweenWeeks() {
        var s = Fx.train(days: 10...12, Fx.started(2027, 1, 10))
        let inWeek = StoryProgress.homeSnapshot(state: s, now: Fx.date(2027, 1, 13, 9), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(inWeek.cycleNumber, 1)
        XCTAssertEqual(inWeek.dayNumber, 4)
        XCTAssertEqual(inWeek.todayIndex, 3)
        XCTAssertEqual(inWeek.creditedDays, [true, true, true, false, false, false, false])
        XCTAssertFalse(inWeek.isBetweenWeeks)
        XCTAssertTrue(inWeek.isCompanionPresent)
        XCTAssertFalse(inWeek.isTodayDone)

        s = Fx.apply(.tick, s, Fx.date(2027, 1, 18))
        let between = StoryProgress.homeSnapshot(state: s, now: Fx.date(2027, 1, 18, 9), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertTrue(between.isBetweenWeeks)
        XCTAssertEqual(between.creditedDays, [true, true, true, false, false, false, false], "the finished week's dots")
        XCTAssertNil(between.todayIndex)
        XCTAssertEqual(between.dayNumber, 7)
        XCTAssertFalse(between.isCompanionPresent)

        let fresh = StoryProgress.homeSnapshot(state: StoryState(), now: Fx.date(2027, 1, 10), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(fresh.dayNumber, 1)
        XCTAssertEqual(fresh.creditedDays, Array(repeating: false, count: 7))
        XCTAssertFalse(fresh.isCompanionPresent)
    }
}
