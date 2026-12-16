import Foundation
import XCTest
@testable import Narrative

final class SceneLibraryTests: XCTestCase {
    func testSampleFixturesLoadWithNoErrorsAndReportThePlaceholder() throws {
        let result = SceneLibrary.load(
            sceneDataByName: ["sample_scene": try NarrativeFixtures.fixtureData("sample_scene.json")],
            storyData: try NarrativeFixtures.fixtureData("story.json")
        )
        XCTAssertFalse(result.hasErrors, "\(result.problems)")
        XCTAssertEqual(result.library.scenes.map(\.id), [SceneID(rawValue: "sample_intro")])
        XCTAssertEqual(result.library.scenes[0].nodes.count, 6)
        XCTAssertEqual(result.library.story.grades.map(\.letter), ["A", "B", "F"])
        XCTAssertEqual(result.library.story.familiarityWeights["recent"], 0.5)
        XCTAssertTrue(result.library.story.placeholder)
        XCTAssertEqual(result.library.releaseProblems, [
            NarrativePlaceholderScene(scene: SceneID(rawValue: "sample_intro"), title: "Sample intro", note: "Draft copy")
        ])
    }

    func testLibraryScenesRunThroughTheRuntimeWhenGivenCharacters() throws {
        let library = try sampleLibrary()
        let mika = NarrativeCharacter(id: CharacterID(rawValue: "mika"), allowedExpressions: [ExpressionID(rawValue: "calm")], defaultExpression: ExpressionID(rawValue: "calm"))
        let script = library.script(id: ScriptID(rawValue: "story"), characters: [mika])
        let validated = try XCTUnwrap(NarrativeScriptValidator.validate(script).validatedScript)
        guard case .stage = NarrativeRuntime(script: validated).start(scene: SceneID(rawValue: "sample_intro")).step else {
            return XCTFail("Expected the sample scene to open on a stage step")
        }
    }

