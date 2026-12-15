import Foundation
import XCTest
@testable import Narrative

/// The scene-format additions for the story: optional speaker and expression, `{fact}` placeholders, `random`,
/// `workout`, `workout_rough`, `backdrop.visible`, `sprite.y`, music moods and the `jolt` effect.
final class StoryStructureTests: XCTestCase {
    private let characters = #"[{"id":"companion","allowedExpressions":["normal","shocked"],"defaultExpression":"normal","expressionAssets":[]},{"id":"me","allowedExpressions":["normal"],"defaultExpression":"normal","expressionAssets":[]}]"#
    private let scene = SceneID(rawValue: "scene")

    private func load(_ nodes: String) -> NarrativeLoadResult {
        NarrativeFixtures.load(NarrativeFixtures.script(nodes: nodes, characters: characters))
    }

    private func errors(_ nodes: String) -> [NarrativeIssue] {
        load(nodes).issues.filter { $0.severity == .error }
    }

    private func runtime(_ nodes: String, facts: NarrativeFacts = .empty, seed: UInt64 = 0) throws -> NarrativeRuntime {
        let result = load(nodes)
        return NarrativeRuntime(script: try XCTUnwrap(result.validatedScript, "\(result.issues)"), facts: facts, randomSeed: seed)
    }

    private func line(_ result: NarrativeRuntimeResult, file: StaticString = #filePath, line lineNumber: UInt = #line) throws -> CompanionPresentation {
        guard case let .line(presentation, _) = result.step else {
            XCTFail("Expected a line, got \(result.step)", file: file, line: lineNumber)
            throw XCTSkip("no line")
        }
        return presentation
    }

    // MARK: Optional speaker and expression

    func testNarrationLineHasNoSpeakerOrExpression() throws {
        let nodes = #"[{"type":"line","id":"entry","text":"The door opens."},{"type":"end","id":"done"}]"#
        let presentation = try line(try runtime(nodes).start(scene: scene))
        XCTAssertNil(presentation.character)
        XCTAssertNil(presentation.expression)
        XCTAssertNil(presentation.expressionAsset)
        XCTAssertEqual(presentation.text, "The door opens.")
    }

    func testExpressionWithoutSpeakerAndSpeakerWithoutExpressionBothWork() throws {
        let nodes = #"[{"type":"line","id":"entry","expression":"shocked","text":"Oof."},{"type":"line","id":"second","speaker":"me","text":"Hi."},{"type":"end","id":"done"}]"#
        let rt = try runtime(nodes)
        let first = rt.start(scene: scene)
        let narrated = try line(first)
        XCTAssertNil(narrated.character)
        XCTAssertEqual(narrated.expression, ExpressionID(rawValue: "shocked"))
        let spoken = try line(rt.advance(from: try XCTUnwrap(first.state)))
        XCTAssertEqual(spoken.character, CharacterID(rawValue: "me"))
        XCTAssertNil(spoken.expression)
    }

