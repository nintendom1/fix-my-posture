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

    func testEveryShapeResolvesToThePhoneLayout() {
        let size = CGSize(width: 393, height: 852)
        let insets = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let phone = StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: 170)
        let shapes: [WindowShape] = [.short, .wide(gutter: nil), .laptop(fold: CGRect(x: 0, y: 455.5, width: 669, height: 40))]
        for shape in shapes {
            XCTAssertEqual(StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: 170,
                                            shape: shape), phone)
        }
    }

    func testTheTextBoxNeverTakesMoreThanItsShareAtLargeTextSizes() {
        let layout = StoryLayout.make(container: CGSize(width: 393, height: 852), safeInsets: EdgeInsets(),
                                      scaledDialogueHeight: 900)
        XCTAssertEqual(layout.text.height, 852 * 0.4, accuracy: 0.01)
        XCTAssertEqual(layout.ground.maxY, 852, accuracy: 0.01)
    }
}
