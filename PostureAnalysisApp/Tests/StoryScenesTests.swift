import Narrative
import XCTest
@testable import PostureAnalysisApp

/// The story files the app bundle ships: `Story/story.json`, `Story/scenes/*.scene`, `Story/presentation.json` and the
/// mood table in `Music/music-map.json`. This class checks what the installed bundle itself carries.
final class StoryScenesTests: XCTestCase {
    /// The ids `StoryProgress.StorySceneID` selects, plus the developer-only demo.
    private let storySceneIDs: Set<String> = ["first-run", "wipe-first", "wipe-again", "daily", "day-7"]
    private let developerSceneIDs: Set<String> = ["camera-demo"]
    /// Written, but no selection rule plays them yet.
    private let unplayedSceneIDs: Set<String> = ["day-3"]

    private var storyFolder: URL { Bundle.main.bundleURL.appendingPathComponent("Story") }
    private var musicFolder: URL { Bundle.main.bundleURL.appendingPathComponent("Music") }

    private func json(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any], url.lastPathComponent)
    }

    /// Scenes by file name (without the extension), parsed with no problems.
    private func sceneFiles() throws -> [String: NarrativeScene] {
        let folder = storyFolder.appendingPathComponent("scenes")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".scene") }.sorted()
        var scenes: [String: NarrativeScene] = [:]
        for name in names {
            let parsed = ScreenplayParser.parse(try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8))
            XCTAssertEqual(parsed.problems, [], name)
            scenes[String(name.dropLast(".scene".count))] = try XCTUnwrap(parsed.scene, name)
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
            XCTAssertEqual(scene.id.rawValue, file, "\(file).scene: the id must match the file name")
        }
        XCTAssertEqual(Set(scenes.keys).subtracting(storySceneIDs), developerSceneIDs.union(unplayedSceneIDs))
        XCTAssertTrue(storySceneIDs.isSubset(of: Set(scenes.keys)))
    }

    func testEveryNodeInTheBundleHasARealID() throws {
        for (id, scene) in try sceneFiles() {
            XCTAssertEqual(scene.nodes.map(\.id.rawValue).filter { $0.contains("auto-") }, [], id)
        }
    }

    func testEveryMoodAScenePlaysIsInTheStoryMoodsTable() throws {
        let table = try storyMoods()
        for (id, scene) in try sceneFiles() {
            for case let .music(_, mood?, _) in scene.nodes {
                XCTAssertTrue(table.keys.contains(mood.rawValue), "\(id): mood \(mood.rawValue) is not in storyMoods")
            }
        }
    }

    func testEveryStoryMoodNamesAShippedFileOrNone() throws {
        let table = try storyMoods()
        // The story editor may add moods.
        XCTAssertTrue(Set(table.keys).isSuperset(of: ["arrival", "meeting", "silence", "unease", "warmth"]))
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
            for node in scene.nodes {
                let face: String?
                switch node {
                case let .line(_, _, expression, _, _), let .random(_, _, expression, _): face = expression?.rawValue
                case let .stage(_, stage, _): face = stage.sprite.expression
                default: face = nil
                }
                guard let face else { continue }
                XCTAssertFalse(confident.contains(face), "\(id) \(node.id.rawValue): \(face)")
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
        XCTAssertTrue(files.contains("presentation.json"))
        for id in storySceneIDs.union(developerSceneIDs).union(unplayedSceneIDs) {
            XCTAssertTrue(files.contains("scenes/\(id).scene"), "\(id).scene is not in the bundle")
        }
    }

    /// The crossfade and the reduced fade are shared with other screens, so the app keeps them in code. The editor's
    /// preview reads them from the file.
    func testSharedNumbersMatchThePresentationFile() throws {
        let file = try StoryPresentation.load(bundle: .main)
        XCTAssertEqual(file.music.crossfadeSeconds, MusicTiming.crossfade)
        XCTAssertEqual(file.stage.reducedFadeSeconds, TimelineMath.reducedFadeDuration)
    }

    func testTheBuiltInPresentationNumbersMatchTheFile() throws {
        XCTAssertEqual(try StoryPresentation.load(bundle: .main), StoryPresentation.builtIn)
    }

    private func storyMoods() throws -> [String: String?] {
        let map = try json(musicFolder.appendingPathComponent("music-map.json"))
        let moods = try XCTUnwrap(map["storyMoods"] as? [String: Any])
        return moods.mapValues { $0 as? String }
    }
}