    func testNamedSpeakerStillMustBeDeclaredAndExpressionAllowed() {
        XCTAssertTrue(errors(#"[{"type":"line","id":"entry","speaker":"ghost","text":"x"},{"type":"end","id":"done"}]"#).contains { $0.code == .unknownSpeaker })
        XCTAssertTrue(errors(#"[{"type":"line","id":"entry","speaker":"me","expression":"shocked","text":"x"},{"type":"end","id":"done"}]"#).contains { $0.code == .disallowedExpression })
        XCTAssertTrue(errors(#"[{"type":"line","id":"entry","speaker":"me","text":"ok"},{"type":"end","id":"done"}]"#).isEmpty)
    }

    func testLineNodeRoundTripsWithoutSpeakerOrExpression() throws {
        let node = NarrativeNode.line(id: NodeID(rawValue: "n"), speaker: nil, expression: nil, text: "Hi", audio: nil)
        let decoded = try JSONDecoder().decode(NarrativeNode.self, from: JSONEncoder().encode(node))
        XCTAssertEqual(decoded, node)
    }

    // MARK: Placeholders

    func testKnownPlaceholderIsAcceptedAndUnknownIsAnErrorWithAClearMessage() throws {
        XCTAssertTrue(errors(#"[{"type":"line","id":"entry","text":"I came {story_workouts}."},{"type":"end","id":"done"}]"#).isEmpty)
        let bad = errors(#"[{"type":"line","id":"entry","text":"Hello {nickname}."},{"type":"end","id":"done"}]"#)
        let issue = try XCTUnwrap(bad.first { $0.code == .unknownPlaceholder })
        XCTAssertEqual(issue.path, "scenes[0].nodes[0].text")
        XCTAssertTrue(issue.message.contains("{nickname}"), issue.message)
    }

    func testPlaceholdersInRandomTextsAreValidatedToo() {
        let bad = errors(#"[{"type":"random","id":"entry","texts":["fine","bad {nope}"]},{"type":"end","id":"done"}]"#)
        XCTAssertEqual(bad.filter { $0.code == .unknownPlaceholder }.map(\.path), ["scenes[0].nodes[0].texts[1]"])
    }

    func testPlaceholderIsCheckedAgainstTheHostsKnownFacts() {
        let json = NarrativeFixtures.script(nodes: #"[{"type":"line","id":"entry","text":"{custom_fact}"},{"type":"end","id":"done"}]"#)
        XCTAssertTrue(NarrativeFixtures.load(json).issues.contains { $0.code == .unknownPlaceholder })
        let known = NarrativeFixtures.load(json, knownFacts: [FactID(rawValue: "custom_fact")])
        XCTAssertFalse(known.issues.contains { $0.code == .unknownPlaceholder })
    }

    func testStoryWorkoutsReadsOnceOrNTimesAndNeverBelowOne() throws {
        func shown(_ count: Int) throws -> String? {
            let nodes = #"[{"type":"line","id":"entry","text":"I did it {story_workouts}."},{"type":"end","id":"done"}]"#
            let facts = NarrativeFacts(values: [NarrativeFacts.storyWorkoutsID: count])
            return try line(try runtime(nodes, facts: facts).start(scene: scene)).text
        }
        XCTAssertEqual(try shown(1), "I did it once.")
        XCTAssertEqual(try shown(5), "I did it 5 times.")
        XCTAssertEqual(try shown(0), "I did it once.")
        XCTAssertEqual(try shown(2), "I did it 2 times.")
    }

    func testPlaceholderWithoutAValueIsLeftAsWritten() {
        XCTAssertEqual(NarrativeFacts.empty.fill("a {story_workouts} b"), "a {story_workouts} b")
        XCTAssertEqual(NarrativeFacts.placeholders(in: "{a} and {b}c{"), ["a", "b"])
    }

    // MARK: Random

    func testRandomNeedsAtLeastOneText() {
        XCTAssertTrue(errors(#"[{"type":"random","id":"entry","texts":[]},{"type":"end","id":"done"}]"#).contains { $0.code == .emptyRandomTexts })
        // A missing key decodes as empty rather than failing the whole scene.
        XCTAssertTrue(errors(#"[{"type":"random","id":"entry"},{"type":"end","id":"done"}]"#).contains { $0.code == .emptyRandomTexts })
    }

    func testRandomPickIsSavedInTheStateAndReusedOnResume() throws {
        let nodes = #"[{"type":"random","id":"entry","speaker":"companion","expression":"normal","texts":["one","two","three","four","five"]},{"type":"line","id":"next","text":"after"},{"type":"end","id":"done"}]"#
        let first = try runtime(nodes, seed: 7).start(scene: scene)
        let picked = try line(first).text
        let state = try XCTUnwrap(first.state)
        XCTAssertEqual(state.picks.count, 1)
        // Resume with a runtime that would roll differently: the saved pick wins.
        for seed in UInt64(0)..<20 {
            let resumed = try runtime(nodes, seed: seed).resume(state)
            XCTAssertEqual(try line(resumed).text, picked)
        }
        // The state survives a save and load.
        let restored = try JSONDecoder().decode(NarrativeState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(restored, state)
        XCTAssertEqual(try line(try runtime(nodes, seed: 99).resume(restored)).text, picked)
    }

    func testRandomPickIsDeterministicForASeedAndVariesAcrossSeeds() throws {
        let nodes = #"[{"type":"random","id":"entry","texts":["a","b","c","d"]},{"type":"end","id":"done"}]"#
        var seen = Set<String>()
        for seed in UInt64(0)..<40 {
            let first = try line(try runtime(nodes, seed: seed).start(scene: scene)).text
            let again = try line(try runtime(nodes, seed: seed).start(scene: scene)).text
            XCTAssertEqual(first, again)
            seen.insert(try XCTUnwrap(first))
        }
        XCTAssertEqual(seen, ["a", "b", "c", "d"])
    }

    func testRandomTextsFillPlaceholders() throws {
        let nodes = #"[{"type":"random","id":"entry","texts":["{story_workouts}"]},{"type":"end","id":"done"}]"#
        let facts = NarrativeFacts(values: [NarrativeFacts.storyWorkoutsID: 3])
        XCTAssertEqual(try line(try runtime(nodes, facts: facts).start(scene: scene)).text, "3 times")
    }

    func testAdvancingPastARandomNodeKeepsItsPick() throws {
        let nodes = #"[{"type":"random","id":"entry","texts":["a","b","c"]},{"type":"line","id":"next","text":"after"},{"type":"end","id":"done"}]"#
        let rt = try runtime(nodes, seed: 3)
        let first = rt.start(scene: scene)
        let next = rt.advance(from: try XCTUnwrap(first.state))
        XCTAssertEqual(next.state?.picks, first.state?.picks)
    }

    func testStateFromBeforePicksExistedStillDecodes() throws {
        let json = #"{"scene":"scene","node":"entry","flags":[],"isEnded":false}"#
        let state = try JSONDecoder().decode(NarrativeState.self, from: Data(json.utf8))
        XCTAssertEqual(state.picks, [:])
        let minimal = try JSONDecoder().decode(NarrativeState.self, from: Data(#"{"scene":"scene","node":"entry"}"#.utf8))
        XCTAssertFalse(minimal.isEnded)
    }

    // MARK: Workout

    private let workoutScene = #"""
    [
      {"type":"line","id":"entry","text":"Show me."},
      {"type":"workout","id":"work"},
      {"type":"branch","id":"react","condition":{"type":"fact","fact":"workout_rough","comparison":"equal","value":1},"thenTarget":"rough","elseTarget":"fine"},
      {"type":"line","id":"rough","text":"Rough one.","next":"after"},
      {"type":"jump","id":"skip_fine","target":{"scene":"scene","node":"after"}},
      {"type":"line","id":"fine","text":"Nice one."},
      {"type":"line","id":"after","text":"See you."},
      {"type":"end","id":"done"}
    ]
    """#

    func testWorkoutNodePausesTheSceneAndResumesAfter() throws {
        let rt = try runtime(workoutScene)
        let first = rt.start(scene: scene)
        _ = try line(first)
        let paused = rt.advance(from: try XCTUnwrap(first.state))
        XCTAssertEqual(paused.step, .workout)
        let state = try XCTUnwrap(paused.state)
        XCTAssertEqual(state.node, NodeID(rawValue: "work"))
        // Asking again from the pause stays paused only if the host resumes the same state; advancing moves on.
        XCTAssertEqual(rt.resume(state).step, .workout)
        let after = rt.with(facts: NarrativeFacts(values: [NarrativeFacts.workoutRoughID: 0])).advance(from: state)
        XCTAssertEqual(try line(after).text, "Nice one.")
    }

    func testWorkoutRoughFactSelectsTheReaction() throws {
        let rt = try runtime(workoutScene)
        let state = try XCTUnwrap(rt.advance(from: try XCTUnwrap(rt.start(scene: scene).state)).state)
        let rough = rt.with(facts: NarrativeFacts(values: [NarrativeFacts.workoutRoughID: 1])).advance(from: state)
        XCTAssertEqual(try line(rough).text, "Rough one.")
        let complete = rt.with(facts: NarrativeFacts(values: [NarrativeFacts.workoutRoughID: 0])).advance(from: state)
        XCTAssertEqual(try line(complete).text, "Nice one.")
        // Lines after the reaction play for both results.
        XCTAssertEqual(try line(rt.advance(from: try XCTUnwrap(rough.state))).text, "See you.")
        XCTAssertEqual(try line(rt.advance(from: try XCTUnwrap(complete.state))).text, "See you.")
    }

    func testWorkoutStateSurvivesSaveAndLoad() throws {
        let rt = try runtime(workoutScene)
        let state = try XCTUnwrap(rt.advance(from: try XCTUnwrap(rt.start(scene: scene).state)).state)
        let restored = try JSONDecoder().decode(NarrativeState.self, from: JSONEncoder().encode(state))
        XCTAssertEqual(rt.resume(restored).step, .workout)
    }

    func testOnlyOneWorkoutNodePerScene() {
        let nodes = #"[{"type":"workout","id":"entry"},{"type":"workout","id":"again"},{"type":"end","id":"done"}]"#
        let found = errors(nodes).filter { $0.code == .multipleWorkoutNodes }
        XCTAssertEqual(found.map(\.path), ["scenes[0].nodes[1]"])
        XCTAssertTrue(found[0].message.contains("only one workout"), found[0].message)
    }

    func testWorkoutInsideABranchIsAnError() {
        let nodes = #"""
        [
          {"type":"branch","id":"entry","condition":{"type":"fact","fact":"workouts_this_week","comparison":"equal","value":0},"thenTarget":"work","elseTarget":"skip"},
          {"type":"workout","id":"work","next":"done"},
          {"type":"line","id":"skip","text":"no workout"},
          {"type":"end","id":"done"}
        ]
        """#
        let found = errors(nodes).filter { $0.code == .workoutInBranch }
        XCTAssertEqual(found.map(\.path), ["scenes[0].nodes[1]"])
        XCTAssertTrue(found[0].message.contains("branch"), found[0].message)
    }

    func testWorkoutDeeperInsideOneBranchSideIsAnError() {
        let nodes = #"""
        [
          {"type":"branch","id":"entry","condition":{"type":"fact","fact":"workouts_this_week","comparison":"equal","value":0},"thenTarget":"a","elseTarget":"b"},
          {"type":"line","id":"a","text":"a"},
          {"type":"workout","id":"work","next":"join"},
          {"type":"line","id":"b","text":"b","next":"join"},
          {"type":"line","id":"join","text":"join"},
          {"type":"end","id":"done"}
        ]
        """#
        XCTAssertTrue(errors(nodes).contains { $0.code == .workoutInBranch })
    }

    func testWorkoutBeforeABranchOrAfterItsSidesRejoinIsFine() {
        XCTAssertTrue(errors(workoutScene).isEmpty, "\(errors(workoutScene))")
        let rejoined = #"""
        [
          {"type":"branch","id":"entry","condition":{"type":"fact","fact":"workouts_this_week","comparison":"equal","value":0},"thenTarget":"a","elseTarget":"b"},
          {"type":"line","id":"a","text":"a","next":"work"},
          {"type":"line","id":"b","text":"b"},
          {"type":"workout","id":"work"},
          {"type":"end","id":"done"}
        ]
        """#
        XCTAssertTrue(errors(rejoined).isEmpty, "\(errors(rejoined))")
    }

    func testWorkoutNextMustExist() {
        XCTAssertTrue(errors(#"[{"type":"workout","id":"entry","next":"absent"},{"type":"end","id":"done"}]"#).contains { $0.code == .missingNode })
    }

    // MARK: Backdrop, sprite, music, effect

    private func stage(backdrop: String = "{}", sprite: String = #"{"expression":"normal"}"#, effect: String = "none") -> String {
        "[{\"type\":\"stage\",\"id\":\"entry\",\"backdrop\":\(backdrop),\"sprite\":\(sprite),\"effect\":\"\(effect)\"},{\"type\":\"end\",\"id\":\"done\"}]"
    }

    func testBackdropVisibleDefaultsToTrueAndCanBeFalse() throws {
        XCTAssertTrue(try JSONDecoder().decode(NarrativeBackdrop.self, from: Data("{}".utf8)).visible)
        XCTAssertFalse(try JSONDecoder().decode(NarrativeBackdrop.self, from: Data(#"{"visible":false}"#.utf8)).visible)
        let rt = try runtime(stage(backdrop: #"{"visible":false}"#))
        guard case let .stage(shown) = rt.start(scene: scene).step else { return XCTFail("Expected stage") }
        XCTAssertFalse(shown.backdrop.visible)
    }

    func testSpriteYOnlyLowersHer() throws {
        XCTAssertTrue(errors(stage(sprite: #"{"expression":"normal","y":0}"#)).isEmpty)
        XCTAssertTrue(errors(stage(sprite: #"{"expression":"normal","y":1}"#)).isEmpty)
        XCTAssertTrue(errors(stage(sprite: #"{"expression":"normal","y":0.6}"#)).isEmpty)
        for bad in ["-0.1", "1.1"] {
            let found = errors(stage(sprite: "{\"expression\":\"normal\",\"y\":\(bad)}")).filter { $0.code == .valueOutOfRange }
            XCTAssertEqual(found.map(\.path), ["scenes[0].nodes[0].sprite.y"], bad)
            XCTAssertTrue(found[0].message.contains("never raised"), found[0].message)
        }
        let defaulted = try JSONDecoder().decode(NarrativeSprite.self, from: Data(#"{"expression":"normal"}"#.utf8))
        XCTAssertEqual(defaulted.y, 0)
    }

    func testMusicNodeNamesAMoodAndNilMoodKeepsTheCurrentTrack() throws {
        let rt = try runtime(#"[{"type":"music","id":"entry","mood":"unease"},{"type":"music","id":"keep"},{"type":"music","id":"quiet","mood":"silence"},{"type":"end","id":"done"}]"#)
        let first = rt.start(scene: scene)
        XCTAssertEqual(first.step, .music(mood: MoodID(rawValue: "unease")))
        let second = rt.advance(from: try XCTUnwrap(first.state))
        XCTAssertEqual(second.step, .music(mood: nil))
        XCTAssertEqual(rt.advance(from: try XCTUnwrap(second.state)).step, .music(mood: MoodID(rawValue: "silence")))
    }

    func testMoodMustBeAValidIdentifier() {
        XCTAssertTrue(errors(#"[{"type":"music","id":"entry","mood":"Bad Mood"},{"type":"end","id":"done"}]"#).contains { $0.code == .invalidIDSyntax })
    }

    func testJoltEffectDecodesAndValidates() throws {
        XCTAssertTrue(errors(stage(effect: "jolt")).isEmpty)
        let rt = try runtime(stage(effect: "jolt"))
        guard case let .stage(shown) = rt.start(scene: scene).step else { return XCTFail("Expected stage") }
        XCTAssertEqual(shown.effect, .jolt)
    }

    func testStageRoundTripKeepsNewFields() throws {
        let node = NarrativeNode.stage(
            id: NodeID(rawValue: "s"),
            stage: NarrativeStage(
                backdrop: NarrativeBackdrop(visible: false, focus: 0.2, blur: 4, scale: 1.1),
                sprite: NarrativeSprite(expression: "normal", x: 0.1, y: 0.7),
                effect: .jolt,
                duration: 0.4
            ),
            next: nil
        )
        XCTAssertEqual(try JSONDecoder().decode(NarrativeNode.self, from: JSONEncoder().encode(node)), node)
        let random = NarrativeNode.random(id: NodeID(rawValue: "r"), speaker: CharacterID(rawValue: "me"), expression: nil, texts: ["a"])
        XCTAssertEqual(try JSONDecoder().decode(NarrativeNode.self, from: JSONEncoder().encode(random)), random)
        let workout = NarrativeNode.workout(id: NodeID(rawValue: "w"), next: NodeID(rawValue: "n"))
        XCTAssertEqual(try JSONDecoder().decode(NarrativeNode.self, from: JSONEncoder().encode(workout)), workout)
    }

    // MARK: Story file

    func testStoryGradesNeedNotReachZeroAndSinglePoorSetGradeIsRead() throws {
        let story = #"{"order":[],"grades":[{"letter":"S","minimumScore":7},{"letter":"C","minimumScore":1}],"singlePoorSetGrade":"D"}"#
        let result = SceneLibrary.load(sceneDataByName: [:], storyData: Data(story.utf8))
        XCTAssertTrue(result.problems.isEmpty, "\(result.problems)")
        XCTAssertEqual(result.library.story.singlePoorSetGrade, "D")
    }

    func testStandardFactsIncludeTheStoryFacts() {
        XCTAssertTrue(NarrativeFacts.standardFactIDs.isSuperset(of: [NarrativeFacts.workoutsThisWeekID, NarrativeFacts.storyWorkoutsID, NarrativeFacts.workoutRoughID]))
    }
}
