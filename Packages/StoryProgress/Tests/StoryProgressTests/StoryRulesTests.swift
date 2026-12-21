import XCTest
@testable import StoryProgress

/// Scoring, weeks and grades (spec 3.6), plus the rules kept from the first build.
final class StoryRulesTests: XCTestCase {
    // MARK: Week one

    func testWeekOneStartsWhenFirstRunReachesItsWorkout() {
        let s = Fx.started(2027, 1, 10)
        XCTAssertEqual(s.currentCycle?.number, 1)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-10")
        XCTAssertTrue(s.introDone)
    }

    func testStartingFirstRunAloneDoesNotStartTheWeek() {
        let s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), Fx.date(2027, 1, 10))
        XCTAssertNil(s.currentCycle)
        XCTAssertFalse(s.introDone)
        XCTAssertEqual(s.activeVisit?.sceneID, StorySceneID.firstRun)
    }

    func testSkippingFirstRunToItsWorkoutStartsTheWeekOnThatDay() {
        // Skip jumps to the workout step, which is the same event as reaching it.
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), Fx.date(2027, 1, 10, 23, 50))
        s = Fx.apply(.visitWorkoutReached, s, Fx.date(2027, 1, 10, 23, 50))
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-10")
        XCTAssertEqual(s.activeVisit?.cycleNumber, 1)
    }

    func testTheFirstRunWorkoutCountsAsDayOne() {
        let s = Fx.visit(StorySceneID.firstRun, workout: "w1", startedAt: Fx.date(2027, 1, 10, 12, 5), StoryState())
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-10"])
        XCTAssertEqual(s.storyWorkoutCount, 1)
    }

    func testWorkoutSavedEarlierTheSameDayCountsAndAnEarlierDayDoesNot() {
        var s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 9), StoryState())
        XCTAssertNil(s.currentCycle)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), s, Fx.date(2027, 1, 10, 18))
        s = Fx.apply(.visitWorkoutReached, s, Fx.date(2027, 1, 10, 18))
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertTrue(s.creditedWorkoutIDs.contains("w1"))

        var older = Fx.save("w0", startedAt: Fx.date(2027, 1, 9, 9), StoryState())
        older = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), older, Fx.date(2027, 1, 10, 18))
        older = Fx.apply(.visitWorkoutReached, older, Fx.date(2027, 1, 10, 18))
        XCTAssertEqual(older.currentCycle?.score, 0)
        XCTAssertTrue(older.creditedWorkoutIDs.isEmpty)
    }

    // MARK: Day key from the workout START

    func testDayKeyIsTheLocalDateTheWorkoutStartedAndStaysStored() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", startedAt: Fx.date(2027, 1, 11, 23, 30), s)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-11"])
        // Later events in another time zone never rewrite the stored key.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 12, 8, zone: "Asia/Tokyo"), zone: "Asia/Tokyo")
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-11"])
        XCTAssertEqual(s.workoutDayKeys["w1"], "2027-01-11")
    }

    func testSessionCrossingMidnightCreditsItsStartDay() {
        // Starts 11:59 PM on the 10th, saved 12:20 AM on the 11th: counts for the 10th.
        let started = Fx.date(2027, 1, 10, 23, 59)
        let saved = Fx.date(2027, 1, 11, 0, 20)
        let s = Fx.save("late", startedAt: started, Fx.started(2027, 1, 10), now: saved)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-10"])
        XCTAssertEqual(s.workoutDayKeys["late"], "2027-01-10")
    }

    func testSessionCrossingTheWeekEndCreditsTheWeekItStartedIn() {
        var s = Fx.started(2027, 1, 10)
        // The 16th is week one's last day; the save lands after midnight, in the next week.
        s = Fx.save("edge", startedAt: Fx.date(2027, 1, 16, 23, 50), s, now: Fx.date(2027, 1, 17, 0, 20))
        XCTAssertNil(s.currentCycle, "the week is over and the next one has not started")
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].creditedDayKeys, ["2027-01-16"])
        XCTAssertEqual(s.archivedCycles[0].score, 1)
    }

    func testTimeZoneTravelKeepsStoredDayKeys() {
        var s = Fx.started(2027, 1, 10)
        let before = s.currentCycle?.dayKeys
        s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 20), s)
        // Travel to Tokyo: the instant is the next calendar day there, but the stored keys stay.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 11, 6, zone: "Asia/Tokyo"), zone: "Asia/Tokyo")
        XCTAssertEqual(s.currentCycle?.dayKeys, before)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-10"])
        let again = StoryProgress.reconcile(
            workouts: [Fx.record("w1", startedAt: Fx.date(2027, 1, 10, 20))],
            state: s, now: Fx.date(2027, 1, 11, 6, zone: "Asia/Tokyo"),
            calendar: Fx.calendar("Asia/Tokyo"), config: Fx.config
        )
        XCTAssertEqual(again.currentCycle, s.currentCycle)
    }

    // MARK: A week is seven calendar days

    func testWeekCoversSevenConsecutiveLocalDays() {
        XCTAssertEqual(Fx.started(2027, 1, 30).currentCycle?.dayKeys, [
            "2027-01-30", "2027-01-31", "2027-02-01", "2027-02-02", "2027-02-03", "2027-02-04", "2027-02-05"
        ])
    }

    func testWeekIsSevenDaysAcrossDST() {
        XCTAssertEqual(Fx.started(2027, 3, 11).currentCycle?.dayKeys.count, 7)
        XCTAssertEqual(Fx.started(2027, 3, 11).currentCycle?.dayKeys[3], "2027-03-14")
        XCTAssertEqual(Fx.started(2026, 10, 30).currentCycle?.dayKeys[2], "2026-11-01")
        var s = Fx.started(2027, 3, 13)
        s = Fx.save("spring", startedAt: Fx.date(2027, 3, 14, 3, 30), s)
        s = Fx.save("late", startedAt: Fx.date(2027, 3, 15, 23, 59), s)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-03-14", "2027-03-15"])
    }

    // MARK: Score: a day counts with at least one finished set

    func testAFinishedSetIsRequiredForTheDayToCount() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("stray", startedAt: Fx.date(2027, 1, 10, 9), sets: 0, s)
        XCTAssertEqual(s.currentCycle?.score, 0)
        XCTAssertEqual(s.storyWorkoutCount, 0)
        s = Fx.save("real", startedAt: Fx.date(2027, 1, 10, 19), sets: 1, s)
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.storyWorkoutCount, 1)
    }

    func testMoreSetsOrWorkoutsThatDayAddNothingToTheScore() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 9), sets: 5, s)
        s = Fx.save("w2", startedAt: Fx.date(2027, 1, 10, 19), sets: 3, s)
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.currentCycle?.finishedSets, 8)
        s = Fx.save("w3", startedAt: Fx.date(2027, 1, 11, 9), s)
        XCTAssertEqual(s.currentCycle?.score, 2)
    }

    func testSetCountsAndPoorSetCountsAreKeptForEverySavedWorkout() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), sets: 4, poor: 1, s)
        s = Fx.save("b", startedAt: Fx.date(2027, 1, 11, 9), sets: 2, poor: 2, s)
        XCTAssertEqual(s.currentCycle?.finishedSets, 6)
        XCTAssertEqual(s.currentCycle?.poorFinishedSets, 3)
        // A record can never claim more poor sets than finished sets.
        XCTAssertEqual(Fx.record("x", startedAt: Fx.date(2027, 1, 1), sets: 1, poor: 5).poorFinishedSets, 1)
    }

    func testDuplicateSaveIsCreditedOnce() {
        var s = Fx.started(2027, 1, 10)
        let at = Fx.date(2027, 1, 10, 15)
        s = Fx.save("w1", startedAt: at, s)
        let once = s
        s = Fx.save("w1", startedAt: at, s)
        XCTAssertEqual(s, once)
        XCTAssertEqual(s.storyWorkoutCount, 1)
    }

    func testDeletingAWorkoutNeverRemovesItsPointBecauseNoEventExists() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 7), s)
        let events: [StoryEvent] = [.tick, .sceneCompleted(id: "x"), .sceneSkipped(id: "y"), .notToday, .visitWorkoutReached]
        for e in events { s = Fx.apply(e, s, Fx.date(2027, 1, 10, 20)) }
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertTrue(s.creditedWorkoutIDs.contains("w1"))
    }

    // MARK: Week end

    func testDaySevenScoresSevenAndDayEightArchivesWithoutStartingAWeek() {
        var s = Fx.train(days: 10...16, Fx.started(2027, 1, 10))
        XCTAssertEqual(s.currentCycle?.score, 7)
        XCTAssertTrue(s.archivedCycles.isEmpty)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 16, 23, 59))
        XCTAssertTrue(s.archivedCycles.isEmpty, "day 7 itself must not expire")
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 17, 8))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 7)
        XCTAssertEqual(s.archivedCycles[0].grade, "S")
        XCTAssertNil(s.currentCycle, "opening the app uses up no days of the next week")
        XCTAssertTrue(s.pendingWipe)
    }

    func testTheNextWeekStartsAtTheFirstWorkout() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        XCTAssertNil(s.currentCycle)
        s = Fx.save("n1", startedAt: Fx.date(2027, 1, 22, 9), s)
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-22")
        XCTAssertEqual(s.currentCycle?.score, 1)
    }

    func testAStrayRepDoesNotStartTheNextWeek() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        s = Fx.save("stray", startedAt: Fx.date(2027, 1, 22, 9), sets: 0, s)
        XCTAssertNil(s.currentCycle)
    }

    func testTheNextWeekStartsAtTheFirstStoryVisitEvenIfThePlayerPicksNotToday() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 22, 9))
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-22")
        s = Fx.apply(.notToday, s, Fx.date(2027, 1, 22, 9))
        XCTAssertEqual(s.currentCycle?.number, 2, "Not today keeps the week")
        XCTAssertEqual(s.currentCycle?.score, 0)
    }

    func testThreeWeekAbsenceIsOneExpiryAndTickIsIdempotent() {
        var s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 31, 9))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].number, 1)
        XCTAssertEqual(s.archivedCycles[0].grade, "C")
        XCTAssertTrue(s.pendingWipe)
        let again = Fx.apply(.tick, s, Fx.date(2027, 1, 31, 10))
        XCTAssertEqual(again.archivedCycles.count, 1)
    }

    func testAZeroDayWeekIsArchivedWithoutAGrade() {
        let s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 17, 6))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 0)
        XCTAssertNil(s.archivedCycles[0].grade)
        XCTAssertTrue(s.pendingWipe)
    }

    func testAWorkoutInsideTheOldWeekIsCreditedToItFirstEvenIfSavedLater() {
        // Started on day 3, but the app only learns of it on day 12.
        let s = Fx.save("late", startedAt: Fx.date(2027, 1, 12, 9), Fx.started(2027, 1, 10), now: Fx.date(2027, 1, 22, 9))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 1)
        XCTAssertEqual(s.archivedCycles[0].creditedDayKeys, ["2027-01-12"])
        XCTAssertNil(s.currentCycle)
    }

    func testBackwardClockNeverExpiresAWeekOrLowersTheScore() {
        var s = Fx.save("w1", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10))
        s = Fx.apply(.sceneCompleted(id: "x"), s, Fx.date(2027, 1, 20))
        let backward = Fx.apply(.tick, s, Fx.date(2027, 1, 18))
        XCTAssertTrue(backward.archivedCycles.isEmpty)
        XCTAssertEqual(backward.currentCycle?.score, 1)
        XCTAssertEqual(backward.lastSeenDate, Fx.date(2027, 1, 20))
        XCTAssertEqual(Fx.apply(.tick, backward, Fx.date(2027, 1, 21)).archivedCycles.count, 1)
        let before = Fx.apply(.tick, s, Fx.date(2027, 1, 1))
        XCTAssertEqual(before.currentCycle, s.currentCycle)
    }

    // MARK: Grades: every row of the table

    func testGradeTableEveryRow() {
        let c = Fx.config
        XCTAssertEqual(c.grade(forScore: 7, finishedSets: 20), "S")
        for days in [6, 5, 4] { XCTAssertEqual(c.grade(forScore: days, finishedSets: 20), "A", "\(days) days") }
        for days in [3, 2] { XCTAssertEqual(c.grade(forScore: days, finishedSets: 20), "B", "\(days) days") }
        XCTAssertEqual(c.grade(forScore: 1, finishedSets: 3), "C")
        XCTAssertNil(c.grade(forScore: 0), "no finished set, no rating")
    }

    func testGradeDIsTheOnlyFinishedSetBeingPoor() {
        let c = Fx.config
        XCTAssertEqual(c.grade(forScore: 1, finishedSets: 1, poorFinishedSets: 1), "D")
        XCTAssertEqual(c.grade(forScore: 1, finishedSets: 1, poorFinishedSets: 0), "C", "one good set is C")
        XCTAssertEqual(c.grade(forScore: 1, finishedSets: 2, poorFinishedSets: 2), "C", "two sets are not 'the only set'")
        XCTAssertEqual(c.grade(forScore: 1, finishedSets: 3, poorFinishedSets: 1), "C")
        XCTAssertNil(c.grade(forScore: 0, finishedSets: 0, poorFinishedSets: 0))
        XCTAssertEqual(StoryConfig(grades: StoryConfig.ownerGradeTable, singlePoorSetGrade: "E", placeholder: false).grade(forScore: 1, finishedSets: 1, poorFinishedSets: 1), "E")
    }

    func testArchivedWeeksCarryTheirGradeFromTheWeeksSets() {
        func gradeAfter(days: ClosedRange<Int>, sets: Int, poor: Int) -> String? {
            var s = Fx.started(2027, 1, 10)
            for day in days { s = Fx.save("d\(day)", startedAt: Fx.date(2027, 1, day, 18), sets: sets, poor: poor, s) }
            return Fx.apply(.tick, s, Fx.date(2027, 1, 20)).archivedCycles.first?.grade
        }
        XCTAssertEqual(gradeAfter(days: 10...16, sets: 3, poor: 0), "S")
        XCTAssertEqual(gradeAfter(days: 10...14, sets: 3, poor: 3), "A")
        XCTAssertEqual(gradeAfter(days: 10...12, sets: 2, poor: 0), "B")
        XCTAssertEqual(gradeAfter(days: 10...10, sets: 4, poor: 0), "C")
        XCTAssertEqual(gradeAfter(days: 10...10, sets: 1, poor: 1), "D")
        XCTAssertNil(gradeAfter(days: 10...10, sets: 0, poor: 0))
    }

    // MARK: Day 7 and the wipe

    func testDaySevenUnlocksWhenTheWeeklyScoreReachesSevenFromDirectTraining() {
        var s = Fx.train(days: 10...15, Fx.started(2027, 1, 10))
        XCTAssertFalse(s.daySevenUnlocked)
        s = Fx.save("last", startedAt: Fx.date(2027, 1, 16, 18), s)
        XCTAssertTrue(s.daySevenUnlocked)
    }

    func testDaySevenUnlocksFromAStoryWorkoutAndNoWipeRemovesIt() {
        var s = Fx.train(days: 10...15, Fx.started(2027, 1, 10))
        s = Fx.visit(StorySceneID.daily, workout: "story", startedAt: Fx.date(2027, 1, 16, 18), s)
        XCTAssertTrue(s.daySevenUnlocked)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertTrue(s.pendingWipe)
        XCTAssertTrue(s.daySevenUnlocked)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 20))
        XCTAssertFalse(s.pendingWipe, "a wipe pending after Day 7 is cleared silently by the next visit")
        XCTAssertTrue(s.daySevenUnlocked)
    }

    func testCompletingAWipeSceneClearsThePendingWipeAndOwesItAgainAfterTheNextExpiry() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        XCTAssertTrue(s.pendingWipe)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, Fx.date(2027, 1, 20))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.wipeFirst), s, Fx.date(2027, 1, 20))
        XCTAssertFalse(s.pendingWipe)
        XCTAssertTrue(s.seenSceneIDs.contains(StorySceneID.wipeFirst))
        s = Fx.apply(.tick, s, Fx.date(2027, 2, 5))
        XCTAssertTrue(s.pendingWipe)
    }

    func testAWipeStaysPendingWhenItsSceneIsOnlyStartedNotFinished() {
        var s = Fx.apply(.tick, Fx.started(2027, 1, 10), Fx.date(2027, 1, 20))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, Fx.date(2027, 1, 20))
        XCTAssertTrue(s.pendingWipe)
    }

    // MARK: Reconcile and recovery

    func testReconcileIsIdempotentAndCreditsMissedWorkouts() {
        let workouts = [
            Fx.record("b", startedAt: Fx.date(2027, 1, 11, 9)),
            Fx.record("a", startedAt: Fx.date(2027, 1, 10, 9))
        ]
        let now = Fx.date(2027, 1, 11, 20)
        let s0 = Fx.started(2027, 1, 10)
        let once = StoryProgress.reconcile(workouts: workouts, state: s0, now: now, calendar: Fx.calendar(), config: Fx.config)
        let twice = StoryProgress.reconcile(workouts: workouts, state: once, now: now, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(once.currentCycle?.score, 2)
        XCTAssertEqual(once, twice)
        XCTAssertEqual(once.storyWorkoutCount, 2)
    }

    func testReconcileCreditsOldWeekWorkoutsBeforeExpiry() {
        let r = StoryProgress.reconcile(
            workouts: [Fx.record("a", startedAt: Fx.date(2027, 1, 13, 9)), Fx.record("b", startedAt: Fx.date(2027, 1, 25, 9))],
            state: Fx.started(2027, 1, 10), now: Fx.date(2027, 1, 25, 10), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(r.archivedCycles.count, 1)
        XCTAssertEqual(r.archivedCycles[0].score, 1)
        XCTAssertEqual(r.currentCycle?.number, 2)
        XCTAssertEqual(r.currentCycle?.startDayKey, "2027-01-25")
        XCTAssertEqual(r.currentCycle?.score, 1)
    }

    func testReconcileKeepsTheStoredDayKeyOfAnIgnoredWorkoutAfterATimeZoneChange() {
        let la = Fx.calendar("America/Los_Angeles")
        let tokyo = Fx.calendar("Asia/Tokyo")
        let workouts = [Fx.record("late", startedAt: Fx.date(2027, 1, 9, 23, 30))]
        let first = StoryProgress.reconcile(workouts: workouts, state: Fx.started(2027, 1, 10), now: Fx.date(2027, 1, 10, 13), calendar: la, config: Fx.config)
        XCTAssertEqual(first.totalCreditedDays, 0)
        XCTAssertEqual(first.workoutDayKeys["late"], "2027-01-09")
        let later = StoryProgress.reconcile(workouts: workouts, state: first, now: Fx.date(2027, 1, 10, 14), calendar: tokyo, config: Fx.config)
        XCTAssertEqual(later.totalCreditedDays, 0)
        XCTAssertEqual(later.workoutDayKeys["late"], "2027-01-09")
    }

    func testRecoveryFromAPreviousCopyBeforeAWeekTransitionKeepsTheWorkout() {
        let previous = Fx.started(2027, 1, 10)
        let live = Fx.save("w17", startedAt: Fx.date(2027, 1, 17, 9), previous)
        XCTAssertEqual(live.currentCycle?.number, 2)
        let recovered = StoryProgress.reconcile(
            workouts: [Fx.record("w17", startedAt: Fx.date(2027, 1, 17, 9))],
            state: previous, now: Fx.date(2027, 1, 18, 9), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(recovered.currentCycle?.number, 2)
        XCTAssertEqual(recovered.currentCycle?.score, 1)
        XCTAssertEqual(recovered.totalCreditedDays, 1)
        XCTAssertEqual(recovered.archivedCycles.count, 1)
    }

    func testReconcilingFullHistoryFromAFreshStateMatchesTheLivePath() {
        let events = [
            Fx.record("a", startedAt: Fx.date(2027, 1, 10, 9)),
            Fx.record("b", startedAt: Fx.date(2027, 1, 12, 9)),
            Fx.record("c", startedAt: Fx.date(2027, 1, 17, 9)),
            Fx.record("d", startedAt: Fx.date(2027, 1, 18, 9))
        ]
        var live = Fx.started(2027, 1, 10)
        for e in events { live = Fx.apply(.workoutSaved(e), live, e.startedAt) }
        let rebuilt = StoryProgress.reconcile(
            workouts: events.reversed(), state: Fx.started(2027, 1, 10),
            now: Fx.date(2027, 1, 18, 9), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(rebuilt.currentCycle, live.currentCycle)
        XCTAssertEqual(rebuilt.archivedCycles, live.archivedCycles)
        XCTAssertEqual(rebuilt.totalCreditedDays, live.totalCreditedDays)
        XCTAssertEqual(rebuilt.creditedWorkoutIDs, live.creditedWorkoutIDs)
        XCTAssertEqual(rebuilt.storyWorkoutCount, live.storyWorkoutCount)
    }

    // MARK: Familiarity, new playthrough, highlights

    func testFamiliarityIsTotalCreditedDaysPlusLastScoreWithWeights() {
        var s = Fx.train(days: 10...12, Fx.started(2027, 1, 10))
        XCTAssertEqual(s.storyFamiliarity, 3)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertEqual(s.storyFamiliarity, 6)
        var config = Fx.config
        config.familiarityWeights = .init(creditedDay: 2, lastScore: 10)
        let weighted = StoryProgress.apply(.tick, to: s, now: Fx.date(2027, 1, 21), calendar: Fx.calendar(), config: config)
        XCTAssertEqual(weighted.storyFamiliarity, 3 * 2 + 3 * 10)
    }

    func testNewPlaythroughResetsStoryStateOnly() {
        var s = Fx.train(days: 10...12, Fx.started(2027, 1, 10))
        s = Fx.apply(.tick, s, Fx.date(2027, 2, 1))
        let now = Fx.date(2027, 2, 2)
        let fresh = Fx.apply(.newPlaythrough, s, now)
        var expected = StoryState()
        expected.lastSeenDate = now
        expected.playthroughStartedAt = now
        XCTAssertEqual(fresh, expected)
    }

    func testHighlightsAreStoredWithTheArchivedWeekAsPlainValues() {
        var s = Fx.apply(.tick, Fx.save("a", startedAt: Fx.date(2027, 1, 10, 9), Fx.started(2027, 1, 10)), Fx.date(2027, 1, 20))
        let many = (0..<5).map { StoryHighlight(exerciseID: "ex\($0)", exerciseName: "Exercise \($0)", setSummary: "20 lb × 10", kind: $0 == 0 ? .record : .bestSet) }
        s = Fx.apply(.highlightsComputed(cycleNumber: 1, highlights: many), s, Fx.date(2027, 1, 20))
        XCTAssertEqual(s.archivedCycles[0].highlights.count, 3, "at most three")
        XCTAssertEqual(s.archivedCycles[0].highlights.first?.kind, .record)
        let unchanged = Fx.apply(.highlightsComputed(cycleNumber: 99, highlights: many), s, Fx.date(2027, 1, 20))
        XCTAssertEqual(unchanged.archivedCycles, s.archivedCycles)
        // A later week never rewrites the stored values.
        let later = Fx.save("b", startedAt: Fx.date(2027, 1, 22, 9), s)
        XCTAssertEqual(later.archivedCycles[0].highlights, s.archivedCycles[0].highlights)
    }

    // MARK: Codable and determinism

    func testCodableRoundTripOfStateEventAndConfig() throws {
        var s = Fx.visit(StorySceneID.daily, workout: "w1", startedAt: Fx.date(2027, 1, 11, 18), sets: 3, poor: 1, Fx.started(2027, 1, 10))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, Fx.date(2027, 1, 12))
        s = Fx.apply(.visitProgressed(node: "n3", randomPicks: ["greet": 2]), s, Fx.date(2027, 1, 12))
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 25))
        let state = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(state, s)
        let events: [StoryEvent] = [
            .visitStarted(sceneID: "daily"), .visitProgressed(node: "n", randomPicks: ["r": 1]), .visitWorkoutReached,
            .visitWorkoutFinished(workoutID: "w", startedAt: Fx.date(2027, 1, 1), result: .rough), .notToday,
            .workoutSaved(Fx.record("w", startedAt: Fx.date(2027, 1, 1), sets: 2, poor: 1)),
            .sceneCompleted(id: "a"), .sceneSkipped(id: "b"), .ratingShown(cycleNumber: 1),
            .highlightsComputed(cycleNumber: 1, highlights: [StoryHighlight(exerciseID: "e", exerciseName: "E", setSummary: "45 s", kind: .bestSet)]),
            .tick, .newPlaythrough
        ]
        XCTAssertEqual(try JSONDecoder().decode([StoryEvent].self, from: JSONEncoder().encode(events)), events)
        let config = try JSONDecoder().decode(StoryConfig.self, from: JSONEncoder().encode(Fx.config))
        XCTAssertEqual(config, Fx.config)
        XCTAssertEqual(state.schemaVersion, StoryState.currentSchemaVersion)
    }

    func testDecodingToleratesMissingKeysAndIgnoresTheOldQueue() throws {
        let empty = try JSONDecoder().decode(StoryState.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, StoryState())
        let old = #"{"schemaVersion":1,"introDone":true,"queuedScenes":[{"id":"progression.1","kind":"progression","cycleNumber":1,"dayCount":1,"score":1}],"pendingAmnesia":true,"currentCycle":{"number":1,"startDayKey":"2027-01-10","dayKeys":["2027-01-10"]},"archivedCycles":[{"number":1,"dayKeys":[],"creditedDayKeys":[],"score":2,"grade":"B"}]}"#
        let loaded = try JSONDecoder().decode(StoryState.self, from: Data(old.utf8))
        XCTAssertTrue(loaded.introDone)
        XCTAssertEqual(loaded.currentCycle?.finishedSets, 0)
        XCTAssertEqual(loaded.archivedCycles[0].grade, "B")
        XCTAssertEqual(loaded.archivedCycles[0].highlights, [])
        XCTAssertNil(loaded.activeVisit)
        XCTAssertTrue(loaded.seenSceneIDs.isEmpty)
        let visit = try JSONDecoder().decode(StoryVisit.self, from: Data(#"{"sceneID":"daily"}"#.utf8))
        XCTAssertEqual(visit, StoryVisit(sceneID: "daily"))
        let config = try JSONDecoder().decode(StoryConfig.self, from: Data("{}".utf8))
        XCTAssertEqual(config.grades, StoryConfig.ownerGradeTable)
        XCTAssertEqual(config.singlePoorSetGrade, "D")
    }

    func testDeterminismSameInputsGiveTheSameOutput() {
        func run() -> StoryState {
            var s = Fx.started(2027, 3, 12)
            for day in 12...20 { s = Fx.save("w\(day)", startedAt: Fx.date(2027, 3, day, 18), s) }
            return Fx.apply(.tick, s, Fx.date(2027, 4, 15))
        }
        XCTAssertEqual(run(), run())
    }
}
