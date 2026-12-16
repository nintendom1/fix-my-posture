import XCTest
@testable import StoryProgress

/// Voice stages (package 23). Week one starts on Monday 4 January 2027 and ends on the 10th.
final class StoryVoiceTests: XCTestCase {
    private func voice(_ state: StoryState, _ now: Date) -> StoryVoiceSnapshot {
        StoryVoice.snapshot(state, on: now, calendar: Fx.calendar(), config: Fx.config)
    }

    private func jan(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        Fx.date(2027, 1, day, hour, minute)
    }

    /// She met the player in the first scene on 4 January.
    private var met: StoryState {
        Fx.visit(StorySceneID.firstRun, workout: "first", startedAt: jan(4), StoryState())
    }

    /// Met in week one, then the first wipe scene finished on the 12th: week two.
    private var wiped: StoryState {
        Fx.visit(StorySceneID.wipeFirst, workout: "wipe", startedAt: jan(12), met)
    }

    // MARK: Neutral and the meeting

    func testNothingIsRememberedBeforeTheStory() {
        let v = voice(StoryState(), jan(4))
        XCTAssertEqual(v.stage, .neutral)
        XCTAssertNil(v.windowStartDayKey)
        XCTAssertNil(v.windowEndDayKey)
        XCTAssertFalse(v.remembers(factStartingOn: "2027-01-04"))
    }

    func testTheFirstSceneClosingAfterARealWorkoutMakesHerAStrangerWhoRemembersFromThatDay() {
        let s = met
        XCTAssertEqual(s.metAt, jan(4))
        let v = voice(s, jan(5))
        XCTAssertEqual(v.stage, .stranger)
        XCTAssertEqual(v.windowStartDayKey, "2027-01-04")
        XCTAssertEqual(v.windowEndDayKey, "2027-01-10")
        XCTAssertTrue(v.remembers(factStartingOn: "2027-01-04"))
        XCTAssertFalse(v.remembers(factStartingOn: "2027-01-03"))
        XCTAssertFalse(v.remembers(factStartingOn: "2027-01-11"))
        XCTAssertFalse(v.remembers(factStartingOn: nil))
    }

