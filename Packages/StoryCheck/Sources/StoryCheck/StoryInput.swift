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
    /// The file of every track in `music-map.json`.
    public var trackFiles: Set<String> = []
    /// Moods whose value is neither a file name nor null.
    public var malformedMoods: Set<String> = []
    public var musicFiles: Set<String>

    public init(scenes: [String: String], story: Data, faces: [String: Set<String>],
                moods: [String: String?], musicFiles: Set<String>) {
        self.scenes = scenes
        self.story = story
        self.faces = faces
        self.moods = moods
        self.musicFiles = musicFiles
    }

    mutating func read(musicMap data: Data) {
        let map = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let entries = map?["storyMoods"] as? [String: Any] ?? [:]
        moods = entries.mapValues { $0 as? String }
        malformedMoods = Set(entries.filter { !($0.value is String || $0.value is NSNull) }.keys)
        let tracks = map?["tracks"] as? [String: Any] ?? [:]
        trackFiles = Set(tracks.values.compactMap { ($0 as? [String: Any])?["file"] as? String })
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
        var input = StoryInput(scenes: scenes, story: story, faces: faces, moods: [:], musicFiles: Set(names(music)))
        if let map = try? Data(contentsOf: music.appendingPathComponent("music-map.json")) { input.read(musicMap: map) }
        return input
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
