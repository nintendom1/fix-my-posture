import XCTest
import SwiftUI

/// Renders every design frame in the fixed 393x852 window so `make design-snapshots` can write the PNGs.
/// Element positions are no longer compared with `Design/Metrics/design-metrics.json` (retired by issue 204).
final class DesignMetricsTests: XCTestCase {
    @MainActor
    func testTrainFrame() throws {
        let result = try SnapshotHost.render(TrainHomeFixtures.designTabView, frameId: "train", testCase: self)
        XCTAssertEqual(result.hostSafeAreaInsets.top, 59, accuracy: 0.5)
        XCTAssertEqual(result.hostSafeAreaInsets.bottom, 34, accuracy: 0.5)
        XCTAssertEqual(result.hostFrameInWindow, CGRect(origin: .zero, size: DesignWindow.fixedSize))
        XCTAssertEqual(result.window.windowScene?.activationState, .foregroundActive)
    }

    @MainActor
    func testRoutinesFrame() throws {
        _ = try SnapshotHost.render(RoutinesFixtures.designTabView, frameId: "routines", testCase: self)
    }

    @MainActor
    func testRoutineDetailFrame() throws {
        _ = try SnapshotHost.render(RoutineDetailFixtures.designTabView, frameId: "routine", testCase: self)
    }

    @MainActor
    func testRoutineEditorFrame() throws {
        _ = try SnapshotHost.render(RoutineEditorFixtures.designTabView, frameId: "editor", testCase: self)
    }

    @MainActor
    func testRoutineEditorPickerFrame() throws {
        _ = try SnapshotHost.render(RoutineEditorFixtures.pickerSheet, frameId: "editor-picker", testCase: self)
    }

    @MainActor
    func testNewRoutineFrame() throws {
        _ = try SnapshotHost.render(RoutineEditorFixtures.newRoutineTabView, frameId: "editor-new", testCase: self)
    }

    @MainActor
    func testLibraryFrame() throws {
        _ = try SnapshotHost.render(LibraryFixtures.designTabView, frameId: "library", testCase: self)
    }

    @MainActor
    func testExerciseDetailFrame() throws {
        _ = try SnapshotHost.render(ExerciseDetailFixtures.designTabView, frameId: "exercise", testCase: self)
    }

    @MainActor
    func testWorkoutCameraReadyFrame() throws { try renderCameraFrame("camera-ready") }

    @MainActor
    func testWorkoutCameraActiveFrame() throws { try renderCameraFrame("camera-active") }

    @MainActor
    func testWorkoutCameraPausedFrame() throws { try renderCameraFrame("camera-paused") }

    @MainActor
    func testWorkoutCameraTipFrame() throws { try renderCameraFrame("camera-tip") }

    @MainActor
    func testWorkoutCameraRestCoachMutedFrame() throws { try renderCameraFrame("camera-rest-coach-muted") }

    @MainActor
    func testWorkoutCameraLostMicOffFrame() throws { try renderCameraFrame("camera-lost-mic-off") }

    @MainActor
    func testWorkoutCameraTiltFrame() throws { try renderCameraFrame("camera-tilt") }

    @MainActor
    func testWorkoutCompleteFrame() throws {
        _ = try SnapshotHost.render(WorkoutCompleteFixtures.screen(), frameId: "complete", testCase: self)
    }

    @MainActor
    func testProgressFrame() throws {
        _ = try SnapshotHost.render(ProgressFixtures.designTabView(), frameId: "progress", testCase: self)
    }

    @MainActor
    func testHistoryFrame() throws {
        _ = try SnapshotHost.render(HistoryFixtures.designTabView(), frameId: "history", testCase: self)
    }

    @MainActor
    func testPostureFrame() throws {
        _ = try SnapshotHost.render(PostureFixtures.designTabView(), frameId: "posture", testCase: self)
    }

