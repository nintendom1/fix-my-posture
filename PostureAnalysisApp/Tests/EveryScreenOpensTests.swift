import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// One quick render of each main screen from its fixture. The picture-only snapshot tests skip in the normal run
/// (see `docs/baseline.md`), so this is what still catches a screen that crashes or whose layout never settles.
@MainActor
final class EveryScreenOpensTests: XCTestCase {
    func testEveryMainScreenOpens() throws {
        let screens: [(String, AnyView)] = [
            ("train", AnyView(TrainHomeFixtures.designTabView)),
            ("routines", AnyView(RoutinesFixtures.designTabView)),
            ("routine-detail", AnyView(RoutineDetailFixtures.designTabView)),
            ("routine-editor", AnyView(RoutineEditorFixtures.designTabView)),
            ("library", AnyView(LibraryFixtures.designTabView)),
            ("exercise-detail", AnyView(ExerciseDetailFixtures.designTabView)),
            ("progress", AnyView(ProgressFixtures.designTabView())),
            ("history", AnyView(HistoryFixtures.designTabView())),
            ("posture", AnyView(PostureFixtures.designTabView())),
            ("assessment", AnyView(AssessmentFixtures.designTabView())),
            ("settings", AnyView(SettingsFixtures.screen())),
            ("workout-complete", AnyView(WorkoutCompleteFixtures.screen())),
            ("workout-camera", AnyView(WorkoutCameraFixtures.screen(frameID: "camera-active")))
        ]
        for (name, screen) in screens {
            let result = try SnapshotHost.render(screen, frameId: "opens-\(name)", imageScale: 1)
            XCTAssertGreaterThan(result.image.size.width, 0, "\(name) rendered nothing")
        }
    }
}
