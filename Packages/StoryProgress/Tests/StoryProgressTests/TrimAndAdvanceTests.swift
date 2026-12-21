import XCTest
@testable import StoryProgress

private let firstMonday = Fx.date(2027, 1, 4)

private func day(_ offset: Int, hour: Int = 18) -> Date {
    let calendar = Fx.calendar()
    let base = calendar.date(byAdding: .day, value: offset, to: firstMonday)!
    return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base)!
}

private func key(_ date: Date) -> String { StoryProgress.dayKey(for: date, calendar: Fx.calendar()) }

/// The story file keeps the newest finished weeks only.
final class TrimTests: XCTestCase {
    /// One workout on the first day of each of `weeks` weeks, then a tick past the last one.
    private func trained(weeks: Int) -> (state: StoryState, now: Date) {
        var s = Fx.started(2027, 1, 4)
        for week in 0..<weeks {
            s = Fx.save("w\(week)", startedAt: day(week * 7), s)
            s = Fx.apply(.workoutAssessed(id: "w\(week)", result: .complete), s, day(week * 7))
            s = Fx.apply(.ratingShown(cycleNumber: week + 1), s, day(week * 7))
        }
        let now = day(weeks * 7)
        return (Fx.apply(.tick, s, now), now)
    }

    private func reconcile(_ records: [StoryWorkoutRecord], _ state: StoryState, _ now: Date) -> StoryState {
        StoryProgress.reconcile(workouts: records, state: state, now: now, calendar: Fx.calendar(), config: Fx.config)
    }

    func testTwentyWeeksLeaveTwelveAndNumberingContinues() {
        var (s, now) = trained(weeks: 20)

        XCTAssertEqual(s.archivedCycles.map(\.number), Array(9...20))
        XCTAssertEqual(s.ratedCycleNumbers, Set(9...20))
        let kept = Set((8..<20).map { "w\($0)" })
        XCTAssertEqual(s.creditedWorkoutIDs, kept)
        XCTAssertEqual(Set(s.workoutDayKeys.keys), kept)
        XCTAssertEqual(Set(s.workoutResults.keys), kept)
        XCTAssertEqual(Set(s.workoutStartDates.keys), kept)
        XCTAssertTrue(s.usedWorkoutIDs.isSubset(of: kept))

        s = Fx.save("next", startedAt: now, s)
        XCTAssertEqual(s.currentCycle?.number, 21)
    }

    func testALateSaveToAKeptWeekIsStillCredited() {
        let (s, now) = trained(weeks: 20)
        let late = Fx.save("late", startedAt: day(8 * 7 + 1), s, now: now)
        XCTAssertEqual(late.archivedCycles.first?.score, 2)
        XCTAssertTrue(late.creditedWorkoutIDs.contains("late"))
    }

    func testOldWorkoutsAtLaunchDoNotComeBack() {
        let (s, now) = trained(weeks: 20)
        let records = (0..<20).map { Fx.record("w\($0)", startedAt: day($0 * 7)) }
            + [Fx.record("unseen", startedAt: day(3))]
        var after = reconcile(records, s, now)
        XCTAssertEqual(after, s)
        after = Fx.apply(.workoutSaved(Fx.record("unseen", startedAt: day(3))), after, now)
        after = Fx.apply(.workoutAssessed(id: "unseen", result: .rough), after, now)
        XCTAssertEqual(after, s)
    }

    func testAStoryThatWasNeverTrimmedIgnoresNothing() {
        let (s, now) = trained(weeks: 12)
        XCTAssertNil(s.ignoredThrough)
        let after = reconcile([Fx.record("early", startedAt: day(1))], s, now)
        XCTAssertEqual(after.archivedCycles.first?.score, 2)
    }

