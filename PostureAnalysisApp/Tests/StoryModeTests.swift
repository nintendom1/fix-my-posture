import Narrative
import StoryProgress
import SwiftData
import XCTest
@testable import PostureAnalysisApp

@MainActor
private final class MovingClock {
    var date = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(days: Int) { date = date.addingTimeInterval(TimeInterval(days * 86_400)) }
}

@MainActor
private final class MemoryHistory: WorkoutHistoryRepository {
    var records: [WorkoutRecord] = []
    func list() throws -> [WorkoutRecord] { records }
    func save(_ record: WorkoutRecord) throws { records.append(record) }
    func updateWeights(for record: WorkoutRecord) throws {}
    func delete(id: UUID) throws { records.removeAll { $0.id == id } }
}

@MainActor
private final class FakeLauncher: StoryWorkoutLaunching {
    var launched: [StoryWorkoutOption] = []
    var problem: String?
    var todaySessionEntry: StoryWorkoutEntry? { nil }
    var routineEntries: [StoryWorkoutEntry] { [] }
    var exerciseEntries: [StoryWorkoutEntry] { [] }
    func launch(_ option: StoryWorkoutOption) -> String? {
        launched.append(option)
        return problem
    }
}

@MainActor
private final class SinkSpy: StoryWorkoutSink {
    var saved: [StoryWorkoutFacts] = []
    func workoutSaved(_ facts: StoryWorkoutFacts) { saved.append(facts) }
}

private final class UnreadableStore: StoryStore, @unchecked Sendable {
    private(set) var saves = 0
    func load() throws -> StoryLoadResult { throw CocoaError(.fileReadUnknown) }
    func save(_ state: StoryState) throws { saves += 1 }
}

