import Foundation
import XCTest
@testable import Narrative

final class ScreenplayParserTests: XCTestCase {
    private func parse(_ body: String) -> ScreenplayParseResult {
        ScreenplayParser.parse("scene t-1 (repeatable) \"Test\"\n" + body)
    }

    func testLinesAndDirections() throws {
        let result = parse("""
        note: draft
        // comment
        (shocked) She turns.  #a-1
        Her (sad): "Sorry: really."  #a-2
        Me: Wait #1
        \\Her: not a speaker
        random Her (smile):  #a-5
          One
          Two
        [music keep]
        [gym hidden; her shocked x 0.5; jolt 0.3s]
        [gym shown]
        """)
        XCTAssertEqual(result.problems, [])
        let scene = try XCTUnwrap(result.scene)
        XCTAssertTrue(scene.placeholder)
        XCTAssertEqual(scene.entry, NodeID(rawValue: "a-1"))
        XCTAssertEqual(scene.nodes[2], .line(id: NodeID(rawValue: "auto-6"), speaker: CharacterID(rawValue: "me"), expression: nil, text: "Wait #1", audio: nil))
        XCTAssertEqual(scene.nodes[3], .line(id: NodeID(rawValue: "auto-7"), speaker: nil, expression: nil, text: "Her: not a speaker", audio: nil))
        XCTAssertEqual(result.spans[4], ScreenplaySpan(line: 8, endLine: 10, hidden: false))
        guard case let .stage(_, first, _) = scene.nodes[6], case let .stage(_, second, _) = scene.nodes[7] else { return XCTFail("stages") }
        XCTAssertEqual(first.effect, .jolt)
        XCTAssertFalse(first.backdrop.visible)
        XCTAssertTrue(second.backdrop.visible)
        XCTAssertEqual(second.sprite, first.sprite)
        XCTAssertEqual(second.effect, .none)
        XCTAssertEqual(second.duration, 0)
    }

    func testAStageInsideABranchDoesNotCarryOut() throws {
        let scene = try XCTUnwrap(parse("""
        if rough:  #b-1
          [her x 0.5]
        else:
          [her y 1]
        [her size 2]
        """).scene)
        let stages = scene.nodes.compactMap { if case let .stage(_, stage, _) = $0 { stage.sprite } else { nil } }
        XCTAssertEqual(stages.map(\.x), [0.5, 0, 0])
        XCTAssertEqual(stages.map(\.y), [0, 1, 0])
    }

    func testProblemsCarryLineAndColumnAndParsingGoesOn() {
        let result = parse("""
        if rough and pr_reps or pr_weight:
          Hi.
        [wait soon]
        -> nowhere
        Still here.
        else:
        """)
        XCTAssertEqual(result.problems.map(\.line), [2, 4, 5, 7])
        XCTAssertEqual(result.problems[0].column, 22)
        XCTAssertTrue(result.scene?.nodes.contains { if case .line(_, _, _, "Still here.", _) = $0 { true } else { false } } == true)
    }

    func testNeverCrashes() {
        var inputs = ["", "[", "[]", "[;]", "if :", "else:", "== ", "-> ", "random", "random:", "Her:", "#a-1", "scene", "scene (", "scene x (y) \"", "when ((((", "[her x nan]", "[gym zoom inf]", "[wait 1e999s]"]
        inputs.append((0..<200).map { String(repeating: "  ", count: $0) + "if rough:" }.joined(separator: "\n"))
        inputs.append("when " + String(repeating: "(", count: 5000))
        inputs.append("when " + String(repeating: "not ", count: 5000))
        inputs.append("if rough:\n== end-1")
        inputs.append("== a\n-> a")
        inputs.append("if a = 99999999999999999999:\n  x")
        for input in inputs {
            for text in [input, "scene t-1 (repeatable) \"T\"\n" + input] {
                _ = NarrativeTool.run(["parse"], input: { text }, readFile: { _ in nil })
                _ = NarrativeTool.run(["format"], input: { text }, readFile: { _ in nil })
                _ = NarrativeTool.run(["play", "--line", "3"], input: { text }, readFile: { _ in nil })
            }
        }
    }

    func testConditions() throws {
        for text in ["rough", "not rough", "story_workouts > 2", "a != 3 and b <= 4", "flag met or no flag met", "(a or b) and not (c)", "not (a and b)", "(a and b) and c"] {
            var parser = ScreenplayConditionParser(text)
            let condition = try parser.parse().get()
            XCTAssertEqual(ScreenplayConditionParser.describe(condition), text)
        }
    }

