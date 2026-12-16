import Narrative
import StoryProgress
import XCTest
@testable import PostureAnalysisApp

@MainActor
private final class Launcher: StoryWorkoutLaunching {
    var todaySessionEntry: StoryWorkoutEntry? { nil }
    var routineEntries: [StoryWorkoutEntry] { [] }
    var exerciseEntries: [StoryWorkoutEntry] { [] }
    func launch(_ option: StoryWorkoutOption) -> String? { nil }
}

/// The extra lines the shipped `daily` and wipe scenes add about the workout just done: which one plays, that it
/// comes back after a resume, and where its numbers come from. All records are made up.
@MainActor
final class StoryExtraLinesTests: XCTestCase {
    private let scenes = ["daily", "wipe-first", "wipe-again"]
    private let prefixes = ["daily": "dy", "wipe-first": "wf", "wipe-again": "wa"]
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    // MARK: Which line plays

    /// Facts keyed by id, everything not named 0, as the app sends them.
    private func facts(_ set: [String: Int]) -> [String: Int] {
        var all = Dictionary(uniqueKeysWithValues: NarrativeFacts.extraFactIDs.map { ($0.rawValue, 0) })
        all.merge(set) { _, new in new }
        return all
    }

    private func model() throws -> StoryPlayerModel {
        let content = try XCTUnwrap(StoryContent.bundled())
        let model = StoryPlayerModel(script: content.script, storyWorkouts: 4, seed: 1)
        model.revealsInstantly = true
        return model
    }

