import Foundation
import XCTest
@testable import Narrative

final class NarrativeValidationTests: XCTestCase {
    func testValidTwoSceneFixtureHasBranchCheckpointJumpAndEnd() throws {
        let result = NarrativeFixtures.load(NarrativeFixtures.twoSceneScript)
        XCTAssertTrue(result.issues.isEmpty, "\(result.issues)")
        let validated = try XCTUnwrap(result.validatedScript)
        XCTAssertEqual(validated.script.scenes.count, 2)
        let nodes = validated.script.scenes.flatMap(\.nodes)
        XCTAssertTrue(nodes.contains { if case .branch = $0 { true } else { false } })
        XCTAssertTrue(nodes.contains { if case .checkpoint = $0 { true } else { false } })
        XCTAssertTrue(nodes.contains { if case .jump = $0 { true } else { false } })
        XCTAssertTrue(nodes.contains { if case .end = $0 { true } else { false } })
    }

    func testEveryValidationIssueCodeAndPath() {
        assertIssue(.decoding, "$", json: "{")

        let unsupported = NarrativeFixtures.twoSceneScript.replacingOccurrences(of: "\"version\": 1", with: "\"version\": 2")
        assertIssue(.unsupportedVersion, "version", json: unsupported)

        let invalidID = NarrativeFixtures.twoSceneScript.replacingOccurrences(of: "\"id\": \"morning_story\"", with: "\"id\": \"\"", range: NarrativeFixtures.twoSceneScript.range(of: "\"id\": \"morning_story\""))
        assertIssue(.invalidIDSyntax, "id", json: invalidID)

        let duplicateExpression = NarrativeFixtures.twoSceneScript.replacingOccurrences(of: "\"allowedExpressions\": [\"calm\", \"happy\"]", with: "\"allowedExpressions\": [\"calm\", \"calm\"]")
        assertIssue(.duplicateID, "characters[0].allowedExpressions[1]", json: duplicateExpression)

        let unknownSpeaker = replacingFirst("\"speaker\": \"mika\"", with: "\"speaker\": \"nobody\"", in: NarrativeFixtures.twoSceneScript)
        assertIssue(.unknownSpeaker, "scenes[0].nodes[0].speaker", json: unknownSpeaker)

        let disallowedExpression = replacingFirst("\"id\": \"intro\", \"speaker\": \"mika\", \"expression\": \"calm\"", with: "\"id\": \"intro\", \"speaker\": \"mika\", \"expression\": \"angry\"", in: NarrativeFixtures.twoSceneScript)
        assertIssue(.disallowedExpression, "scenes[0].nodes[0].expression", json: disallowedExpression)

        let missingScene = replacingFirst("\"scene\": \"outro\"", with: "\"scene\": \"missing\"", in: NarrativeFixtures.twoSceneScript)
        assertIssue(.missingScene, "scenes[0].nodes[5].target.scene", json: missingScene)

        let missingBranch = replacingFirst("\"thenTarget\": \"finish\"", with: "\"thenTarget\": \"missing\"", in: NarrativeFixtures.twoSceneScript)
        assertIssue(.missingBranchTarget, "scenes[0].nodes[2].thenTarget", json: missingBranch)

        let undeclaredFlag = NarrativeFixtures.script(nodes: "[{\"type\":\"setFlag\",\"id\":\"entry\",\"flag\":\"absent\",\"value\":true},{\"type\":\"end\",\"id\":\"done\"}]")
        assertIssue(.undeclaredFlag, "scenes[0].nodes[0].flag", json: undeclaredFlag)

        let unknownFact = replacingFirst("\"fact\": \"workouts_this_week\"", with: "\"fact\": \"unknown_fact\"", in: NarrativeFixtures.twoSceneScript)
        assertIssue(.unknownFact, "scenes[0].nodes[2].condition.fact", json: unknownFact, severity: .warning)

        let unreachable = NarrativeFixtures.script(nodes: "[{\"type\":\"end\",\"id\":\"entry\"},{\"type\":\"end\",\"id\":\"orphan\"}]")
        assertIssue(.unreachableNode, "scenes[0].nodes[1]", json: unreachable, severity: .warning)

        let emptyManifest = NarrativeAssetManifest(portraitsAndExpressions: [], audio: [])
        assertIssue(.missingPortraitAsset, "characters[0].portrait", json: NarrativeFixtures.twoSceneScript, manifest: emptyManifest, severity: .warning)
        assertIssue(.missingExpressionAsset, "characters[0].expressionAssets[0].asset", json: NarrativeFixtures.twoSceneScript, manifest: emptyManifest, severity: .warning)
        assertIssue(.missingAudioAsset, "scenes[0].nodes[0].audio", json: NarrativeFixtures.twoSceneScript, manifest: emptyManifest, severity: .warning)
    }

