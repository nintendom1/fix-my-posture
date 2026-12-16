import XCTest
@testable import StoryProgress

final class StoryRulesTests: XCTestCase {
    // MARK: Rule 1

    func testRule1_cycleOneStartsOnTheDayTheIntroIsFinished() {
        let s = Fx.started(2027, 1, 10)
        XCTAssertEqual(s.currentCycle?.number, 1)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-10")
        XCTAssertTrue(s.introDone)
    }

    func testRule1_cycleOneStartsOnTheDayTheIntroIsSkipped() {
        let s = Fx.apply(.introSkipped, StoryState(), Fx.date(2027, 1, 10, 23, 50))
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-10")
    }

    func testRule1_workoutSavedEarlierTheSameDayCounts() {
        var s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 9), StoryState())
        XCTAssertNil(s.currentCycle)
        s = Fx.apply(.introFinished, s, Fx.date(2027, 1, 10, 18))
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertTrue(s.creditedWorkoutIDs.contains("w1"))
        XCTAssertEqual(s.queuedScenes.count, 1)
    }

    func testRule1_workoutFromAnEarlierDayDoesNotCount() {
        var s = Fx.save("w1", endedAt: Fx.date(2027, 1, 9, 9), StoryState(), now: Fx.date(2027, 1, 9, 9))
        s = Fx.apply(.introFinished, s, Fx.date(2027, 1, 10, 18))
        XCTAssertEqual(s.currentCycle?.score, 0)
        XCTAssertTrue(s.creditedWorkoutIDs.isEmpty)
    }

    // MARK: Rule 2

    func testRule2_dayKeyIsTheLocalDateOfEndedAtAndStaysStored() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 11, 23, 30), s)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-11"])
        // Later events in another time zone never rewrite the stored key.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 12, 8, zone: "Asia/Tokyo"), zone: "Asia/Tokyo")
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-11"])
    }

    func testRule2_timeZoneTravelKeepsStoredDayKeys() {
        var s = Fx.started(2027, 1, 10)
        let before = s.currentCycle?.dayKeys
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 20), s)
        // Travel to Tokyo: the instant is the next calendar day there, but the stored keys stay.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 11, 6, zone: "Asia/Tokyo"), zone: "Asia/Tokyo")
        XCTAssertEqual(s.currentCycle?.dayKeys, before)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-01-10"])
        // Reconciling the same workout under the new zone changes nothing (id already credited).
        let again = StoryProgress.reconcile(
            workouts: [(id: "w1", endedAt: Fx.date(2027, 1, 10, 20))],
            state: s, now: Fx.date(2027, 1, 11, 6, zone: "Asia/Tokyo"),
            calendar: Fx.calendar("Asia/Tokyo"), config: Fx.config
        )
        XCTAssertEqual(again.currentCycle, s.currentCycle)
    }

    // MARK: Rule 3

    func testRule3_cycleCoversSevenConsecutiveLocalDays() {
        let s = Fx.started(2027, 1, 30)
        XCTAssertEqual(s.currentCycle?.dayKeys, [
            "2027-01-30", "2027-01-31", "2027-02-01", "2027-02-02", "2027-02-03", "2027-02-04", "2027-02-05"
        ])
    }

    func testRule3_cycleIsSevenDaysAcrossSpringForwardDST() {
        let s = Fx.started(2027, 3, 11) // US clocks jump on 2027-03-14
        XCTAssertEqual(s.currentCycle?.dayKeys, [
            "2027-03-11", "2027-03-12", "2027-03-13", "2027-03-14", "2027-03-15", "2027-03-16", "2027-03-17"
        ])
    }

    func testRule3_cycleIsSevenDaysAcrossFallBackDST() {
        let s = Fx.started(2026, 10, 30) // US clocks fall back on 2026-11-01
        XCTAssertEqual(s.currentCycle?.dayKeys, [
            "2026-10-30", "2026-10-31", "2026-11-01", "2026-11-02", "2026-11-03", "2026-11-04", "2026-11-05"
        ])
    }

    func testRule3_dstChangeDayWorkoutCreditsThatDay() {
        var s = Fx.started(2027, 3, 13)
        s = Fx.save("spring", endedAt: Fx.date(2027, 3, 14, 3, 30), s)
        s = Fx.save("late", endedAt: Fx.date(2027, 3, 15, 23, 59), s)
        XCTAssertEqual(s.currentCycle?.creditedDayKeys, ["2027-03-14", "2027-03-15"])

        var f = Fx.started(2026, 10, 31)
        f = Fx.save("fall", endedAt: Fx.date(2026, 11, 1, 1, 30), f)
        f = Fx.save("after", endedAt: Fx.date(2026, 11, 2, 0, 5), f)
        XCTAssertEqual(f.currentCycle?.creditedDayKeys, ["2026-11-01", "2026-11-02"])
    }

    // MARK: Rule 4

    func testRule4_duplicateSaveIsCreditedOnce() {
        var s = Fx.started(2027, 1, 10)
        let at = Fx.date(2027, 1, 10, 15)
        s = Fx.save("w1", endedAt: at, s)
        let once = s
        s = Fx.save("w1", endedAt: at, s)
        XCTAssertEqual(s, once)
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.queuedScenes.count, 1)
    }

    func testRule4_secondWorkoutTheSameDayGivesNothing() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 9), s)
        s = Fx.save("w2", endedAt: Fx.date(2027, 1, 10, 19), s)
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertEqual(s.queuedScenes.count, 1)
        XCTAssertEqual(s.creditedWorkoutIDs, ["w1", "w2"])
        s = Fx.save("w3", endedAt: Fx.date(2027, 1, 11, 9), s)
        XCTAssertEqual(s.currentCycle?.score, 2)
        XCTAssertEqual(s.queuedScenes.count, 2)
    }

    func testRule4_day7ScoresSevenAndDay8StartsTheNextCycle() {
        var s = Fx.started(2027, 1, 10)
        for day in 10...16 {
            s = Fx.save("w\(day)", endedAt: Fx.date(2027, 1, day, 18), s)
        }
        XCTAssertEqual(s.currentCycle?.score, 7)
        XCTAssertTrue(s.archivedCycles.isEmpty)
        // Day 7 itself must not expire; day 8 does.
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 16, 23, 59))
        XCTAssertTrue(s.archivedCycles.isEmpty)
        s = Fx.save("w17", endedAt: Fx.date(2027, 1, 17, 8), s)
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 7)
        XCTAssertEqual(s.archivedCycles[0].grade, "S")
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-17")
        XCTAssertEqual(s.currentCycle?.score, 1)
    }

    // MARK: Rule 5

    func testRule5_anySavedRecordCountsAndNoEventRevokesIt() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("tiny-stopped-early", endedAt: Fx.date(2027, 1, 10, 7), s)
        XCTAssertEqual(s.currentCycle?.score, 1)
        let events: [StoryEvent] = [.tick, .sceneCompleted(id: "x"), .sceneSkipped(id: "y"), .introFinished, .introSkipped]
        for e in events {
            s = Fx.apply(e, s, Fx.date(2027, 1, 10, 20))
        }
        XCTAssertEqual(s.currentCycle?.score, 1)
        XCTAssertTrue(s.creditedWorkoutIDs.contains("tiny-stopped-early"))
    }

    // MARK: Rule 6

    func testRule6_threeWeekAbsenceIsOneExpiry() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 9), s)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 31, 9))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].number, 1)
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.startDayKey, "2027-01-31")
        XCTAssertEqual(s.currentCycle?.score, 0)
        XCTAssertTrue(s.pendingAmnesia)
        let again = Fx.apply(.tick, s, Fx.date(2027, 1, 31, 10))
        XCTAssertEqual(again.archivedCycles.count, 1)
    }

    func testRule6_workoutInsideTheOldCycleIsCreditedToTheOldCycleFirst() {
        var s = Fx.started(2027, 1, 10)
        // Saved on day 3, but the app only learns of it on day 12.
        s = Fx.save("late", endedAt: Fx.date(2027, 1, 12, 9), s, now: Fx.date(2027, 1, 22, 9))
        XCTAssertEqual(s.archivedCycles.count, 1)
        XCTAssertEqual(s.archivedCycles[0].score, 1)
        XCTAssertEqual(s.archivedCycles[0].creditedDayKeys, ["2027-01-12"])
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.currentCycle?.score, 0)
        XCTAssertEqual(s.queuedScenes.first?.cycleNumber, 1)
    }

    func testRule6_expiryHappensOnTickBeforeASessionIsReturned() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 17, 6))
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(s.archivedCycles[0].grade, "C")
    }

    func testRule6_amnesiaIsClearedByCompletingOrSkippingItAndNeverRecordedAsCompleted() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertTrue(s.pendingAmnesia)
        s = Fx.apply(.sceneSkipped(id: StoryProgress.amnesiaSceneID), s, Fx.date(2027, 1, 20))
        XCTAssertFalse(s.pendingAmnesia)
        XCTAssertFalse(s.completedSceneIDs.contains(StoryProgress.amnesiaSceneID))
        s = Fx.apply(.tick, s, Fx.date(2027, 2, 5))
        XCTAssertTrue(s.pendingAmnesia)
    }

    // MARK: Rule 7

    func testRule7_backwardClockNeverExpiresACycleOrLowersTheScore() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 9), s)
        // The app is used on day 20 without a tick, then the clock is set back past the cycle end.
        s = Fx.apply(.sceneCompleted(id: "intro"), s, Fx.date(2027, 1, 20))
        let backward = Fx.apply(.tick, s, Fx.date(2027, 1, 18))
        XCTAssertTrue(backward.archivedCycles.isEmpty)
        XCTAssertEqual(backward.currentCycle?.score, 1)
        XCTAssertEqual(backward.lastSeenDate, Fx.date(2027, 1, 20))
        // Moving forward again expires normally.
        let forward = Fx.apply(.tick, backward, Fx.date(2027, 1, 21))
        XCTAssertEqual(forward.archivedCycles.count, 1)
    }

    func testRule7_backwardClockBeforeTheCycleStartKeepsTheScore() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 9), s)
        let back = Fx.apply(.tick, s, Fx.date(2027, 1, 1))
        XCTAssertEqual(back.currentCycle, s.currentCycle)
        XCTAssertEqual(back.lastSeenDate, s.lastSeenDate)
    }

    // MARK: Rule 8

    func testRule8_queuedScenesKeepTheirUnlockFactsAndOrderAcrossExpiry() {
        var s = Fx.started(2027, 1, 10)
        for day in 10...12 {
            s = Fx.save("w\(day)", endedAt: Fx.date(2027, 1, day, 18), s)
        }
        let before = s.queuedScenes
        XCTAssertEqual(before.map(\.dayCount), [1, 2, 3])
        XCTAssertEqual(before.map(\.score), [1, 2, 3])
        XCTAssertEqual(before.map(\.cycleNumber), [1, 1, 1])
        s = Fx.apply(.tick, s, Fx.date(2027, 2, 20))
        XCTAssertEqual(s.queuedScenes, before)
        s = Fx.save("n1", endedAt: Fx.date(2027, 2, 20, 9), s)
        XCTAssertEqual(s.queuedScenes.count, 4)
        XCTAssertEqual(Array(s.queuedScenes.prefix(3)), before)
        XCTAssertEqual(s.queuedScenes[3].cycleNumber, 2)
    }

    // MARK: Rule 9

    func testRule9_skippingCompletesASceneAndRemovesItFromTheQueue() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 18), s)
        let id = s.queuedScenes[0].id
        s = Fx.apply(.sceneSkipped(id: id), s, Fx.date(2027, 1, 10, 19))
        XCTAssertTrue(s.completedSceneIDs.contains(id))
        XCTAssertTrue(s.queuedScenes.isEmpty)
    }

    func testRule9_replayingACompletedSceneChangesNothing() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 18), s)
        let id = s.queuedScenes[0].id
        s = Fx.apply(.sceneCompleted(id: id), s, Fx.date(2027, 1, 10, 19))
        let done = s
        s = Fx.apply(.sceneCompleted(id: id), s, Fx.date(2027, 1, 10, 19))
        XCTAssertEqual(s, done)
        s = Fx.apply(.sceneSkipped(id: id), s, Fx.date(2027, 1, 10, 19))
        XCTAssertEqual(s, done)
    }

    func testRule9_completingASceneNeverDropsOtherUnreadScenes() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 18), s)
        s = Fx.save("w2", endedAt: Fx.date(2027, 1, 11, 18), s)
        let first = s.queuedScenes[0].id
        let second = s.queuedScenes[1]
        s = Fx.apply(.sceneCompleted(id: first), s, Fx.date(2027, 1, 11, 19))
        XCTAssertEqual(s.queuedScenes, [second])
    }

    // MARK: Rule 10

    func testRule10_newPlaythroughResetsStoryStateOnly() {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 18), s)
        s = Fx.apply(.sceneCompleted(id: "intro.1"), s, Fx.date(2027, 1, 11))
        s = Fx.apply(.tick, s, Fx.date(2027, 2, 1))
        let now = Fx.date(2027, 2, 2)
        let fresh = Fx.apply(.newPlaythrough, s, now)
        var expected = StoryState()
        expected.lastSeenDate = now
        XCTAssertEqual(fresh, expected)
        XCTAssertEqual(fresh.storyFamiliarity, 0)
        XCTAssertTrue(fresh.completedSceneIDs.isEmpty)
        XCTAssertTrue(fresh.queuedScenes.isEmpty)
        XCTAssertNil(fresh.currentCycle)
        XCTAssertTrue(fresh.archivedCycles.isEmpty)
    }

    // MARK: Rule 11

    func testRule11_gradePicksTheHighestLetterWhoseMinimumIsMet() {
        let c = Fx.config
        XCTAssertTrue(c.placeholder)
        XCTAssertEqual(c.grade(forScore: 7), "S")
        XCTAssertEqual(c.grade(forScore: 6), "A")
        XCTAssertEqual(c.grade(forScore: 5), "A")
        XCTAssertEqual(c.grade(forScore: 4), "B")
        XCTAssertEqual(c.grade(forScore: 3), "B")
        XCTAssertEqual(c.grade(forScore: 2), "C")
        XCTAssertEqual(c.grade(forScore: 0), "C")
    }

    func testRule11_gradePicksCorrectlyWhenGradesAreUnordered() {
        let c = StoryConfig(grades: [
            .init(letter: "C", minimumScore: 0), .init(letter: "S", minimumScore: 7), .init(letter: "B", minimumScore: 3)
        ], placeholder: false)
        XCTAssertEqual(c.grade(forScore: 7), "S")
        XCTAssertEqual(c.grade(forScore: 4), "B")
    }

    func testRule11_familiarityIsTotalCreditedDaysPlusLastScore() {
        var s = Fx.started(2027, 1, 10)
        for day in 10...12 {
            s = Fx.save("a\(day)", endedAt: Fx.date(2027, 1, day, 18), s)
        }
        XCTAssertEqual(s.storyFamiliarity, 3) // 3 days + no archived score yet
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 20))
        XCTAssertEqual(s.storyFamiliarity, 6) // 3 days + last score 3
        s = Fx.save("b", endedAt: Fx.date(2027, 1, 20, 9), s)
        XCTAssertEqual(s.storyFamiliarity, 7)
    }

    func testRule11_familiarityUsesConfigWeights() {
        var config = Fx.config
        config.familiarityWeights = .init(creditedDay: 2, lastScore: 10)
        var s = StoryProgress.apply(.introFinished, to: StoryState(), now: Fx.date(2027, 1, 10), calendar: Fx.calendar(), config: config)
        s = StoryProgress.apply(.workoutSaved(id: "w", endedAt: Fx.date(2027, 1, 10, 18)), to: s, now: Fx.date(2027, 1, 10, 18), calendar: Fx.calendar(), config: config)
        XCTAssertEqual(s.storyFamiliarity, 2)
        s = StoryProgress.apply(.tick, to: s, now: Fx.date(2027, 1, 20), calendar: Fx.calendar(), config: config)
        XCTAssertEqual(s.storyFamiliarity, 2 + 10)
    }

    // MARK: Reconcile

    func testReconcileIsIdempotentAndCreditsMissedWorkouts() {
        let s0 = Fx.started(2027, 1, 10)
        let workouts: [(id: String, endedAt: Date)] = [
            (id: "b", endedAt: Fx.date(2027, 1, 11, 9)),
            (id: "a", endedAt: Fx.date(2027, 1, 10, 9))
        ]
        let now = Fx.date(2027, 1, 11, 20)
        let once = StoryProgress.reconcile(workouts: workouts, state: s0, now: now, calendar: Fx.calendar(), config: Fx.config)
        let twice = StoryProgress.reconcile(workouts: workouts, state: once, now: now, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(once.currentCycle?.score, 2)
        XCTAssertEqual(once, twice)
        XCTAssertEqual(once.queuedScenes.map(\.dayCount), [1, 2])
    }

    func testReconcileCreditsOldCycleWorkoutsBeforeExpiry() {
        let s0 = Fx.started(2027, 1, 10)
        let r = StoryProgress.reconcile(
            workouts: [(id: "a", endedAt: Fx.date(2027, 1, 13, 9)), (id: "b", endedAt: Fx.date(2027, 1, 25, 9))],
            state: s0, now: Fx.date(2027, 1, 25, 10), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(r.archivedCycles.count, 1)
        XCTAssertEqual(r.archivedCycles[0].score, 1)
        XCTAssertEqual(r.currentCycle?.number, 2)
        XCTAssertEqual(r.currentCycle?.score, 1)
    }

    func testReconcileKeepsTheStoredDayKeyOfAnIgnoredWorkoutAfterATimeZoneChange() {
        let la = Fx.calendar("America/Los_Angeles")
        let tokyo = Fx.calendar("Asia/Tokyo")
        let s0 = Fx.started(2027, 1, 10)
        let late = Fx.date(2027, 1, 9, 23, 30)
        let workouts: [(id: String, endedAt: Date)] = [(id: "late", endedAt: late)]
        let first = StoryProgress.reconcile(workouts: workouts, state: s0, now: Fx.date(2027, 1, 10, 13), calendar: la, config: Fx.config)
        XCTAssertEqual(first.totalCreditedDays, 0)
        XCTAssertEqual(first.workoutDayKeys["late"], "2027-01-09")
        let later = StoryProgress.reconcile(workouts: workouts, state: first, now: Fx.date(2027, 1, 10, 14), calendar: tokyo, config: Fx.config)
        XCTAssertEqual(later.totalCreditedDays, 0)
        XCTAssertTrue(later.queuedScenes.isEmpty)
        XCTAssertEqual(later.workoutDayKeys["late"], "2027-01-09")
    }

    func testRecoveryFromAPreviousCopyBeforeACycleTransitionKeepsTheWorkout() {
        let previous = Fx.started(2027, 1, 10)
        let live = Fx.save("w17", endedAt: Fx.date(2027, 1, 17, 9), previous)
        XCTAssertEqual(live.currentCycle?.number, 2)
        XCTAssertEqual(live.totalCreditedDays, 1)
        let recovered = StoryProgress.reconcile(
            workouts: [(id: "w17", endedAt: Fx.date(2027, 1, 17, 9))],
            state: previous, now: Fx.date(2027, 1, 18, 9), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(recovered.currentCycle?.number, 2)
        XCTAssertEqual(recovered.currentCycle?.score, 1)
        XCTAssertEqual(recovered.totalCreditedDays, 1)
        XCTAssertEqual(recovered.queuedScenes, live.queuedScenes)
        XCTAssertEqual(recovered.archivedCycles.count, 1)
    }

    func testReconcilingFullHistoryFromAFreshStateMatchesTheLivePath() {
        let events: [(id: String, endedAt: Date)] = [
            (id: "a", endedAt: Fx.date(2027, 1, 10, 9)),
            (id: "b", endedAt: Fx.date(2027, 1, 12, 9)),
            (id: "c", endedAt: Fx.date(2027, 1, 17, 9)),
            (id: "d", endedAt: Fx.date(2027, 1, 18, 9))
        ]
        var live = Fx.started(2027, 1, 10)
        for e in events { live = Fx.save(e.id, endedAt: e.endedAt, live) }
        let rebuilt = StoryProgress.reconcile(
            workouts: events.reversed(), state: Fx.started(2027, 1, 10),
            now: Fx.date(2027, 1, 18, 9), calendar: Fx.calendar(), config: Fx.config
        )
        XCTAssertEqual(rebuilt.currentCycle, live.currentCycle)
        XCTAssertEqual(rebuilt.archivedCycles, live.archivedCycles)
        XCTAssertEqual(rebuilt.totalCreditedDays, live.totalCreditedDays)
        XCTAssertEqual(rebuilt.queuedScenes, live.queuedScenes)
        XCTAssertEqual(rebuilt.creditedWorkoutIDs, live.creditedWorkoutIDs)
    }

    // MARK: Codable, determinism

    func testCodableRoundTripOfStateEventAndConfig() throws {
        var s = Fx.started(2027, 1, 10)
        s = Fx.save("w1", endedAt: Fx.date(2027, 1, 10, 18), s)
        s = Fx.apply(.tick, s, Fx.date(2027, 1, 25))
        let state = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(state, s)
        let events: [StoryEvent] = [
            .introFinished, .introSkipped, .workoutSaved(id: "w", endedAt: Fx.date(2027, 1, 1)),
            .tick, .sceneCompleted(id: "a"), .sceneSkipped(id: "b"), .newPlaythrough
        ]
        let decoded = try JSONDecoder().decode([StoryEvent].self, from: JSONEncoder().encode(events))
        XCTAssertEqual(decoded, events)
        let config = try JSONDecoder().decode(StoryConfig.self, from: JSONEncoder().encode(Fx.config))
        XCTAssertEqual(config, Fx.config)
        XCTAssertEqual(state.schemaVersion, StoryState.currentSchemaVersion)
        XCTAssertEqual(config.schemaVersion, StoryConfig.currentSchemaVersion)
    }

    func testDeterminismSameInputsGiveTheSameOutput() {
        func run() -> StoryState {
            var s = Fx.started(2027, 3, 12)
            for day in 12...20 {
                s = Fx.save("w\(day)", endedAt: Fx.date(2027, 3, day, 18), s)
            }
            return Fx.apply(.tick, s, Fx.date(2027, 4, 15))
        }
        XCTAssertEqual(run(), run())
    }
}
