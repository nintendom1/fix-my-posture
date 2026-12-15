import XCTest
@testable import PostureAnalysisApp

/// Contrast of the camera chrome's text over the worst two video frames, all black and all white, computed from the
/// colors and opacities the views use.
final class CameraGlassContrastTests: XCTestCase {
    private typealias Hex = CameraGlass.Hex

    private let frames: [(String, UInt32)] = [("black", 0x000000), ("white", 0xFFFFFF)]

    /// `top` at `alpha` over `bottom`, blended per sRGB channel as the compositor does.
    private func blend(_ top: UInt32, _ alpha: Double, over bottom: UInt32) -> UInt32 {
        [16, 8, 0].reduce(UInt32(0)) { result, shift in
            let a = Double((top >> shift) & 0xFF), b = Double((bottom >> shift) & 0xFF)
            return result | UInt32((a * alpha + b * (1 - alpha)).rounded(.down)) << shift
        }
    }

    private func panel(over frame: UInt32) -> UInt32 {
        blend(0xFFFFFF, CameraGlass.opacity, over: frame)
    }

    private func assertContrast(_ text: UInt32, on backing: UInt32, atLeast minimum: Double, _ label: String,
                                line: UInt = #line) {
        let ratio = RePhaseContrastTests.contrast(text, backing)
        print("CONTRAST \(label): \(String(format: "%.2f", ratio))")
        XCTAssertGreaterThanOrEqual(ratio, minimum, label, line: line)
    }

    func testPanelTextOverBlackAndWhiteFrames() {
        let colors: [(String, UInt32)] = [
            ("ink", Hex.ink), ("secondary", Hex.secondary), ("muted", Hex.muted), ("accent", Hex.accent),
            ("rest", Hex.rest), ("success", Hex.success), ("warning", Hex.warning), ("danger", Hex.danger)
        ]
        for (frameName, frame) in frames {
            for (name, color) in colors {
                assertContrast(color, on: panel(over: frame), atLeast: 4.5, "\(name) over \(frameName)")
            }
        }
    }

    /// Cards are more opaque than panels, so their quietest text is checked on them too.
    func testCardTextOverBlackAndWhiteFrames() {
        for (frameName, frame) in frames {
            let card = blend(0xFFFFFF, CameraGlass.cardOpacity, over: frame)
            assertContrast(Hex.muted, on: card, atLeast: 4.5, "muted on card over \(frameName)")
        }
    }

    func testLargeRepCounterOverBlackAndWhiteFrames() {
        for (frameName, frame) in frames {
            assertContrast(Hex.ink, on: panel(over: frame), atLeast: 3, "rep counter over \(frameName)")
        }
    }

    func testEveryWorkoutStateTintReadsOnThePanel() {
        let states: [WorkoutVisualState.Primary] = [.ready, .active, .tip, .tilt, .rest, .lost, .complete]
        for (frameName, frame) in frames {
            for state in states {
                assertContrast(CameraGlass.tintHex(for: state), on: panel(over: frame), atLeast: 4.5,
                               "\(state) over \(frameName)")
            }
        }
    }

    /// Rows and secondary buttons inside a panel carry an ink wash.
    func testTextOnRowFill() {
        for (frameName, frame) in frames {
            let row = blend(Hex.ink, CameraGlass.rowFillOpacity, over: panel(over: frame))
            for (name, color) in [("ink", Hex.ink), ("secondary", Hex.secondary), ("warning", Hex.warning),
                                  ("danger", Hex.danger)] {
                assertContrast(color, on: row, atLeast: 4.5, "\(name) on row over \(frameName)")
            }
        }
    }

    /// The effort, bonus and "Too hard?" answers are filled with the light palette's warning, active and success.
    func testTextOnAnswerButtons() {
        let tints: [(String, UInt32)] = [("warning", 0x8A5A12), ("okay", RePhaseColors.Hex.navSelected),
                                         ("success", 0x2F7D62)]
        for (frameName, frame) in frames {
            for (name, tint) in tints {
                let resting = blend(tint, CameraGlass.choiceFillOpacity, over: panel(over: frame))
                let selected = blend(tint, CameraGlass.selectedChoiceFillOpacity, over: panel(over: frame))
                assertContrast(Hex.ink, on: resting, atLeast: 4.5, "ink on \(name) button over \(frameName)")
                assertContrast(Hex.secondary, on: resting, atLeast: 4.5, "detail on \(name) button over \(frameName)")
                assertContrast(Hex.ink, on: selected, atLeast: 4.5, "ink on chosen \(name) over \(frameName)")
            }
        }
    }
}
