import Foundation
import XCTest
@testable import StoryProgress

/// The scene files the app ships must be named for the ids the selection rules use.
final class ShippedSceneIDTests: XCTestCase {
    /// Written, but no selection rule plays it yet.
    private let unplayed: Set<String> = ["day-3"]

    func testEveryShippedSceneMatchesAStorySceneIDExceptTheDeveloperDemoAndUnplayedOnes() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // StoryProgressTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // StoryProgress
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repository root
        let story = root.appendingPathComponent("PostureAnalysisApp/Resources/Story")
        let known: Set<String> = StorySceneID.ordinary.union([StorySceneID.daySeven])

        let files = try FileManager.default.contentsOfDirectory(atPath: story.appendingPathComponent("scenes").path)
            .filter { $0.hasSuffix(".scene") }
            .map { String($0.dropLast(".scene".count)) }
        XCTAssertEqual(Set(files).subtracting(known), unplayed.union(["camera-demo"]), "Every other scene file must be named for a StorySceneID")
        XCTAssertTrue(known.isSubset(of: Set(files)), "A StorySceneID has no scene file")

        let data = try Data(contentsOf: story.appendingPathComponent("story.json"))
        let order = try XCTUnwrap((JSONSerialization.jsonObject(with: data) as? [String: Any])?["order"] as? [String])
        XCTAssertEqual(Set(order), Set(files))
        for file in files {
            // This package doesn't link the parser; the header reads `scene <id> (<kind>) "<title>"`.
            let text = try String(contentsOf: story.appendingPathComponent("scenes/\(file).scene"), encoding: .utf8)
            let header = try XCTUnwrap(text.split(separator: "\n").first { $0.hasPrefix("scene ") }, file)
            let id = String(header.split(separator: " ")[1])
            XCTAssertEqual(id, file, "A scene's id must match its file name")
        }
    }
}
