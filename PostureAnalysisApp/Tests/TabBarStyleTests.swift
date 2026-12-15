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
        XCTAssertEqual(style.titleFont.weight, .heavy)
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

    func testTabChangesTakeNoMoreThanTwoTenthsOfASecond() {
        XCTAssertLessThanOrEqual(ShellMotion.tabChangeDuration, 0.2)
    }
}