    func testAFileFromBeforeTrimmingLoadsUnchangedAndIsTrimmedWhenItsWeekEnds() throws {
        var old = StoryState(introDone: true)
        for number in 1...15 {
            let keys = (0..<7).map { key(day((number - 1) * 7 + $0)) }
            if number < 15 {
                old.archivedCycles.append(ArchivedCycle(number: number, dayKeys: keys, creditedDayKeys: [keys[0]],
                                                        score: 1, grade: "C"))
            } else {
                old.currentCycle = StoryCycle(number: number, startDayKey: keys[0], dayKeys: keys)
            }
            old.creditedWorkoutIDs.insert("w\(number)")
            old.workoutDayKeys["w\(number)"] = keys[0]
        }
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        object["workoutStartDates"] = nil
        let loaded = try JSONDecoder().decode(StoryState.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(loaded.archivedCycles.count, 14)
        XCTAssertNil(loaded.ignoredThrough)

        let ended = Fx.apply(.tick, loaded, day(15 * 7))

        XCTAssertEqual(ended.archivedCycles.map(\.number), Array(4...15))
        XCTAssertEqual(ended.creditedWorkoutIDs, Set((4...15).map { "w\($0)" }))
        XCTAssertEqual(reconcile([Fx.record("w1", startedAt: day(0))], ended, day(15 * 7)), ended)
    }

    func testWorkoutsDroppedAfterManyAdvancedDaysStayDropped() {
        var s = Fx.started(2027, 1, 4)
        var records: [StoryWorkoutRecord] = []
        let now = day(0, hour: 20)
        // Every press is on the same real day, so stored days run far behind the workouts' real starts.
        for press in 0..<100 {
            let record = Fx.record("p\(press)", startedAt: day(0, hour: 19))
            records.append(record)
            s = Fx.save(record.id, startedAt: record.startedAt, s, now: now)
            s = Fx.apply(.advanceDay, s, now)
        }
        XCTAssertEqual(s.archivedCycles.count, 12)
        XCTAssertNotNil(s.ignoredThrough)

        XCTAssertEqual(reconcile(records, s, now), s)
    }
}

/// `.advanceDay`: today counts as the next day.
final class AdvanceDayTests: XCTestCase {
    private func advance(_ state: StoryState, _ now: Date) -> StoryState { Fx.apply(.advanceDay, state, now) }

    private func home(_ state: StoryState, _ now: Date) -> StoryHomeSnapshot {
        StoryProgress.homeSnapshot(state: state, now: now, calendar: Fx.calendar(), config: Fx.config)
    }

    func testDoneTodayAndNotTodayClearAndTheCompanionArrivesOnDayTwo() {
        var s = Fx.started(2027, 1, 4)
        s = Fx.visit(StorySceneID.daily, workout: "a", startedAt: day(0), s)
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.daily), s, day(0, hour: 19))
        s = Fx.apply(.notToday, s, day(0, hour: 19))
        let now = day(0, hour: 20)
        XCTAssertTrue(home(s, now).isTodayDone)
        XCTAssertFalse(home(s, now).isCompanionPresent)

        s = advance(s, now)

