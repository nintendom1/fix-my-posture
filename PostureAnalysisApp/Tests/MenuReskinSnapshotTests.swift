import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Writes the reskinned Routines, Library and Exercise screens at three text sizes to `build/agents/p07/snapshots`.
/// The pictures are for looking at; the layout assertions live in the other tests.
@MainActor
final class MenuReskinSnapshotTests: XCTestCase {
    private let sizes: [(String, DynamicTypeSize)] = [
        ("standard", .large), ("xxxl", .xxxLarge), ("ax3", .accessibility3)
    ]

    override func setUpWithError() throws {
        try skipUnlessPicturesRequested()
    }

    func testRoutines() throws {
        try write("routines", RoutinesFixtures.designTabView)
        try write("routines-empty", screen(RoutinesScreen(state: RoutinesState(routines: []), send: { _ in })))
    }

    func testRoutineDetail() throws {
        try write("routine-detail", RoutineDetailFixtures.designTabView)
    }

    func testRoutineEditor() throws {
        try write("editor", RoutineEditorFixtures.designTabView)
        try write("editor-new", RoutineEditorFixtures.newRoutineTabView)
        try write("editor-picker", RoutineEditorFixtures.pickerSheet)
    }

    func testLibrary() throws {
        try write("library", LibraryFixtures.designTabView)
        try write("library-empty", screen(LibraryScreen(state: LibraryState(groups: [], query: "zzz"), send: { _ in })))
    }

    func testExerciseDetail() throws {
        try write("exercise", ExerciseDetailFixtures.designTabView)
    }

    func testExerciseGuideAndTargetEditor() throws {
        let exercise = try XCTUnwrap(ExerciseCatalog.definition(for: .shoulderPress))
        try write("guide", ExerciseGuideView(
            exercise: exercise, hasStarted: false, isSpeaking: false,
            onReadAloud: {}, onStopReading: nil, onShowVoiceCommands: {}, onDone: {}
        ))
        try write("target-editor", ExerciseTargetEditor(
            exercise: exercise, preferences: InMemoryPreferences(), onChange: {}
        ))
    }

    private func screen<Content: View>(_ content: Content) -> some View {
        NavigationStack { content }
    }

    private func write<Content: View>(_ name: String, _ content: Content, file: String = #filePath) throws {
        let directory = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/agents/p07/snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (label, size) in sizes {
            let result = try SnapshotHost.render(
                content, frameId: "\(name)-\(label)", testCase: self, dynamicTypeSize: size,
                settleSeconds: size.isAccessibilitySize ? 0.6 : 0
            )
            let data = try XCTUnwrap(result.image.pngData(), name)
            try data.write(to: directory.appendingPathComponent("\(name)-\(label).png"), options: .atomic)
        }
    }
}
