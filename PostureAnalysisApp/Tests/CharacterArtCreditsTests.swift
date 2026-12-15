import XCTest
@testable import PostureAnalysisApp

final class CharacterArtCreditsTests: XCTestCase {
    func testBothSpriteAuthorsAreCredited() {
        let authors = Set(CharacterArtCredits.all.map(\.author))
        XCTAssertEqual(authors, ["dicortesia", "Sutemo"])
        for credit in CharacterArtCredits.all {
            XCTAssertEqual(credit.sourceURL.scheme, "https")
            XCTAssertFalse(credit.terms.isEmpty)
        }
    }

    /// A shipped character asset family must have an in-app credit and a notice entry.
    func testShippedPortraitsAreCreditedInNotices() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let notices = try String(contentsOf: root.appendingPathComponent("THIRD_PARTY_NOTICES.md"), encoding: .utf8)
        for credit in CharacterArtCredits.all {
            XCTAssertTrue(notices.contains(credit.author), "\(credit.author) missing from THIRD_PARTY_NOTICES.md")
            XCTAssertTrue(notices.contains(credit.sourceURL.absoluteString),
                          "\(credit.sourceURL) missing from THIRD_PARTY_NOTICES.md")
        }
        XCTAssertFalse(notices.contains("No portrait ships"))
    }
}
