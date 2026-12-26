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

    private func assertSameAsPortrait(_ plan: MovementPlan, name: String, mode: MovementLabMode,
                                      requireCount: Bool = true) {
        let authored = MovementGenerator.authoredSize
        let portrait = summaries(plan: plan, canvas: authored, mode: mode)
        XCTAssertTrue(!requireCount || portrait.values.contains { $0.reps > 0 },
                      "\(name): the scenarios must count something to compare")
        let shapes = [("3:4", CGSize(width: 1440, height: 1920)), ("4:3", CGSize(width: 2560, height: 1920))]
        // Short: the landscape picture, the furthest from the portrait one.
        for (label, canvas) in TestTier.cases(shapes, short: [shapes[1]]) {
            let other = summaries(plan: plan, canvas: canvas, mode: mode)
            for (id, expected) in portrait.sorted(by: { $0.key < $1.key }) {
                XCTAssertEqual(other[id], expected, "\(name) \(id) in a \(label) picture")
            }
        }
    }

    func testPushUpCountsTheSameInEveryPictureShape() throws {
        try skipUnlessDeep()
        assertSameAsPortrait(MovementPresets.pushUp(), name: "push-up", mode: .pipeline)
    }

    func testAirSquatCountsTheSameInEveryPictureShape() throws {
        try skipUnlessDeep()
        assertSameAsPortrait(MovementPresets.airSquat(), name: "air squat", mode: .pipeline)
    }

    func testCoachRunCountsTheSameInEveryPictureShape() throws {
        try skipUnlessDeep()
        assertSameAsPortrait(MovementPresets.airSquat(), name: "air squat coach", mode: .coach)
    }

    /// One good and one faulty (half-depth) scenario for an exercise in one camera view. No assertions: the test
    /// compares the shapes with the 9:16 run, so it needs no authored expectation.
    private func plan(for exercise: ExerciseDefinition, view: ExerciseCameraView) -> MovementPlan {
        let revision = MovementCanonicalRevision.value(for: exercise)
        func scenario(_ id: String, _ category: MovementCategory, _ mutations: [MovementMutation]) -> MovementScenario {
            MovementScenario(id: id, exercise: exercise.id, category: category, purpose: "Picture shape comparison.",
                             canonicalRevision: revision, seed: 133, reps: 3, mode: .constrained,
                             mutations: mutations, assertions: [], cameraView: view)
        }
        return MovementPlan(id: "shape-\(exercise.id.rawValue)-\(view.rawValue)", title: "Shape check",
                            purpose: "Same result in every picture shape.", author: .agent,
                            createdAt: "1970-01-01T00:00:00Z",
                            scenarios: [scenario("good", .canonical, []),
                                        scenario("faulty-shallow", .depthROM, [.depthScale(scale: 0.5, reps: nil)])])
    }

    func testEveryCameraTrackedExerciseCountsTheSameInEveryPictureShape() {
        var compared = 0
        for exercise in ExerciseCatalog.all where !exercise.isSelfReported {
            for view in exercise.views {
                let definition = exercise.inView(view)
                let plan = plan(for: definition, view: view)
                assertSameAsPortrait(plan, name: "\(exercise.id.rawValue) \(view.rawValue)", mode: .pipeline,
                                     requireCount: false)
                compared += 1
            }
        }
        XCTAssertGreaterThan(compared, 12, "every camera-tracked exercise and view must be compared")
    }
}
