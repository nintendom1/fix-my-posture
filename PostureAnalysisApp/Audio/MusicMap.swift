import Foundation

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

    let schemaVersion: Int
    let provisional: Bool
    let menuTargetLufs: Double
    let tracks: [String: Track]
    let areas: [String: String]
    let fanfares: [String: Fanfare]
    let unusedSources: [String]

    /// The track key for an area, or nil if the map has no entry for it.
    func trackKey(for area: MusicArea) -> String? {
        areas[area.rawValue]
    }

    func track(for area: MusicArea) -> Track? {
        trackKey(for: area).flatMap { tracks[$0] }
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
