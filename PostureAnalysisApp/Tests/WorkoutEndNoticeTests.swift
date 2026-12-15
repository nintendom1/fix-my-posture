import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The End Workout confirmation against what ending really saves: each message is checked with the record the
/// session would write.
@MainActor
final class WorkoutEndNoticeTests: XCTestCase {
    private let reliable = FramingStatus(isReliable: true, guidance: nil)

    private func exercise(tracking: ExerciseTracking = .camera, doseUnit: ExerciseDoseUnit = .reps,
                          sets: Int = 2) -> ExerciseDefinition {
        var copy = ShoulderPressExercise.definition()
        copy.tracking = tracking
        copy.doseUnit = doseUnit
        copy.targetReps = doseUnit == .seconds ? 30...30 : 8...8
        copy.autoCompleteReps = copy.targetReps.upperBound
        copy.targetRangeAnnouncementReps = nil
        copy.sets = sets
        return copy
    }

    private func started(_ exercise: ExerciseDefinition, plan: WorkoutPlan? = nil) -> WorkoutSession {
        var session = WorkoutSession(exercises: [exercise], initialExercise: plan == nil ? exercise.id : nil,
                                     plan: plan)
        _ = session.handle(.opened, at: 0)
        _ = session.handle(.framingChanged(reliable), at: 1)
        _ = session.handle(.command(.start), at: 2)
        return session
    }

    private func rep(_ session: inout WorkoutSession, at time: TimeInterval) {
        _ = session.handle(.repCompleted(RepEvent(epoch: session.analyzerEpoch, timestamp: time,
                                                  sides: [.left, .right])), at: time)
    }

    private func saved(endingNow session: WorkoutSession, at time: TimeInterval) -> WorkoutRecord? {
        var copy = session
        _ = copy.handle(.command(.endWorkout), at: time)
        return WorkoutRecord(session: copy, startedAt: Date(timeIntervalSince1970: 0),
                             endedAt: Date(timeIntervalSince1970: 600))
    }

    func testNothingDoneYetSaysNothingIsSaved() {
        let session = started(exercise())
        XCTAssertEqual(WorkoutEndNotice.message(for: session),
                       "No set is finished yet, so nothing is saved to workout history.")
        XCTAssertNil(saved(endingNow: session, at: 5))
    }

    func testRepsCountedInTheSetUnderWayAreSaved() {
        var session = started(exercise())
        rep(&session, at: 10)
        rep(&session, at: 20)
        rep(&session, at: 30)
        XCTAssertEqual(WorkoutEndNotice.message(for: session),
                       "The 3 reps counted in this set will be saved to workout history.")
        XCTAssertEqual(saved(endingNow: session, at: 31)?.entries.first?.sets.map(\.reps), [3])
    }

    func testFinishedSetsAndTheCurrentOnesAreBothNamed() {
        var session = started(exercise())
        for index in 0..<8 { rep(&session, at: 10 + Double(index) * 5) }
        XCTAssertEqual(session.progress.values.first?.setReps, [8], "the first set is finished")
        XCTAssertEqual(WorkoutEndNotice.message(for: session), "Your finished sets are saved to workout history.")
        _ = session.handle(.command(.start), at: 100)
        rep(&session, at: 110)
        XCTAssertEqual(WorkoutEndNotice.message(for: session),
                       "Your finished sets and the 1 rep counted in this set are saved to workout history.")
        XCTAssertEqual(saved(endingNow: session, at: 111)?.entries.first?.sets.map(\.reps), [8, 1])
    }

    func testASelfReportedSetNotMarkedDoneIsSaidToBeLost() {
        var session = WorkoutSession(exercises: [exercise(tracking: .selfReported)],
                                     initialExercise: exercise().id)
        _ = session.handle(.opened, at: 0)
        _ = session.handle(.command(.start), at: 2)
        XCTAssertEqual(WorkoutEndNotice.message(for: session),
                       "No set is finished yet, so nothing is saved to workout history. "
                           + "A set you haven’t marked done isn’t saved.")
        XCTAssertNil(saved(endingNow: session, at: 30))
    }

    func testAHoldUnderWayKeepsItsSeconds() {
        var session = WorkoutSession(exercises: [exercise(tracking: .selfReported, doseUnit: .seconds)],
                                     initialExercise: exercise().id)
        _ = session.handle(.opened, at: 0)
        _ = session.handle(.command(.start), at: 2)
        XCTAssertEqual(WorkoutEndNotice.message(for: session),
                       "The seconds you have held so far will be saved to workout history.")
        XCTAssertEqual(saved(endingNow: session, at: 12)?.entries.first?.sets.first?.seconds, 10)
    }

    func testAPlanNamesWhatStaysUnfinishedAndACalibrationSampleSavesNothing() {
        let press = exercise()
        let plan = WorkoutPlan(name: "Plan", items: [
            WorkoutPlanItem(id: UUID(), exerciseID: press.id, sets: 1, targetReps: 8...8),
            WorkoutPlanItem(id: UUID(), exerciseID: press.id, sets: 1, targetReps: 8...8)
        ])
        let session = started(press, plan: plan)
        XCTAssertTrue(WorkoutEndNotice.message(for: session).hasSuffix("2 exercises in your plan stay unfinished."))

        var reps = started(press)
        rep(&reps, at: 10)
        let sample = WorkoutEndNotice.message(for: reps, savesHistory: false, hasOpenQuestion: true)
        XCTAssertEqual(sample, "This is a calibration sample, so nothing is added to workout history. "
            + "The open “How was that?” question closes as it is.")
    }

    func testTheSheetPutsKeepGoingFirstAndFitsTheLongestMessage() throws {
        let message = "Your finished sets and the 12 reps counted in this set are saved to workout history. "
            + "The open “How was that?” question closes as it is. 4 exercises in your plan stay unfinished."
        let result = try SnapshotHost.render(
            EndWorkoutConfirmationSheet(message: message, onEndWorkout: {}, onKeepGoing: {})
                .frame(height: 380)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .background(Color.gray),
            frameId: "end-workout-sheet", testCase: self, motionPolicy: .reduced, colorScheme: .light
        )
        StorySnapshotOutput.write(result.image, name: "end-workout-sheet")
        let keep = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.end.keepGoing"])
        let end = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.end.confirm"])
        XCTAssertLessThan(keep.maxY, end.minY, "cancel comes first")
        XCTAssertLessThanOrEqual(end.maxY, DesignWindow.fixedSize.height)
    }
}