    private func finish(_ model: StoryPlayerModel) {
        for _ in 0..<100 where !model.isFinished && model.phase != .awaitingWorkout {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
    }

    private func played(_ scene: String, result: StoryWorkoutResult = .complete,
                        facts: [String: Int]) throws -> [StoryLine] {
        let model = try model()
        model.start(scene: scene)
        finish(model)
        XCTAssertEqual(model.phase, .awaitingWorkout)
        model.completeWorkout(result, extraFacts: facts)
        finish(model)
        XCTAssertTrue(model.isFinished, "\(scene) did not reach its end")
        return model.history
    }

    private func isExtra(_ line: StoryLine) -> Bool { line.node.contains("-x") }

    /// `expected` is the row's node name without the scene prefix ("x4"), or nil for no extra line.
    private func check(_ set: [String: Int], daily: String?, wipe: String?, result: StoryWorkoutResult = .complete,
                       file: StaticString = #filePath, line: UInt = #line) throws {
        for scene in scenes {
            let lines = try played(scene, result: result, facts: facts(set))
            let expected = (scene == "daily" ? daily : wipe).map { ["\(prefixes[scene]!)-\($0)-line"] } ?? []
            XCTAssertEqual(lines.filter(isExtra).map(\.node), expected, "\(scene) \(set)", file: file, line: line)
            let without = try played(scene, result: result, facts: [:])
            XCTAssertEqual(lines.filter { !isExtra($0) }.map(\.text), without.map(\.text),
                           "\(scene): the owner's lines changed", file: file, line: line)
        }
    }

    func testEachLineShowsOnlyUnderItsCondition() throws {
        try check(["workout_milestone": 10, "milestone_is_story_count": 1], daily: "x1a", wipe: "x1a")
        try check(["workout_milestone": 10], daily: "x1a", wipe: "x1b")
        try check(["streak_milestone": 7, "first_workout_today": 1], daily: "x2", wipe: "x2")
        try check(["streak_milestone": 7], daily: nil, wipe: nil)
        try check(["best_streak": 1, "first_workout_today": 1], daily: "x3", wipe: "x3")
        try check(["best_streak": 1], daily: nil, wipe: nil)
        try check(["pr_weight": 1], daily: "x4", wipe: "x4")
        try check(["pr_reps": 1], daily: "x5", wipe: "x5")
        try check(["perfect_week": 1, "first_workout_today": 1], daily: "x6", wipe: "x6")
        try check(["perfect_week": 1], daily: nil, wipe: nil)
        try check(["first_workout_today": 1], daily: "x7", wipe: nil)
        try check([:], daily: nil, wipe: nil)
    }

    func testAtMostOneLinePlaysInTheTableOrder() throws {
        var all = ["workout_milestone": 10, "milestone_is_story_count": 1, "streak_milestone": 7, "best_streak": 1,
                   "pr_weight": 1, "pr_reps": 1, "perfect_week": 1, "first_workout_today": 1]
        for (dropped, next) in [("workout_milestone", "x1a"), ("streak_milestone", "x2"), ("best_streak", "x3"),
                                ("pr_weight", "x4"), ("pr_reps", "x5"), ("perfect_week", "x6")] {
            try check(all, daily: next, wipe: next)
            all[dropped] = 0
        }
        try check(all, daily: "x7", wipe: nil)
    }

    func testARoughWorkoutGetsNoExtraLine() throws {
        try check(["workout_milestone": 10, "streak_milestone": 7, "best_streak": 1, "pr_weight": 1, "pr_reps": 1,
                   "perfect_week": 1, "first_workout_today": 1], daily: nil, wipe: nil, result: .rough)
    }

    func testTheMilestoneAndStreakWording() throws {
        func text(_ scene: String, _ set: [String: Int]) throws -> String {
            try XCTUnwrap(played(scene, facts: facts(set)).first(where: isExtra)?.text)
        }
        // Only `wipe-first` has a spoken count for "even before here?" to follow.
        XCTAssertTrue(try text("wipe-first", ["workout_milestone": 10]).contains("even before here?"))
        XCTAssertEqual(
            try text("wipe-again", ["workout_milestone": 10]),
            try text("wipe-again", ["workout_milestone": 10, "milestone_is_story_count": 1])
        )
        // Seven planned days are not seven calendar days.
        for scene in scenes {
            let streak = try text(scene, ["streak_milestone": 7, "first_workout_today": 1])
            XCTAssertTrue(streak.contains("7 in a row"), streak)
        }
    }

    func testTheNumbersAreFilledIn() throws {
        let lines = try played("daily", facts: facts(["workout_milestone": 25]))
        XCTAssertEqual(lines.first(where: isExtra)?.text.contains("25"), true)
        XCTAssertFalse(lines.contains { $0.text.contains("{") })
    }

    private let oneEach: [(row: String, facts: [String: Int])] = [
        ("x1a", ["workout_milestone": 10, "milestone_is_story_count": 1]),
        ("x1b", ["workout_milestone": 10]),
        ("x2", ["streak_milestone": 7, "first_workout_today": 1]),
        ("x3", ["best_streak": 1, "first_workout_today": 1]),
        ("x4", ["pr_weight": 1]),
        ("x5", ["pr_reps": 1]),
        ("x6", ["perfect_week": 1, "first_workout_today": 1]),
        ("x7", ["first_workout_today": 1])
    ]

    func testEveryLineSurvivesAResume() throws {
        for scene in scenes {
            for (row, set) in oneEach where !(scene == "daily" && row == "x1b") && !(scene != "daily" && row == "x7") {
                let node = "\(prefixes[scene]!)-\(row)-line"
                // Left on the extra line itself.
                let onTheLine = try model()
                onTheLine.resume(scene: scene, node: node, picks: [:], result: .complete, extraFacts: facts(set))
                XCTAssertEqual(onTheLine.line?.node, node, "\(scene) \(row)")
                finish(onTheLine)
                XCTAssertTrue(onTheLine.isFinished, "\(scene) \(row)")

                // Closed on the workout screen, after the workout was saved.
                let workoutNode = ["daily": "dy-004", "wipe-first": "wf-035", "wipe-again": "wa-024"][scene]
                let atWorkout = try model()
                atWorkout.resume(scene: scene, node: workoutNode, picks: [:], result: .complete,
                                 extraFacts: facts(set))
                finish(atWorkout)
                XCTAssertEqual(atWorkout.history.filter(isExtra).map(\.node), [node], "\(scene) \(row)")
            }
        }
    }

    // MARK: The host

    private let clock = Date(timeIntervalSince1970: 1_800_000_000)
    private var history: [WorkoutRecord] = []

    private func keeper(store: (any StoryStore)? = nil, state: StoryState) -> StoryProgressKeeper {
        let keeper = StoryProgressKeeper(store: store, state: state, now: { [clock] in clock }, calendar: calendar)
        keeper.history = { [unowned self] in history }
        return keeper
    }

    private func host(_ keeper: StoryProgressKeeper) throws -> StoryHost {
        let host = StoryHost(content: try XCTUnwrap(StoryContent.bundled()), keeper: keeper)
        host.launcher = Launcher()
        host.reminderSettings = { WorkoutReminderSettings(weekdays: Set(1...7)) }
        return host
    }

    private func playToTheWorkout(_ host: StoryHost) throws -> StoryPlayerModel {
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        finish(model)
        XCTAssertEqual(model.phase, .awaitingWorkout)
        return model
    }

    /// Records the way the workout screen does: saved to history, then handed to the story.
    private func save(_ record: WorkoutRecord, to keeper: StoryProgressKeeper) {
        history.append(record)
        keeper.workoutSaved(StoryWorkoutFacts(record: record))
    }

    private func made(daysAgo: Int = 0, offset: TimeInterval = 0) -> WorkoutRecord {
        let start = clock.addingTimeInterval(TimeInterval(-daysAgo * 86_400) + offset)
        return WorkoutRecord(startedAt: start, endedAt: start.addingTimeInterval(60), planName: nil, entries: [
            WorkoutRecordEntry(exerciseID: .airSquat, name: "Synthetic squat", outcome: .completed,
                               sets: [RecordedSet(reps: AirSquatExercise.definition().targetReps.lowerBound)])
        ])
    }

    func testTheScenesOwnWorkoutSavesItsFactsAndTheLineComesBackAfterAReload() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let store = FileStoryStore(url: folder.appendingPathComponent("story.json"), clock: { Date() })
        history = (1...9).map { made(daysAgo: $0 * 3) }
        let keeper = keeper(store: store, state: StoryState(introDone: true, storyWorkoutCount: 9))
        let host = try host(keeper)
        host.beginVisit()
        XCTAssertEqual(host.currentSceneID, "daily")
        let model = try playToTheWorkout(host)

        host.launch(.quickStart(.airSquat))
        save(made(), to: keeper)
        host.workoutFlowDidClose()

        XCTAssertEqual(keeper.state.activeVisit?.extraFacts["workout_milestone"], 10)
        XCTAssertEqual(keeper.state.activeVisit?.extraFacts["milestone_is_story_count"], 1,
                       "the story count includes this workout")
        XCTAssertEqual(model.line?.node, "dy-x1a-line")

        let reloaded = StoryProgressKeeper(store: store, now: { [clock] in clock }, calendar: calendar)
        let again = try self.host(reloaded)
        again.beginVisit()
        XCTAssertEqual(again.model?.line?.node, "dy-x1a-line")
        XCTAssertEqual(again.model?.line?.text, model.line?.text)
    }