    func testParsePlacesValidatorIssuesOnTheNodesLine() throws {
        let output = try object(["parse"], "scene t-1 (repeatable) \"T\"\n[her size 9]\nHi {nope}.\n-> other-scene x-1")
        let problems = try XCTUnwrap(output["problems"] as? [[String: Any]])
        // The jump to another scene is only checked against a story.
        XCTAssertEqual(problems.compactMap { $0["line"] as? Int }, [2, 3])
        XCTAssertEqual(output["ok"] as? Bool, false)
    }

    func testFormatReturnsBrokenTextUntouched() throws {
        let text = "scene t-1 (repeatable) \"T\"\n[wait soon]\n"
        XCTAssertEqual(try object(["format"], text)["text"] as? String, text)
    }

    private func object(_ arguments: [String], _ input: String) throws -> [String: Any] {
        let output = try XCTUnwrap(NarrativeTool.run(arguments, input: { input }, readFile: { _ in nil }))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
    }
}

final class ScreenplayPrinterTests: XCTestCase {
    /// Printing a parsed scene and parsing it again gives the same nodes.
    func testBlocksRoundTrip() throws {
        let source = """
        scene t-1 (repeatable) "Test"
        order 2
        when workouts_this_week >= 3

        if rough:  #b-1
          if pr_reps:  #b-2
            Deep.  #l-1
          Then.  #l-2
        elif pr_weight:  #b-3
          [her x 0.5]  #s-1
        else:
          Other.  #l-3
        == l-4
        After.  #l-4
        -> l-4  #j-1
        if rough:  #b-4
          Last.  #l-5
        else:
          Very last.  #l-6

        """
        let scene = try XCTUnwrap(ScreenplayParser.parse(source).scene)
        let printed = ScreenplayPrinter.print(scene)
        XCTAssertEqual(printed.problems, [])
        XCTAssertEqual(printed.text, source)
        XCTAssertEqual(ScreenplayParser.parse(printed.text).scene, scene)
    }

    func testABranchThatIsNotABlockFallsBackToJumps() throws {
        let nodes: [NarrativeNode] = [
            .branch(id: NodeID(rawValue: "b-1"), condition: .flagIsSet(FlagID(rawValue: "f")), thenTarget: NodeID(rawValue: "l-2"), elseTarget: NodeID(rawValue: "l-1")),
            .line(id: NodeID(rawValue: "l-1"), speaker: nil, expression: nil, text: "One.", audio: nil),
            .end(id: NodeID(rawValue: "e-1")),
            .line(id: NodeID(rawValue: "l-2"), speaker: nil, expression: nil, text: "Two.", audio: nil)
        ]
        let printed = ScreenplayPrinter.print(NarrativeScene(id: SceneID(rawValue: "t-1"), entry: nodes[0].id, nodes: nodes))
        XCTAssertTrue(printed.text.contains("-> l-2"), printed.text)
        XCTAssertTrue(printed.text.contains("== l-2"), printed.text)
        let parsed = ScreenplayParser.parse(printed.text)
        XCTAssertEqual(parsed.problems, [])
        for flag in [true, false] {
            let original = try Playthrough.run(NarrativeScene(id: SceneID(rawValue: "t-1"), entry: nodes[0].id, nodes: nodes), flags: [FlagID(rawValue: "f"): flag])
            XCTAssertEqual(try Playthrough.run(XCTUnwrap(parsed.scene), flags: [FlagID(rawValue: "f"): flag]), original)
        }
    }
}

final class NarrativePreviewTests: XCTestCase {
    private let source = """
    scene t-1 (repeatable) "T"
    [music meeting]
    [gym focus 1]
    random Her (smile):  #r-1
      A
      B
    [workout]
    if rough:
      Her (sad): "Easy."  #l-1
    elif streak_milestone > 0 and first_workout_today:
      Wow {streak_milestone}.  #l-2
    else:
      [sound door]
      Me: Ok.  #l-3
    """

    private func play(_ arguments: [String]) throws -> [String: Any] {
        let output = try XCTUnwrap(NarrativeTool.run(["play"] + arguments, input: { self.source }, readFile: { _ in nil }))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
    }

    private func ids(_ output: [String: Any]) -> [String] {
        (output["boxes"] as? [[String: Any]] ?? []).compactMap { $0["nodeID"] as? String }
    }

