import StoryProgress
import XCTest
@testable import PostureAnalysisApp

final class StoryWorkoutAssessmentTests: XCTestCase {
    private func item(_ amounts: [Int], planned: Int? = nil, target: Int = 8, poor: [Bool] = [],
                      tracking: FinishedWorkoutItem.Tracking = .camera,
                      result: FinishedWorkoutItem.Result = .completed, lost: Bool = false, bonus: Bool = false,
                      swap: Bool = false, adjusted: Int? = nil) -> FinishedWorkoutItem {
        FinishedWorkoutItem(planItemID: UUID(), exerciseID: .wallPushUp, reducedRange: false, unit: .reps,
                            tracking: tracking, setAmounts: amounts, target: target, result: result,
                            trackingLost: lost, isBonus: bonus, isEasierSwap: swap,
                            plannedSets: planned ?? amounts.count, poorSets: poor, adjustedAmount: adjusted)
    }

    private func assess(_ items: [FinishedWorkoutItem]) -> StoryWorkoutAssessment {
        StoryWorkoutAssessment.assess(items: items)
    }

    func testEverySetAtTargetIsComplete() {
        XCTAssertEqual(assess([item([8, 9]), item([8])]),
                       StoryWorkoutAssessment(result: .complete, finishedSets: 3, poorFinishedSets: 0, plannedSets: 3))
    }

    func testExactlyHalfIsRoughAndUnderHalfIsNot() {
        XCTAssertEqual(assess([item([8, 8], planned: 4)]).result, .rough)
        XCTAssertEqual(assess([item([8, 8, 8], planned: 5)]).result, .complete)
    }

    func testSkippedNeverReachedAndUnderTargetSetsAreIncomplete() {
        let skipped = item([8], planned: 2, result: .skipped)
        let unreached = item([], planned: 2, result: .endedWorkout)
        let short = item([7, 3], result: .completed)
        let assessment = assess([skipped, unreached, short])
        XCTAssertEqual(assessment, StoryWorkoutAssessment(result: .rough, finishedSets: 1, poorFinishedSets: 0,
                                                          plannedSets: 6))
    }

    func testThePlayersCorrectionDecidesWhetherASetReachedItsTarget() {
        XCTAssertEqual(assess([item([6, 6], adjusted: 8)]).result, .complete)
        XCTAssertEqual(assess([item([8, 8], adjusted: 5)]).result, .rough)
    }

    func testPoorCameraSetsCountAgainstThePlayer() {
        let assessment = assess([item([8, 8], poor: [true, false])])
        XCTAssertEqual(assessment, StoryWorkoutAssessment(result: .rough, finishedSets: 2, poorFinishedSets: 1,
                                                          plannedSets: 2))
        XCTAssertEqual(assess([item([8, 8, 8], poor: [true, false, false])]).result, .complete)
    }

    func testPoorAndIncompleteSetsAddUpAndASetIsOnlyCountedOnce() {
        XCTAssertEqual(assess([item([8, 8, 8], planned: 4, poor: [true, false, false])]).result, .rough)
        let shortAndPoor = assess([item([8, 8, 3], poor: [false, false, true])])
        XCTAssertEqual(shortAndPoor.result, .complete)
        XCTAssertEqual(shortAndPoor.poorFinishedSets, 0)
    }

    func testHoldsSelfReportedSetsAndLostTrackingAreNeverPoor() {
        for tracking in [FinishedWorkoutItem.Tracking.timedHold, .selfReported] {
            XCTAssertEqual(assess([item([8], poor: [true], tracking: tracking)]).poorFinishedSets, 0)
        }
        XCTAssertEqual(assess([item([8], poor: [true], lost: true)]).result, .complete)
    }

    func testBonusSetsNeverCountAgainstThePlayer() {
        let assessment = assess([item([8]), item([2], poor: [true], bonus: true), item([9], poor: [true], bonus: true)])
        XCTAssertEqual(assessment, StoryWorkoutAssessment(result: .complete, finishedSets: 2, poorFinishedSets: 0,
                                                          plannedSets: 1))
    }

    func testAFinishedEasierVersionStandsInForWhatItReplaced() {
        let original = item([8, 3], planned: 3, result: .skipped)
        let swap = item([5], target: 5, poor: [true], swap: true)
        XCTAssertEqual(assess([original, swap]),
                       StoryWorkoutAssessment(result: .complete, finishedSets: 2, poorFinishedSets: 0, plannedSets: 2))
    }

    func testAnUnfinishedEasierVersionChangesNothing() {
        let original = item([3], planned: 2, result: .skipped)
        let swap = item([1], target: 5, swap: true)
        XCTAssertEqual(assess([original, swap]),
                       StoryWorkoutAssessment(result: .rough, finishedSets: 0, poorFinishedSets: 0, plannedSets: 2))
    }

    func testAWorkoutWithNothingDoneIsRough() {
        XCTAssertEqual(assess([]).result, .rough)
    }

