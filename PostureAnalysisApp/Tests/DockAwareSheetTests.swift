import XCTest
@testable import PostureAnalysisApp

final class DockAwareSheetTests: XCTestCase {
    func testTheCardEndsAtTheClosedDuosStrip() {
        let layout = DockSheetLayout(leadingInset: 0, trailingInset: 84)
        let card = layout.cardFrame(in: CGSize(width: 466, height: 678))
        XCTAssertTrue(layout.isDocked)
        XCTAssertEqual(card, CGRect(x: 0, y: 0, width: 382, height: 678))
        XCTAssertEqual(card.maxX, 382)
    }

    func testAStripOnTheLeftStartsTheCardAfterIt() {
        let card = DockSheetLayout(leadingInset: 84, trailingInset: 0).cardFrame(in: CGSize(width: 678, height: 466))
        XCTAssertEqual(card, CGRect(x: 84, y: 0, width: 594, height: 466))
    }

    func testNoStripAddsNoPadding() {
        let layout = DockSheetLayout(leadingInset: 0, trailingInset: 0)
        XCTAssertFalse(layout.isDocked)
        XCTAssertEqual(layout.leadingPadding, 0)
        XCTAssertEqual(layout.trailingPadding, 0)
        XCTAssertEqual(layout.cardFrame(in: CGSize(width: 393, height: 852)), CGRect(x: 0, y: 0, width: 393, height: 852))
    }

    func testNegativeInsetsAreIgnored() {
        XCTAssertFalse(DockSheetLayout(leadingInset: -3, trailingInset: -1).isDocked)
    }
}