        XCTAssertEqual(home(s, now).dayNumber, 2)
        XCTAssertTrue(home(s, now).isCompanionPresent)
        XCTAssertFalse(home(s, now).isTodayDone)
        XCTAssertNotEqual(s.notTodayDayKey, key(now))
    }

    func testAnEarlierWorkoutIsNotOfferedAgainAndALaterOneCountsForTheNewDay() {
        var s = Fx.save("before", startedAt: day(0, hour: 9), Fx.started(2027, 1, 4))
        let now = day(0, hour: 20)
        s = advance(s, now)
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: key(now), state: s), [])
        let relaunched = StoryProgress.reconcile(workouts: [Fx.record("before", startedAt: day(0, hour: 9))], state: s,
                                                 now: now, calendar: Fx.calendar(), config: Fx.config)
        XCTAssertEqual(relaunched, s)

        s = Fx.save("after", startedAt: now, s)

        XCTAssertEqual(s.currentCycle?.score, 2)
        XCTAssertEqual(StoryProgress.unusedWorkoutIDs(onDayKey: key(now), state: s), ["after"])
    }

    func testPressingOnDaySevenEndsAndRatesTheWeekAndMorePressesDoNoHarm() {
        var s = Fx.save("a", startedAt: day(0), Fx.started(2027, 1, 4))
        let now = day(0, hour: 20)
        for expected in 2...7 {
            s = advance(s, now)
            XCTAssertEqual(home(s, now).dayNumber, expected)
        }
        s = advance(s, now)
        XCTAssertNil(s.currentCycle)
        XCTAssertEqual(s.archivedCycles.map(\.score), [1])
        XCTAssertEqual(Fx.plan(s, now).first, .rating(cycleNumber: 1))

        let between = advance(advance(s, now), now)
        XCTAssertNil(between.currentCycle)
        XCTAssertEqual(between.archivedCycles.count, 1)
        XCTAssertEqual(Fx.save("b", startedAt: now, between).currentCycle?.number, 2)
    }

    func testBeforeTheStoryBeginsItDoesNoHarm() {
        XCTAssertNil(advance(StoryState(), day(0)).currentCycle)

        var s = Fx.save("early", startedAt: day(0, hour: 9), StoryState())
        s = advance(s, day(0))
        s = Fx.apply(.visitStarted(sceneID: StorySceneID.firstRun), s, day(0))
        s = Fx.apply(.visitWorkoutReached, s, day(0))
        XCTAssertEqual(s.currentCycle?.score, 0, "yesterday's workout stays yesterday's")
    }

    func testAnOpenSceneStillResumes() {
        let s = advance(Fx.apply(.visitStarted(sceneID: StorySceneID.daily), Fx.started(2027, 1, 4), day(0)), day(0))
        XCTAssertEqual(s.activeVisit?.sceneID, StorySceneID.daily)
        XCTAssertNil(s.activeVisit?.result)
    }

    func testDaysMoveAcrossAMonthYearAndDaylightSavingAfterAReset() {
        // 1 January and the day after the US spring change.
        for (y, m, d, previous) in [(2027, 1, 1, "2026-12-31"), (2027, 3, 15, "2027-03-14")] {
            var s = Fx.started(y, m, d)
            let now = Fx.date(y, m, d, 20)
            s = Fx.apply(.resetWeek, s, now)
            s = Fx.save("new-\(m)", startedAt: now, s)
            s = advance(advance(s, now), now)
            XCTAssertEqual(s.archivedCycles.first?.endedEarlyDayKey,
                           key(Fx.calendar().date(byAdding: .day, value: -2, to: now)!))
            XCTAssertEqual(advance(Fx.started(y, m, d), now).currentCycle?.startDayKey, previous)
            XCTAssertEqual(home(s, now).dayNumber, 3)
        }
    }

    /// Checks dictionary values, not keys: no stored dictionary is keyed by day. One that is needs its keys checked.
    func testEveryStoredDayKeyMoves() throws {
        let keys = (0..<7).map { key(day($0)) }
        var archived = ArchivedCycle(number: 1, dayKeys: keys, creditedDayKeys: [keys[1]], score: 1, grade: "C",
                                     highlights: [StoryHighlight(exerciseID: "e", exerciseName: "E",
                                                                 setSummary: "45 s", kind: .record)])
        archived.endedEarlyAt = day(1)
        archived.endedEarlyDayKey = keys[1]
        var state = StoryState(
            introDone: true,
            currentCycle: StoryCycle(number: 2, startDayKey: keys[0], dayKeys: keys, creditedDayKeys: [keys[2]]),
            archivedCycles: [archived],
            creditedWorkoutIDs: ["a"], pendingWipe: true, seenSceneIDs: ["daily"], daySevenUnlocked: true,
            storyWorkoutCount: 1, ratedCycleNumbers: [1],
            activeVisit: StoryVisit(sceneID: "daily", node: "n", randomPicks: ["n": 1], workoutID: "a",
                                    result: .complete, workoutDayKey: keys[3], cycleNumber: 2, extraFacts: ["x": 1]),
            storyDoneDayKeys: [keys[3]], usedWorkoutIDs: ["a"], savedResults: ["daily": .complete],
            totalCreditedDays: 1, lastScore: 1, storyFamiliarity: 2, lastSeenDate: day(0),
            preIntroWorkouts: [PreIntroWorkout(id: "p", dayKey: keys[4])],
            workoutDayKeys: ["a": keys[2]], savedPicks: ["daily": ["n": 1]], workoutResults: ["a": .complete],
            metAt: day(0), metCycleNumber: 1, seenCycleNumber: 2, seenDayKey: keys[5], notTodayDayKey: keys[6]
        )
        state.workoutStartDates = ["a": day(2)]
        state.ignoredThrough = day(-30)
        state.playthroughStartedAt = day(-40)
        // A new field must be filled in above, or its day keys would go unchecked.
        assertFilled(state, path: "state")

        let moved = advance(state, day(2))

        try assertMoved(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)),
                        JSONSerialization.jsonObject(with: JSONEncoder().encode(moved)), path: "state")
    }

    private func assertFilled(_ value: Any, path: String) {
        let mirror = Mirror(reflecting: value)
        switch mirror.displayStyle {
        case .optional:
            guard let wrapped = mirror.children.first?.value else { return XCTFail("\(path) is nil") }
            assertFilled(wrapped, path: path)
        case .collection, .set, .dictionary:
            XCTAssertFalse(mirror.children.isEmpty, "\(path) is empty")
            for child in mirror.children { assertFilled(child.value, path: path) }
        case .struct where !(value is Date):
            for child in mirror.children { assertFilled(child.value, path: "\(path).\(child.label ?? "_")") }
        default:
            break
        }
    }

    private func assertMoved(_ before: Any, _ after: Any, path: String) {
        if let before = before as? [String: Any] {
            guard let after = after as? [String: Any] else { return XCTFail(path) }
            XCTAssertEqual(Set(before.keys), Set(after.keys), path)
            for (name, value) in before { assertMoved(value, after[name] ?? NSNull(), path: "\(path).\(name)") }
        } else if let before = before as? [Any] {
            guard let after = after as? [Any], after.count == before.count else { return XCTFail(path) }
            for (left, right) in zip(before, after) { assertMoved(left, right, path: path) }
        } else if let text = before as? String, text.range(of: #"^\d{4}-\d\d-\d\d$"#, options: .regularExpression) != nil {
            let parts = text.split(separator: "-").compactMap { Int($0) }
            let noon = Fx.date(parts[0], parts[1], parts[2])
            XCTAssertEqual(after as? String, key(Fx.calendar().date(byAdding: .day, value: -1, to: noon)!), path)
        }
    }
}