    func testTheRecordCarriesTheCounts() {
        let start = Date(timeIntervalSince1970: 500)
        let record = assess([item([8, 8], poor: [true, false])]).record(id: "w", startedAt: start)
        XCTAssertEqual(record, StoryWorkoutRecord(id: "w", startedAt: start, finishedSets: 2, poorFinishedSets: 1))
    }
}

/// The tally and item builder, fed by the real reducer.
final class StorySetTallyTests: XCTestCase {
    private let reliable = FramingStatus(isReliable: true, guidance: nil)
    private var press: ExerciseDefinition {
        ShoulderPressExercise.definition().withTarget(sets: 2, reps: 2...2)
    }

    private struct Run {
        var session: WorkoutSession
        var tally = StorySetTally()
        var time = 0.0

        mutating func send(_ event: WorkoutEvent) {
            time += 100
            let before = session
            _ = session.handle(event, at: time)
            tally.sessionDidHandle(event, before: before, after: session)
        }

        /// One counted rep, its form judged in the same frame, as the pipeline delivers them.
        mutating func rep(flagged: Bool) {
            let form = RepForm(timestamp: time, flags: flagged ? [CoachingCueID(rawValue: "test.cue")] : [])
            let events: [WorkoutEvent] = [
                .repCompleted(RepEvent(epoch: session.analyzerEpoch, timestamp: time, sides: [.left, .right])),
                .formObserved(FormObservation(epoch: session.analyzerEpoch, repForms: [form]))
            ]
            tally.observe(events, in: session)
            events.forEach { send($0) }
        }
    }

    private func start(plan: WorkoutPlan? = nil) -> Run {
        var run = Run(session: WorkoutSession(exercises: [press], initialExercise: plan == nil ? press.id : nil,
                                              plan: plan))
        run.send(.opened)
        run.send(.framingChanged(reliable))
        run.send(.command(.start))
        return run
    }

    func testHalfTheJudgedRepsMakesASetPoorIncludingTheRepThatCompletesIt() {
        var run = start()
        run.rep(flagged: false)
        run.rep(flagged: true)
        run.send(.command(.start))
        run.rep(flagged: false)
        run.rep(flagged: false)

        let items = StoryWorkoutItems.items(in: run.session, tally: run.tally)
        XCTAssertEqual(items.map(\.poorSets), [[true, false]])
        XCTAssertEqual(items.map(\.plannedSets), [2])
        XCTAssertEqual(StoryWorkoutAssessment.assess(items: items),
                       StoryWorkoutAssessment(result: .rough, finishedSets: 2, poorFinishedSets: 1, plannedSets: 2))
    }

    func testARestartedSetForgetsItsReps() {
        var run = start()
        run.rep(flagged: true)
        run.send(.command(.restartSet))
        run.rep(flagged: false)
        run.rep(flagged: false)
        XCTAssertEqual(StoryWorkoutItems.items(in: run.session, tally: run.tally).first?.poorSets, [false])
    }

    func testAPlanListsItemsNeverReachedAndLeavesOutAPassedOverOptionalOne() {
        let plan = WorkoutPlan(name: "Plan", items: [
            WorkoutPlanItem(id: UUID(), exerciseID: press.id, sets: 1, targetReps: 2...2),
            WorkoutPlanItem(id: UUID(), exerciseID: press.id, sets: 2, targetReps: 2...2),
            WorkoutPlanItem(id: UUID(), exerciseID: press.id, sets: 1, targetReps: 2...2, isOptional: true)
        ])
        var run = start(plan: plan)
        run.rep(flagged: false)
        run.rep(flagged: false)
        run.send(.command(.endWorkout))

        let items = StoryWorkoutItems.items(in: run.session, tally: run.tally)
        XCTAssertEqual(items.map(\.setAmounts), [[2], []])
        XCTAssertEqual(StoryWorkoutAssessment.assess(items: items),
                       StoryWorkoutAssessment(result: .rough, finishedSets: 1, poorFinishedSets: 0, plannedSets: 3))
    }

    func testACorrectionReplacesTheRecordedAmounts() throws {
        var run = start()
        run.send(.command(.nextSet))
        run.send(.command(.start))
        run.send(.command(.nextSet))
        XCTAssertEqual(StoryWorkoutAssessment.assess(
            items: StoryWorkoutItems.items(in: run.session, tally: run.tally)).finishedSets, 0)

        run.tally.correct(.exercise(press.id, round: 1), to: 2, setCount: 2)
        let corrected = StoryWorkoutAssessment.assess(items: StoryWorkoutItems.items(in: run.session, tally: run.tally))
        XCTAssertEqual(corrected.finishedSets, 2)
        XCTAssertEqual(corrected.result, .complete)
    }

    @MainActor
    func testTheCoachModelReportsItsItems() {
        let harness = WorkoutCoachHarness.make(exercises: [press], initialExercise: press.id)
        harness.model.onAppear(isApplicationActive: true)
        let items = harness.model.storyWorkoutItems()
        XCTAssertEqual(items.map(\.plannedSets), [2])
        XCTAssertEqual(StoryWorkoutAssessment.assess(items: items).result, .rough)
    }
}
