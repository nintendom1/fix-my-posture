import Foundation
import XCTest
@testable import StoryProgress

/// The scene files the app ships must be named for the ids the selection rules use.
final class ShippedSceneIDTests: XCTestCase {
    func testEveryShippedSceneMatchesAStorySceneIDExceptTheDeveloperDemo() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // StoryProgressTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // StoryProgress
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repository root
        let story = root.appendingPathComponent("PostureAnalysisApp/Resources/Story")
        let known: Set<String> = StorySceneID.ordinary.union([StorySceneID.daySeven])

        let files = try FileManager.default.contentsOfDirectory(atPath: story.appendingPathComponent("scenes").path)
            .filter { $0.hasSuffix(".json") }
            .map { String($0.dropLast(".json".count)) }
        XCTAssertEqual(Set(files).subtracting(known), ["camera-demo"], "Every other scene file must be named for a StorySceneID")
        XCTAssertTrue(known.isSubset(of: Set(files)), "A StorySceneID has no scene file")

        let data = try Data(contentsOf: story.appendingPathComponent("story.json"))
        let order = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["order"] as? [String])
        XCTAssertEqual(Set(order), Set(files))
        for file in files {
            let sceneData = try Data(contentsOf: story.appendingPathComponent("scenes/\(file).json"))
            let id = try XCTUnwrap((JSONSerialization.jsonObject(with: sceneData) as? [String: Any])?["id"] as? String)
            XCTAssertEqual(id, file, "A scene's id must match its file name")
        }
    }
}