    func testSkippingTheClosingAlsoMeets() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.apply(.visitWorkoutFinished(workoutID: "used", startedAt: jan(4), result: .rough), s, jan(4))
        s = Fx.apply(.sceneSkipped(id: StorySceneID.firstRun), s, jan(4))
        XCTAssertEqual(voice(s, jan(4)).stage, .stranger)
    }

    func testNotTodayDoesNotMeet() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.apply(.notToday, s, jan(4))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.firstRun), s, jan(4))
        XCTAssertNil(s.metAt)
        XCTAssertEqual(voice(s, jan(4)).stage, .neutral)
    }

    func testFirstRunLeftAtTheChooserThenAnOutsideWorkoutStaysNeutral() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.save("routine", startedAt: jan(4, 18), s)
        XCTAssertNil(s.metAt)
        XCTAssertEqual(voice(s, jan(4, 19)).stage, .neutral)
    }

    func testARoughResultForcedByTheWeekEndingDoesNotMeet() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.apply(.tick, s, jan(11))
        XCTAssertEqual(s.activeVisit?.result, .rough)
        s = Fx.apply(.sceneCompleted(id: StorySceneID.firstRun), s, jan(11))
        XCTAssertNil(s.metAt)
        XCTAssertEqual(voice(s, jan(11)).stage, .neutral)
    }

    func testOnlyAnOrdinarySceneMeets() {
        var unmet = Fx.train(days: 4...4, started())
        unmet.seenCycleNumber = nil
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daySeven), unmet, jan(4))
        s = Fx.apply(.visitWorkoutFinished(workoutID: "w1-4", startedAt: jan(4, 18), result: .complete), s, jan(4, 19))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.daySeven), s, jan(4, 19))
        XCTAssertNil(s.metAt)
        XCTAssertNil(s.seenCycleNumber)
    }

    /// Week one running, `first-run` closed with "Not today", so she has not met the player.
    private func started() -> StoryState {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.apply(.notToday, s, jan(4))
        return Fx.apply(.sceneCompleted(id: StorySceneID.firstRun), s, jan(4))
    }

    // MARK: Forgetting

    func testAfterTheWeekEndsSheHasForgottenWithNoTick() {
        let s = met
        XCTAssertEqual(voice(s, jan(10, 23)).stage, .stranger)
        let v = voice(s, jan(11, 8))
        XCTAssertEqual(v.stage, .forgotten)
        XCTAssertNil(v.windowStartDayKey)
        XCTAssertNil(v.windowEndDayKey)
        XCTAssertEqual(v.reason, "Forgotten: week 1 ended 2027-01-10, no scene since")
        XCTAssertEqual(s.currentCycle?.number, 1, "a snapshot stores nothing")
    }

    func testAnOutsideWorkoutThatStartsAWeekLeavesHerForgotten() {
        let s = Fx.save("outside", startedAt: jan(11, 18), met)
        XCTAssertEqual(s.currentCycle?.number, 2)
        let v = voice(s, jan(11, 19))
        XCTAssertEqual(v.stage, .forgotten)
        XCTAssertNil(v.windowStartDayKey)
        XCTAssertEqual(v.windowEndDayKey, "2027-01-17")
    }

    func testAPendingWipeForgetsEvenInAWeekSheHasSeen() {
        var s = met
        s.pendingWipe = true
        XCTAssertEqual(voice(s, jan(5)).stage, .forgotten)
    }

    func testTheWipeSceneStartsThisWeekFromItsDayAndLaterClosingsDoNotMoveIt() {
        var s = wiped
        XCTAssertEqual(voice(s, jan(12)).stage, .thisWeek)
        XCTAssertEqual(voice(s, jan(12)).windowStartDayKey, "2027-01-12")
        s = Fx.visit(StorySceneID.daily, workout: "daily", startedAt: jan(14), s)
        XCTAssertEqual(voice(s, jan(14)).windowStartDayKey, "2027-01-12")
        XCTAssertEqual(s.metAt, jan(4), "she is met once")
    }

    func testAWipeSceneClosedWithNotTodayStillSeesThePlayer() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), met, jan(12))
        s = Fx.apply(.notToday, s, jan(12))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.wipeFirst), s, jan(12))
        XCTAssertEqual(voice(s, jan(12)).stage, .thisWeek)
        XCTAssertEqual(voice(s, jan(12)).windowStartDayKey, "2027-01-12")
    }

    func testAfterDaySevenSheStillForgetsUntilTheDailyScene() {
        var s = Fx.train(days: 5...10, met)
        XCTAssertTrue(s.daySevenUnlocked)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, jan(12))
        XCTAssertFalse(s.pendingWipe)
        XCTAssertEqual(voice(s, jan(12)).stage, .forgotten)
        s = Fx.visit(StorySceneID.daily, workout: "daily", startedAt: jan(12), s)
        XCTAssertEqual(voice(s, jan(12)).stage, .thisWeek)
    }

    func testResetWeekAfterAClosingTheSameDayForgetsAndTheNewWeekIsNotAFirstMeeting() {
        var s = Fx.apply(.resetWeek, met, jan(4, 13))
        XCTAssertEqual(voice(s, jan(4, 13)).stage, .forgotten)
        XCTAssertEqual(voice(s, jan(4, 13)).reason, "Forgotten: week 1 ended 2027-01-04, no scene since")
        s = Fx.visit(StorySceneID.wipeFirst, workout: "again", startedAt: jan(4, 14), s)
        XCTAssertEqual(s.currentCycle?.number, 2)
        XCTAssertEqual(voice(s, jan(4, 15)).stage, .thisWeek)
    }

    func testAClosingAfterMidnightForAnArchivedWeekMeetsButIsNoSighting() {
        // Week one opened on the 4th; the first scene's workout is only done on its last night.
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4))
        s = Fx.apply(.visitWorkoutReached, s, jan(4))
        s = Fx.apply(.visitWorkoutFinished(workoutID: "late", startedAt: jan(10, 23, 40), result: .complete), s, jan(10, 23, 55))
        s = Fx.apply(.tick, s, jan(11, 0, 5))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.firstRun), s, jan(11, 0, 10))
        XCTAssertNotNil(s.metAt)
        XCTAssertNil(s.seenCycleNumber)
        XCTAssertEqual(voice(s, jan(11, 0, 15)).stage, .forgotten)
        // The next week, started on the closing's day, is not the week she met the player.
        s = Fx.visit(StorySceneID.wipeFirst, workout: "next", startedAt: jan(11, 18), s)
        XCTAssertEqual(voice(s, jan(11, 19)).stage, .thisWeek)
    }

    func testAWipeSceneResumedAfterItsWeekExpiredIsNoSighting() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), met, jan(12))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.wipeFirst), s, jan(20))
        XCTAssertEqual(s.activeVisit?.cycleNumber, 2)
        XCTAssertEqual(s.currentCycle?.number, 3)
        s = Fx.apply(.sceneCompleted(id: StorySceneID.wipeFirst), s, jan(20))
        XCTAssertFalse(s.pendingWipe)
        XCTAssertEqual(s.seenCycleNumber, 1)
        XCTAssertEqual(voice(s, jan(20)).stage, .forgotten)
        XCTAssertEqual(voice(s, jan(20)).reason, "Forgotten: she has not seen you in week 3")
    }

    // MARK: Memory window

    func testASightingAfterMidnightRemembersTheWorkoutsDay() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), StoryState(), jan(4, 23, 30))
        s = Fx.apply(.visitWorkoutReached, s, jan(4, 23, 30))
        s = Fx.apply(.visitWorkoutFinished(workoutID: "late", startedAt: jan(4, 23, 40), result: .complete), s, jan(4, 23, 55))
        s = Fx.apply(.sceneCompleted(id: StorySceneID.firstRun), s, jan(5, 0, 5))
        XCTAssertEqual(voice(s, jan(5)).windowStartDayKey, "2027-01-04")
    }

    func testTheWindowNeverStartsBeforeTheWeek() {
        var s = met
        s.seenDayKey = "2027-01-01"
        XCTAssertEqual(voice(s, jan(5)).windowStartDayKey, "2027-01-04")
    }

    func testAClockSetBackRemembersNothing() {
        let s = Fx.apply(.tick, wiped, jan(15))
        let v = voice(s, jan(13))
        XCTAssertEqual(v.stage, .thisWeek)
        XCTAssertNil(v.windowStartDayKey)
        XCTAssertFalse(v.remembers(factStartingOn: "2027-01-13"))
        XCTAssertEqual(voice(s, jan(15, 8)).windowStartDayKey, "2027-01-12", "earlier the same day is not set back")
    }

    // MARK: Not today

    func testNotTodayMarksOnlyItsDayAndAResetClearsIt() {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), met, jan(5))
        s = Fx.apply(.notToday, s, jan(5))
        XCTAssertTrue(voice(s, jan(5, 20)).isNotTodayDay)
        XCTAssertFalse(voice(s, jan(6)).isNotTodayDay)
        XCTAssertFalse(voice(Fx.apply(.resetWeek, s, jan(5, 13)), jan(5, 14)).isNotTodayDay)
    }

    // MARK: Migration

    /// A state as saved before voice stages: the closings happened, but nothing about meeting was stored.
    private func old(_ state: StoryState) -> StoryState {
        var s = state
        s.metAt = nil
        s.metCycleNumber = nil
        s.seenCycleNumber = nil
        s.seenDayKey = nil
        return s
    }

    func testAnOldFileInItsFirstWeekMigratesToStrangerAndIsStoredByTheNextEvent() {
        let s = old(met)
        XCTAssertEqual(voice(s, jan(5)).stage, .stranger)
        XCTAssertEqual(voice(s, jan(5)).windowStartDayKey, "2027-01-04")
        let stored = Fx.apply(.tick, s, jan(5))
        XCTAssertEqual(stored.metAt, jan(4, 0))
        XCTAssertEqual(stored.seenCycleNumber, 1)
        let reconciled = StoryProgress.reconcile(workouts: [], state: s, now: jan(5), calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(reconciled.metAt, jan(4, 0))
    }

    func testAnOldFileInALaterWeekMigratesToThisWeekFromItsFirstDoneDayThere() {
        let s = old(Fx.visit(StorySceneID.daily, workout: "daily", startedAt: jan(14), wiped))
        let v = voice(s, jan(15))
        XCTAssertEqual(v.stage, .thisWeek)
        XCTAssertEqual(v.windowStartDayKey, "2027-01-12")
    }

    func testAnOldFileOwedAWipeMigratesToForgottenWithNoSighting() {
        let s = old(Fx.apply(.tick, met, jan(11)))
        XCTAssertEqual(voice(s, jan(11)).stage, .forgotten)
        var pending = old(met)
        pending.pendingWipe = true
        XCTAssertNil(Fx.apply(.tick, pending, jan(5)).seenCycleNumber)
    }

    func testAnOldFileMigratesOnlyWithAFinishedStoryDay() {
        XCTAssertEqual(voice(old(started()), jan(4)).stage, .neutral)
        var unseen = old(met)
        unseen.seenSceneIDs = []
        XCTAssertEqual(voice(unseen, jan(5)).stage, .neutral)
        var noIntro = old(met)
        noIntro.introDone = false
        XCTAssertEqual(voice(noIntro, jan(5)).stage, .neutral)
    }

    func testAFileWithoutTheNewKeysLoadsWithDefaults() throws {
        let json = #"{"schemaVersion":2,"activeVisit":{"sceneID":"daily"}}"#
        let s = try JSONDecoder().decode(StoryState.self, from: Data(json.utf8))
        XCTAssertNil(s.metAt)
        XCTAssertNil(s.metCycleNumber)
        XCTAssertNil(s.seenCycleNumber)
        XCTAssertNil(s.seenDayKey)
        XCTAssertNil(s.notTodayDayKey)
        XCTAssertEqual(s.activeVisit?.extraFacts, [:])
    }

    // MARK: Saved values

    func testExtraFactsAndVoiceValuesSurviveASaveAndAResume() throws {
        var s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), met, jan(5))
        s = Fx.apply(.visitExtraFacts(["streak_days": 3]), s, jan(5))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, jan(5, 18))
        s.notTodayDayKey = "2027-01-05"
        let loaded = try JSONDecoder().decode(StoryState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(loaded.activeVisit?.extraFacts, ["streak_days": 3])
        XCTAssertEqual(loaded, s)
    }

    // MARK: Replanning

    func testVoiceInputsChangeWithEveryStageInputAndNotWithAPlainCredit() {
        let base = met
        XCTAssertEqual(Fx.save("more", startedAt: jan(5), base).voiceInputs, base.voiceInputs)

        let changes: [(String, (inout StoryState) -> Void)] = [
            ("metAt", { $0.metAt = nil }),
            ("metCycleNumber", { $0.metCycleNumber = 9 }),
            ("seenCycleNumber", { $0.seenCycleNumber = 9 }),
            ("seenDayKey", { $0.seenDayKey = "2027-01-09" }),
            ("cycleNumber", { $0.currentCycle = nil }),
            ("pendingWipe", { $0.pendingWipe = true }),
            ("daySevenUnlocked", { $0.daySevenUnlocked = true }),
            ("notTodayDayKey", { $0.notTodayDayKey = "2027-01-04" })
        ]
        for (name, change) in changes {
            var s = base
            change(&s)
            XCTAssertNotEqual(s.voiceInputs, base.voiceInputs, name)
        }
    }
}
