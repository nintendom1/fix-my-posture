import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// The phone story layout, against the rectangles the story editor's preview is also checked against.
final class StoryLayoutTests: XCTestCase {
    private struct Rect: Decodable {
        let x, y, width, height: CGFloat
        var cgRect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
    }

    private struct Case: Decodable {
        let name: String
        let width, height, safeTop, safeBottom, scaledDialogueHeight: CGFloat
        let ground, text, controls, sprite: Rect
        let spriteAspect: CGFloat
    }

    private struct Expected: Decodable {
        let margin, controlsHeight, controlsGap: CGFloat
        let cases: [Case]
    }

    private func expected() throws -> Expected {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("tools/story-editor/test/fixtures/phone-story-layout.json")
        return try JSONDecoder().decode(Expected.self, from: Data(contentsOf: url))
    }

    private func assertEqual(_ actual: CGRect, _ expected: CGRect, _ label: String) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.01, label)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.01, label)
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.01, label)
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.01, label)
    }

    func testPhoneRectsMatchTheSharedFile() throws {
        let file = try expected()
        XCTAssertEqual(StoryLayout.margin, file.margin)
        XCTAssertEqual(StoryLayout.controlsHeight, file.controlsHeight)
        XCTAssertEqual(StoryLayout.controlsGap, file.controlsGap)
        for item in file.cases {
            let size = CGSize(width: item.width, height: item.height)
            let insets = EdgeInsets(top: item.safeTop, leading: 0, bottom: item.safeBottom, trailing: 0)
            let layout = StoryLayout.make(container: size, safeInsets: insets,
                                          scaledDialogueHeight: item.scaledDialogueHeight)
            assertEqual(layout.ground, item.ground.cgRect, "\(item.name) ground")
            assertEqual(layout.text, item.text.cgRect, "\(item.name) text")
            assertEqual(layout.menu, item.text.cgRect, "\(item.name) menu")
            assertEqual(layout.controls, item.controls.cgRect, "\(item.name) controls")
            assertEqual(layout.spriteFrame(aspect: item.spriteAspect), item.sprite.cgRect, "\(item.name) sprite")
            assertEqual(layout.backdrop, CGRect(origin: .zero, size: size), "\(item.name) backdrop")
            assertEqual(layout.stage, CGRect(origin: .zero, size: size), "\(item.name) stage")
            assertEqual(layout.advancePad, CGRect(origin: .zero, size: size), "\(item.name) advance pad")
        }
    }

    func testTheTextBoxNeverTakesMoreThanItsShareAtLargeTextSizes() {
        let layout = StoryLayout.make(container: CGSize(width: 393, height: 852), safeInsets: EdgeInsets(),
                                      scaledDialogueHeight: 900)
        XCTAssertEqual(layout.text.height, 852 * 0.4, accuracy: 0.01)
        XCTAssertEqual(layout.ground.maxY, 852, accuracy: 0.01)
    }

    /// The text box and the chooser box it grows into, as literals, sideways and in tent mode.
    func testTheTextBoxAndTheChoicesBoxAreFixedNumbers() {
        let docked = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
        let leftDocked = EdgeInsets(top: 0, leading: 84, bottom: 34, trailing: 0)
        let flat = CGSize(width: 951, height: 669), tent = CGSize(width: 678, height: 466)
        let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)
        // name, container, insets, shape, scaled text height, text box, choices box
        let table: [(String, CGSize, EdgeInsets, WindowShape, CGFloat, CGRect, CGRect)] = [
            ("flat", flat, docked, .wide(gutter: nil), 170, CGRect(x: 418.44, y: 457, width: 430.56, height: 170), CGRect(x: 418.44, y: 326, width: 430.56, height: 301)),
            ("flat largest", flat, docked, .wide(gutter: nil), 900, CGRect(x: 418.44, y: 359.4, width: 430.56, height: 267.6), CGRect(x: 418.44, y: 326, width: 430.56, height: 301)),
            ("book", flat, docked, .wide(gutter: gutter), 170, CGRect(x: 513.5, y: 457, width: 335.5, height: 170), CGRect(x: 513.5, y: 326, width: 335.5, height: 301)),
            ("book largest", flat, docked, .wide(gutter: gutter), 900, CGRect(x: 513.5, y: 359.4, width: 335.5, height: 267.6), CGRect(x: 513.5, y: 326, width: 335.5, height: 301)),
            ("tent right", tent, docked, .shortWide, 130, CGRect(x: 18, y: 306, width: 558, height: 118), CGRect(x: 18, y: 224, width: 558, height: 200)),
            ("tent right largest", tent, docked, .shortWide, 900, CGRect(x: 18, y: 306, width: 558, height: 118), CGRect(x: 18, y: 224, width: 558, height: 200)),
            ("tent left", tent, leftDocked, .shortWide, 130, CGRect(x: 102, y: 306, width: 558, height: 118), CGRect(x: 102, y: 224, width: 558, height: 200)),
            ("tent left largest", tent, leftDocked, .shortWide, 900, CGRect(x: 102, y: 306, width: 558, height: 118), CGRect(x: 102, y: 224, width: 558, height: 200))
        ]
        for (name, size, insets, shape, scaled, text, choices) in table {
            let layout = StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: scaled, shape: shape)
            assertEqual(layout.text, text, "\(name) text")
            assertEqual(layout.choices, choices, "\(name) choices")
        }
    }
}
