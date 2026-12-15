import AVFoundation
import CryptoKit
import XCTest
@testable import PostureAnalysisApp

final class MusicMapTests: XCTestCase {
    private let expectedFiles: Set<String> = [
        "Lite Saturation - Sparkling Twilight (Background Piano Instrumental).mp3",
        "Loading (juanjo_sound).mp3",
        "Loading 2 (juanjo_sound).mp3",
        "castle grounds (juanjo_sound).mp3",
        "hopeful flute eventually (juanjo_sound).mp3",
        "low fi (juanjo_sound).mp3",
        "random house joint (juanjo_sound).mp3",
        "rom hack (juanjo_sound).mp3",
        "try to rebuild (juanjo_sound).mp3"
    ]

    private func loadMap() throws -> MusicMap {
        try MusicMap.load(bundle: .main)
    }

    func testMapDecodes() throws {
        let map = try loadMap()
        XCTAssertEqual(map.schemaVersion, 1)
        XCTAssertEqual(map.tracks.count, 9)
    }

    func testEveryTrackFileExistsAndMatchesItsHash() throws {
        let map = try loadMap()
        for (key, track) in map.tracks {
            let url = try XCTUnwrap(MusicLibrary.url(for: track, bundle: .main), "\(key) missing from bundle")
            let digest = SHA256.hash(data: try Data(contentsOf: url))
            let hex = digest.map { String(format: "%02x", $0) }.joined()
            XCTAssertEqual(hex, track.sha256, "\(key) hash")
        }
    }

    /// The fanfares' exact scheduled lengths are measured on the shipped files: decoded frames minus the 31 ms
    /// encoder delay the player trims (1,367 frames at 44.1 kHz).
    func testFanfareDecodedFramesMatchTheShippedFiles() throws {
        let map = try loadMap()
        for name in map.fanfares.keys {
            let fanfare = try XCTUnwrap(map.fanfares[name])
            let track = try XCTUnwrap(map.tracks[fanfare.track])
            let url = try XCTUnwrap(MusicLibrary.url(for: track, bundle: .main))
            let file = try AVAudioFile(forReading: url)
            let rate = file.processingFormat.sampleRate
            XCTAssertEqual(track.decodedSampleRate, rate, "\(name) sample rate")
            let kept = MusicLoopTiming.keptFrames(totalFrames: Int(file.length), sampleRate: rate)
            XCTAssertEqual(track.decodedFrames, kept, "\(name) decoded frames")
            XCTAssertEqual(track.playbackSeconds, Double(kept) / rate, accuracy: 1e-9)
        }
    }

    func testEveryAreaNamesAKnownTrack() throws {
        let map = try loadMap()
        for area in MusicArea.allCases {
            let key = try XCTUnwrap(map.trackKey(for: area), "\(area) has no entry")
            XCTAssertNotNil(map.tracks[key], "\(area) names unknown track \(key)")
            XCTAssertNotNil(map.track(for: area))
        }
        for (name, key) in map.areas {
            XCTAssertNotNil(MusicArea(rawValue: name), "map area \(name) is not a MusicArea")
            XCTAssertNotNil(map.tracks[key])
        }
    }

    func testFanfaresNameKnownTracksAndAreas() throws {
        let map = try loadMap()
        for (name, fanfare) in map.fanfares {
            XCTAssertNotNil(map.tracks[fanfare.track], "\(name) track")
            XCTAssertNotNil(MusicArea(rawValue: fanfare.then), "\(name) then")
        }
    }

    func testTheNineListedFilesAreTheOnlyAudioInTheMusicFolder() throws {
        let map = try loadMap()
        XCTAssertEqual(Set(map.tracks.values.map(\.file)), expectedFiles)
        let folder = Bundle.main.bundleURL.appendingPathComponent(MusicLibrary.folder)
        let audio = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { $0.lowercased().hasSuffix(".mp3") }
        XCTAssertEqual(Set(audio), expectedFiles)
    }

    func testEveryRouteMapsToAnAreaInTheMap() throws {
        let map = try loadMap()
        let id = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let exercise = ExerciseID(rawValue: "shoulder_press")
        // One sample per AppRoute case; `AppRoute.musicArea` has no default, so a new case also fails to compile.
        let expected: [(AppRoute, MusicArea)] = [
            (.train, .home), (.workoutComplete, .home), (.settings, .settings),
            (.routines, .routines), (.routine(id: id), .routines), (.routineEditor(id: nil), .routines),
            (.library, .routines), (.exercise(id: exercise), .routines),
            (.workout(exerciseID: nil, routineID: nil), .workout), (.todaySession, .workout),
            (.calibration, .workout), (.progress, .progress), (.history, .progress),
            (.posture, .posture), (.postureHistory, .posture), (.assessment(id: id), .posture),
            (.livePostureCheck, .posture), (.photoAssessment(view: .front), .posture),
            (.capturePosturePhoto(view: .front), .posture), (.importPosturePhoto(view: .front), .posture)
        ]
        for (route, area) in expected {
            XCTAssertEqual(route.musicArea, area, "\(route)")
            XCTAssertNotNil(map.track(for: route.musicArea), "\(route) has no track")
        }
    }
}
