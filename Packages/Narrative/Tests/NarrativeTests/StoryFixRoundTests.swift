import Foundation
import XCTest
@testable import Narrative

/// Review fixes F4 (checkpoints carry random picks) and F5 (branch arms that jump into a workout path).
final class StoryFixRoundTests: XCTestCase {
    private let scene = SceneID(rawValue: "scene")

    private func script(scenes: String) -> String {
        "{\"version\":1,\"id\":\"test_script\",\"characters\":[],\"flags\":[],\"scenes\":\(scenes)}"
    }

    private func issues(_ scenes: String) -> [NarrativeIssue] {
        NarrativeFixtures.load(script(scenes: scenes)).issues.filter { $0.severity == .error }
    }

    // MARK: F4

    func testCheckpointCarriesRandomPicksAndRestoreKeepsThem() throws {
        let nodes = #"[{"type":"random","id":"entry","texts":["a","b","c","d","e"]},{"type":"checkpoint","id":"mark","checkpointID":"after_pick"},{"type":"line","id":"next","text":"after"},{"type":"end","id":"done"}]"#
        let result = NarrativeFixtures.load(NarrativeFixtures.script(nodes: nodes))
        let runtime = NarrativeRuntime(script: try XCTUnwrap(result.validatedScript, "\(result.issues)"), randomSeed: 3)
        let first = runtime.start(scene: scene)
        let pickState = try XCTUnwrap(first.state)
        XCTAssertFalse(pickState.picks.isEmpty)
        let second = runtime.advance(from: pickState)
        let checkpoint = try XCTUnwrap(second.checkpoint)
        XCTAssertEqual(checkpoint.picks, pickState.picks)

        let reloaded = try JSONDecoder().decode(NarrativeCheckpoint.self, from: JSONEncoder().encode(checkpoint))
        let otherSeed = NarrativeRuntime(script: try XCTUnwrap(result.validatedScript), randomSeed: 99)
        XCTAssertEqual(otherSeed.restore(reloaded).state?.picks, pickState.picks)
    }

    func testCheckpointWithoutPicksStillDecodes() throws {
        let json = #"{"id":"after_pick","scene":"scene","node":"mark","flags":[]}"#
        let decoded = try JSONDecoder().decode(NarrativeCheckpoint.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.picks, [:])
    }

    // MARK: F5

    private func crossSceneScenes(elseArm: String, thenArm: String = "go") -> String {
        """
        [
          {"id":"scene","kind":"intro","order":0,"title":"A","entry":"entry","nodes":[
            {"type":"branch","id":"entry","condition":{"type":"fact","fact":"workouts_this_week","comparison":"equal","value":0},"thenTarget":"\(thenArm)","elseTarget":"\(elseArm)"},
            {"type":"jump","id":"go","target":{"scene":"work","node":"w_entry"}},
            {"type":"end","id":"stop"}
          ]},
          {"id":"work","kind":"progression","order":0,"title":"B","entry":"w_entry","nodes":[
            {"type":"workout","id":"w_entry"},
            {"type":"end","id":"w_done"}
          ]}
        ]
        """
    }

    func testBranchArmJumpingIntoAnotherScenesWorkoutIsAnError() {
        XCTAssertTrue(issues(crossSceneScenes(elseArm: "stop")).contains { $0.code == .workoutInBranch })
    }

    func testBothArmsJumpingIntoTheWorkoutSceneIsFine() {
        let scenes = """
        [
          {"id":"scene","kind":"intro","order":0,"title":"A","entry":"entry","nodes":[
            {"type":"branch","id":"entry","condition":{"type":"fact","fact":"workouts_this_week","comparison":"equal","value":0},"thenTarget":"go","elseTarget":"go"},
            {"type":"jump","id":"go","target":{"scene":"work","node":"w_entry"}}
          ]},
          {"id":"work","kind":"progression","order":0,"title":"B","entry":"w_entry","nodes":[
            {"type":"workout","id":"w_entry"},
            {"type":"end","id":"w_done"}
          ]}
        ]
        """
        XCTAssertTrue(issues(scenes).isEmpty, "\(issues(scenes))")
    }
}
