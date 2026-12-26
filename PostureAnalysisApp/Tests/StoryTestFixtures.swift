import Foundation
import Narrative
import StoryProgress
import XCTest
@testable import PostureAnalysisApp

/// Small made-up scenes and a made-up music map for the story player tests. They are not the shipped story or the
/// shipped music map.
enum StoryTestFixtures {
    /// One scene with every node kind: staging, moods, narration, speech, a random line, a sound, a pause, the
    /// workout, and a reaction that branches on `workout_rough`.
    static let sceneJSON = #"""
    {
      "id": "fixture", "kind": "intro", "order": 0, "title": "Fixture", "entry": "n01",
      "nodes": [
        {"type": "music", "id": "n01", "mood": "arrival"},
        {"type": "stage", "id": "n02", "backdrop": {"visible": false}, "sprite": {"visible": false, "expression": "normal"}},
        {"type": "line", "id": "n03", "text": "I open the glass door."},
        {"type": "music", "id": "n04", "mood": "meeting"},
        {"type": "stage", "id": "n05", "backdrop": {"visible": true, "focus": 1, "scale": 1.05},
         "sprite": {"visible": true, "expression": "normal", "scale": 1}, "effect": "dissolve", "duration": 1},
        {"type": "line", "id": "n06", "speaker": "companion", "expression": "smile", "text": "“Hi there.”"},
        {"type": "random", "id": "n07", "speaker": "me", "texts": ["One.", "Two.", "Three.", "Four."]},
        {"type": "sound", "id": "n08", "cue": "chime"},
        {"type": "wait", "id": "n09", "seconds": 0.5},
        {"type": "stage", "id": "n10", "backdrop": {"visible": true, "focus": 0, "blur": 8},
         "sprite": {"visible": true, "expression": "shocked", "y": 0.5}, "effect": "jolt", "duration": 0.3},
        {"type": "line", "id": "n11", "speaker": "me", "text": "I have been here {story_workouts}."},
        {"type": "line", "id": "n12", "speaker": "companion", "text": "“Go on.”"},
        {"type": "workout", "id": "n13"},
        {"type": "branch", "id": "n14", "condition": {"type": "fact", "fact": "workout_rough", "comparison": "equal", "value": 1},
         "thenTarget": "n15", "elseTarget": "n17"},
        {"type": "music", "id": "n15", "mood": "hush"},
        {"type": "line", "id": "n16", "speaker": "companion", "expression": "laugh", "text": "“Rough one.”"},
        {"type": "jump", "id": "n16j", "target": {"scene": "fixture", "node": "n19"}},
        {"type": "music", "id": "n17", "mood": "warmth"},
        {"type": "line", "id": "n18", "speaker": "companion", "expression": "delighted", "text": "“Good one.”"},
        {"type": "line", "id": "n19", "text": "She is gone."},
        {"type": "end", "id": "n20"}
      ]
    }
    """#

    /// A scene with no workout: Skip ends it.
    static let shortSceneJSON = #"""
    {
      "id": "short", "kind": "progression", "order": 1, "title": "Short", "entry": "s1",
      "nodes": [
        {"type": "line", "id": "s1", "text": "One."},
        {"type": "line", "id": "s2", "text": "Two."},
        {"type": "end", "id": "s3"}
      ]
    }
    """#

    static let storyJSON = #"""
    {"order": ["fixture", "short"], "grades": [{"letter": "S", "minimumScore": 7}], "placeholder": true,
     "speakerNames": {"me": "Me", "companion": null}}
    """#

    static func content() throws -> StoryContent {
        try XCTUnwrap(StoryContent.make(
            sceneData: ["fixture.json": Data(sceneJSON.utf8), "short.json": Data(shortSceneJSON.utf8)],
            storyData: Data(storyJSON.utf8)
        ))
    }

    @MainActor
    static func model(seed: UInt64 = 1, storyWorkouts: Int = 5) throws -> StoryPlayerModel {
        let content = try content()
        return StoryPlayerModel(script: content.script, speakerNames: content.speakerNames,
                                storyWorkouts: storyWorkouts, seed: seed)
    }

    /// A made-up music map: two areas, three moods with tracks, one silent by `null`, one naming a missing track.
    static let musicMapJSON = #"""
    {
      "schemaVersion": 1, "provisional": true, "menuTargetLufs": -23,
      "areas": {"home": "t-home", "story": "t-area"},
      "fanfares": {}, "unusedSources": [],
      "storyMoods": {"arrival": "arrive.mp3", "meeting": "meet.mp3", "warmth": "warm.mp3", "hush": null, "broken": "gone.mp3"},
      "tracks": {
        "t-home": {"file": "home.mp3", "gainDb": -5, "loops": true, "seconds": 20, "sha256": "00"},
        "t-area": {"file": "area.mp3", "gainDb": -5, "loops": true, "seconds": 20, "sha256": "00"},
        "t-arrive": {"file": "arrive.mp3", "gainDb": -5, "loops": true, "seconds": 20, "sha256": "00"},
        "t-meet": {"file": "meet.mp3", "gainDb": -5, "loops": true, "seconds": 20, "sha256": "00"},
        "t-warm": {"file": "warm.mp3", "gainDb": -5, "loops": true, "seconds": 20, "sha256": "00"}
      }
    }
    """#

    static func musicMap() throws -> MusicMap {
        try MusicMap.decode(from: Data(musicMapJSON.utf8))
    }
}

/// Writes review PNGs to `<worktree>/build/agents/p20/snapshots`, found from this file's own path.
enum StorySnapshotOutput {
    static func directory(file: String = #filePath) -> URL {
        URL(fileURLWithPath: file)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("build/agents/p20/snapshots", isDirectory: true)
    }

    /// Only when pictures are asked for (`scripts/orchestrate/pictures.sh`).
    @MainActor
    @discardableResult
    static func write(_ image: UIImage?, name: String) -> URL? {
        guard SnapshotHost.wantsPictures, let image else { return nil }
        let directory = directory()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("\(name).png")
            try image.pngData()?.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
