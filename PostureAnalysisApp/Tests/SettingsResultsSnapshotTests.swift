import AdaptiveTraining
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Writes the reskinned Settings, Calibration, results and sheet screens at three text sizes to
/// `build/agents/p09/snapshots`. The pictures are for looking at.
@MainActor
final class SettingsResultsSnapshotTests: XCTestCase {
    private let sizes: [(String, DynamicTypeSize)] = [
        ("standard", .large), ("xxxl", .xxxLarge), ("ax3", .accessibility3)
    ]

    override func setUpWithError() throws {
        try skipUnlessPicturesRequested()
    }

    func testSettingsHome() throws {
        try write("settings", SettingsFixtures.screen())
    }

    func testSettingsSubpages() throws {
        let destinations: [(String, SettingsDestination)] = [
            ("reminders", .workoutReminders), ("rest", .restPolicy), ("camera", .cameraAndFraming),
            ("posture", .postureDisplay), ("about", .about), ("acknowledgements", .acknowledgements),
            ("diagnostics", .developerDiagnostics), ("voice-help", .voiceCommandsHelp)
        ]
        for (name, destination) in destinations {
            let preferences = InMemoryPreferences()
            preferences.workoutReminderSettings = WorkoutReminderSettings(enabled: true, style: .character)
            let viewModel = SettingsViewModel(preferences: preferences, router: AppRouter())
            viewModel.path = [destination]
            try write(name, SettingsScreen(viewModel: viewModel))
        }
    }

    func testCalibration() throws {
        let engine = AdaptiveTrainingEngine(store: InMemoryAdaptiveTrainingStore(),
                                            builtExerciseIDs: ExerciseVariantBridge()
                                                .availability(equipment: []).builtExerciseIDs,
                                            calendar: FixedClock.calendar)
        let coordinator = AdaptiveTrainingCoordinator(engine: engine, bridge: ExerciseVariantBridge())
        let viewModel = CalibrationViewModel(coordinator: coordinator, now: { FixedClock.date })
        viewModel.begin()
        try write("calibration-equipment", CalibrationScreen(viewModel: viewModel))
        viewModel.continueFromEquipment()
        viewModel.continueFromAreas()
        try write("calibration-closeness", CalibrationScreen(viewModel: viewModel))
        viewModel.answerCloseness(nil)
        viewModel.answerCloseness(nil)
        try write("calibration-sample", CalibrationScreen(viewModel: viewModel))
        try write("calibration-unavailable", CalibrationUnavailableView())
    }

    func testResults() throws {
        try write("complete", WorkoutCompleteFixtures.screen())
    }

    func testSheets() throws {
        try write("invitation", AdaptiveInvitationSheet(onAccept: {}, onNotNow: {}))
        try write("voice-sheet", VoiceCommandsHelpView(
            sections: VoiceCommandHelp.sections(exercises: ExerciseCatalog.all), suggestions: [],
            micStatus: .paused, isMicMuted: false, isCoachMuted: false, onSetMicMuted: { _ in },
            onSetCoachMuted: { _ in }, progressLine: "Set 1 · 4 reps", onRetry: {}, onOpenSettings: {}, onDone: {}
        ))
    }

    private func write<Content: View>(_ name: String, _ content: Content, file: String = #filePath) throws {
        let directory = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/agents/p09/snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (label, size) in sizes {
            let result = try SnapshotHost.render(
                content, frameId: "\(name)-\(label)", testCase: self, dynamicTypeSize: size,
                settleSeconds: 0.8, colorScheme: .light
            )
            let data = try XCTUnwrap(result.image.pngData(), name)
            try data.write(to: directory.appendingPathComponent("\(name)-\(label).png"), options: .atomic)
        }
    }
}