    // MARK: Choices removed

    func testChoiceNodeFailsValidationWithClearErrorAndDoesNotCrash() throws {
        let nodes = #"[{"type":"choice","id":"entry","prompt":"Pick","options":[{"id":"yes","text":"Yes","target":"done"}]},{"type":"end","id":"done"}]"#
        let result = NarrativeFixtures.load(NarrativeFixtures.script(nodes: nodes))
        XCTAssertNil(result.validatedScript)
        let issue = try XCTUnwrap(result.issues.first { $0.code == .choicesNotSupported })
        XCTAssertEqual(issue.path, "scenes[0].nodes[0].type")
        XCTAssertEqual(issue.severity, .error)
        XCTAssertFalse(result.issues.contains { $0.code == .decoding })
    }

    func testUnknownNodeKindIsReportedNotCrashed() {
        let nodes = #"[{"type":"teleport","id":"entry"},{"type":"end","id":"done"}]"#
        assertIssue(.unknownNodeKind, "scenes[0].nodes[0].type", json: NarrativeFixtures.script(nodes: nodes))
    }

    // MARK: Scene metadata

    func testUnknownSceneKindIsAnError() {
        let json = NarrativeFixtures.script(nodes: #"[{"type":"end","id":"entry"}]"#, sceneExtras: #""kind":"cutscene","order":0,"title":"T","#)
        assertIssue(.unknownSceneKind, "scenes[0].kind", json: json)
    }

    func testEverySceneKindIsAccepted() {
        for kind in ["intro", "progression", "amnesia", "repeatable", "postWorkout", "ending"] {
            let json = NarrativeFixtures.script(nodes: #"[{"type":"end","id":"entry"}]"#, sceneExtras: "\"kind\":\"\(kind)\",\"order\":0,\"title\":\"T\",")
            let result = NarrativeFixtures.load(json)
            XCTAssertTrue(result.issues.isEmpty, "\(kind): \(result.issues)")
        }
    }

    func testDuplicateOrderWithinKindIsAnErrorButDifferentKindsMayShareOrder() {
        func twoScenes(secondKind: String) -> String {
            #"{"version":1,"id":"s","characters":[],"flags":[],"scenes":[{"id":"one","kind":"progression","order":3,"title":"One","entry":"a","nodes":[{"type":"end","id":"a"}]},{"id":"two","kind":"\#(secondKind)","order":3,"title":"Two","entry":"b","nodes":[{"type":"end","id":"b"}]}]}"#
        }
        assertIssue(.duplicateSceneOrder, "scenes[1].order", json: twoScenes(secondKind: "progression"))
        let different = NarrativeFixtures.load(twoScenes(secondKind: "ending"))
        XCTAssertFalse(different.issues.contains { $0.code == .duplicateSceneOrder })
    }

    func testSceneConditionIsValidatedAndPlaceholderMetadataDecodes() throws {
        let json = NarrativeFixtures.script(
            nodes: #"[{"type":"end","id":"entry"}]"#,
            sceneExtras: #""kind":"intro","order":0,"title":"T","placeholder":true,"placeholderNote":"draft","condition":{"type":"flagIsSet","flag":"missing"},"#
        )
        assertIssue(.undeclaredFlag, "scenes[0].condition.flag", json: json)
        let scene = try JSONDecoder().decode(NarrativeScript.self, from: Data(json.utf8)).scenes[0]
        XCTAssertTrue(scene.placeholder)
        XCTAssertEqual(scene.placeholderNote, "draft")
    }

    func testMissingEntryIsReported() {
        let json = NarrativeFixtures.script(nodes: #"[{"type":"end","id":"entry"}]"#)
            .replacingOccurrences(of: "\"entry\":\"entry\"", with: "\"entry\":\"absent\"")
        assertIssue(.missingNode, "scenes[0].entry", json: json)
    }

    // MARK: Stage, music, sound, wait

    func testStageRangesAreCheckedAndUnknownExpressionsAreNot() {
        func stage(backdrop: String = #"{"focus":0.5,"blur":2,"scale":1}"#, sprite: String = #"{"expression":"anything_the_app_owns","x":0,"scale":1,"blur":0}"#, duration: String = "1") -> String {
            NarrativeFixtures.script(nodes: #"[{"type":"stage","id":"entry","backdrop":\#(backdrop),"sprite":\#(sprite),"effect":"flare","duration":\#(duration)},{"type":"end","id":"done"}]"#)
        }
        let valid = NarrativeFixtures.load(stage())
        XCTAssertTrue(valid.issues.isEmpty, "\(valid.issues)")
        XCTAssertNotNil(valid.validatedScript)

        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].backdrop.focus", json: stage(backdrop: #"{"focus":1.5,"blur":0,"scale":1}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].backdrop.blur", json: stage(backdrop: #"{"focus":0,"blur":21,"scale":1}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].backdrop.scale", json: stage(backdrop: #"{"focus":0,"blur":0,"scale":0}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].sprite.x", json: stage(sprite: #"{"expression":"a","x":-1.1}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].sprite.scale", json: stage(sprite: #"{"expression":"a","scale":3.5}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].sprite.scale", json: stage(sprite: #"{"expression":"a","scale":0.4}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].sprite.blur", json: stage(sprite: #"{"expression":"a","blur":-1}"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].duration", json: stage(duration: "5.5"))
    }

    func testRangeBoundariesAreInclusive() {
        let json = NarrativeFixtures.script(nodes: #"[{"type":"stage","id":"entry","backdrop":{"focus":1,"blur":20,"scale":2},"sprite":{"expression":"a","x":1,"scale":3,"blur":20},"duration":5},{"type":"wait","id":"pause","seconds":5},{"type":"end","id":"done"}]"#)
        let result = NarrativeFixtures.load(json)
        XCTAssertTrue(result.issues.isEmpty, "\(result.issues)")
    }

    func testWaitRangeAndUnknownNextTargetsAreErrors() {
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].seconds", json: NarrativeFixtures.script(nodes: #"[{"type":"wait","id":"entry","seconds":6},{"type":"end","id":"done"}]"#))
        assertIssue(.valueOutOfRange, "scenes[0].nodes[0].seconds", json: NarrativeFixtures.script(nodes: #"[{"type":"wait","id":"entry","seconds":-0.5},{"type":"end","id":"done"}]"#))
        for node in [
            #"{"type":"wait","id":"entry","seconds":1,"next":"absent"}"#,
            #"{"type":"music","id":"entry","mood":"warmth","next":"absent"}"#,
            #"{"type":"sound","id":"entry","cue":"c","next":"absent"}"#,
            #"{"type":"stage","id":"entry","backdrop":{},"sprite":{"expression":"a"},"next":"absent"}"#
        ] {
            assertIssue(.missingNode, "scenes[0].nodes[0].next", json: NarrativeFixtures.script(nodes: "[\(node),{\"type\":\"end\",\"id\":\"done\"}]"))
        }
    }

    func testJumpToUnknownNodeAndSceneAreErrors() {
        assertIssue(.missingNode, "scenes[0].nodes[0].target.node", json: NarrativeFixtures.script(nodes: #"[{"type":"jump","id":"entry","target":{"scene":"scene","node":"absent"}},{"type":"end","id":"done"}]"#))
        assertIssue(.missingScene, "scenes[0].nodes[0].target.scene", json: NarrativeFixtures.script(nodes: #"[{"type":"jump","id":"entry","target":{"scene":"nope","node":"done"}},{"type":"end","id":"done"}]"#))
    }

    func testDuplicateNodeIDsAndUnreachableNodesWithNextAreReported() {
        assertIssue(.duplicateID, "scenes[0].nodes[1].id", json: NarrativeFixtures.script(nodes: #"[{"type":"wait","id":"entry","seconds":1},{"type":"end","id":"entry"}]"#))
        // The explicit next skips "skipped", so it is unreachable.
        let skipping = NarrativeFixtures.script(nodes: #"[{"type":"wait","id":"entry","seconds":1,"next":"done"},{"type":"wait","id":"skipped","seconds":1},{"type":"end","id":"done"}]"#)
        assertIssue(.unreachableNode, "scenes[0].nodes[1]", json: skipping, severity: .warning)
    }

    func testUnknownFactIsAWarningAndDoesNotPreventValidatedRuntime() throws {
        let json = replacingFirst("\"fact\": \"workouts_this_week\"", with: "\"fact\": \"unknown_fact\"", in: NarrativeFixtures.twoSceneScript)
        let result = NarrativeFixtures.load(json)
        XCTAssertNotNil(result.validatedScript)
        let issue = try XCTUnwrap(result.issues.first(where: { $0.code == .unknownFact }))
        XCTAssertEqual(issue.severity, .warning)
    }

    func testBlockingCalloutIsRejectedAndFactoryCreatesNonBlockingPresentation() throws {
        let callout = CompanionCallout.make(character: CharacterID(rawValue: "mika"), expression: ExpressionID(rawValue: "calm"), cueID: CueID(rawValue: "stand_tall"), text: "Lift your chest.")
        XCTAssertEqual(callout.character, CharacterID(rawValue: "mika"))
        XCTAssertEqual(callout.expression, ExpressionID(rawValue: "calm"))
        XCTAssertEqual(callout.text, "Lift your chest.")
        XCTAssertEqual(callout.cueID, CueID(rawValue: "stand_tall"))
        XCTAssertEqual(callout.kind, .callout)
        XCTAssertFalse(callout.blocking)
        XCTAssertEqual(callout.dismissal, .auto(seconds: 4))
        XCTAssertTrue(NarrativeScriptValidator.validate(presentation: callout).isEmpty)

        let blocked = CompanionPresentation(character: CharacterID(rawValue: "mika"), expression: ExpressionID(rawValue: "calm"), text: "Lift your chest.", kind: .callout, blocking: true, dismissal: .tap)
        let issue = try XCTUnwrap(NarrativeScriptValidator.validate(presentation: blocked).first)
        XCTAssertEqual(issue.code, .blockingCallout)
        XCTAssertEqual(issue.path, "presentation.blocking")
    }

    private func assertIssue(
        _ code: NarrativeIssueCode,
        _ path: String,
        json: String,
        manifest: NarrativeAssetManifest? = nil,
        severity: NarrativeIssueSeverity = .error
    ) {
        let result = NarrativeFixtures.load(json, manifest: manifest)
        let issue = result.issues.first { $0.code == code && $0.path == path }
        XCTAssertNotNil(issue, "Missing \(code.rawValue) at \(path): \(result.issues)")
        XCTAssertEqual(issue?.severity, severity)
        XCTAssertEqual(result.validatedScript == nil, severity == .error, "Unexpected validation token state for \(code.rawValue) at \(path).")
    }

    private func replacingFirst(_ target: String, with replacement: String, in source: String) -> String {
        guard let range = source.range(of: target) else {
            XCTFail("Fixture did not contain: \(target)")
            return source
        }
        return source.replacingCharacters(in: range, with: replacement)
    }
}
