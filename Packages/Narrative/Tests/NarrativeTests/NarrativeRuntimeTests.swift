import Foundation
import XCTest
@testable import Narrative

final class NarrativeRuntimeTests: XCTestCase {
    func testRuntimeStepOrderAndCheckpointSnapshot() throws {
        let validated = try validatedFixture()
        let runtime = NarrativeRuntime(script: validated, facts: NarrativeFacts(values: [FactID(rawValue: "workouts_this_week"): 3]))

        let opening = runtime.start(scene: SceneID(rawValue: "opening"))
        guard case let .line(presentation, fallbacks) = opening.step else { return XCTFail("Expected opening line, got \(opening.step)") }
        XCTAssertEqual(presentation.character, CharacterID(rawValue: "mika"))
        XCTAssertEqual(presentation.expression, ExpressionID(rawValue: "calm"))
        XCTAssertEqual(presentation.expressionAsset, AssetRef(rawValue: "mika_calm"))
        XCTAssertEqual(presentation.text, "Welcome back.")
        XCTAssertEqual(presentation.audio, AudioRef(rawValue: "hello"))
        XCTAssertEqual(presentation.kind, .sceneLine)
        XCTAssertTrue(presentation.blocking)
        XCTAssertEqual(presentation.dismissal, .tap)
        XCTAssertNil(presentation.cueID)
        XCTAssertTrue(fallbacks.isEmpty)
        let openingState = try XCTUnwrap(opening.state)
        XCTAssertEqual(openingState.scene, SceneID(rawValue: "opening"))
        XCTAssertEqual(openingState.node, NodeID(rawValue: "intro"))
        XCTAssertFalse(openingState.isEnded)

        // The checkpoint and the passing branch resolve automatically on the way to "finish".
        let finished = runtime.advance(from: openingState)
        guard case let .line(finish, _) = finished.step else { return XCTFail("Expected finish line, got \(finished.step)") }
        XCTAssertEqual(finish.expression, ExpressionID(rawValue: "happy"))
        XCTAssertEqual(finish.text, "Good work.")
        XCTAssertEqual(finished.state?.node, NodeID(rawValue: "finish"))
        XCTAssertNil(finished.state?.flags[FlagID(rawValue: "met_today")])
        let checkpoint = try XCTUnwrap(finished.checkpoint)
        XCTAssertEqual(checkpoint.id, CheckpointID(rawValue: "after_intro"))
        XCTAssertEqual(checkpoint.node, NodeID(rawValue: "mark"))
        XCTAssertEqual(checkpoint.flags, [:])

        let outro = runtime.advance(from: try XCTUnwrap(finished.state))
        guard case let .line(outroPresentation, _) = outro.step else { return XCTFail("Expected outro line, got \(outro.step)") }
        XCTAssertEqual(outroPresentation.text, "See you soon.")
        XCTAssertEqual(outro.state?.scene, SceneID(rawValue: "outro"))
        let ended = runtime.advance(from: try XCTUnwrap(outro.state))
        XCTAssertEqual(ended.step, .end)
        XCTAssertTrue(try XCTUnwrap(ended.state).isEnded)
        XCTAssertEqual(runtime.advance(from: try XCTUnwrap(ended.state)).step, .end)
    }

    func testFailingBranchSetsFlagBeforeNextLine() throws {
        let runtime = NarrativeRuntime(script: try validatedFixture(), facts: NarrativeFacts(values: [FactID(rawValue: "workouts_this_week"): 1]))
        let opening = runtime.start(scene: SceneID(rawValue: "opening"))
        let next = runtime.advance(from: try XCTUnwrap(opening.state))
        guard case let .line(presentation, _) = next.step else { return XCTFail("Expected line, got \(next.step)") }
        XCTAssertEqual(presentation.text, "Good work.")
        XCTAssertEqual(next.state?.flags[FlagID(rawValue: "met_today")], true)
    }

