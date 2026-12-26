import Foundation
import XCTest
@testable import Narrative

/// Loads the story the app ships (`PostureAnalysisApp/Resources/Story`) through `SceneLibrary`,
/// from the files in the repository.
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
        for file in try FileManager.default.contentsOfDirectory(atPath: scenesFolder.path) where file.hasSuffix(".scene") {
            scenes[file] = try Data(contentsOf: scenesFolder.appendingPathComponent(file))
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
            ["first-run", "wipe-first", "wipe-again", "daily", "day-7", "camera-demo", "day-3"]
        )
    }

    /// A generated id moves with its line number, so a saved visit would lose its place.
    func testEveryShippedNodeHasARealID() throws {
        for scene in try load().library.scenes {
            XCTAssertEqual(scene.nodes.map(\.id.rawValue).filter { $0.contains("auto-") }, [], scene.id.rawValue)
        }
    }

    func testEverySceneIsAnOwnerDraftPlaceholder() throws {
        let otherNotes = ["day-3": "New scene, not played yet"]
        let library = try load().library
        XCTAssertEqual(library.releaseProblems.count, library.scenes.count)
        XCTAssertTrue(library.releaseProblems.allSatisfy { 
            $0.scene.rawValue == "camera-demo" || $0.note == otherNotes[$0.scene.rawValue] ?? "Owner draft, 2026-12-15"
        })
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
        // The story editor may add moods.
        XCTAssertTrue(Set(try storyMoods().keys).isSuperset(of: ["arrival", "meeting", "silence", "unease", "warmth"]))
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

    func testThePlayerLinesUseTheMeSpeakerAndHerLinesTheCompanion() throws {
        for scene in try load().library.scenes {
            for case let .line(_, speaker?, _, _, _) in scene.nodes {
                XCTAssertTrue(["me", "companion"].contains(speaker.rawValue), "\(scene.id): speaker \(speaker)")
            }
        }
    }
}