/// The saved story, its events, Home's values and the host's flow, all against a moving test clock.
@MainActor
final class StoryModeTests: XCTestCase {
    private let clock = MovingClock()
    private let history = MemoryHistory()
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func temporaryFile() -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return folder.appendingPathComponent("story.json")
    }

    private func makeKeeper(store: (any StoryStore)? = nil, state: StoryState = StoryState()) -> StoryProgressKeeper {
        let keeper = StoryProgressKeeper(store: store, state: state, now: { [clock] in clock.date }, calendar: calendar)
        keeper.history = { [history] in history.records }
        return keeper
    }

    /// The fixture scene under every id the selection rules use, with node ids unique across the script.
    private func content() throws -> StoryContent {
        let scenes = [("first-run", "n"), ("daily", "d"), ("wipe-first", "f"), ("wipe-again", "g"), ("day-7", "s")]
        var data: [String: Data] = [:]
        for (order, (id, prefix)) in scenes.enumerated() {
            let json = StoryTestFixtures.sceneJSON
                .replacingOccurrences(of: "\"fixture\"", with: "\"\(id)\"")
                .replacingOccurrences(of: "\"order\": 0", with: "\"order\": \(order)")
                .replacingOccurrences(of: "\"n([0-9]{2}j?)\"", with: "\"\(prefix)$1\"", options: .regularExpression)
            data["\(id).json"] = Data(json.utf8)
        }
        let ids = scenes.map { "\"\($0.0)\"" }.joined(separator: ",")
        let story = "{\"order\": [\(ids)], \"grades\": [{\"letter\": \"S\", \"minimumScore\": 7}], \"placeholder\": true}"
        return try XCTUnwrap(StoryContent.make(sceneData: data, storyData: Data(story.utf8)))
    }

    private func makeHost(_ keeper: StoryProgressKeeper, launcher: FakeLauncher? = nil) throws -> StoryHost {
        let host = StoryHost(content: try content(), keeper: keeper)
        host.launcher = launcher
        host.saveSyntheticRecord = { [history] in history.records.append($0) }
        return host
    }

    private func playToTheWorkout(_ host: StoryHost) throws {
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<100 where model.phase != .awaitingWorkout {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
        XCTAssertEqual(model.phase, .awaitingWorkout)
    }

    private func finishScene(_ host: StoryHost) throws {
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<100 where host.model === model && !model.isFinished {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
    }

    /// One whole visit with a stand-in workout.
    private func visit(_ host: StoryHost, _ choice: StoryWorkoutChoice = .complete) throws {
        host.beginVisit()
        try playToTheWorkout(host)
        host.chooseWorkout(choice)
        try finishScene(host)
    }

    /// Sets on the air squat's catalog target, or `reps` when given.
    private func record(startedAt: Date, sets: Int = 1, reps: Int? = nil) -> WorkoutRecord {
        let amount = reps ?? AirSquatExercise.definition().targetReps.lowerBound
        return WorkoutRecord(startedAt: startedAt, endedAt: startedAt.addingTimeInterval(60), planName: nil, entries: [
            WorkoutRecordEntry(exerciseID: .airSquat, name: "Squat", outcome: .completed,
                               sets: Array(repeating: RecordedSet(reps: amount), count: sets))
        ])
    }

    func testAReconciledSetUnderItsTargetEarnsNoDay() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        let short = record(startedAt: clock.date, reps: AirSquatExercise.definition().targetReps.lowerBound - 1)
        history.records = [short]

        keeper.launch()

        XCTAssertEqual(keeper.state.currentCycle?.score, 0)
        XCTAssertEqual(keeper.result(for: short), .rough)
    }

    func testAStoryThatCouldNotBeReadTakesNothingAndSaysSo() throws {
        let store = UnreadableStore()
        let keeper = makeKeeper(store: store)
        let host = try makeHost(keeper)

        host.beginVisit()
        keeper.workoutSaved(StoryWorkoutFacts(record: record(startedAt: clock.date)))
        keeper.launch()

        XCTAssertNil(host.model)
        XCTAssertEqual(host.problem, "The story could not be read.")
        XCTAssertEqual(keeper.state, StoryState())
        XCTAssertEqual(store.saves, 0)
    }

    // MARK: Store

    func testTheStateIsSavedAfterEveryEventAndLoadedAgain() {
        let url = temporaryFile()
        let keeper = makeKeeper(store: FileStoryStore(url: url))
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)

        let reloaded = makeKeeper(store: FileStoryStore(url: url))
        XCTAssertEqual(reloaded.state, keeper.state)
        XCTAssertTrue(reloaded.state.introDone)
    }

    func testACorruptFileFallsBackToThePreviousCopy() throws {
        let url = temporaryFile()
        let keeper = makeKeeper(store: FileStoryStore(url: url))
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        try Data("not json".utf8).write(to: url)

        let reloaded = makeKeeper(store: FileStoryStore(url: url))
        XCTAssertEqual(reloaded.state.activeVisit?.sceneID, "first-run")
    }

    func testTheStoreLivesInItsOwnFolderInsideTheAppStorage() {
        let sandbox = URL(fileURLWithPath: "/tmp-sandbox", isDirectory: true)
        XCTAssertEqual(StoryProgressKeeper.storeURL(in: sandbox).path, "/tmp-sandbox/Story/story.json")
    }

    // MARK: Reset week

    func testResetWeekFromSettingsAsksFirstThenEndsTheWeekForHomeAtOnce() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        history.records = [record(startedAt: clock.date)]
        keeper.launch()
        var changes = 0
        keeper.onChange = { changes += 1 }
        let settings = SettingsViewModel(preferences: InMemoryPreferences(), router: AppRouter(),
                                         endStoryWeek: { keeper.resetWeek() })

        settings.requestWeekReset()
        XCTAssertTrue(settings.isWeekResetConfirmationPresented)
        settings.cancelWeekReset()
        XCTAssertNotNil(keeper.state.currentCycle)

        settings.requestWeekReset()
        settings.confirmWeekReset()

        XCTAssertFalse(settings.isWeekResetConfirmationPresented)
        XCTAssertNil(keeper.state.currentCycle)
        XCTAssertEqual(keeper.ratedWeeks.map(\.score), [1])
        XCTAssertTrue(StoryProgressHomeStateProvider(keeper: keeper).homeState(asOf: clock.date).isBetweenWeeks)
        XCTAssertGreaterThan(changes, 0)

        // A relaunch with the same history must not score the old week's workout again.
        keeper.launch()
        XCTAssertNil(keeper.state.currentCycle)
    }

    // MARK: Next day

    func testNextDayFromSettingsAsksFirstTakesHistoryInAndSaysWhereTheStoryIs() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        // Saved, but the story has not seen it: it must stay on today, not land on the new day.
        history.records = [record(startedAt: clock.date)]
        var changes = 0
        var replans = 0
        keeper.onChange = { changes += 1 }
        keeper.onVoiceInputsChanged = { replans += 1 }
        let settings = SettingsViewModel(preferences: InMemoryPreferences(), router: AppRouter(),
                                         advanceStoryDay: { keeper.advanceDay() })

        settings.requestNextDay()
        XCTAssertTrue(settings.isNextDayConfirmationPresented)
        settings.cancelNextDay()
        XCTAssertNil(settings.storyDayNote)

        settings.requestNextDay()
        settings.confirmNextDay()

        XCTAssertEqual(settings.storyDayNote, "Day 2")
        XCTAssertEqual(keeper.state.currentCycle?.score, 1)
        XCTAssertTrue(keeper.unusedWorkoutsToday().isEmpty)
        let home = StoryProgressHomeStateProvider(keeper: keeper).homeState(asOf: clock.date)
        XCTAssertEqual(home.summary, "Day 2")
        XCTAssertGreaterThan(changes, 0)
        XCTAssertGreaterThan(replans, 0)

        let advanced = keeper.state
        keeper.launch()
        XCTAssertEqual(keeper.state, advanced)

        for _ in 0..<6 {
            settings.requestNextDay()
            settings.confirmNextDay()
        }
        XCTAssertEqual(settings.storyDayNote, "The week ended.")
        settings.requestNextDay()
        settings.confirmNextDay()
        XCTAssertEqual(settings.storyDayNote, "No week is running.")
    }

    // MARK: Reset story

    func testResetStoryFromSettingsAsksFirstThenPlaysFirstRunWithNoCreditForOldWorkouts() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        history.records = [record(startedAt: clock.date)]
        keeper.launch()
        keeper.apply(.visitStarted(sceneID: "daily"))
        XCTAssertNotNil(keeper.state.activeVisit)
        var changes = 0
        keeper.onChange = { changes += 1 }
        clock.advance(days: 1)
        let settings = SettingsViewModel(preferences: InMemoryPreferences(), router: AppRouter(),
                                         restartStory: { keeper.resetStory() })

        XCTAssertTrue(settings.canResetStory)
        settings.requestStoryReset()
        XCTAssertTrue(settings.isStoryResetConfirmationPresented)
        settings.cancelStoryReset()
        XCTAssertFalse(settings.isStoryResetConfirmationPresented)
        XCTAssertNotNil(keeper.state.currentCycle, "cancel changes nothing")

        settings.requestStoryReset()
        settings.confirmStoryReset()

        XCTAssertFalse(settings.isStoryResetConfirmationPresented)
        XCTAssertGreaterThan(changes, 0, "Home is told")
        XCTAssertNil(keeper.state.activeVisit, "the resume point goes")
        XCTAssertEqual(keeper.plan(playedThisVisit: []), [.scene("first-run")])
        let home = StoryProgressHomeStateProvider(keeper: keeper).homeState(asOf: clock.date)
        XCTAssertEqual(home.summary, "Day 1")
        // The workout from before the reset stays in history but earns the new story nothing, even on relaunch.
        keeper.launch()
        XCTAssertTrue(keeper.state.creditedWorkoutIDs.isEmpty)
        XCTAssertTrue(keeper.state.preIntroWorkouts.isEmpty)
        XCTAssertEqual(history.records.count, 1)
    }

    func testResetStoryReplansHerVoiceWhenItHadAStory() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        history.records = [record(startedAt: clock.date)]
        keeper.workoutSaved(StoryWorkoutFacts(record: history.records[0]))
        keeper.apply(.sceneCompleted(id: "first-run"))
        var replans = 0
        keeper.onVoiceInputsChanged = { replans += 1 }
        keeper.resetStory()
        XCTAssertGreaterThan(replans, 0)
    }

    func testHighlightsAfterResetStoryLeaveOutTheSameDaysEarlierWorkouts() throws {
        let keeper = makeKeeper()
        func begin() {
            keeper.apply(.visitStarted(sceneID: "first-run"))
            keeper.apply(.visitWorkoutReached)
        }
        func save(_ record: WorkoutRecord) {
            history.records.append(record)
            keeper.workoutSaved(StoryWorkoutFacts(record: record))
        }
        let target = AirSquatExercise.definition().targetReps.lowerBound
        begin()
        save(record(startedAt: clock.date))
        var press = record(startedAt: clock.date)
        press.entries[0].exerciseID = .shoulderPress
        save(press)

        // Reset four hours later, then train again the same day.
        clock.date = clock.date.addingTimeInterval(4 * 3600)
        keeper.resetStory()
        begin()
        clock.date = clock.date.addingTimeInterval(3600)
        save(record(startedAt: clock.date, reps: target + 5))

        let highlights = try XCTUnwrap(keeper.rating(cycleNumber: 1)).highlights
        XCTAssertEqual(highlights.map(\.exerciseID), [ExerciseID.airSquat.rawValue], "the press was before the reset")
        XCTAssertEqual(highlights.map(\.kind), [.record], "the morning's sets are still what it beats")
    }

    func testAWeeksHighlightsAfterNextDayAreItsOwnWorkouts() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        func save(_ record: WorkoutRecord) {
            history.records.append(record)
            keeper.workoutSaved(StoryWorkoutFacts(record: record))
        }
        for _ in 0..<7 {
            save(record(startedAt: clock.date))
            clock.advance(days: 1)
        }
        keeper.tick()

        // The second week runs on one real day, so its days end up on the first week's real dates.
        var own = record(startedAt: clock.date)
        own.entries[0].exerciseID = .shoulderPress
        save(own)
        XCTAssertEqual(keeper.state.currentCycle?.number, 2)
        for _ in 0..<7 { _ = keeper.advanceDay() }

        XCTAssertNil(keeper.state.currentCycle)
        XCTAssertEqual(keeper.state.archivedCycles.map { $0.highlights.map(\.exerciseID) },
                       [[ExerciseID.airSquat.rawValue], [ExerciseID.shoulderPress.rawValue]])
    }

    func testNextDayWithTheClockBehindSaysTheWeekHasNotEnded() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        history.records = [record(startedAt: clock.date)]
        keeper.launch()
        clock.advance(days: 6)
        keeper.tick()
        clock.date.addTimeInterval(-60)

        XCTAssertEqual(keeper.advanceDay(), "The week ends when the clock catches up.")
        XCTAssertNotNil(keeper.state.currentCycle)
    }

    // MARK: Events

    func testADirectWorkoutSavedByTheCoachReachesTheStoryWithItsItems() throws {
        var exercise = ShoulderPressExercise.definition()
        exercise.tracking = .selfReported
        exercise.doseUnit = .reps
        exercise.startsByHolding = false
        exercise.sets = 1
        exercise.targetReps = 1...1
        exercise.autoCompleteReps = 1
        exercise.targetRangeAnnouncementReps = nil
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), exercises: [exercise],
                                               initialExercise: exercise.id)
        harness.model.send(.start)
        harness.model.send(.nextSet)
        let spy = SinkSpy()

        let saved = WorkoutCoachHistory.save(
            session: harness.model.session, startedAt: clock.date, endedAt: clock.date,
            workoutID: harness.model.workoutID, savesHistory: true, history: history,
            preferences: InMemoryPreferences(), reminders: nil, story: spy, notifying: harness.model)

        XCTAssertNotNil(saved)
        XCTAssertEqual(spy.saved.map(\.record.id), [harness.model.workoutID])
        XCTAssertEqual(spy.saved.first?.items.count, 1)
    }

    func testANothingDoneWorkoutAndACalibrationSampleTellTheStoryNothing() {
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences())
        let spy = SinkSpy()
        _ = WorkoutCoachHistory.save(
            session: harness.model.session, startedAt: clock.date, endedAt: clock.date,
            workoutID: harness.model.workoutID, savesHistory: true, history: history,
            preferences: InMemoryPreferences(), reminders: nil, story: spy, notifying: harness.model)
        XCTAssertTrue(spy.saved.isEmpty)
    }

    func testDirectTrainingCreditsADayOnce() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        let first = record(startedAt: clock.date)
        keeper.workoutSaved(StoryWorkoutFacts(record: first))
        keeper.workoutSaved(StoryWorkoutFacts(record: first))
        keeper.workoutSaved(StoryWorkoutFacts(record: record(startedAt: clock.date)))

        XCTAssertEqual(keeper.state.currentCycle?.score, 1)
        XCTAssertEqual(keeper.state.currentCycle?.finishedSets, 2)
    }

    func testLaunchCreditsHistoryTheStoryMissed() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        history.records = [record(startedAt: clock.date)]

        keeper.launch()

        XCTAssertEqual(keeper.state.currentCycle?.score, 1)
    }

    func testALiveWorkoutIsJudgedFromItsItemsAndHistoryFromItsRecord() {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        // Two planned sets, neither reached: rough, and nothing finished, whatever the history record says.
        var item = FinishedWorkoutItem(planItemID: nil, exerciseID: .airSquat, reducedRange: false, unit: .reps,
                                       tracking: .camera, setAmounts: [3], target: 8, result: .endedWorkout,
                                       trackingLost: false)
        item.plannedSets = 2
        let live = record(startedAt: clock.date)

        keeper.workoutSaved(StoryWorkoutFacts(record: live, items: [item]))

        XCTAssertEqual(keeper.state.workoutResults[live.id.uuidString], .rough)
        XCTAssertEqual(keeper.state.currentCycle?.finishedSets, 0)
        XCTAssertEqual(keeper.result(for: record(startedAt: clock.date)), .complete)
    }

    func testARatedWeekKeepsAHighlightFromItsLastDay() throws {
        let keeper = makeKeeper()
        keeper.apply(.visitStarted(sceneID: "first-run"))
        keeper.apply(.visitWorkoutReached)
        clock.advance(days: 6)
        let last = record(startedAt: clock.date)
        history.records = [last]
        keeper.workoutSaved(StoryWorkoutFacts(record: last))
        clock.advance(days: 2)
        keeper.tick()

        XCTAssertEqual(keeper.state.archivedCycles.first?.highlights.map(\.exerciseID), [ExerciseID.airSquat.rawValue])
    }

    // MARK: Home

    func testHomeValuesFollowTheStory() throws {
        let keeper = makeKeeper()
        let provider = StoryProgressHomeStateProvider(keeper: keeper)
        var home: StoryHomeState { provider.homeState(asOf: clock.date) }

        XCTAssertEqual(home, StoryHomeState.placeholder, "before the story")

        let host = try makeHost(keeper)
        try visit(host)
        XCTAssertEqual(home.day, 1)
        XCTAssertEqual(home.filledDays, 1)
        XCTAssertTrue(home.isTodayDone)
        XCTAssertFalse(home.isCompanionPresent, "away on day 1")

        clock.advance(days: 1)
        XCTAssertEqual(home.day, 2)
        XCTAssertEqual(home.today, 2)
        XCTAssertFalse(home.isTodayDone, "the checkmark clears at midnight")
        XCTAssertTrue(home.isCompanionPresent)

        clock.advance(days: 7)
        XCTAssertTrue(home.isBetweenWeeks)
        XCTAssertNil(home.today)
        XCTAssertEqual(home.filledDays, 1, "the finished week's dots")
        XCTAssertFalse(home.isCompanionPresent)
    }

    func testHomeIsToldWhenTheStoryChanges() {
        let keeper = makeKeeper()
        var changes = 0
        keeper.onChange = { changes += 1 }
        keeper.apply(.visitStarted(sceneID: "first-run"))
        XCTAssertEqual(changes, 1)
    }

    func testTheCheckmarkIsDrawnAndSpoken() throws {
        for done in [false, true] {
            var state = TrainHomeFixtures.designWithToday
            state.story = StoryHomeState(cycle: 1, day: 2, filledDays: 1, isTodayDone: done)
            let result = try SnapshotHost.render(TrainHomeFixtures.tabView(state), frameId: "home-done-\(done)",
                                                 testCase: self)
            try writeSnapshot(result.drawn, name: "home-done-\(done)")
            XCTAssertEqual(result.snapshotMeasuredAnchors["train.hero.continue.done"] != nil, done)
            XCTAssertEqual(HomeAccessibility.controlLabels(for: state).contains("Continue Story, done for today"), done)
        }
    }

    func testTheChooserRatingAndBetweenWeeksStatesRender() throws {
        var between = TrainHomeFixtures.designWithToday
        between.story = StoryHomeState(cycle: 1, day: 7, completedDays: [true, true, false, true], today: nil,
                                       isCompanionPresent: false, isTodayDone: false, isBetweenWeeks: true)
        let home = try SnapshotHost.render(TrainHomeFixtures.tabView(between), frameId: "home-between", testCase: self)
        XCTAssertNotNil(home.snapshotMeasuredAnchors["train.betweenWeeks"])
        try writeSnapshot(home.drawn, name: "home-between-weeks")

        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        try visit(host)
        clock.advance(days: 8)
        host.beginVisit()
        let request = try XCTUnwrap(host.rating)
        let rating = try SnapshotHost.render(
            StoryRatingView(rating: request.rating, highlights: request.rating.highlights, onContinue: {}),
            frameId: "story-rating", testCase: self, motionPolicy: .reduced)
        XCTAssertNotNil(rating.snapshotMeasuredAnchors["rating.days"])
        XCTAssertNotNil(rating.snapshotMeasuredAnchors["rating.row.0"], "the week's highlight")
        try writeSnapshot(rating.drawn, name: "story-rating")

        // As the app does it: the overlay opens on an idle host and starts the visit itself.
        host.endVisit()
        let opened = Date()
        let overlay = try SnapshotHost.render(
            ContinueStoryOverlay(openedAt: .distantPast, host: host, onClose: {}), frameId: "story-rating-overlay",
            testCase: self, motionPolicy: .reduced,
            // A picture for a person shows the week once it is all revealed.
            until: { !keeper.state.ratedCycleNumbers.isEmpty
                && (!SnapshotHost.wantsPictures || Date().timeIntervalSince(opened) > 3) },
            patience: 6)
        XCTAssertEqual(host.rating?.rating.cycleNumber, 1, "the rating is what the visit opened on")
        XCTAssertEqual(keeper.state.ratedCycleNumbers, [1], "and it counted as shown once on screen")
        try writeSnapshot(overlay.drawn, name: "story-rating-overlay")
    }

    private func writeSnapshot(_ image: UIImage?, name: String) throws {
        guard SnapshotHost.wantsPictures, let image else { return }
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("build/agents/p14b/snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try XCTUnwrap(image.pngData()).write(to: folder.appendingPathComponent("\(name).png"))
    }

    // MARK: Workout step

    func testARealWorkoutFinishesTheVisitAndSurvivesAForceQuitOnItsResults() throws {
        let url = temporaryFile()
        let keeper = makeKeeper(store: FileStoryStore(url: url))
        let launcher = FakeLauncher()
        let host = try makeHost(keeper, launcher: launcher)
        host.beginVisit()
        try playToTheWorkout(host)

        host.launch(.quickStart(.airSquat))
        XCTAssertEqual(launcher.launched, [.quickStart(.airSquat)])
        keeper.workoutSaved(StoryWorkoutFacts(record: record(startedAt: clock.date)))

        XCTAssertEqual(host.model?.phase, .awaitingWorkout, "the results are still on screen")
        XCTAssertEqual(keeper.state.activeVisit?.result, .complete)

        let relaunched = try makeHost(makeKeeper(store: FileStoryStore(url: url)))
        relaunched.beginVisit()
        XCTAssertEqual(relaunched.model?.line?.text, "“Good one.”")

        host.workoutFlowDidClose()
        XCTAssertEqual(host.model?.line?.text, "“Good one.”")
    }

    func testClosingAWorkoutWithNothingSavedStaysOnTheChooser() throws {
        let host = try makeHost(makeKeeper(), launcher: FakeLauncher())
        host.beginVisit()
        try playToTheWorkout(host)

        host.launch(.quickStart(.airSquat))
        host.workoutFlowDidClose()

        XCTAssertEqual(host.model?.phase, .awaitingWorkout)
        XCTAssertNil(host.state.activeVisit?.result)
    }

    func testAWorkoutThatCannotStartSaysWhy() throws {
        let launcher = FakeLauncher()
        launcher.problem = "Not ready."
        let host = try makeHost(makeKeeper(), launcher: launcher)
        host.beginVisit()
        try playToTheWorkout(host)

        host.launch(.todaySession)

        XCTAssertEqual(host.launchProblem, "Not ready.")
        XCTAssertFalse(host.isRunningWorkout)
    }

    func testDirectTrainingDuringAVisitIsOfferedAsTodaysWorkout() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        host.beginVisit()
        try playToTheWorkout(host)
        let done = record(startedAt: clock.date)
        history.records = [done]
        keeper.workoutSaved(StoryWorkoutFacts(record: done))
        XCTAssertNil(keeper.state.activeVisit?.result, "direct training does not finish the visit by itself")
        XCTAssertEqual(host.unusedWorkouts.map(\.id), [done.id])

        host.useTodaysWorkout(done)

        XCTAssertEqual(host.model?.line?.text, "“Good one.”")
        XCTAssertTrue(host.unusedWorkouts.isEmpty)
    }

    func testAWeekEndingUnderTheChooserPlaysTheRoughClosing() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        host.beginVisit()
        try playToTheWorkout(host)

        clock.advance(days: 8)
        keeper.tick()
        host.refreshVisit()

        XCTAssertEqual(host.model?.line?.text, "“Rough one.”")
    }

    // MARK: Weeks and ratings

    func testAFinishedWeekIsRatedOnceBeforeTheWipeScene() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        try visit(host)
        host.endVisit()
        clock.advance(days: 8)

        host.beginVisit()
        XCTAssertEqual(host.rating?.rating.cycleNumber, 1)
        XCTAssertEqual(host.rating?.rating.score, 1)
        XCTAssertNil(host.model)
        host.ratingAppeared()

        // A force-quit on the rating screen: it is not shown again.
        let relaunched = try makeHost(makeKeeper(state: keeper.state))
        relaunched.beginVisit()
        XCTAssertNil(relaunched.rating)
        XCTAssertEqual(relaunched.currentSceneID, "wipe-first")

        host.continueAfterRating()
        XCTAssertNil(host.rating)
        XCTAssertEqual(host.currentSceneID, "wipe-first")
    }

    func testAWeekWithNoFinishedSetIsNotRated() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        try visit(host, .notToday)
        host.endVisit()
        clock.advance(days: 8)

        host.beginVisit()

        XCTAssertNil(host.rating)
        XCTAssertEqual(host.currentSceneID, "wipe-first")
    }

    func testSevenDaysUnlockDaySevenThenTheRating() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        for day in 1...7 {
            if day > 1 { clock.advance(days: 1) }
            host.beginVisit()
            try playToTheWorkout(host)
            host.chooseWorkout(.complete)
            try finishScene(host)
        }

        XCTAssertTrue(keeper.state.daySevenUnlocked)
        XCTAssertEqual(host.currentSceneID, "day-7")
        try playToTheWorkout(host)
        host.chooseWorkout(.notToday)
        try finishScene(host)
        XCTAssertEqual(host.rating?.rating.score, 7)
        host.ratingAppeared()
        host.continueAfterRating()
        XCTAssertTrue(host.isVisitOver)
    }

    func testReplaysChangeNothing() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        try visit(host, .rough)
        host.endVisit()
        clock.advance(days: 8)
        keeper.tick()
        let before = keeper.state

        host.beginReplay(scene: "first-run")
        let model = try XCTUnwrap(host.model)
        model.revealsInstantly = true
        for _ in 0..<100 where !model.isFinished {
            if case .waiting = model.phase { model.waitFinished() } else { model.advance() }
        }
        XCTAssertTrue(model.history.map(\.text).contains("“Rough one.”"), "both halves, with the saved result")
        XCTAssertTrue(host.isVisitOver)

        host.beginRatingReplay(cycleNumber: 1)
        host.ratingAppeared()
        host.continueAfterRating()

        XCTAssertEqual(keeper.state, before)
    }

    // MARK: Progress

    func testProgressListsPastWeeksAndSeenScenes() throws {
        let keeper = makeKeeper()
        let host = try makeHost(keeper)
        try visit(host)
        clock.advance(days: 8)
        keeper.tick()

        let archive = StoryProgressArchive(keeper: keeper, content: try content()).storyArchive()

        XCTAssertEqual(archive.weeks.map(\.id), [1])
        XCTAssertEqual(archive.weeks.first?.detail.hasPrefix("1 of 7 days"), true)
        XCTAssertEqual(archive.scenes.map(\.id), ["first-run"])
    }

    func testProgressRowsOpenReplays() {
        let router = AppRouter()
        let viewModel = ProgressViewModel(workoutHistory: nil, assessments: nil, router: router)
        viewModel.send(.replayRating(3))
        XCTAssertEqual(router.storyRequest, .rating(3))
        router.closeStory()
        viewModel.send(.replayScene("daily"))
        XCTAssertEqual(router.storyRequest, .replay("daily"))
    }
}
