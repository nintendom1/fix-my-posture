import Foundation

/// What the checker reads, as plain values so tests can make their own.
public struct StoryInput {
    /// Scene files by file name.
    public var scenes: [String: String]
    public var story: Data
    /// Face names with an overlay, by sprite set (`full`, `chibi`).
    public var faces: [String: Set<String>]
    /// `storyMoods` of `music-map.json`: a mood's file name, or nil for silence.
    public var moods: [String: String?]
    public var musicFiles: Set<String>

    public init(scenes: [String: String], story: Data, faces: [String: Set<String>],
                moods: [String: String?], musicFiles: Set<String>) {
        self.scenes = scenes
        self.story = story
        self.faces = faces
        self.moods = moods
        self.musicFiles = musicFiles
    }

    /// Reads the shipped story, art and music from a repository checkout. Nil when `story.json` is not there.
    public static func repository(at root: URL) -> StoryInput? {
        let resources = root.appendingPathComponent("PostureAnalysisApp/Resources")
        let storyFolder = resources.appendingPathComponent("Story")
        guard let story = try? Data(contentsOf: storyFolder.appendingPathComponent("story.json")) else { return nil }
        func names(_ folder: URL) -> [String] {
            (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        }
        let sceneFolder = storyFolder.appendingPathComponent("scenes")
        var scenes: [String: String] = [:]
        for name in names(sceneFolder) where name.hasSuffix(".scene") {
            scenes[name] = try? String(contentsOf: sceneFolder.appendingPathComponent(name), encoding: .utf8)
        }
        var faces: [String: Set<String>] = [:]
        for art in ["full", "chibi"] {
            faces[art] = Set(names(resources.appendingPathComponent("Art/Sprites/\(art)"))
                .filter { $0.hasPrefix("face-") && $0.hasSuffix(".png") }
                .map { String($0.dropFirst(5).dropLast(4)) })
        }
        let music = resources.appendingPathComponent("Music")
        let map = (try? Data(contentsOf: music.appendingPathComponent("music-map.json")))
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let moods = (map?["storyMoods"] as? [String: Any])?.mapValues { $0 as? String } ?? [:]
        return StoryInput(scenes: scenes, story: story, faces: faces, moods: moods, musicFiles: Set(names(music)))
    }
}

public struct StoryProblem: Equatable, CustomStringConvertible {
    public enum Severity: String { case error, warning }

    public let severity: Severity
    public let file: String
    /// Nil when the problem belongs to the whole file.
    public let line: Int?
    public let message: String

    public var description: String {
        "\(file)\(line.map { ":\($0)" } ?? ""): \(severity.rawValue): \(message)"
    }
}
