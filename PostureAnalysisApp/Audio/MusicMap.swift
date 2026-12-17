import Foundation

enum StoryMoodName {
    /// A music node with this mood fades the music out. A node with no mood keeps the track.
    static let silence = "silence"
}

/// Where in the app music plays. Each area names one track in `music-map.json`.
enum MusicArea: String, CaseIterable, Codable {
    case opening
    case home
    case settings
    case routines
    case progress
    case posture
    case workout
    case story
    case amnesia
    case repeatableStory
}

/// Decoded `Resources/Music/music-map.json`: which file plays where, and how loud.
struct MusicMap: Codable, Equatable {
    struct Track: Codable, Equatable {
        let file: String
        let gainDb: Double
        let loops: Bool
        let seconds: Double
        let sha256: String
        /// Exact frames the player schedules after the encoder delay is trimmed (non-looping fanfares only).
        let decodedFrames: Int?
        /// Sample rate of the file, so `decodedFrames / decodedSampleRate` is the exact scheduled duration.
        let decodedSampleRate: Double?

        init(file: String, gainDb: Double, loops: Bool, seconds: Double, sha256: String,
             decodedFrames: Int? = nil, decodedSampleRate: Double? = nil) {
            self.file = file
            self.gainDb = gainDb
            self.loops = loops
            self.seconds = seconds
            self.sha256 = sha256
            self.decodedFrames = decodedFrames
            self.decodedSampleRate = decodedSampleRate
        }

        /// The duration one playback really lasts: exact decoded frames when known, else the rounded manifest seconds.
        var playbackSeconds: Double {
            if let decodedFrames, let decodedSampleRate, decodedSampleRate > 0 {
                return Double(decodedFrames) / decodedSampleRate
            }
            return seconds
        }
    }

    struct Fanfare: Codable, Equatable {
        let track: String
        let plays: Int
        /// The area whose music resumes after the fanfare.
        let then: String
    }

    /// What a story mood plays: the file name of one of the `tracks`, or JSON `null` for no music.
    struct StoryMood: Codable, Equatable {
        let file: String?

        init(file: String?) { self.file = file }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            file = container.decodeNil() ? nil : try container.decode(String.self)
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            if let file { try container.encode(file) } else { try container.encodeNil() }
        }
    }

    let schemaVersion: Int
    let provisional: Bool
    let menuTargetLufs: Double
    let tracks: [String: Track]
    let areas: [String: String]
    let fanfares: [String: Fanfare]
    let unusedSources: [String]
    /// Scenes name a mood, never a file; this table maps each mood to a track. Absent in older maps.
    let storyMoods: [String: StoryMood]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, provisional, menuTargetLufs, tracks, areas, fanfares, unusedSources, storyMoods
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        provisional = try c.decode(Bool.self, forKey: .provisional)
        menuTargetLufs = try c.decode(Double.self, forKey: .menuTargetLufs)
        tracks = try c.decode([String: Track].self, forKey: .tracks)
        areas = try c.decode([String: String].self, forKey: .areas)
        fanfares = try c.decode([String: Fanfare].self, forKey: .fanfares)
        unusedSources = try c.decode([String].self, forKey: .unusedSources)
        storyMoods = try c.decodeIfPresent([String: StoryMood].self, forKey: .storyMoods) ?? [:]
    }

    /// What a story mood asks of the music.
    enum MoodTarget: Equatable {
        /// The mood is not in the table: keep whatever plays.
        case unknown
        /// No music: fade out.
        case silence
        case track(String)
    }

    /// The `silence` mood and a `null` entry both mean no music. An unknown mood, or one naming a file that no
    /// track has, leaves the music alone.
    func target(forMood mood: String) -> MoodTarget {
        if mood == StoryMoodName.silence { return .silence }
        guard let entry = storyMoods[mood] else { return .unknown }
        guard let file = entry.file else { return .silence }
        guard let key = tracks.first(where: { $0.value.file == file })?.key else { return .unknown }
        return .track(key)
    }

    /// The track key for an area, or nil if the map has no entry for it.
    func trackKey(for area: MusicArea) -> String? {
        areas[area.rawValue]
    }

    func track(for area: MusicArea) -> Track? {
        trackKey(for: area).flatMap { tracks[$0] }
    }

    /// The looping tracks worth decoding ahead: those any area or story mood plays. The workout area does not count,
    /// because music is suspended there, but its track stays if another area or a mood plays it.
    var preloadKeys: [String] {
        let areaKeys = areas.filter { $0.key != MusicArea.workout.rawValue }.values
        let moodKeys = storyMoods.values.compactMap { mood in
            tracks.first { $0.value.file == mood.file }?.key
        }
        return Set(areaKeys).union(moodKeys)
            .filter { tracks[$0]?.loops == true }
            .sorted()
    }

    static func decode(from data: Data) throws -> MusicMap {
        try JSONDecoder().decode(MusicMap.self, from: data)
    }

    /// Loads the map from the app bundle (`Music/music-map.json`).
    static func load(bundle: Bundle = .main) throws -> MusicMap {
        guard let url = MusicLibrary.mapURL(bundle: bundle) else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try decode(from: Data(contentsOf: url))
    }
}

/// Finds music files in the app bundle. `Music` is a folder reference, so the files sit at
/// `<bundle>/Music/<file>`, not under `Resources/`.
enum MusicLibrary {
    static let folder = "Music"
    static let mapFileName = "music-map.json"

    static func mapURL(bundle: Bundle = .main) -> URL? {
        url(forFile: mapFileName, bundle: bundle)
    }

    static func url(for track: MusicMap.Track, bundle: Bundle = .main) -> URL? {
        url(forFile: track.file, bundle: bundle)
    }

    private static func url(forFile name: String, bundle: Bundle) -> URL? {
        let candidate = bundle.bundleURL.appendingPathComponent(folder).appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
    }
}