    func testUnknownFactsEvaluateFalse() throws {
        let json = NarrativeFixtures.twoSceneScript.replacingOccurrences(of: "\"fact\": \"workouts_this_week\"", with: "\"fact\": \"custom_unknown\"")
        let validated = try XCTUnwrap(NarrativeFixtures.load(json).validatedScript)
        let runtime = NarrativeRuntime(script: validated, facts: NarrativeFacts(values: [FactID(rawValue: "custom_unknown"): 9], knownFactIDs: []))
        let opening = runtime.start(scene: SceneID(rawValue: "opening"))
        let next = runtime.advance(from: try XCTUnwrap(opening.state))
        // The false branch sets the flag; a true branch would not.
        XCTAssertEqual(next.state?.flags[FlagID(rawValue: "met_today")], true)
    }

    func testBranchAndJumpCyclesStopAtLimitWithoutChangingInputState() throws {
        let loopJSON = NarrativeFixtures.script(nodes: "[{\"type\":\"branch\",\"id\":\"entry\",\"condition\":{\"type\":\"flagIsSet\",\"flag\":\"seen\"},\"thenTarget\":\"entry\",\"elseTarget\":\"entry\"},{\"type\":\"end\",\"id\":\"unreachable\"}]", flags: "[{\"id\":\"seen\",\"scope\":\"loop\"}]")
        let validated = try XCTUnwrap(NarrativeFixtures.load(loopJSON).validatedScript)
        let runtime = NarrativeRuntime(script: validated, automaticStepLimit: 5)
        let result = runtime.start(scene: SceneID(rawValue: "scene"))
        XCTAssertEqual(result.step.issueCode, .stepLimitExceeded)
        XCTAssertEqual(result.state, NarrativeState(scene: SceneID(rawValue: "scene"), node: NodeID(rawValue: "entry"), flags: [:]))

        let jumpJSON = NarrativeFixtures.script(nodes: "[{\"type\":\"jump\",\"id\":\"entry\",\"target\":{\"scene\":\"scene\",\"node\":\"entry\"}},{\"type\":\"end\",\"id\":\"unreachable\"}]")
        let jumpScript = try XCTUnwrap(NarrativeFixtures.load(jumpJSON).validatedScript)
        let jumpResult = NarrativeRuntime(script: jumpScript, automaticStepLimit: 3).start(scene: SceneID(rawValue: "scene"))
        XCTAssertEqual(jumpResult.step.issueCode, .stepLimitExceeded)
    }

    func testExpressionAndAudioFallbacksAreRecordedOnStep() throws {
        let target = "\"id\": \"intro\", \"speaker\": \"mika\", \"expression\": \"calm\""
        let replacement = "\"id\": \"intro\", \"speaker\": \"mika\", \"expression\": \"happy\""
        let json = NarrativeFixtures.twoSceneScript.replacingOccurrences(of: target, with: replacement, range: NarrativeFixtures.twoSceneScript.range(of: target))
        let manifest = NarrativeAssetManifest(portraitsAndExpressions: [AssetRef(rawValue: "mika_portrait"), AssetRef(rawValue: "mika_calm")], audio: [])
        let validated = try XCTUnwrap(NarrativeFixtures.load(json, manifest: manifest).validatedScript)
        let result = NarrativeRuntime(script: validated, assetManifest: manifest).start(scene: SceneID(rawValue: "opening"))
        guard case let .line(presentation, fallbacks) = result.step else { return XCTFail("Expected line") }
        XCTAssertEqual(presentation.expression, ExpressionID(rawValue: "calm"))
        XCTAssertEqual(presentation.expressionAsset, AssetRef(rawValue: "mika_calm"))
        XCTAssertNil(presentation.audio)
        XCTAssertTrue(fallbacks.contains(.expressionAssetMissing(requested: ExpressionID(rawValue: "happy"), used: ExpressionID(rawValue: "calm"), asset: AssetRef(rawValue: "mika_happy"))))
        XCTAssertTrue(fallbacks.contains(.audioAssetMissing(dropped: AudioRef(rawValue: "hello"))))
    }

