import XCTest
@testable import PostureAnalysisApp

/// The Duo gives the workout a 3:4 or 4:3 picture. The same body, the same movement and the same pixel size must count
/// the same reps and raise the same rejections as in the 9:16 picture every scenario is authored in.
@MainActor
final class MovementLabPictureShapeTests: XCTestCase {
    private struct Summary: Equatable {
        var reps: Int
        var outcome: MovementOutcome
        var rejections: [String]
    }

    private func summaries(plan: MovementPlan, canvas: CGSize, mode: MovementLabMode) -> [String: Summary] {
        let saved = MovementGenerator.imageSize
        MovementGenerator.imageSize = canvas
        defer { MovementGenerator.imageSize = saved }
        let run = MovementLabRunner.run(plan: plan, mode: mode)
        return Dictionary(uniqueKeysWithValues: run.results.map {
            ($0.scenarioID, Summary(reps: $0.observed.reps ?? -1, outcome: $0.outcome, rejections: $0.observed.rejections))
        })
    }

    private func assertSameAsPortrait(_ plan: MovementPlan, name: String, mode: MovementLabMode) {
        let authored = MovementGenerator.authoredSize
        let portrait = summaries(plan: plan, canvas: authored, mode: mode)
        XCTAssertTrue(portrait.values.contains { $0.reps > 0 }, "\(name): the scenarios must count something to compare")
        for (label, canvas) in [("3:4", CGSize(width: 1440, height: 1920)), ("4:3", CGSize(width: 2560, height: 1920))] {
            let other = summaries(plan: plan, canvas: canvas, mode: mode)
            for (id, expected) in portrait.sorted(by: { $0.key < $1.key }) {
                XCTAssertEqual(other[id], expected, "\(name) \(id) in a \(label) picture")
            }
        }
    }

    func testPushUpCountsTheSameInEveryPictureShape() {
        assertSameAsPortrait(MovementPresets.pushUp(), name: "push-up", mode: .pipeline)
    }

    func testAirSquatCountsTheSameInEveryPictureShape() {
        assertSameAsPortrait(MovementPresets.airSquat(), name: "air squat", mode: .pipeline)
    }

    func testCoachRunCountsTheSameInEveryPictureShape() {
        assertSameAsPortrait(MovementPresets.airSquat(), name: "air squat coach", mode: .coach)
    }
}
