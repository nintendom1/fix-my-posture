import XCTest
@testable import PostureAnalysisApp

final class MusicCreditsTests: XCTestCase {
    private func notices() throws -> String {
        // PostureAnalysisApp/Tests/MusicCreditsTests.swift -> repo root is three levels up.
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: root.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)
    }

    func testCreditsListBothSources() {
        XCTAssertEqual(MusicCredit.all.map(\.artist), ["Lite Saturation", "juanjo_sound"])
    }

    /// The CC BY-ND licence needs the credit on screen, not only in the notices.
    func testAcknowledgementsShowsTheMusicCredits() throws {
        let view = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Features/Settings/AcknowledgementsView.swift")
        XCTAssertTrue(try String(contentsOf: view, encoding: .utf8).contains("MusicCreditsView()"))
    }

    func testNoticesNameEveryArtistAndURL() throws {
        let text = try notices()
        for credit in MusicCredit.all {
            XCTAssertTrue(text.contains(credit.artist), "notices miss \(credit.artist)")
            if let url = credit.url {
                XCTAssertTrue(text.contains(url.absoluteString), "notices miss \(url)")
            }
        }
    }

    func testOnlyTheCreativeCommonsSourceLinks() {
        XCTAssertNotNil(MusicCredit.all.first { $0.artist == "Lite Saturation" }?.url)
        XCTAssertNil(MusicCredit.all.first { $0.artist == "juanjo_sound" }?.url)
    }

    func testSparklingTwilightCreditStatesTheOwnerDecision() throws {
        let note = try XCTUnwrap(MusicCredit.all.first { $0.artist == "Lite Saturation" }?.note)
        XCTAssertTrue(note.contains("unmodified"))
        XCTAssertTrue(note.contains("synchronized"))
        XCTAssertTrue(note.contains("2026-12-14"))
    }
}