    func testReusingTodaysWorkoutAddsNoLine() throws {
        let keeper = keeper(state: StoryState(introDone: true))
        let host = try host(keeper)
        let earlier = made(offset: -3600)
        host.beginVisit()
        save(earlier, to: keeper)
        let model = try playToTheWorkout(host)

        host.useTodaysWorkout(earlier)
        finish(model)

        XCTAssertEqual(keeper.state.savedResults["daily"], .complete)
        XCTAssertEqual(model.history.filter(isExtra), [])
    }

    func testARoutinesWorkoutWhileTheChooserWaitsSavesNoFacts() throws {
        let keeper = keeper(state: StoryState(introDone: true))
        let host = try host(keeper)
        host.beginVisit()
        _ = try playToTheWorkout(host)

        save(made(), to: keeper)

        XCTAssertEqual(keeper.state.activeVisit?.extraFacts, [:])
    }

    // MARK: Where the numbers come from

    /// January 2026; the 5th is a Monday.
    private func record(_ day: Int, hour: Int = 12, weight: Double? = nil, reps: Int = 5) -> WorkoutRecord {
        let ended = calendar.date(from: DateComponents(year: 2026, month: 1, day: day, hour: hour))!
        let set = RecordedSet(reps: reps, weight: weight.map { .mass($0, .kilograms) })
        return WorkoutRecord(startedAt: ended.addingTimeInterval(-600), endedAt: ended, planName: nil, entries: [
            WorkoutRecordEntry(exerciseID: .shoulderPress, name: "Press", sets: [set])
        ])
    }

