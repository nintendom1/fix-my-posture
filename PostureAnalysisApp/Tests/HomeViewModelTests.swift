import AdaptiveTraining
import Foundation
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class HomeViewModelTests: XCTestCase {
    private let catalog = MemoryExerciseCatalog(exercises: [
        ShoulderPressExercise.definition(),
        AirSquatExercise.definition(),
        DumbbellRowExercise.definition(),
        PushUpExercise.definition(),
        WallPushUpExercise.definition()
    ])

    // MARK: story state

    func testStubProviderReportsCycleOneDayOneWithNoDotsFilled() {
        let state = StubStoryHomeStateProvider().homeState(asOf: FixedClock.date)

        XCTAssertEqual(state.cycle, 1)
        XCTAssertEqual(state.day, 1)
        XCTAssertEqual(state.filledDays, 0)
        XCTAssertEqual(state.summary, "Cycle 1 · Day 1")
        XCTAssertEqual(state, .placeholder)
    }

    func testStoryStateClampsItsDayAndDots() {
        let state = StoryHomeState(cycle: 0, day: 12, filledDays: 99)

        XCTAssertEqual(state.cycle, 1)
        XCTAssertEqual(state.day, 7)
        XCTAssertEqual(state.filledDays, 7)
        XCTAssertEqual(StoryHomeState(cycle: 2, day: -3, filledDays: -1), StoryHomeState(cycle: 2, day: 1, filledDays: 0))
    }

    func testViewModelDefaultsToTheStubAndTakesAnotherProvider() {
        XCTAssertEqual(makeViewModel().state.story, .placeholder)

        let provider = FixedStoryProvider(StoryHomeState(cycle: 2, day: 4, filledDays: 3))
        let viewModel = makeViewModel(storyHome: provider)
        XCTAssertEqual(viewModel.state.story, StoryHomeState(cycle: 2, day: 4, filledDays: 3))

        provider.value = StoryHomeState(cycle: 2, day: 5, filledDays: 4)
        viewModel.send(.appeared)
        XCTAssertEqual(viewModel.state.story.day, 5)
    }

    func testHomeKeepsTheInternalTrainCaseAndOnlyRenamesTheTitle() {
        XCTAssertEqual(AppTab.train.rawValue, "train")
        XCTAssertEqual(AppTab.train.title, "Home")
        XCTAssertEqual(AppTab.allCases.map(\.title), ["Home", "Routines", "Progress", "Posture"])
        XCTAssertEqual(AppRoute.train.owningTab, .train)
    }

    // MARK: every existing state survives

    func testReadyCompletedAndNeedsCalibrationStillMapToTheTodayHero() {
        let provider = FakeHomeSessionProvider(status: .needsCalibration)
        let viewModel = makeViewModel(provider: provider)
        XCTAssertEqual(viewModel.state.todayHero?.kind, .needsCalibration)

        provider.todayStatus = .completedToday(family: .push, next: nil)
        viewModel.send(.appeared)
        XCTAssertEqual(viewModel.state.todayHero?.kind, .completed)

        provider.todayStatus = .ready(session())
        viewModel.send(.appeared)
        XCTAssertEqual(viewModel.state.todayHero?.kind, .ready)
        XCTAssertEqual(viewModel.state.todayHero?.actionTitle, "Start")
    }

    func testRoutinePickerAndPersonaIntroStillWork() throws {
        let first = try routine(name: "First", ids: [.shoulderPress])
        let second = try routine(name: "Second", ids: [.airSquat])
        let preferences = InMemoryPreferences()
        preferences.workoutReminderSettings = WorkoutReminderSettings(enabled: true, style: .character)
        let viewModel = makeViewModel(
            routines: MemoryRoutineRepository(entries: [
                SavedExerciseSetRecord(set: first, createdAt: Date(timeIntervalSince1970: 10), updatedAt: Date(timeIntervalSince1970: 20)),
                SavedExerciseSetRecord(set: second, createdAt: Date(timeIntervalSince1970: 20), updatedAt: Date(timeIntervalSince1970: 10))
            ]),
            preferences: preferences
        )

        XCTAssertTrue(viewModel.state.showsPersonaIntro)
        viewModel.send(.pickAnother)
        XCTAssertTrue(viewModel.state.isRoutinePickerPresented)
        viewModel.send(.selectRoutine(second.id))
        XCTAssertEqual(viewModel.state.heroRoutine?.id, second.id)
        viewModel.send(.dismissPersonaIntro)
        XCTAssertFalse(viewModel.state.showsPersonaIntro)
    }

    // MARK: Continue Story and Direct Training

    func testContinueStoryOpensTheOverlayAndClosingReturnsHome() {
        let router = AppRouter()
        let viewModel = makeViewModel(router: router)

        viewModel.send(.continueStory)

        XCTAssertTrue(router.isStoryOpen)
        XCTAssertNotNil(router.storyOpenedAt)
        XCTAssertEqual(router.selectedTab, .train)
        XCTAssertTrue(router.path(for: .train).isEmpty)
        XCTAssertNil(router.presentedFullScreenRoute)
        XCTAssertEqual(router.currentMusicArea, .story)

        router.closeStory()

        XCTAssertFalse(router.isStoryOpen)
        XCTAssertNil(router.storyOpenedAt)
        XCTAssertEqual(router.currentMusicArea, .home)
    }

    func testContinueStoryDoesNotOpenOverAFullScreenRouteOrTwice() {
        let router = AppRouter()
        router.open(.settings)
        router.openStory()
        XCTAssertFalse(router.isStoryOpen)

        router.dismissFullScreen()
        let first = Date(timeIntervalSince1970: 100)
        router.openStory(at: first)
        router.openStory(at: Date(timeIntervalSince1970: 200))
        XCTAssertEqual(router.storyOpenedAt, first)
    }

    func testOpeningARouteOrPresentingFullScreenClosesTheOverlay() {
        let router = AppRouter()
        router.openStory()
        router.open(.library)
        XCTAssertFalse(router.isStoryOpen)

        router.openStory()
        router.present(.settings)
        XCTAssertFalse(router.isStoryOpen)

        router.dismissFullScreen()
        router.openStory()
        router.showTrainRoot()
        XCTAssertFalse(router.isStoryOpen)
    }

    func testQuickStartRoutineAndTodaySessionNeverNeedAScene() throws {
        let saved = try routine(name: "Upper Body", ids: [.shoulderPress])
        let routines = MemoryRoutineRepository(entries: [SavedExerciseSetRecord(set: saved, updatedAt: FixedClock.date)])

        // Quick Start tile.
        var router = AppRouter()
        var viewModel = makeViewModel(routines: routines, router: router)
        viewModel.send(.startExercise(.airSquat))
        XCTAssertEqual(router.presentedFullScreenRoute, .workout(exerciseID: .airSquat, routineID: nil))
        XCTAssertFalse(router.isStoryOpen)
        XCTAssertNil(router.storyOpenedAt)

        // The routine, "Or start <routine>".
        router = AppRouter()
        viewModel = makeViewModel(routines: routines, router: router)
        viewModel.send(.startRoutine)
        XCTAssertEqual(router.presentedFullScreenRoute, .workout(exerciseID: nil, routineID: saved.id))
        XCTAssertFalse(router.isStoryOpen)

        // Today's Session.
        router = AppRouter()
        let provider = FakeHomeSessionProvider(status: .ready(session()), launch: makeLaunch())
        viewModel = makeViewModel(routines: routines, provider: provider, router: router)
        viewModel.send(.startTodaySession)
        XCTAssertEqual(router.presentedFullScreenRoute, .todaySession)
        XCTAssertFalse(router.isStoryOpen)
        XCTAssertEqual(router.currentMusicArea, .workout)
    }

    func testStartingTrainingWhileTheOverlayIsOpenClosesTheOverlay() {
        let router = AppRouter()
        let viewModel = makeViewModel(router: router)
        viewModel.send(.continueStory)

        viewModel.send(.startExercise(.airSquat))

        XCTAssertFalse(router.isStoryOpen)
        XCTAssertEqual(router.presentedFullScreenRoute, .workout(exerciseID: .airSquat, routineID: nil))
    }

    // MARK: accessibility labels

    func testEveryLegacyControlLabelSurvivesInEachState() throws {
        let states: [(String, TrainHomeState)] = [
            ("routine hero", TrainHomeFixtures.design),
            ("today ready with routine", TrainHomeFixtures.designWithToday),
            ("completed with routine", withToday(.completed, action: nil)),
            ("needs calibration with routine", withToday(.needsCalibration, action: .findStartingPoint)),
            ("persona intro", { var state = TrainHomeFixtures.design; state.showsPersonaIntro = true; return state }()),
            ("empty", emptyState())
        ]
        for (name, state) in states {
            let legacy = HomeAccessibility.legacyControlLabels(for: state)
            let now = HomeAccessibility.controlLabels(for: state)
            XCTAssertTrue(Set(legacy).isSubset(of: Set(now)), "\(name): lost \(Set(legacy).subtracting(now))")
            XCTAssertTrue(now.contains(HomeAccessibility.continueStory), "\(name): no Continue Story")
        }
    }

    func testControlLabelsForTheDesignState() {
        let tiles = TrainHomeFixtures.design.exercises.map { "\($0.name), \($0.target)" }
        XCTAssertEqual(tiles.count, 4)
        XCTAssertEqual(
            HomeAccessibility.controlLabels(for: TrainHomeFixtures.design),
            ["Settings", "Continue Story", "Start Routine", "Pick another", "All Exercises"]
                + tiles
                + ["Last workout · Wed, Upper Body · 26 min · 74 reps"]
        )
        XCTAssertEqual(HomeAccessibility.legacyControlLabels(for: TrainHomeFixtures.design).count,
                       HomeAccessibility.controlLabels(for: TrainHomeFixtures.design).count - 1)
    }

    func testCycleRecordLabelReadsTheCycleDayAndDots() {
        XCTAssertEqual(
            HomeAccessibility.cycleRecord(StoryHomeState(cycle: 2, day: 4, filledDays: 3)),
            "Cycle record. Cycle 2 · Day 4. 3 of 7 days complete."
        )
    }

    // MARK: helpers

    private func withToday(_ kind: TrainTodayHeroKind, action: TrainTodayHeroAction?) -> TrainHomeState {
        var state = TrainHomeFixtures.design
        state.todayHero = TrainTodayHeroPresentation(
            kind: kind, eyebrow: "ADAPTIVE TRAINING", title: "Title", subtitle: "Subtitle",
            action: action, actionTitle: action == nil ? nil : "Find your starting point"
        )
        return state
    }

    private func emptyState() -> TrainHomeState {
        TrainHomeState(
            dateLabel: "Tuesday, Dec 15", heroRoutine: nil, routineChoices: [], isRoutinePickerPresented: false,
            exercises: TrainHomeFixtures.design.exercises, lastWorkout: nil
        )
    }

    private func makeViewModel(
        routines: MemoryRoutineRepository? = nil,
        provider: (any TodaySessionHeroProviding)? = nil,
        storyHome: (any StoryHomeStateProviding)? = nil,
        preferences: InMemoryPreferences = InMemoryPreferences(),
        router: AppRouter? = nil
    ) -> TrainHomeViewModel {
        TrainHomeViewModel(
            routines: routines ?? MemoryRoutineRepository(entries: []),
            workoutHistory: HomeMemoryHistory(),
            exerciseCatalog: catalog,
            preferences: preferences,
            router: router ?? AppRouter(),
            todaySession: provider,
            storyHome: storyHome,
            now: { FixedClock.date }
        )
    }

    private func routine(name: String, ids: [ExerciseID]) throws -> SavedExerciseSet {
        let items = try ids.map { id -> SavedExerciseSetItem in
            let exercise = try XCTUnwrap(catalog.exercise(id))
            return SavedExerciseSetItem(
                exerciseID: id,
                setCount: 2,
                targetRepMinimum: exercise.targetReps.lowerBound,
                targetRepMaximum: exercise.targetReps.upperBound
            )
        }
        return SavedExerciseSet(name: name, items: items)
    }

    private func session() -> TodaySession {
        TodaySession(
            family: .push,
            main: RungDose(variant: VariantID(rawValue: "push.wall_push_up"), dose: .reps(4)),
            harderSample: nil,
            offersBonus: false,
            isTiny: true,
            confidence: .low,
            estimatedSeconds: 30,
            rationale: "",
            basedOnTransitionID: nil
        )
    }

    private func makeLaunch() -> TodaySessionLaunch {
        let itemID = UUID()
        let target = RungDose(variant: VariantID(rawValue: "push.wall_push_up"), dose: .reps(4))
        let prescription = Prescription(
            id: UUID(),
            issuedAt: FixedClock.date,
            kind: .todaySession,
            policyVersion: .v1,
            catalogVersion: "ladders-1",
            items: [PrescriptionItem(id: itemID, family: .push, target: target)],
            rationale: ""
        )
        let plan = WorkoutPlan(name: "Today's Session", items: [
            WorkoutPlanItem(id: itemID, exerciseID: .wallPushUp, sets: 1, targetReps: 4...4)
        ])
        let item = AdaptivePlanItem(
            itemID: itemID, role: .main, family: .push, rungDose: target, exerciseID: .wallPushUp, reducedRange: false
        )
        return TodaySessionLaunch(prescription: prescription, plan: plan, items: [item])
    }
}

@MainActor
private final class FixedStoryProvider: StoryHomeStateProviding {
    var value: StoryHomeState
    init(_ value: StoryHomeState) { self.value = value }
    func homeState(asOf now: Date) -> StoryHomeState { value }
}

@MainActor
private final class FakeHomeSessionProvider: TodaySessionHeroProviding {
    var todayStatus: TodaySessionStatus
    var launch: TodaySessionLaunch?
    var lastStartProblem: String?

    init(status: TodaySessionStatus, launch: TodaySessionLaunch? = nil) {
        todayStatus = status
        self.launch = launch
    }

    func status(asOf now: Date) -> TodaySessionStatus { todayStatus }
    func displayName(of variant: VariantID) -> String { variant.rawValue }
    func start(asOf now: Date) -> TodaySessionLaunch? { launch }
}

@MainActor
private final class HomeMemoryHistory: WorkoutHistoryRepository {
    func list() throws -> [WorkoutRecord] { [] }
    func save(_ record: WorkoutRecord) throws {}
    func updateWeights(for record: WorkoutRecord) throws {}
    func delete(id: UUID) throws {}
}
