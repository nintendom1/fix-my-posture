import XCTest
@testable import PostureAnalysisApp

@MainActor
final class RouteParityTests: XCTestCase {
    private var routineID: UUID { Self.uuid(0x31) }

    func testTrainWorkoutAndQuickStartReplaceThePresentedWorkoutRoute() {
        let router = AppRouter()
        var trace = [state(router)]

        router.open(.workout(exerciseID: .airSquat, routineID: nil))
        trace.append(state(router))
        router.dismissFullScreen()
        trace.append(state(router))
        router.open(.workout(exerciseID: .lateralRaise, routineID: nil))
        trace.append(state(router))

        XCTAssertEqual(trace, [
            "tab=train;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=false",
            "tab=train;train=[];routines=[];progress=[];posture=[];cover=workout(air_squat,-);calibrating=false",
            "tab=train;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=false",
            "tab=train;train=[];routines=[];progress=[];posture=[];cover=workout(lateral_raise,-);calibrating=false"
        ])
    }

    func testRoutineWorkoutCompletesBackIntoTrainPath() {
        let router = AppRouter(selectedTab: .routines)
        var trace = [state(router)]

        router.open(.routine(id: routineID))
        trace.append(state(router))
        router.open(.workout(exerciseID: nil, routineID: routineID))
        trace.append(state(router))
        router.dismissFullScreen()
        trace.append(state(router))
        router.open(.workoutComplete)
        trace.append(state(router))

        XCTAssertEqual(trace, [
            "tab=routines;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=false",
            "tab=routines;train=[];routines=[routine(00000000-0000-4000-8000-000000000031)];progress=[];posture=[];cover=none;calibrating=false",
            "tab=train;train=[];routines=[routine(00000000-0000-4000-8000-000000000031)];progress=[];posture=[];cover=workout(-,00000000-0000-4000-8000-000000000031);calibrating=false",
            "tab=train;train=[];routines=[routine(00000000-0000-4000-8000-000000000031)];progress=[];posture=[];cover=none;calibrating=false",
            "tab=train;train=[workoutComplete];routines=[routine(00000000-0000-4000-8000-000000000031)];progress=[];posture=[];cover=none;calibrating=false"
        ])
    }

    func testTodaySessionPresentsOverTrainWithoutChangingOtherPaths() {
        let router = AppRouter(selectedTab: .progress)
        router.setPath([.history], for: .progress)

        router.open(.todaySession)

        XCTAssertEqual(state(router),
                       "tab=train;train=[];routines=[];progress=[history];posture=[];cover=todaySession;calibrating=false")
    }

    func testCalibrationInSettingsKeepsItsPageAndIgnoresReminderTap() {
        let router = AppRouter()
        router.open(.settings)
        router.settingsPath = [.adaptiveTraining, .calibration]
        let beforeTap = state(router)
        let coordinator = WorkoutReminderCoordinator(
            preferences: InMemoryPreferences(), routines: nil, workoutHistory: nil,
            exerciseCatalog: LiveExerciseCatalog(), router: router, scenarioCatalog: nil
        )

        coordinator.handleTap(.exercise(.airSquat))

        XCTAssertEqual([beforeTap, state(router)], [
            "tab=settings;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=true",
            "tab=settings;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=true"
        ])
    }

    func testTodaySessionTapShowsTheTrainRootAndClearsOnlyTheStaleTrainStack() {
        let router = AppRouter(selectedTab: .progress)
        router.setPath([.library, .exercise(id: .airSquat)], for: .train)
        router.setPath([.history], for: .progress)

        notificationCoordinator(router: router).handleTodaySessionTap()

        XCTAssertEqual(state(router),
                       "tab=train;train=[];routines=[];progress=[history];posture=[];cover=none;calibrating=false")
    }

    func testTodaySessionTapLeavesSettingsAndTheLivePostureCheck() {
        for route in [AppRoute.settings, .livePostureCheck] {
            let router = AppRouter()
            router.setPath([.library], for: .train)
            router.open(route)

            notificationCoordinator(router: router).handleTodaySessionTap()

            XCTAssertEqual(state(router),
                           "tab=train;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=false")
        }
    }