    func testReleaseProblemsIsEmptyWithoutPlaceholdersAndNeverThrows() throws {
        let scene = try sceneJSON(placeholder: false)
        let result = SceneLibrary.load(sceneDataByName: ["a": scene], storyData: storyJSON(order: #"["sample_intro"]"#))
        XCTAssertTrue(result.library.releaseProblems.isEmpty)
        // Broken input still yields a list rather than an error.
        let broken = SceneLibrary.load(sceneDataByName: ["a": Data("nope".utf8)], storyData: Data("nope".utf8))
        XCTAssertTrue(broken.library.releaseProblems.isEmpty)
    }

    func testEveryProblemIsReportedNotJustTheFirst() throws {
        let badScene = #"{"id":"bad","kind":"cutscene","order":1,"title":"Bad","entry":"gone","nodes":[{"type":"choice","id":"c","prompt":"?","options":[]},{"type":"wait","id":"w","seconds":9,"next":"nowhere"},{"type":"end","id":"e"}]}"#
        let undecodable = "{ not json"
        let story = #"{"order":["bad","ghost","bad"],"grades":[{"letter":"B","minimumScore":50},{"letter":"A","minimumScore":90}],"familiarityWeights":{"x":-1}}"#
        let result = SceneLibrary.load(
            sceneDataByName: ["bad": Data(badScene.utf8), "broken": Data(undecodable.utf8)],
            storyData: Data(story.utf8)
        )
        let codes = Set(result.problems.map(\.code))
        let expected: Set<NarrativeIssueCode> = [
            .decoding, .unknownSceneKind, .missingNode, .choicesNotSupported, .valueOutOfRange,
            .duplicateID, .missingScene, .gradesNotSorted, .invalidWeight
        ]
        XCTAssertTrue(expected.isSubset(of: codes), "Missing: \(expected.subtracting(codes)) in \(result.problems)")
        XCTAssertTrue(result.hasErrors)
        XCTAssertTrue(result.problems.contains { $0.code == .decoding && $0.path == "scenes.broken" })
    }

    func testBrokenStoryFileIsReportedAndScenesStillLoad() throws {
        let result = SceneLibrary.load(sceneDataByName: ["a": try sceneJSON(placeholder: false)], storyData: Data("[".utf8))
        XCTAssertTrue(result.problems.contains { $0.code == .decoding && $0.path == "story" })
        XCTAssertEqual(result.library.scenes.count, 1)
    }

    func testDuplicateSceneOrderAcrossFilesIsReported() throws {
        let one = try sceneJSON(id: "one", order: 2)
        let two = try sceneJSON(id: "two", order: 2)
        let result = SceneLibrary.load(sceneDataByName: ["one": one, "two": two], storyData: storyJSON(order: #"["one","two"]"#))
        XCTAssertTrue(result.problems.contains { $0.code == .duplicateSceneOrder })
    }

    func testScenesFollowStoryOrderThenIdAndUnlistedScenesWarn() throws {
        let result = SceneLibrary.load(
            sceneDataByName: [
                "a": try sceneJSON(id: "alpha", order: 1),
                "b": try sceneJSON(id: "beta", order: 2),
                "c": try sceneJSON(id: "gamma", order: 3)
            ],
            storyData: storyJSON(order: #"["gamma","alpha"]"#)
        )
        XCTAssertEqual(result.library.scenes.map(\.id.rawValue), ["gamma", "alpha", "beta"])
        let warning = try XCTUnwrap(result.problems.first { $0.code == .sceneNotInOrder })
        XCTAssertEqual(warning.severity, .warning)
        XCTAssertFalse(result.hasErrors, "\(result.problems)")
    }

    func testGradeRules() throws {
        func problems(grades: String) throws -> [NarrativeIssueCode] {
            let story = #"{"order":[],"grades":\#(grades),"familiarityWeights":{}}"#
            return SceneLibrary.load(sceneDataByName: [:], storyData: Data(story.utf8)).problems.map(\.code)
        }
        XCTAssertEqual(try problems(grades: #"[{"letter":"A","minimumScore":90},{"letter":"F","minimumScore":0}]"#), [])
        XCTAssertEqual(try problems(grades: #"[{"letter":"A","minimumScore":90},{"letter":"B","minimumScore":95},{"letter":"F","minimumScore":0}]"#), [.gradesNotSorted])
        XCTAssertEqual(try problems(grades: #"[{"letter":"A","minimumScore":90},{"letter":"B","minimumScore":90},{"letter":"F","minimumScore":0}]"#), [.gradesNotSorted])
        // Grades no longer need to reach down to 0: a week with no finished set earns no letter.
        XCTAssertEqual(try problems(grades: #"[{"letter":"A","minimumScore":90},{"letter":"B","minimumScore":50}]"#), [])
        XCTAssertEqual(try problems(grades: "[]"), [])
    }

    func testChoiceSceneFileFailsWithChoicesNotSupportedNotDecoding() throws {
        let scene = #"{"id":"c","kind":"intro","order":0,"title":"C","entry":"q","nodes":[{"type":"choice","id":"q","prompt":"?","options":[{"id":"a","text":"A","target":"e"}]},{"type":"end","id":"e"}]}"#
        let result = SceneLibrary.load(sceneDataByName: ["c": Data(scene.utf8)], storyData: storyJSON(order: #"["c"]"#))
        XCTAssertTrue(result.problems.contains { $0.code == .choicesNotSupported && $0.severity == .error })
        XCTAssertFalse(result.problems.contains { $0.code == .decoding })
    }

    func testStoryFlagWithInvalidIDSyntaxIsReportedAtLoad() throws {
        let story = #"{"order":[],"grades":[{"letter":"F","minimumScore":0}],"familiarityWeights":{},"flags":[{"id":"Bad","scope":"player"}]}"#
        let result = SceneLibrary.load(sceneDataByName: [:], storyData: Data(story.utf8))
        XCTAssertTrue(result.problems.contains { $0.code == .invalidIDSyntax && $0.path == "story.flags[0].id" && $0.severity == .error }, "\(result.problems)")
        XCTAssertTrue(result.hasErrors)
    }

    func testDuplicateStoryFlagAcrossScopesIsReportedAtLoad() throws {
        let story = #"{"order":[],"grades":[{"letter":"F","minimumScore":0}],"familiarityWeights":{},"flags":[{"id":"met","scope":"player"},{"id":"met","scope":"loop"}]}"#
        let result = SceneLibrary.load(sceneDataByName: [:], storyData: Data(story.utf8))
        XCTAssertTrue(result.problems.contains { $0.code == .duplicateID && $0.path == "story.flags[1].id" }, "\(result.problems)")
        XCTAssertFalse(result.problems.contains { $0.code == .invalidIDSyntax })
    }

    func testSameUppercaseFlagInBothScopesReportsEveryProblem() throws {
        let story = #"{"order":[],"grades":[{"letter":"F","minimumScore":0}],"familiarityWeights":{},"flags":[{"id":"Bad","scope":"player"},{"id":"Bad","scope":"loop"}]}"#
        let result = SceneLibrary.load(sceneDataByName: [:], storyData: Data(story.utf8))
        XCTAssertEqual(result.problems.filter { $0.code == .invalidIDSyntax }.map(\.path), ["story.flags[0].id", "story.flags[1].id"])
        XCTAssertEqual(result.problems.filter { $0.code == .duplicateID }.map(\.path), ["story.flags[1].id"])
    }

    // MARK: Helpers

    private func sampleLibrary() throws -> SceneLibrary {
        SceneLibrary.load(
            sceneDataByName: ["sample_scene": try NarrativeFixtures.fixtureData("sample_scene.json")],
            storyData: try NarrativeFixtures.fixtureData("story.json")
        ).library
    }

    private func storyJSON(order: String) -> Data {
        Data(#"{"order":\#(order),"grades":[{"letter":"A","minimumScore":90},{"letter":"F","minimumScore":0}],"familiarityWeights":{}}"#.utf8)
    }

    private func sceneJSON(id: String = "sample_intro", order: Int = 1, placeholder: Bool = false) throws -> Data {
        Data(#"{"id":"\#(id)","kind":"progression","order":\#(order),"title":"T","placeholder":\#(placeholder),"entry":"\#(id)_end","nodes":[{"type":"end","id":"\#(id)_end"}]}"#.utf8)
    }
}
