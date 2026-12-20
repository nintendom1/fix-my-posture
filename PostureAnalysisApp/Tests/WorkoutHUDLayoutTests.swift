import CoreGraphics
import XCTest
@testable import PostureAnalysisApp

final class WorkoutHUDLayoutTests: XCTestCase {
    func testBottomClearanceIsTheLongStandingValue() {
        XCTAssertEqual(WorkoutHUDLayout.bottomControlsClearance, 196)
    }

    func testClassicRegionsFillTheScreenWithNoDock() {
        let regions = WorkoutHUDLayout.classic.regions(in: CGSize(width: 393, height: 852))
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 393, height: 852))
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 0, width: 393, height: 852))
        XCTAssertNil(regions.dock)
    }

    func testToolbarCentreWhenVisibleAndHidden() {
        let size = CGSize(width: 393, height: 852)
        XCTAssertEqual(WorkoutHUDLayout.classic.toolbarCenter(in: size, isVisible: true), CGPoint(x: 357, y: 424))
        XCTAssertEqual(WorkoutHUDLayout.classic.toolbarCenter(in: size, isVisible: false), CGPoint(x: 365, y: 424))
    }

    func testClassicInsets() {
        let layout = WorkoutHUDLayout.classic
        XCTAssertEqual(layout.topInset, 4)
        XCTAssertEqual(layout.tooHardLeading, 20)
        XCTAssertEqual(layout.topScrimHeight, 220)
        XCTAssertEqual(layout.bottomScrimHeight, 330)
    }
}
