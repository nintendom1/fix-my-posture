import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The workout's five buttons: which are drawn and where a dock puts them.
@MainActor
final class WorkoutButtonsTests: XCTestCase {
    private let five = ["camera.close", "camera.mic", "camera.speaker", "camera.tool.exerciseGuide",
                        "camera.tool.nextSet"]

    /// When pictures are asked for, also writes the screen, with the hardware drawn over it, to build/design/duo/.
    private func buttons(_ fixture: PostureFixture) throws -> [String: CGRect] {
        let result = try SnapshotHost.render(
            WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: fixture.chrome),
            frameId: "workout-buttons-\(fixture.name)", chrome: fixture.chrome)
        if let picture = result.drawn { try write(picture, fixture) }
        return result.records
            .filter { $0.key.hasPrefix("camera.tool.") || ["camera.close", "camera.speaker", "camera.mic"].contains($0.key) }
            .mapValues(\.frame)
    }

    private func write(_ picture: UIImage, _ fixture: PostureFixture) throws {
        let folder = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try DuoHardwareOverlay.compose(picture, chrome: fixture.chrome).pngData()?
            .write(to: folder.appendingPathComponent("buttons-\(fixture.name).png"), options: .atomic)
    }

    func testEveryPostureDrawsTheSameFiveButtons() throws {
        for fixture in DuoPostureFixtures.all {
            XCTAssertEqual(try buttons(fixture).keys.sorted(), five, fixture.name)
        }
    }

    /// The buttons stand in one column in every strip: 44 pt, 10 pt apart, 20 pt or more from the window's edges and
    /// above the bottom safe area, and clear of the clock and the camera. A tent's used to start 2.7 pt from the top.
    func testEveryStripHoldsTheColumnClearOfTheEdges() throws {
        for fixture in DuoPostureFixtures.all {
            guard let strip = fixture.chrome.strip else { continue }
            let chrome = fixture.chrome
            let frames = try buttons(fixture).values.sorted { $0.minY < $1.minY }
            XCTAssertEqual(frames.count, 5, fixture.name)
            let bottom = chrome.size.height - max(20, chrome.safeInsets.bottom)
            for (index, frame) in frames.enumerated() {
                let label = "\(fixture.name) button \(index): \(frame)"
                XCTAssertEqual(frame.width, 44, accuracy: 0.5, label)
                XCTAssertEqual(frame.height, 44, accuracy: 0.5, label)
                XCTAssertEqual(frame.midX, strip.rect.midX, accuracy: 0.5, label)
                XCTAssertGreaterThanOrEqual(frame.minX, 19.5, label)
                XCTAssertLessThanOrEqual(frame.maxX, chrome.size.width - 19.5, label)
                XCTAssertGreaterThanOrEqual(frame.minY, 19.5, label)
                XCTAssertLessThanOrEqual(frame.maxY, bottom + 0.5, label)
                XCTAssertTrue(chrome.clear(frame), label)
                if index > 0 { XCTAssertEqual(frame.minY - frames[index - 1].maxY, 10, accuracy: 0.5, label) }
            }
        }
    }
}
