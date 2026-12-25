import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The sheet and column rules in the arrangements the audit renders no sheet in (the workout guide and voice help).
@MainActor
final class HardwareClearanceTests: XCTestCase {
    private func chrome(_ name: String) throws -> WindowChrome {
        try XCTUnwrap(DuoPostureFixtures.named(name)).chrome
    }

    func testAFullHeightSheetKeepsTheStripOfTheClosedDuoAndABottomSheetRunsUnderIt() throws {
        let closed = try chrome("closed")
        XCTAssertEqual(closed.sheetPadding(for: CGRect(x: 0, y: 10, width: 466, height: 668)).trailing, 84)
        XCTAssertEqual(closed.sheetPadding(for: CGRect(x: 0, y: 348, width: 466, height: 330)), EdgeInsets())
    }

    func testATentSheetKeepsItsStripAndStaysAtTheTop() throws {
        let left = try chrome("tentLeft").sheetPadding(for: CGRect(origin: .zero, size: DuoPostures.tentLeft.size))
        XCTAssertEqual(left, EdgeInsets(top: 0, leading: 84, bottom: 0, trailing: 0))
    }

    func testABookCardHoldsItsContentRightOfTheFold() throws {
        let book = try chrome("book")
        let width = try XCTUnwrap(book.cardWidthBesideFold)
        let card = CGRect(x: (book.size.width - width) / 2, y: 100, width: width, height: 400)
        let padding = book.sheetPadding(for: card)
        XCTAssertEqual(card.minX + padding.leading, 495.5, accuracy: 0.5)
        XCTAssertEqual(padding.trailing, 0)
        XCTAssertNil(try chrome("flat").cardWidthBesideFold)
    }

    func testASheetPastASideCameraStepsInOnBothSides() throws {
        let laptop = try chrome("laptop")
        let padding = laptop.sheetPadding(for: CGRect(x: 0, y: 92, width: 669, height: 859))
        XCTAssertEqual(padding.leading, 54, "the camera ends at 62, plus 8, less the 16 pt margin a sheet keeps")
        XCTAssertEqual(padding.trailing, 54)
    }

    func testAScrollViewAcrossTheLaptopFoldEndsAboveIt() throws {
        let laptop = try chrome("laptop")
        XCTAssertEqual(laptop.roomUnderFold(of: CGRect(x: 0, y: 100, width: 669, height: 600)), 244.5)
        XCTAssertEqual(laptop.roomUnderFold(of: CGRect(x: 0, y: 500, width: 669, height: 400)), 0)
        XCTAssertEqual(try chrome("tall").roomUnderFold(of: CGRect(x: 0, y: 100, width: 669, height: 600)), 0)
    }

    func testOrdinaryIPhonesGetNoRoom() throws {
        for name in ["se", "pro", "proMax"] {
            let phone = try chrome(name)
            XCTAssertEqual(phone.sheetPadding(for: CGRect(origin: .zero, size: phone.size)), EdgeInsets(), name)
            XCTAssertEqual(phone.columnPadding(margin: 16), EdgeInsets(), name)
            XCTAssertEqual(phone.drop(toClear: CGRect(x: 0, y: phone.safeInsets.top, width: phone.size.width,
                                                      height: 100)), 0, name)
            XCTAssertNil(phone.cardWidthBesideFold, name)
        }
    }
}
