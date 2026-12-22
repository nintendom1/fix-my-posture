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
            assertEqual(layout.panel, item.ground.cgRect, "\(item.name) ground")
            assertEqual(layout.text, item.text.cgRect, "\(item.name) text")
            assertEqual(layout.controls, item.controls.cgRect, "\(item.name) controls")
            assertEqual(layout.spriteFrame(aspect: item.spriteAspect), item.sprite.cgRect, "\(item.name) sprite")
            assertEqual(layout.backdrop, CGRect(origin: .zero, size: size), "\(item.name) backdrop")
            assertEqual(layout.stage, CGRect(origin: .zero, size: size), "\(item.name) stage")
        }
    }

    func testTheTextBoxNeverTakesMoreThanItsShareAtLargeTextSizes() {
        let layout = StoryLayout.make(container: CGSize(width: 393, height: 852), safeInsets: EdgeInsets(),
                                      scaledDialogueHeight: 900)
        XCTAssertEqual(layout.text.height, 852 * 0.4, accuracy: 0.01)
        XCTAssertEqual(layout.panel.maxY, 852, accuracy: 0.01)
    }

    /// The sheet and its text box, as literals, in every measured posture.
    func testTheSheetIsDockedInItsRegionInEveryPosture() {
        let table: [(DuoPostures.Entry, CGRect, CGRect)] = [
            (DuoPostures.closed, CGRect(x: 0, y: 474.6, width: 382, height: 203.4), CGRect(x: 18, y: 486.6, width: 346, height: 149.4)),
            (DuoPostures.tentRight, CGRect(x: 0, y: 294, width: 594, height: 172), CGRect(x: 18, y: 306, width: 558, height: 118)),
            (DuoPostures.tentLeft, CGRect(x: 84, y: 294, width: 594, height: 172), CGRect(x: 102, y: 306, width: 558, height: 118)),
            (DuoPostures.flat, CGRect(x: 513.5, y: 445, width: 353.5, height: 224), CGRect(x: 531.5, y: 457, width: 317.5, height: 170)),
            (DuoPostures.book, CGRect(x: 513.5, y: 445, width: 353.5, height: 224), CGRect(x: 531.5, y: 457, width: 317.5, height: 170)),
            (DuoPostures.splitFlat, CGRect(x: 0, y: 468.3, width: 385, height: 200.7), CGRect(x: 18, y: 480.3, width: 349, height: 146.7)),
            (DuoPostures.splitBook, CGRect(x: 0, y: 468.3, width: 385, height: 200.7), CGRect(x: 18, y: 480.3, width: 349, height: 146.7)),
            (DuoPostures.laptop, CGRect(x: 0, y: 313.5, width: 669, height: 142), CGRect(x: 18, y: 325.5, width: 633, height: 110)),
            (DuoPostures.tall, CGRect(x: 0, y: 727, width: 669, height: 224), CGRect(x: 18, y: 739, width: 633, height: 170)),
            (DuoPostures.splitLeft, CGRect(x: 0, y: 468.3, width: 469, height: 200.7), CGRect(x: 18, y: 480.3, width: 433, height: 146.7)),
            (DuoPostures.splitLeftBook, CGRect(x: 0, y: 468.3, width: 469, height: 200.7), CGRect(x: 18, y: 480.3, width: 433, height: 146.7))
        ]
        XCTAssertEqual(table.count, DuoPostures.all.count)
        for (entry, panel, text) in table {
            let layout = story(entry, 170)
            assertEqual(layout.panel, panel, "\(entry.name) panel")
            assertEqual(layout.text, text, "\(entry.name) text")
        }
        XCTAssertEqual(story(DuoPostures.flat, 170), story(DuoPostures.book, 170), "flat and half open look the same")
    }

    /// The chooser is the same sheet grown upward: same x, width and bottom edge, never past 55% of its region or under
    /// what the system puts at the top, never in the strip, and never on a button.
    func testTheChooserIsTheSameSheetGrownUpward() {
        for entry in DuoPostures.all {
            for scaled in [CGFloat(130), 170, 900] {
                let layout = story(entry, scaled), chrome = entry.chrome
                let label = "\(entry.name) \(scaled)"
                for height in [CGFloat(0), 178, 240, 5000] {
                    let sheet = layout.panel(choicesHeight: height), box = layout.choices(height: height)
                    if !layout.keepsTextAtMenu {
                        XCTAssertEqual(sheet.minX, layout.panel.minX, label)
                        XCTAssertEqual(sheet.width, layout.panel.width, label)
                        XCTAssertEqual(sheet.maxY, entry.size.height, accuracy: 0.01, label)
                        XCTAssertLessThanOrEqual(sheet.minY, layout.panel.minY + 0.01, "\(label): it only grows")
                        XCTAssertLessThanOrEqual(sheet.height, 0.55 * entry.size.height + 0.01, label)
                        XCTAssertGreaterThanOrEqual(sheet.minY, chrome.topClearance(over: sheet.minX...sheet.maxX), label)
                        XCTAssertEqual(box.minY, sheet.minY + 12, accuracy: 0.01, label)
                        XCTAssertEqual(box.minX, layout.text.minX, accuracy: 0.01, label)
                        XCTAssertEqual(box.maxY, layout.text.maxY, accuracy: 0.01, "\(label): the text box's bottom edge")
                        if height == 0 { assertEqual(box, layout.text, "\(label): never shorter than the text box") }
                    }
                    XCTAssertEqual(box.minX, layout.text.minX, accuracy: 0.01, label)
                    XCTAssertEqual(box.width, layout.text.width, accuracy: 0.01, label)
                    XCTAssertFalse(sheet.intersects(chrome.strip?.rect.insetBy(dx: 0.01, dy: 0) ?? .null), label)
                    for control in StoryControl.allCases {
                        let button = layout.place(control, over: sheet, atMenu: true)
                        XCTAssertFalse(button.intersects(sheet), "\(label) \(control)")
                        XCTAssertFalse(button.intersects(box), "\(label) \(control)")
                        if layout.controlsAxis == .vertical {
                            XCTAssertEqual(button, layout.place(control, over: layout.panel, atMenu: false),
                                           "\(label): the column never moves")
                        } else {
                            XCTAssertEqual(button.maxY, sheet.minY - 8, accuracy: 0.01, "\(label): the row rides the edge")
                        }
                    }
                }
            }
        }
    }

    /// A laptop's chooser stands on the flat half: past the fold's margin, on the window's bottom edge, at most 55% of it.
    func testTheLaptopsChooserStandsOnTheFlatHalf() {
        let layout = story(DuoPostures.laptop, 170)
        XCTAssertTrue(layout.keepsTextAtMenu)
        assertEqual(layout.choicesRegion, CGRect(x: 0, y: 495.5, width: 669, height: 455.5), "the flat half")
        assertEqual(layout.choices(height: 5000), CGRect(x: 18, y: 712.475, width: 633, height: 196.525), "capped")
        assertEqual(layout.choices(height: 178), CGRect(x: 18, y: 731, width: 633, height: 178), "as tall as its content")
        assertEqual(layout.panel(choicesHeight: 178), layout.panel, "the line's sheet stays")
    }

    private func story(_ entry: DuoPostures.Entry, _ scaled: CGFloat) -> StoryLayout {
        StoryLayout.make(container: entry.size, safeInsets: entry.safeInsets, scaledDialogueHeight: scaled,
                         chrome: entry.chrome)
    }
}
