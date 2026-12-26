import XCTest
@testable import PostureAnalysisApp

@MainActor
final class AppRouteTests: XCTestCase {
    private let routineID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let assessmentID = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private let shoulderPress = ExerciseID(rawValue: "shoulder_press")

    func testEveryRouteSurvivesCodableRoundTrip() throws {
        let routes: [AppRoute] = [
            .train, .routines, .routine(id: routineID), .routineEditor(id: nil),
            .routineEditor(id: routineID), .library, .exercise(id: shoulderPress),
            .workout(exerciseID: nil, routineID: nil),
            .workout(exerciseID: shoulderPress, routineID: routineID), .todaySession, .calibration,
            .workoutComplete, .progress, .history, .posture,
            .assessment(id: assessmentID), .livePostureCheck,
            .photoAssessment(view: .front), .capturePosturePhoto(view: .uncertain),
            .importPosturePhoto(view: .uncertain), .settings, .postureHistory
        ]

        for route in routes {
            let data = try JSONEncoder().encode(route)
            XCTAssertEqual(try JSONDecoder().decode(AppRoute.self, from: data), route, "Round trip for \(route)")
        }
    }

    func testEveryRouteHasAnOwningTab() {
        let expected: [(AppRoute, AppTab)] = [
            (.train, .train), (.routines, .routines), (.routine(id: routineID), .routines),
            (.routineEditor(id: nil), .routines), (.library, .train),
            (.exercise(id: shoulderPress), .train),
            (.workout(exerciseID: shoulderPress, routineID: routineID), .train), (.todaySession, .train),
            (.calibration, .train), (.workoutComplete, .train), (.progress, .progress), (.history, .progress),
            (.posture, .posture), (.assessment(id: assessmentID), .posture),
            (.postureHistory, .posture), (.livePostureCheck, .posture),
            (.photoAssessment(view: .leftSide), .posture),
            (.capturePosturePhoto(view: .uncertain), .posture),
            (.importPosturePhoto(view: .uncertain), .posture), (.settings, .settings)
        ]

        for (route, tab) in expected {
            XCTAssertEqual(route.owningTab, tab, "Owner for \(route)")
        }
    }

    func testOpeningHistorySelectsProgressAndPushesHistory() {
        let router = AppRouter()

        router.open(.history)

        XCTAssertEqual(router.selectedTab, .progress)
        XCTAssertEqual(router.path(for: .progress), [.history])
    }

    func testOpeningSettingsSelectsItsTabAtTheRoot() {
        let router = AppRouter()
        router.settingsPath = [.privacy]
        router.present(.livePostureCheck)

        router.open(.settings)

        XCTAssertEqual(router.selectedTab, .settings)
        XCTAssertNil(router.presentedFullScreenRoute)
        XCTAssertEqual(router.settingsPath, [])
        XCTAssertEqual(router.path(for: .settings), [], "Settings is the tab's root, never a page on it.")
    }

    func testSettingsKeepsItsPageWhileAnotherTabIsChosen() {
        let router = AppRouter(selectedTab: .settings)
        router.settingsPath = [.developerDiagnostics, .personaDebug]

        for tab in AppTab.allCases where tab != .settings {
            router.select(tab)
            router.select(.settings)
            XCTAssertEqual(router.settingsPath, [.developerDiagnostics, .personaDebug], tab.rawValue)
        }
        router.open(.workout(exerciseID: shoulderPress, routineID: nil))
        router.dismissFullScreen()
        XCTAssertEqual(router.settingsPath, [.developerDiagnostics, .personaDebug], "after a workout")
    }

    func testChoosingSettingsAgainReturnsToItsRootAndLeavesTheOtherTabs() {
        let router = AppRouter(selectedTab: .settings)
        router.settingsPath = [.workoutReminders]
        router.setPath([.history], for: .progress)

        router.select(.settings)

        XCTAssertEqual(router.settingsPath, [])
        XCTAssertEqual(router.path(for: .progress), [.history])
    }

    /// A calibration has its own way out, which asks first.
    func testChoosingSettingsAgainKeepsACalibration() {
        let router = AppRouter(selectedTab: .settings)
        router.settingsPath = [.adaptiveTraining, .calibration]

        router.select(.settings)
        router.open(.settings)

        XCTAssertEqual(router.settingsPath, [.adaptiveTraining, .calibration])
    }

    func testReselectingCurrentTabPopsItsPathToRoot() {
        let router = AppRouter()
        router.open(.routine(id: routineID))
        XCTAssertEqual(router.path(for: .routines), [.routine(id: routineID)])

        router.select(.routines)

        XCTAssertEqual(router.path(for: .routines), [])
    }

    func testOpeningWorkoutPresentsCameraFullScreen() {
        let router = AppRouter()
        let route = AppRoute.workout(exerciseID: shoulderPress, routineID: routineID)

        router.open(route)

        XCTAssertEqual(router.presentedFullScreenRoute, route)
        XCTAssertEqual(router.selectedTab, .train)
    }

    func testOpeningTodaySessionPresentsTheCoachFullScreenOnTheTrainTab() {
        let router = AppRouter(selectedTab: .progress)

        router.open(.todaySession)

        XCTAssertEqual(router.presentedFullScreenRoute, .todaySession)
        XCTAssertEqual(router.selectedTab, .train)
        XCTAssertTrue(router.path(for: .train).isEmpty)
    }

    func testOpeningCalibrationPresentsItFullScreenOnTheTrainTab() {
        let router = AppRouter(selectedTab: .posture)

        router.open(.calibration)

        XCTAssertEqual(router.presentedFullScreenRoute, .calibration)
        XCTAssertEqual(router.selectedTab, .train)
        XCTAssertTrue(router.path(for: .train).isEmpty)

        router.dismissFullScreen()
        XCTAssertNil(router.presentedFullScreenRoute)
    }

    func testOpeningLivePostureCheckPresentsFullScreen() {
        let router = AppRouter()

        router.open(.livePostureCheck)

        XCTAssertEqual(router.presentedFullScreenRoute, .livePostureCheck)
        XCTAssertEqual(router.selectedTab, .posture)
        XCTAssertTrue(router.path(for: .posture).isEmpty)
    }
}
