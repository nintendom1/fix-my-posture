import XCTest
@testable import PostureAnalysisApp

/// The story files the app bundle ships: `Story/story.json`, `Story/scenes/*.json` and the mood table in
/// `Music/music-map.json`. The app does not link the Narrative and StoryProgress packages yet, so the checks that need
/// `SceneLibrary` (zero validation problems) and `StorySceneID` run in `ShippedStoryTests` and `ShippedSceneIDTests`
/// inside those packages. This class checks what the installed bundle itself carries, with plain JSON.
final class StoryScenesTests: XCTestCase {
    /// The ids `StoryProgress.StorySceneID` selects, plus the developer-only demo.
    private let storySceneIDs: Set<String> = ["first-run", "wipe-first", "wipe-again", "daily", "day-7"]
    private let developerSceneIDs: Set<String> = ["camera-demo"]

    private var storyFolder: URL { Bundle.main.bundleURL.appendingPathComponent("Story") }
    private var musicFolder: URL { Bundle.main.bundleURL.appendingPathComponent("Music") }

    private func json(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any], url.lastPathComponent)
    }

    private func sceneFiles() throws -> [String: [String: Any]] {
        let folder = storyFolder.appendingPathComponent("scenes")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()
        var scenes: [String: [String: Any]] = [:]
        for name in names {
            scenes[String(name.dropLast(".json".count))] = try json(folder.appendingPathComponent(name))
        }
        return scenes
    }

    func testStoryAndEverySceneInTheOrderAreInTheBundle() throws {
        let story = try json(storyFolder.appendingPathComponent("story.json"))
        let order = try XCTUnwrap(story["order"] as? [String])
        let scenes = try sceneFiles()
        XCTAssertEqual(Set(order), Set(scenes.keys), "Every scene file is listed in story.json and the other way round")
        XCTAssertEqual(order.count, Set(order).count, "A scene is listed twice")
    }

    func testEverySceneIdMatchesAStorySceneIDOrIsTheDeveloperDemo() throws {
        let scenes = try sceneFiles()
        for (file, scene) in scenes {
            XCTAssertEqual(scene["id"] as? String, file, "\(file).json: the id must match the file name")
        }
        XCTAssertEqual(Set(scenes.keys).subtracting(storySceneIDs), developerSceneIDs)
        XCTAssertTrue(storySceneIDs.isSubset(of: Set(scenes.keys)))
    }

    func testEveryMoodAScenePlaysIsInTheStoryMoodsTable() throws {
        let table = try storyMoods()
        for (id, scene) in try sceneFiles() {
            for node in try XCTUnwrap(scene["nodes"] as? [[String: Any]]) where node["type"] as? String == "music" {
                guard let mood = node["mood"] as? String else { continue }
                XCTAssertTrue(table.keys.contains(mood), "\(id): mood \(mood) is not in storyMoods")
            }
        }
    }

    func testEveryStoryMoodNamesAShippedFileOrNone() throws {
        let table = try storyMoods()
        XCTAssertEqual(table.keys.sorted(), ["arrival", "meeting", "silence", "unease", "warmth"])
        for (mood, file) in table {
            guard let file else {
                XCTAssertEqual(mood, "silence", "Only silence has no track")
                continue
            }
            XCTAssertTrue(FileManager.default.fileExists(atPath: musicFolder.appendingPathComponent(file).path), "\(mood): \(file) is not in the bundle")
        }
    }

    /// She is timid and unsure: no smug, teasing or confident face in any scene a player sees.
    func testNoStorySceneGivesHerAConfidentOrTeasingFace() throws {
        let confident: Set<String> = ["smug", "laugh", "delighted", "angry", "annoyed"]
        for (id, scene) in try sceneFiles() where storySceneIDs.contains(id) {
            for node in try XCTUnwrap(scene["nodes"] as? [[String: Any]]) {
                let face = node["expression"] as? String ?? (node["sprite"] as? [String: Any])?["expression"] as? String
                guard let face else { continue }
                XCTAssertFalse(confident.contains(face), "\(id) \(node["id"] ?? "?"): \(face)")
            }
        }
    }

    func testStoryAndMusicFoldersSitInTheBundleAndNothingIsNamedResourcesAtTheTop() throws {
        var isFolder: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: storyFolder.path, isDirectory: &isFolder) && isFolder.boolValue)
        let top = try FileManager.default.contentsOfDirectory(atPath: Bundle.main.bundleURL.path)
        XCTAssertFalse(top.contains("Resources"), "A top-level Resources folder keeps the app from installing")
        XCTAssertTrue(top.contains("Story"))
        XCTAssertTrue(top.contains("Music"))
        XCTAssertTrue(top.contains("Art"))
    }

    func testEveryStoryFileIsInTheBundleAsAFolderReference() throws {
        // `Story` is a folder reference, so every file under Resources/Story ships without being listed one by one.
        let files = try FileManager.default.subpathsOfDirectory(atPath: storyFolder.path)
        XCTAssertTrue(files.contains("story.json"))
        for id in storySceneIDs.union(developerSceneIDs) {
            XCTAssertTrue(files.contains("scenes/\(id).json"), "\(id).json is not in the bundle")
        }
    }

    private func storyMoods() throws -> [String: String?] {
        let map = try json(musicFolder.appendingPathComponent("music-map.json"))
        let moods = try XCTUnwrap(map["storyMoods"] as? [String: Any])
        return moods.mapValues { $0 as? String }
    }
}
