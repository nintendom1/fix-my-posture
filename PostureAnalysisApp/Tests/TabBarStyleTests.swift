import XCTest
@testable import PostureAnalysisApp

final class TabBarStyleTests: XCTestCase {
    /// The shell's tab bar is light Re:Phase (package 6): porcelain glass with muted-ink inactive items.
    func testStyleMatchesTabBarDesignTokens() {
        let style = TabBarStyle.design

        XCTAssertEqual(style.background.hex, RePhaseColors.Hex.porcelain)
        XCTAssertEqual(style.background.alpha, 0.88, accuracy: 0.0001)
        XCTAssertEqual(style.backgroundBlur, .lightMaterial)
        XCTAssertEqual(style.inactiveColor.hex, RePhaseColors.Hex.mutedInk)
        XCTAssertEqual(style.hairlineColor.hex, RePhaseColors.Hex.mutedInk)
        XCTAssertEqual(style.hairlineColor.alpha, 0.18, accuracy: 0.0001)
        XCTAssertEqual(style.titleFont.pointSize, 11, accuracy: 0.0001)
        XCTAssertEqual(style.titleFont.weight, .medium)
        XCTAssertTrue(style.titleFont.rounded)
    }

    func testTintUsesPostureSlateAndNavigationTealForOtherTabs() {
        for tab in AppTab.allCases {
            XCTAssertEqual(
                TabBarStyle.design.tintHex(for: tab),
                tab == .posture ? RePhaseColors.Hex.buttonStart : RePhaseColors.Hex.navSelected
            )
        }
    }

    func testTabChangesTakeOneTenthOfASecondAndMoveTwelvePoints() {
        XCTAssertEqual(ShellMotion.tabChangeDuration, 0.1, accuracy: 0.0001)
        XCTAssertEqual(ShellMotion.tabChangeOffset, 12, accuracy: 0.0001)
    }

    func testTheIncomingTabSlidesFromTheSideOfTheChosenTab() {
        // Choosing a tab to the right brings the screen in from the right, and the reverse.
        XCTAssertEqual(ShellMotion.incomingOffset(from: 0, to: 2, reduced: false), 12)
        XCTAssertEqual(ShellMotion.incomingOffset(from: 3, to: 1, reduced: false), -12)
        XCTAssertEqual(ShellMotion.incomingOffset(from: 1, to: 2, reduced: false), 12)
    }

    func testReduceMotionFadesOnlyAndNoChangeMovesNothing() {
        XCTAssertEqual(ShellMotion.incomingOffset(from: 0, to: 3, reduced: true), 0)
        XCTAssertEqual(ShellMotion.incomingOffset(from: 2, to: 2, reduced: false), 0)
    }
}