    func testTodaySessionTapLeavesAWorkoutOrCalibrationInProgress() {
        let covers: [AppRoute] = [.workout(exerciseID: .airSquat, routineID: nil), .todaySession, .calibration]
        for cover in covers {
            let router = AppRouter(selectedTab: .routines)
            router.setPath([.library], for: .train)
            router.present(cover)
            let before = state(router)

            notificationCoordinator(router: router).handleTodaySessionTap()

            XCTAssertEqual(state(router), before)
        }
    }

    func testTodaySessionTapLeavesACalibrationInsideSettings() {
        let router = AppRouter()
        router.setPath([.library], for: .train)
        router.open(.settings)
        router.settingsPath = [.adaptiveTraining, .calibration]
        let before = state(router)

        notificationCoordinator(router: router).handleTodaySessionTap()

        XCTAssertEqual(state(router), before)
    }

    func testReselectingTabPopsOnlyThatTabPath() {
        let router = AppRouter(selectedTab: .routines)
        router.setPath([.routine(id: routineID)], for: .routines)
        router.setPath([.history], for: .progress)
        router.setPath([.assessment(id: Self.uuid(0x32))], for: .posture)

        let before = state(router)
        router.select(.routines)

        XCTAssertEqual([before, state(router)], [
            "tab=routines;train=[];routines=[routine(00000000-0000-4000-8000-000000000031)];progress=[history];posture=[assessment(00000000-0000-4000-8000-000000000032)];cover=none;calibrating=false",
            "tab=routines;train=[];routines=[];progress=[history];posture=[assessment(00000000-0000-4000-8000-000000000032)];cover=none;calibrating=false"
        ])
    }

    /// A calibration parked in Settings is still in progress, so a workout opened by name does not end it.
    func testAFullScreenRouteLeavesACalibrationInSettings() {
        let router = AppRouter()
        router.open(.settings)
        router.settingsPath = [.adaptiveTraining, .calibration]
        var trace = [state(router)]

        router.present(.workout(exerciseID: .airSquat, routineID: nil))
        trace.append(state(router))
        router.dismissFullScreen()
        trace.append(state(router))

        XCTAssertEqual(trace, [
            "tab=settings;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=true",
            "tab=settings;train=[];routines=[];progress=[];posture=[];cover=workout(air_squat,-);calibrating=true",
            "tab=settings;train=[];routines=[];progress=[];posture=[];cover=none;calibrating=true"
        ])
    }

    private func notificationCoordinator(router: AppRouter) -> WorkoutReminderCoordinator {
        WorkoutReminderCoordinator(
            preferences: InMemoryPreferences(), routines: nil, workoutHistory: nil,
            exerciseCatalog: LiveExerciseCatalog(), router: router, scenarioCatalog: nil
        )
    }

    private func state(_ router: AppRouter) -> String {
        func path(_ tab: AppTab) -> String {
            "[" + router.path(for: tab).map(routeLabel).joined(separator: ",") + "]"
        }
        let cover = router.presentedFullScreenRoute.map(routeLabel) ?? "none"
        return "tab=\(router.selectedTab.rawValue);train=\(path(.train));routines=\(path(.routines));"
            + "progress=\(path(.progress));posture=\(path(.posture));cover=\(cover);"
            + "calibrating=\(router.isCalibratingInSettings)"
    }

    private func routeLabel(_ route: AppRoute) -> String {
        switch route {
        case .train: return "train"
        case .routines: return "routines"
        case .routine(let id): return "routine(\(id.uuidString))"
        case .routineEditor(let id): return "routineEditor(\(id?.uuidString ?? "new"))"
        case .library: return "library"
        case .exercise(let id): return "exercise(\(id.rawValue))"
        case .workout(let exerciseID, let routineID):
            return "workout(\(exerciseID?.rawValue ?? "-"),\(routineID?.uuidString ?? "-"))"
        case .todaySession: return "todaySession"
        case .calibration: return "calibration"
        case .workoutComplete: return "workoutComplete"
        case .progress: return "progress"
        case .history: return "history"
        case .posture: return "posture"
        case .postureHistory: return "postureHistory"
        case .assessment(let id): return "assessment(\(id.uuidString))"
        case .livePostureCheck: return "livePostureCheck"
        case .photoAssessment(let view): return "photoAssessment(\(view.rawValue))"
        case .capturePosturePhoto(let view): return "capturePosturePhoto(\(view.rawValue))"
        case .importPosturePhoto(let view): return "importPosturePhoto(\(view.rawValue))"
        case .settings: return "settings"
        }
    }

    private static func uuid(_ value: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, value))
    }
}