    func testCheckpointRoundTripAndInvalidRestore() throws {
        let runtime = NarrativeRuntime(script: try validatedFixture(), facts: NarrativeFacts(values: [FactID(rawValue: "workouts_this_week"): 3]))
        let opening = runtime.start(scene: SceneID(rawValue: "opening"))
        let next = runtime.advance(from: try XCTUnwrap(opening.state))
        let checkpoint = try XCTUnwrap(next.checkpoint)
        let encoded = try JSONEncoder().encode(checkpoint)
        let decoded = try JSONDecoder().decode(NarrativeCheckpoint.self, from: encoded)
        XCTAssertEqual(decoded, checkpoint)
        let restored = runtime.restore(decoded)
        XCTAssertTrue(restored.isValid)
        XCTAssertEqual(restored.state?.scene, checkpoint.scene)
        XCTAssertEqual(restored.state?.node, checkpoint.node)
        XCTAssertEqual(restored.state?.flags, checkpoint.flags)

        let invalid = NarrativeCheckpoint(id: CheckpointID(rawValue: "unknown"), scene: checkpoint.scene, node: checkpoint.node, flags: checkpoint.flags)
        let rejected = runtime.restore(invalid)
        XCTAssertNil(rejected.state)
        XCTAssertEqual(rejected.issues.first?.code, .invalidCheckpoint)
    }

    func testLoopMemoryResetKeepsPlayerFlags() throws {
        let runtime = NarrativeRuntime(script: try validatedFixture())
        let state = NarrativeState(
            scene: SceneID(rawValue: "opening"),
            node: NodeID(rawValue: "intro"),
            flags: [FlagID(rawValue: "met_today"): true, FlagID(rawValue: "loop_seen"): true]
        )
        let reset = state.resettingLoopMemory(in: try validatedFixture().script)
        XCTAssertEqual(reset.flags[FlagID(rawValue: "met_today")], true)
        XCTAssertNil(reset.flags[FlagID(rawValue: "loop_seen")])
        XCTAssertEqual(runtime.advance(from: reset).state?.flags[FlagID(rawValue: "met_today")], true)
    }

    func testIdenticalInputsProduceIdenticalStepsAndStates() throws {
        let script = try validatedFixture()
        let facts = NarrativeFacts(values: [FactID(rawValue: "workouts_this_week"): 3])
        let first = NarrativeRuntime(script: script, facts: facts)
        let second = NarrativeRuntime(script: script, facts: facts)

        let firstStart = first.start(scene: SceneID(rawValue: "opening"))
        let secondStart = second.start(scene: SceneID(rawValue: "opening"))
        XCTAssertEqual(firstStart, secondStart)
        let firstLine = first.advance(from: try XCTUnwrap(firstStart.state))
        let secondLine = second.advance(from: try XCTUnwrap(secondStart.state))
        XCTAssertEqual(firstLine, secondLine)
    }

    // MARK: Stage, music, sound, wait

    func testStageMusicSoundWaitEmitStepsInOrderAndThenEnd() throws {
        let scene = try sampleScene()
        let script = NarrativeScript(id: ScriptID(rawValue: "sample"), characters: [
            NarrativeCharacter(id: CharacterID(rawValue: "mika"), allowedExpressions: [ExpressionID(rawValue: "calm")], defaultExpression: ExpressionID(rawValue: "calm"))
        ], scenes: [scene])
        let validated = try XCTUnwrap(NarrativeScriptValidator.validate(script).validatedScript)
        let runtime = NarrativeRuntime(script: validated)

        let first = runtime.start(scene: scene.id)
        guard case let .stage(stage) = first.step else { return XCTFail("Expected stage, got \(first.step)") }
        XCTAssertEqual(stage.backdrop, NarrativeBackdrop(focus: 0.4, blur: 6, scale: 1.1))
        XCTAssertEqual(stage.sprite.expression, "calm")
        XCTAssertEqual(stage.sprite.art, .full)
        XCTAssertEqual(stage.sprite.x, 0.25)
        XCTAssertEqual(stage.effect, .dissolve)
        XCTAssertEqual(stage.duration, 1.5)

        let music = runtime.advance(from: try XCTUnwrap(first.state))
        XCTAssertEqual(music.step, .music(track: AudioRef(rawValue: "theme_calm")))
        let sound = runtime.advance(from: try XCTUnwrap(music.state))
        XCTAssertEqual(sound.step, .sound(cue: CueID(rawValue: "chime")))
        let wait = runtime.advance(from: try XCTUnwrap(sound.state))
        XCTAssertEqual(wait.step, .wait(seconds: 0.5))
        let line = runtime.advance(from: try XCTUnwrap(wait.state))
        guard case .line = line.step else { return XCTFail("Expected line, got \(line.step)") }
        XCTAssertEqual(runtime.advance(from: try XCTUnwrap(line.state)).step, .end)
    }