    @MainActor
    func testAssessmentFrame() throws {
        _ = try SnapshotHost.render(AssessmentFixtures.designTabView(), frameId: "assessment", testCase: self)
    }

    @MainActor
    func testSettingsFrame() throws {
        _ = try SnapshotHost.render(SettingsFixtures.screen(), frameId: "settings", testCase: self)
    }

    @MainActor
    func testTrainScrolledBy200KeepsCompactHeaderAndSettingsReachable() throws {
        let result = try SnapshotHost.render(TrainHomeFixtures.scrolledTabView, frameId: "train-scrolled", testCase: self)
        let compactBar = try XCTUnwrap(result.snapshotMeasuredAnchors["train.compactBar"])
        let settings = try XCTUnwrap(result.snapshotMeasuredAnchors["train.compactBar.settings"])
        XCTAssertEqual(compactBar.minY, 59, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(compactBar.minY, 59)
        XCTAssertLessThanOrEqual(compactBar.maxY, DesignWindow.fixedSize.height - 86)
        XCTAssertGreaterThanOrEqual(settings.minX, 0)
        XCTAssertLessThanOrEqual(settings.maxX, DesignWindow.fixedSize.width)
        XCTAssertGreaterThanOrEqual(settings.minY, 59)
        XCTAssertLessThanOrEqual(settings.maxY, DesignWindow.fixedSize.height - 86)
    }

    @MainActor
    func testTrainSnapshotTitleFrameMatchesAnchorTestFrame() throws {
        let result = try SnapshotHost.render(
            TrainHomeFixtures.designTabView,
            frameId: "train-title-frame",
            markerAnchor: "train.title"
        )
        let anchorTestedFrame = try XCTUnwrap(result.anchors["train.title"])
        let snapshotMeasuredFrame = try XCTUnwrap(result.snapshotMeasuredAnchors["train.title"])
        let imageMeasuredFrame = try XCTUnwrap(result.magentaMarkerFrame)
        XCTAssertEqual(snapshotMeasuredFrame.minX, anchorTestedFrame.minX, accuracy: 0.01)
        XCTAssertEqual(snapshotMeasuredFrame.minY, anchorTestedFrame.minY, accuracy: 0.01)
        XCTAssertEqual(snapshotMeasuredFrame.width, anchorTestedFrame.width, accuracy: 0.01)
        XCTAssertEqual(snapshotMeasuredFrame.height, anchorTestedFrame.height, accuracy: 0.01)
        XCTAssertEqual(imageMeasuredFrame.minX, anchorTestedFrame.minX, accuracy: 0.5)
        XCTAssertEqual(imageMeasuredFrame.minY, anchorTestedFrame.minY, accuracy: 0.5)
        // The 3 pt marker is found by pixel color; CI's simulator renders its edges as 2.33 pt (7 px of 9).
        XCTAssertEqual(imageMeasuredFrame.width, 3, accuracy: 1.0)
        XCTAssertEqual(imageMeasuredFrame.height, 3, accuracy: 1.0)
    }

    @MainActor
    func testTrainQuickStartThumbHeight() throws {
        let result = try SnapshotHost.render(TrainHomeFixtures.designTabView, frameId: "train-thumb-height")
        var measured = 0
        for index in 0..<4 {
            // Quick Start may fall below the fold (#213), and the grid is lazy, so a row off screen has no frame yet.
            guard let frame = result.snapshotMeasuredAnchors["train.quickStart.tile\(index).thumb"] else { continue }
            XCTAssertEqual(frame.height, 88, accuracy: 0.5, "Quick Start thumbnail \(index)")
            measured += 1
        }
        XCTAssertGreaterThanOrEqual(measured, 2, "the first Quick Start row is laid out")
    }

    @MainActor
    private func renderCameraFrame(_ frameID: String) throws {
        _ = try SnapshotHost.render(WorkoutCameraFixtures.screen(frameID: frameID),
                                    frameId: frameID,
                                    testCase: self)
    }
}
