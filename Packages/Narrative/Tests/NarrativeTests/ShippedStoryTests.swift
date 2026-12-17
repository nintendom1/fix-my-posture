import Foundation
import XCTest
@testable import Narrative

/// Loads the story the app ships (`PostureAnalysisApp/Resources/Story`) through `SceneLibrary`. The app project
/// does not link this package yet (`PackageBoundaryTests`), so the check runs here, on the files in the repository.
final class ShippedStoryTests: XCTestCase {
    private var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // NarrativeTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Narrative
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repository root
    }

    private var storyFolder: URL { repositoryRoot.appendingPathComponent("PostureAnalysisApp/Resources/Story") }
    private var musicFolder: URL { repositoryRoot.appendingPathComponent("PostureAnalysisApp/Resources/Music") }

    private func load() throws -> SceneLibraryLoadResult {
        let scenesFolder = storyFolder.appendingPathComponent("scenes")
        var scenes: [String: Data] = [:]
        for file in try FileManager.default.contentsOfDirectory(atPath: scenesFolder.path) where file.hasSuffix(".json") {
            scenes[String(file.dropLast(".json".count))] = try Data(contentsOf: scenesFolder.appendingPathComponent(file))
        }
        return SceneLibrary.load(sceneDataByName: scenes, storyData: try Data(contentsOf: storyFolder.appendingPathComponent("story.json")))
    }

    private func storyMoods() throws -> [String: String?] {
        let data = try Data(contentsOf: musicFolder.appendingPathComponent("music-map.json"))
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let moods = try XCTUnwrap(root["storyMoods"] as? [String: Any])
        return moods.mapValues { $0 as? String }
    }

    func testTheShippedStoryLoadsWithNoProblems() throws {
        let result = try load()
        XCTAssertTrue(result.problems.isEmpty, "\(result.problems)")
        XCTAssertEqual(
            Set(result.library.scenes.map(\.id.rawValue)),
            ["first-run", "wipe-first", "wipe-again", "daily", "day-7", "camera-demo"]
        )
    }

    func testEverySceneIsAnOwnerDraftPlaceholder() throws {
        let library = try load().library
        XCTAssertEqual(library.releaseProblems.count, library.scenes.count)
        XCTAssertTrue(library.releaseProblems.allSatisfy { $0.note == "Owner draft, 2026-12-15" || $0.scene.rawValue == "camera-demo" })
    }

    func testEveryMoodAScenePlaysIsInTheStoryMoodsTable() throws {
        let table = try storyMoods()
        for scene in try load().library.scenes {
            for case let .music(_, mood?, _) in scene.nodes {
                XCTAssertTrue(table.keys.contains(mood.rawValue),"\(scene.id): mood \(mood) is not in storyMoods")
            }
        }
    }

    func testEveryStoryMoodNamesAShippedFileOrNone() throws {
        for (mood, file) in try storyMoods() {
            guard let file else { continue }
            XCTAssertTrue(FileManager.default.fileExists(atPath: musicFolder.appendingPathComponent(file).path), "\(mood) names a missing file: \(file)")
        }
        XCTAssertEqual(try storyMoods().keys.sorted(), ["arrival", "meeting", "silence", "unease", "warmth"])
        XCTAssertNil(try XCTUnwrap(storyMoods()["silence"]))
    }

    func testTheOwnersSceneStructureHoldsTheWorkoutAndReactions() throws {
        let library = try load().library
        for id in ["first-run", "wipe-first", "wipe-again", "daily"] {
            let scene = try XCTUnwrap(library.scene(SceneID(rawValue: id)))
            XCTAssertEqual(scene.nodes.filter { if case .workout = $0 { true } else { false } }.count, 1, id)
        }
        for id in ["first-run", "wipe-first"] {
            let scene = try XCTUnwrap(library.scene(SceneID(rawValue: id)))
            XCTAssertTrue(scene.nodes.contains { if case .branch = $0 { true } else { false } }, "\(id) needs the rough/complete branch")
        }
        let daily = try XCTUnwrap(library.scene(SceneID(rawValue: "daily")))
        XCTAssertEqual(daily.nodes.filter { if case .random = $0 { true } else { false } }.count, 2)
    }

    /// The app's own lines are marked `extra` so the fidelity check can leave them out. They sit only in `daily` and
    /// the wipe scenes, and every node that reads or shows one of their facts is marked.
    func testExtraNodesAreMarkedAndSitOnlyInTheDailyAndWipeScenes() throws {
        let extraFacts = NarrativeFacts.extraFactIDs.map(\.rawValue)
        for scene in try load().library.scenes {
            let id = scene.id.rawValue
            let data = try Data(contentsOf: storyFolder.appendingPathComponent("scenes/\(id).json"))
            let root = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            let nodes = try XCTUnwrap(root["nodes"] as? [[String: Any]])
            let extra = nodes.filter { $0["extra"] as? Bool == true }
            XCTAssertEqual(!extra.isEmpty, ["daily", "wipe-first", "wipe-again"].contains(id), id)
            for node in nodes where node["extra"] as? Bool != true {
                let text = String(decoding: try JSONSerialization.data(withJSONObject: node), as: UTF8.self)
                XCTAssertFalse(extraFacts.contains { text.contains($0) }, "\(id) \(node["id"] ?? "?") is not marked")
            }
        }
    }

    func testThePlayerLinesUseTheMeSpeakerAndHerLinesTheCompanion() throws {
        for scene in try load().library.scenes {
            for case let .line(_, speaker?, _, _, _) in scene.nodes {
                XCTAssertTrue(["me", "companion"].contains(speaker.rawValue), "\(scene.id): speaker \(speaker)")
            }
        }
    }
}
