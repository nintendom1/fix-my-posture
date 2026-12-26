import Foundation
import XCTest
@testable import StoryCheck

/// F4. The checker mirrors the app's `MusicMap.target(forMood:)`; both sides are held to one fixture.
final class MusicRuleTests: XCTestCase {
    private func input(mood: String, map: Data) -> StoryInput {
        var input = StoryCheckerTests().story([
            "daily.scene": "scene daily (repeatable) \"T\"\n[music \(mood)]  #dy-1\n[workout]  #dy-2\n[end]  #dy-3\n"
        ])
        input.read(musicMap: map)
        input.musicFiles = ["calm.mp3", "orphan.mp3"]
        return input
    }

    func testAMoodPassesOnlyWhenTheAppWouldPlayOrSilenceIt() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("Fixtures/music-moods.json")
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let map = try JSONSerialization.data(withJSONObject: XCTUnwrap(fixture["map"]))
        let outcomes = try XCTUnwrap(fixture["outcomes"] as? [String: String])
        XCTAssertEqual(Set(outcomes.values), ["track", "silence", "unknown"])
        for (mood, outcome) in outcomes {
            let problems = StoryChecker.check(input(mood: mood, map: map)).problems
            XCTAssertEqual(problems.isEmpty, outcome != "unknown", "\(mood): \(problems)")
        }
    }

    /// The app cannot decode such a map at all, so it plays no story music.
    func testAMoodThatIsNeitherAFileNorNullIsAnError() {
        let map = Data(#"{"tracks": {}, "storyMoods": {"calm": 3}}"#.utf8)
        XCTAssertEqual(StoryChecker.check(input(mood: "calm", map: map)).problems.map(\.description),
                       ["music-map.json: error: storyMoods \"calm\" must be a file name or null."])
    }
}
