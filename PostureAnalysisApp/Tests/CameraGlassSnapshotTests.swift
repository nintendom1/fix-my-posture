import AdaptiveTraining
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Writes the main camera states over a black and a white stand-in frame to `build/agents/p18/snapshots`. The pictures
/// are for looking at.
@MainActor
final class CameraGlassSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessPicturesRequested()
    }

    func testWorkoutCameraStates() throws {
        for frameID in WorkoutCameraFixtures.ids.sorted() {
            try write(frameID, camera(frameID))
        }
    }

    func testCardsOverTheCamera() throws {
        try write("card-effort", ZStack {
            camera("camera-rest-coach-muted")
            EffortCardView(state: EffortCardState(id: UUID(), unit: .reps, setCount: 2, amount: 8,
                                                  preselected: .tooHard),
                           showsVoiceHint: true, onAdjust: { _ in }, onRate: { _ in }, onSkip: {})
        })
        try write("card-bonus", ZStack {
            camera("camera-rest-coach-muted")
            BonusOfferView(state: BonusOfferState(id: UUID(), offered: .reps(1)), showsVoiceHint: true,
                           onAccept: {}, onDecline: {})
        })
        try write("card-too-hard", ZStack {
            camera("camera-active")
            TooHardOfferView(state: TooHardOfferState(id: UUID(), easierVersion: .init(name: "Seated Press",
                                                                                        amountLabel: "6 reps")),
                             onStopHere: {}, onEasierVersion: {}, onDismiss: {})
        })

        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil,
                                     plan: WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        }))
        _ = session.handle(.opened, at: 0)
        try write("card-chooser", ZStack {
            camera("camera-paused")
            ExerciseChooserOverlay(session: session, voiceActive: true, onSelect: { _ in }, onCancel: {})
        })
        try write("card-complete", ZStack {
            camera("camera-paused")
            ExerciseCompleteCard(session: session, onAnotherRound: {}, onChooseExercise: {}, onEndWorkout: {})
        })
    }

    func testTipBubbles() throws {
        try write("tips", VStack(spacing: 20) {
            WorkoutTipBubble(cue: WorkoutCameraFixtures.tip().cue, borderTint: CameraGlass.warning)
            WorkoutTipBubble(cue: WorkoutCameraFixtures.tip().cue, compact: true)
        }
        .padding(24))
    }

    /// The same states with the ghost figure, joints and thresholds, which keep their colors.
    func testCameraWithItsOverlays() throws {
        for frameID in ["camera-ready", "camera-active", "camera-tip"] {
            try write("overlays-\(frameID)", WorkoutCameraFixtures.screen(frameID: frameID))
        }
    }

    private func camera(_ frameID: String) -> some View {
        WorkoutCameraScreen(state: WorkoutCameraFixtures.viewState(frameID: frameID),
                            scheduler: ManualScheduler(clock: ManualClock()),
                            isVoiceOverRunning: { false },
                            onIntent: { _ in })
    }

    private func write<Content: View>(_ name: String, _ content: Content, file: String = #filePath) throws {
        let directory = URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/agents/p18/snapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (label, frame) in [("black", Color.black), ("white", Color.white)] {
            let result = try SnapshotHost.render(
                ZStack {
                    frame.ignoresSafeArea()
                    content
                },
                frameId: "\(name)-\(label)", testCase: self, settleSeconds: 0.3
            )
            let data = try XCTUnwrap(result.image.pngData(), name)
            try data.write(to: directory.appendingPathComponent("\(name)-\(label).png"), options: .atomic)
        }
    }
}
