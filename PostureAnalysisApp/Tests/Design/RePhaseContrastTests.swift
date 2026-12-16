import XCTest
@testable import PostureAnalysisApp

final class RePhaseContrastTests: XCTestCase {
    private typealias Hex = RePhaseColors.Hex

    static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((hex >> shift) & 0xFF) / 255
            return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testHelperMatchesKnownRatios() {
        XCTAssertEqual(Self.contrast(0x000000, 0xFFFFFF), 21, accuracy: 0.01)
        XCTAssertEqual(Self.contrast(0x777777, 0xFFFFFF), 4.48, accuracy: 0.02)
    }

    func testInkOnPorcelain() {
        XCTAssertGreaterThanOrEqual(Self.contrast(Hex.ink, Hex.porcelain), 4.5)
    }

    func testInkOnMemoryGlass() {
        XCTAssertGreaterThanOrEqual(Self.contrast(Hex.ink, Hex.memoryGlass), 4.5)
    }

    func testMutedInkOnPorcelain() {
        XCTAssertGreaterThanOrEqual(Self.contrast(Hex.mutedInk, Hex.porcelain), 4.5)
    }

    func testWhiteOnButtonStart() {
        XCTAssertGreaterThanOrEqual(Self.contrast(0xFFFFFF, Hex.buttonStart), 4.5)
    }

    func testInkOnMint() {
        XCTAssertGreaterThanOrEqual(Self.contrast(Hex.ink, Hex.mint), 4.5)
    }
}