    private func settings(weekdays: Set<Int>? = nil) -> WorkoutReminderSettings {
        WorkoutReminderSettings(enabled: true, recurrence: weekdays == nil ? .daily : .weekly, hour: 18,
                                weekdays: weekdays ?? Set(1...7))
    }

    /// The facts for the last record of `records`.
    private func computed(_ records: [WorkoutRecord], weekdays: Set<Int>? = nil,
                          storyWorkouts: Int = 1) -> [String: Int] {
        StoryExtraFacts.compute(record: records.last!, history: records, settings: settings(weekdays: weekdays),
                                storyWorkouts: storyWorkouts, calendar: calendar)
    }

    func testAQuietWorkoutOnlySaysItWasTheFirstToday() {
        XCTAssertEqual(computed([record(5)]), facts(["first_workout_today": 1]))
        XCTAssertEqual(computed([record(5, hour: 8), record(5)]), facts([:]))
    }

    func testAWorkoutMilestoneCountsAllHistoryAndComparesTheStoryCount() {
        let ten = (1...10).map { record($0) }
        XCTAssertEqual(computed(ten, storyWorkouts: 10)["workout_milestone"], 10)
        XCTAssertEqual(computed(ten, storyWorkouts: 10)["milestone_is_story_count"], 1)
        XCTAssertEqual(computed(ten, storyWorkouts: 4)["milestone_is_story_count"], 0)
        XCTAssertEqual(computed(Array(ten.prefix(9)))["workout_milestone"], 0)
    }

    func testAStreakMilestoneIsSaidOnTheDayItIsReached() {
        let week = (5...11).map { record($0) }
        XCTAssertEqual(computed(week)["streak_milestone"], 7)
        XCTAssertEqual(computed(Array(week.prefix(6)))["streak_milestone"], 0)
        // Seven planned weekdays ending on Friday the 9th; Saturday is not planned, so the streak stays at seven.
        let weekdays: Set<Int> = [2, 3, 4, 5, 6]
        let planned = [1, 2, 5, 6, 7, 8, 9].map { record($0) }
        XCTAssertEqual(computed(planned, weekdays: weekdays)["streak_milestone"], 7)
        XCTAssertEqual(computed(planned + [record(10)], weekdays: weekdays)["streak_milestone"], 0)
    }

    func testABestStreakMustPassARecordOfSevenOrMore() {
        let old = (1...7).map { record($0) }
        let run = (10...17).map { record($0) }
        XCTAssertEqual(computed(old + run)["best_streak"], 1)
        XCTAssertEqual(computed(old + run.dropLast())["best_streak"], 0)
        XCTAssertEqual(computed(old + run + [record(18)])["best_streak"], 0, "Said once, when the record falls")
    }

    func testWeightAndRepRecords() {
        let before = [5, 6, 7].map { record($0, weight: 10) }
        XCTAssertEqual(computed(before + [record(8, weight: 12)])["pr_weight"], 1)
        XCTAssertEqual(computed(before + [record(8, weight: 10)])["pr_weight"], 0)
        XCTAssertEqual(computed(before + [record(8, weight: 10, reps: 8)])["pr_reps"], 1)
        XCTAssertEqual(computed(before + [record(8, weight: 10)])["pr_reps"], 0)
    }

    func testAPerfectWeekMatchesTheAcknowledgmentsRule() throws {
        let mondayWednesdayFriday: Set<Int> = [2, 4, 6]
        let whole = [record(5), record(7), record(9)]
        let missed = [record(5), record(9)]

        XCTAssertEqual(computed(whole, weekdays: mondayWednesdayFriday)["perfect_week"], 1)
        XCTAssertEqual(computed(missed, weekdays: mondayWednesdayFriday)["perfect_week"], 0)
        XCTAssertEqual(computed(Array(whole.prefix(2)), weekdays: mondayWednesdayFriday)["perfect_week"], 0)
        let acknowledged = NotificationScenarioSelector.acknowledgment(
            for: whole[2], records: whole, settings: settings(weekdays: mondayWednesdayFriday), calendar: calendar
        )
        XCTAssertEqual(acknowledged?.scenarioID, "perfect-week")
    }
}