    func testBoxes() throws {
        let output = try play(["--picks", #"{"r-1":1}"#])
        let boxes = try XCTUnwrap(output["boxes"] as? [[String: Any]])
        XCTAssertEqual(ids(output), ["r-1", "auto-7", "l-3"])
        XCTAssertEqual(boxes[0]["kind"] as? String, "random")
        XCTAssertEqual(boxes[0]["text"] as? String, "B")
        XCTAssertEqual(boxes[0]["choice"] as? Int, 1)
        XCTAssertEqual(boxes[0]["endLine"] as? Int, 6)
        XCTAssertEqual(boxes[0]["mood"] as? String, "meeting")
        XCTAssertEqual((boxes[0]["transitions"] as? [Any])?.count, 1)
        XCTAssertEqual(boxes[2]["sounds"] as? [String], ["door"])
        XCTAssertTrue(boxes[1]["text"] is NSNull)
    }

    func testLineForcesTheBranchesThatLeadThere() throws {
        let output = try play(["--line", "11"])
        XCTAssertEqual(output["forced"] as? [String: Int], ["first_workout_today": 1, "streak_milestone": 1])
        XCTAssertEqual(ids(output).last, "l-2")
        XCTAssertEqual(output["target"] as? Int, 2)

        let given = try play(["--line", "11", "--facts", #"{"workout_rough":1,"streak_milestone":7,"first_workout_today":1}"#])
        XCTAssertEqual(given["forced"] as? [String: Int], ["workout_rough": 0])

        let direction = try play(["--line", "13"])
        XCTAssertEqual(direction["target"] as? Int, 2)
        XCTAssertEqual(ids(direction).last, "l-3")
    }
}

/// Every step the runtime reports for a scene, in the parts a player can tell apart.
enum Playthrough {
    static func run(_ scene: NarrativeScene, facts: [FactID: Int] = [:], flags: [FlagID: Bool] = [:], picks: [NodeID: Int] = [:]) throws -> [String] {
        let characters = ["companion", "me"].map { id in
            NarrativeCharacter(id: CharacterID(rawValue: id), allowedExpressions: [], defaultExpression: ExpressionID(rawValue: "normal"))
        }
        let declared = flags.keys.map { NarrativeFlag(id: $0, scope: .player) }
        let script = NarrativeScript(id: ScriptID(rawValue: "proof"), characters: characters, flags: declared, scenes: [scene])
        let runtime = NarrativeRuntime(script: NarrativeValidatedScript(previewing: script), facts: NarrativeFacts(values: facts, knownFactIDs: NarrativeFacts.standardFactIDs))
        var result = runtime.resume(NarrativeState(scene: scene.id, node: scene.entry, flags: flags, picks: picks))
        var steps: [String] = []
        for _ in 0..<500 {
            guard let state = result.state else { break }
            let node = state.node.rawValue
            switch result.step {
            case let .line(presentation, _):
                let kind = if case .random = scene.nodes.first(where: { $0.id == state.node }) { "random" } else { "line" }
                // The requested face, read from the node: the runtime swaps it for the default without art.
                var face = "-"
                for candidate in scene.nodes where candidate.id == state.node {
                    switch candidate {
                    case let .line(_, _, expression?, _, _), let .random(_, _, expression?, _): face = expression.rawValue
                    default: break
                    }
                }
                steps.append("\(kind) \(node) \(presentation.character?.rawValue ?? "-") \(face) \(presentation.text ?? "")")
            case let .stage(stage): steps.append("stage \(stage)")
            case let .music(mood): steps.append("music \(mood?.rawValue ?? "keep")")
            case let .sound(cue): steps.append("sound \(cue.rawValue)")
            case let .wait(seconds): steps.append("wait \(seconds)")
            case .workout: steps.append("workout \(node)")
            case .end:
                steps.append("end")
                return steps
            case let .failed(issue):
                XCTFail(issue.message)
                return steps
            }
            result = runtime.advance(from: state)
        }
        XCTFail("The scene did not end")
        return steps
    }
}

enum RepositoryFiles {
    static var root: URL {
        (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    }
    static var scenes: URL { root.appendingPathComponent("PostureAnalysisApp/Resources/Story/scenes") }
}

final class ScreenplayConversionTests: XCTestCase {
    private let ids = ["first-run", "wipe-first", "wipe-again", "daily", "day-7", "camera-demo"]

    private func facts(in condition: NarrativeCondition, into result: inout Set<FactID>) {
        switch condition {
        case let .fact(comparison): result.insert(comparison.fact)
        case let .all(items), let .any(items): items.forEach { facts(in: $0, into: &result) }
        case let .not(item): facts(in: item, into: &result)
        default: XCTFail("The shipped scenes use facts only")
        }
    }

    func testEveryScreenplaySceneStepsLikeItsJSON() throws {
        for id in ids {
            let json = try JSONDecoder().decode(NarrativeScene.self, from: Data(contentsOf: RepositoryFiles.scenes.appendingPathComponent("\(id).json")))
            let parsed = ScreenplayParser.parse(try String(contentsOf: RepositoryFiles.scenes.appendingPathComponent("\(id).scene"), encoding: .utf8))
            XCTAssertEqual(parsed.problems, [], id)
            let text = try XCTUnwrap(parsed.scene, id)
            XCTAssertEqual([text.id.rawValue, text.kind.rawValue, text.title, "\(text.order)", text.placeholderNote ?? ""],
                           [json.id.rawValue, json.kind.rawValue, json.title, "\(json.order)", json.placeholderNote ?? ""])
            XCTAssertEqual(text.placeholder, json.placeholder)
            XCTAssertEqual(text.condition, json.condition)

            var read = Set<FactID>()
            var randoms: [(NodeID, Int)] = []
            for node in json.nodes {
                if case let .branch(_, condition, _, _) = node { facts(in: condition, into: &read) }
                if case let .random(node, _, _, texts) = node { randoms.append((node, texts.count)) }
            }
            let names = read.sorted { $0.rawValue < $1.rawValue }
            var picks: [[NodeID: Int]] = [[:]]
            for (node, count) in randoms {
                picks = picks.flatMap { chosen in (0..<count).map { index in chosen.merging([node: index]) { $1 } } }
            }
            // Each fact off and on (7 counts as "above 0" for the counted ones), plus no facts at all.
            var sets: [[FactID: Int]] = [[:]]
            for mask in 0..<(1 << names.count) {
                var values: [FactID: Int] = [NarrativeFacts.storyWorkoutsID: 3]
                for (bit, name) in names.enumerated() {
                    let counted = name == NarrativeFacts.workoutMilestoneID || name == NarrativeFacts.streakMilestoneID
                    values[name] = mask & (1 << bit) == 0 ? 0 : (counted ? 7 : 1)
                }
                sets.append(values)
            }
            for values in sets {
                for pick in picks {
                    let expected = try Playthrough.run(json, facts: values, picks: pick)
                    let actual = try Playthrough.run(text, facts: values, picks: pick)
                    guard expected == actual else {
                        XCTFail("\(id) differs for \(values) \(pick): \(expected.difference(from: actual))")
                        return
                    }
                }
            }
            let kept = { (scene: NarrativeScene) in
                scene.nodes.filter { switch $0 { case .line, .random, .workout: true; default: false } }.map(\.id)
            }
            XCTAssertEqual(kept(text), kept(json), id)
        }
    }

    func testTheLibraryLoadsScreenplayScenesWithNoProblems() throws {
        var data: [String: Data] = [:]
        for id in ids { data["\(id).scene"] = try Data(contentsOf: RepositoryFiles.scenes.appendingPathComponent("\(id).scene")) }
        let story = try Data(contentsOf: RepositoryFiles.scenes.deletingLastPathComponent().appendingPathComponent("story.json"))
        let result = SceneLibrary.load(sceneDataByName: data, storyData: story)
        XCTAssertEqual(result.problems, [])
        XCTAssertEqual(result.library.scenes.map(\.id.rawValue), ["first-run", "wipe-first", "wipe-again", "daily", "day-7", "camera-demo"])

        data["day-7.scene"] = Data("[wait soon]".utf8)
        XCTAssertTrue(SceneLibrary.load(sceneDataByName: data, storyData: story).hasErrors)
    }
}

final class ScreenplaySyntaxTests: XCTestCase {
    func testEveryExampleParses() {
        for construct in ScreenplaySyntax.constructs {
            let example = construct.example
            let text: String
            if construct.id == "scene" { text = example + "\nHi." }
            else { text = "scene t-1 (repeatable) \"T\"\n\(example)\nAfter." }
            let result = ScreenplayParser.parse(text)
            XCTAssertEqual(result.problems, [], construct.id)
            XCTAssertNotNil(result.scene, construct.id)
        }
    }

    func testEveryFactIsListed() {
        XCTAssertEqual(Set(ScreenplaySyntax.facts.map(\.id)), Set(NarrativeFacts.standardFactIDs.map(\.rawValue)))
        for fact in ScreenplaySyntax.facts {
            XCTAssertEqual(ScreenplayParser.parse("scene t-1 (repeatable) \"T\"\n\(fact.sample)\n  Hi.\nBye.").problems, [], fact.id)
        }
    }

    /// Run with `UPDATE_SYNTAX_DOCS=1` to rewrite the section.
    func testTheDocsSectionIsCurrent() throws {
        let url = RepositoryFiles.root.appendingPathComponent("docs/story.md")
        var docs = try String(contentsOf: url, encoding: .utf8)
        if ProcessInfo.processInfo.environment["UPDATE_SYNTAX_DOCS"] != nil {
            if let start = docs.range(of: ScreenplaySyntax.markdownStart), let end = docs.range(of: ScreenplaySyntax.markdownEnd) {
                docs.replaceSubrange(start.lowerBound..<end.upperBound, with: ScreenplaySyntax.markdown())
            } else {
                docs += "\n" + ScreenplaySyntax.markdown() + "\n"
            }
            try docs.write(to: url, atomically: true, encoding: .utf8)
        }
        XCTAssertTrue(docs.contains(ScreenplaySyntax.markdown()), "docs/story.md is stale: run UPDATE_SYNTAX_DOCS=1 swift test --package-path Packages/Narrative")
    }
}