    func testExplicitNextOverridesArrayOrderAndNilMusicKeepsTrack() throws {
        let nodes = #"[{"type":"music","id":"entry","track":null,"next":"target"},{"type":"wait","id":"skipped","seconds":1},{"type":"sound","id":"target","cue":"ping"},{"type":"end","id":"done"}]"#
        let validated = try validated(nodes: nodes)
        let runtime = NarrativeRuntime(script: validated)
        let first = runtime.start(scene: SceneID(rawValue: "scene"))
        XCTAssertEqual(first.step, .music(track: nil))
        let second = runtime.advance(from: try XCTUnwrap(first.state))
        XCTAssertEqual(second.step, .sound(cue: CueID(rawValue: "ping")))
        XCTAssertEqual(second.state?.node, NodeID(rawValue: "target"))
    }

    func testCheckpointBeforeStageIsReportedAndStatePersistsThroughCodable() throws {
        let nodes = #"[{"type":"checkpoint","id":"entry","checkpointID":"saved"},{"type":"wait","id":"pause","seconds":2},{"type":"end","id":"done"}]"#
        let runtime = NarrativeRuntime(script: try validated(nodes: nodes))
        let result = runtime.start(scene: SceneID(rawValue: "scene"))
        XCTAssertEqual(result.step, .wait(seconds: 2))
        XCTAssertEqual(result.checkpoint?.id, CheckpointID(rawValue: "saved"))
        let state = try XCTUnwrap(result.state)
        let roundTrip = try JSONDecoder().decode(NarrativeState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(roundTrip, state)
        let stepRoundTrip = try JSONDecoder().decode(NarrativeStep.self, from: JSONEncoder().encode(result.step))
        XCTAssertEqual(stepRoundTrip, result.step)
        let restored = try XCTUnwrap(runtime.restore(try XCTUnwrap(result.checkpoint)).state)
        XCTAssertEqual(runtime.advance(from: restored).step, .wait(seconds: 2))
    }

    func testNodeCodableRoundTripForEveryKind() throws {
        let scene = try sampleScene()
        let data = try JSONEncoder().encode(scene)
        XCTAssertEqual(try JSONDecoder().decode(NarrativeScene.self, from: data), scene)
    }

    private func sampleScene() throws -> NarrativeScene {
        try JSONDecoder().decode(NarrativeScene.self, from: try NarrativeFixtures.fixtureData("sample_scene.json"))
    }

    private func validated(nodes: String) throws -> NarrativeValidatedScript {
        let result = NarrativeFixtures.load(NarrativeFixtures.script(nodes: nodes, characters: NarrativeFixtures.mikaCharacter))
        return try XCTUnwrap(result.validatedScript, "\(result.issues)")
    }

    private func validatedFixture() throws -> NarrativeValidatedScript {
        try XCTUnwrap(NarrativeFixtures.load(NarrativeFixtures.twoSceneScript).validatedScript)
    }
}

extension NarrativeStep {
    var issueCode: NarrativeIssueCode? {
        guard case let .failed(issue) = self else { return nil }
        return issue.code
    }

    var issuePath: String? {
        guard case let .failed(issue) = self else { return nil }
        return issue.path
    }
}
