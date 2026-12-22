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
                                          scaledDialogueHeight: item.scaledDialogueHeight,
                                          chrome: DuoPostureFixtures.chrome(size, insets))
            assertEqual(layout.panel, item.ground.cgRect, "\(item.name) ground")
            assertEqual(layout.text, item.text.cgRect, "\(item.name) text")
            assertEqual(layout.controls, item.controls.cgRect, "\(item.name) controls")
            assertEqual(layout.spriteFrame(aspect: item.spriteAspect), item.sprite.cgRect, "\(item.name) sprite")
            assertEqual(layout.backdrop, CGRect(origin: .zero, size: size), "\(item.name) backdrop")
            assertEqual(layout.stage, CGRect(origin: .zero, size: size), "\(item.name) stage")
        }
    }

    func testTheTextBoxNeverTakesMoreThanItsShareAtLargeTextSizes() {
        let size = CGSize(width: 393, height: 852)
        let layout = StoryLayout.make(container: size, safeInsets: EdgeInsets(), scaledDialogueHeight: 900,
                                      chrome: DuoPostureFixtures.chrome(size))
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

    /// The chooser is the same sheet grown upward: same x, width and bottom edge, never past 55% of its region (but as
    /// tall as it needs beside her) or under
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
                        if !layout.choicesFillRegion {
                            XCTAssertLessThanOrEqual(sheet.height, 0.55 * entry.size.height + 0.01, label)
                        }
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
                        if layout.controlsAxis == .vertical || layout.keepsTextAtMenu {
                            XCTAssertEqual(button, layout.place(control, over: layout.panel, atMenu: false),
                                           "\(label): the column and a laptop's row never move")
                        } else {
                            XCTAssertEqual(button.maxY, sheet.minY - 8, accuracy: 0.01, "\(label): the row rides the edge")
                        }
                    }
                }
            }
        }
    }

    /// Beside her the chooser grows up to 8 pt under the camera, or to the safe area where that is lower.
    func testBesideHerTheChooserGrowsUpToTheCamera() {
        for entry in [DuoPostures.flat, DuoPostures.book] {
            let layout = story(entry, 170)
            XCTAssertTrue(layout.choicesFillRegion)
            assertEqual(layout.panel(choicesHeight: 5000), CGRect(x: 513.5, y: 70, width: 353.5, height: 599), entry.name)
            assertEqual(layout.choices(height: 5000), CGRect(x: 531.5, y: 82, width: 317.5, height: 545), entry.name)
            assertEqual(layout.choices(height: 240), CGRect(x: 531.5, y: 387, width: 317.5, height: 240), "\(entry.name) short")
            var insets = entry.safeInsets
            insets.top = 90
            let lower = StoryLayout.make(container: entry.size, safeInsets: insets, scaledDialogueHeight: 170, chrome: entry.chrome)
            XCTAssertEqual(lower.panel(choicesHeight: 5000).minY, 90, accuracy: 0.01, "\(entry.name): the safe area is lower")
        }
        let others = DuoPostures.all.filter { story($0, 170).choicesFillRegion }.map(\.name)
        XCTAssertEqual(others, ["flat", "book", "laptop"], "every other posture keeps its cap")
    }

    /// The strip's Back has Auto's place, and exists only where there is a strip.
    func testTheStripsBackStandsUnderClose() throws {
        for entry in DuoPostures.all {
            let layout = story(entry, 170)
            guard entry.chrome.strip != nil else { XCTAssertNil(layout.stripBack, entry.name); continue }
            let back = try XCTUnwrap(layout.stripBack, entry.name)
            XCTAssertEqual(back, layout.place(.auto, over: layout.panel, atMenu: false), entry.name)
            XCTAssertEqual(back.minY, layout.place(.close, over: layout.panel, atMenu: true).maxY + layout.columnGap,
                           accuracy: 0.01, entry.name)
        }
    }

    /// A laptop's chooser has the flat half: from under the buttons down to the usual bottom margin, and a short one hangs
    /// from the buttons.
    func testTheLaptopsChooserStandsOnTheFlatHalf() {
        let layout = story(DuoPostures.laptop, 170)
        XCTAssertTrue(layout.keepsTextAtMenu)
        assertEqual(layout.choicesRegion, CGRect(x: 0, y: 495.5, width: 669, height: 455.5), "the flat half")
        assertEqual(layout.choices(height: 5000), CGRect(x: 18, y: 567.5, width: 633, height: 341.5), "all of it")
        assertEqual(layout.choices(height: 5000), layout.pad, "the tap pad's place")
        assertEqual(layout.choices(height: 178), CGRect(x: 18, y: 567.5, width: 633, height: 178), "as tall as its content")
        assertEqual(layout.panel(choicesHeight: 178), layout.panel, "the line's sheet stays")
    }

    /// A laptop's buttons are on the flat half, at the same places while reading and at the chooser.
    func testTheLaptopsButtonsStayPutOnTheFlatHalf() {
        let layout = story(DuoPostures.laptop, 170)
        let slots: [(StoryControl, CGFloat)] = [(.close, 18), (.auto, 445), (.speed, 499), (.history, 553), (.skip, 607)]
        for (control, x) in slots {
            for (sheet, atMenu) in [(layout.panel, false), (layout.panel(choicesHeight: 5000), true)] {
                assertEqual(layout.place(control, over: sheet, atMenu: atMenu), CGRect(x: x, y: 515.5, width: 44, height: 44),
                            "\(control) \(atMenu)")
            }
            XCTAssertFalse(layout.place(control, over: layout.panel, atMenu: true).intersects(layout.choices(height: 5000)))
            XCTAssertFalse(layout.place(control, over: layout.panel, atMenu: false).intersects(layout.pad))
        }
    }

    // MARK: Her chin

    private let aspect: CGFloat = 1011.0 / 1145

    private func rise(_ entry: DuoPostures.Entry, box: CGFloat) -> CGFloat {
        let layout = story(entry, 170)
        return layout.spriteRise(aspect: aspect, over: layout.panel(choicesHeight: box))
    }

    /// Where the grown sheet would cover her chin she rises by what it covers and 8 pt; elsewhere she stays.
    func testSheRisesJustEnoughToClearHerChin() {
        XCTAssertEqual(rise(DuoPostures.closed, box: 310), 23.4, accuracy: 0.1, "chin 329.4 over a sheet at 314")
        for entry in [DuoPostures.splitFlat, DuoPostures.splitBook, DuoPostures.splitLeft, DuoPostures.splitLeftBook] {
            XCTAssertEqual(rise(entry, box: 310), 28.45, accuracy: 0.1, "\(entry.name): chin 325.45 over a sheet at 305")
        }
        for entry in [DuoPostures.tentRight, DuoPostures.tentLeft, DuoPostures.flat, DuoPostures.book, DuoPostures.laptop] {
            XCTAssertEqual(rise(entry, box: 5000), 0, "\(entry.name): her chin is clear at any height")
        }
        XCTAssertEqual(rise(DuoPostures.tall, box: 310), 0, "tall: clear of the first page")
        for entry in DuoPostures.all { XCTAssertEqual(rise(entry, box: 0), 0, "\(entry.name): not while reading") }
    }

    /// Ordinary iPhones: with the chooser at its usual height (the goldens' sheet) she does not move.
    func testOrdinaryIPhonesDoNotMoveHer() {
        for (size, top, bottom, sheet) in [(CGSize(width: 375, height: 667), CGFloat(20), CGFloat(0), CGFloat(324.67)),
                                           (CGSize(width: 393, height: 852), 59, 34, 487.67),
                                           (CGSize(width: 430, height: 932), 59, 34, 567.67)] {
            let insets = EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0)
            let layout = StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: 170,
                                          chrome: DuoPostureFixtures.chrome(size, insets))
            let grown = layout.panel(choicesHeight: 310.33)
            XCTAssertEqual(grown.minY, sheet, accuracy: 0.01)
            XCTAssertEqual(layout.spriteRise(aspect: aspect, over: grown), 0, "\(size)")
        }
    }

    /// With too little room the lens over her head stops her: her hair goes no higher than 8 pt below it.
    func testHerRiseStopsBelowTheLens() {
        let layout = story(DuoPostures.splitFlat, 170)
        let sheet = CGRect(x: 0, y: 270, width: 385, height: 399)
        XCTAssertEqual(layout.spriteHighest, 70, "the lens ends at 62")
        let rise = layout.spriteRise(aspect: aspect, over: sheet)
        XCTAssertEqual(rise, 38.65, accuracy: 0.1)
        XCTAssertEqual(layout.spriteFrame(aspect: aspect).minY - rise + 0.113 * 441.54, 70, accuracy: 0.01)
    }

    /// A scene that draws her larger lowers her chin and raises her hair, so her rise reads both as drawn.
    func testAZoomIsPartOfHerRise() throws {
        func rise(_ layout: StoryLayout, _ box: CGFloat) -> CGFloat {
            layout.spriteRise(aspect: aspect, zoom: 1.6, over: layout.panel(choicesHeight: box))
        }
        let phone = try XCTUnwrap(DuoPostureFixtures.named("pro")).chrome
        let pro = StoryLayout.make(container: phone.size, safeInsets: phone.safeInsets, scaledDialogueHeight: 170,
                                   chrome: phone)
        XCTAssertEqual(rise(pro, 310.33), 2.87, accuracy: 0.1, "her hair reaches the safe area at 59")
        XCTAssertEqual(rise(pro, 0), 0, "not while reading")
        XCTAssertEqual(rise(story(DuoPostures.closed, 170), 310), 12.57, accuracy: 0.1, "her hair reaches 12")
        XCTAssertEqual(rise(story(DuoPostures.splitFlat, 170), 310), 0, "her hair is already past the lens")
        XCTAssertEqual(rise(story(DuoPostures.laptop, 170), 310), 0, "the sheet under her does not grow")
    }

    /// Over the chooser a close-up is eased to the largest that clears her chin and her hair; one that fits is left alone,
    /// and so is every scene that draws her at her usual size.
    func testACloseUpIsEasedOnlyAsFarAsItMust() throws {
        let expected: [String: CGFloat] = [
            "closed": 1.34, "splitFlat": 1.05, "splitBook": 1.05, "splitLeft": 1.31, "splitLeftBook": 1.31, "tentRight": 1.24,
            "tentLeft": 1.24, "flat": 1.6, "book": 1.6, "laptop": 1.6, "tall": 1.6, "se": 1.37, "pro": 1.54, "proMax": 1.6]
        let phones = [("se", CGSize(width: 375, height: 667), CGFloat(20), CGFloat(0)),
                      ("pro", CGSize(width: 393, height: 852), 59, 34), ("proMax", CGSize(width: 440, height: 956), 62, 34)]
        let windows = DuoPostures.all.map { entry in (entry.name, { self.story(entry, $0) }) }
            + phones.map { name, size, top, bottom in
                (name, {
                    let insets = EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0)
                    return StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: $0,
                                            chrome: DuoPostureFixtures.chrome(size, insets))
                })
            }
        for (name, make) in windows {
            let usual: StoryLayout = make(170)
            let first = usual.panel(choicesHeight: 310)
            XCTAssertEqual(usual.spriteZoom(1.6, aspect: aspect, over: first), try XCTUnwrap(expected[name]), accuracy: 0.01, name)
            XCTAssertEqual(usual.spriteZoom(1.6, aspect: aspect, over: usual.panel), 1.6, "\(name): not while reading")
            for scaled in [CGFloat(170), 300, 470] {
                let layout: StoryLayout = make(scaled)
                let frame = layout.spriteFrame(aspect: aspect), eyes = frame.minY + 0.43 * frame.height
                var last: CGFloat = 1.6, worst: CGFloat = 0
                for height in stride(from: CGFloat(0), through: 700, by: 2) {
                    let sheet = layout.panel(choicesHeight: height), label = "\(name) \(scaled) \(height)"
                    XCTAssertEqual(layout.spriteZoom(1, aspect: aspect, over: sheet), 1, label)
                    let zoom = layout.spriteZoom(1.6, aspect: aspect, over: sheet)
                    XCTAssertTrue(zoom >= 1 && zoom <= last, "\(label): a taller page never enlarges her")
                    last = zoom
                    let rise = layout.spriteRise(aspect: aspect, zoom: zoom, over: sheet)
                    let chin = eyes + zoom * 0.174 * frame.height - rise, hair = eyes - zoom * 0.317 * frame.height - rise
                    let isUnder = frame.midX > sheet.minX && frame.midX < sheet.maxX
                    if isUnder, sheet.minY < layout.panel.minY { worst = max(worst, chin - sheet.minY) }
                    guard zoom < 1.6 else { continue }
                    XCTAssertGreaterThanOrEqual(eyes + zoom * 0.57 * frame.height - rise, sheet.minY + 22, "\(label): the cut edge")
                    guard zoom > 1 else { continue }
                    XCTAssertLessThanOrEqual(chin, sheet.minY - 7.98, "\(label): her chin")
                    XCTAssertGreaterThanOrEqual(hair, layout.spriteHighest - 0.01, "\(label): her hair")
                }
                XCTAssertLessThanOrEqual(worst, 0.01, "\(name) \(scaled): her chin is clear everywhere")
            }
        }
    }

    /// In every posture, text size and chooser height her chin is clear or she is as high as she may go, and the sheet
    /// has risen at least as far as she has, so her cut edge stays behind it.
    func testHerChinIsClearAndHerCutEdgeCoveredEverywhere() {
        for entry in DuoPostures.all {
            for scaled in [CGFloat(130), 170, 400, 900] {
                let layout = story(entry, scaled)
                let frame = layout.spriteFrame(aspect: aspect)
                var last: CGFloat = 0
                for height in stride(from: CGFloat(0), through: 600, by: 2) {
                    let sheet = layout.panel(choicesHeight: height)
                    let rise = layout.spriteRise(aspect: aspect, over: sheet)
                    let label = "\(entry.name) \(scaled) \(height)"
                    XCTAssertGreaterThanOrEqual(rise, last, label)
                    XCTAssertLessThanOrEqual(rise - last, 4.01, "\(label): she never jumps")
                    XCTAssertLessThanOrEqual(rise, layout.panel.minY - sheet.minY + 0.01, "\(label): the cut edge")
                    last = rise
                    guard rise > 0 else { continue }
                    let chin = frame.minY + StoryLayout.chinShare * frame.height - rise
                    let hair = frame.minY + StoryLayout.hairShare * frame.height - rise
                    XCTAssertTrue(chin <= sheet.minY + 0.01 || abs(hair - layout.spriteHighest) < 0.01, label)
                    XCTAssertGreaterThanOrEqual(hair, layout.spriteHighest - 0.01, label)
                }
            }
        }
    }

    // MARK: A cut list

    /// A list that does not fit ends between a quarter and three quarters of a row, never on a row's edge or in a gap.
    func testACutListEndsPartWayThroughARow() {
        let rows: [ClosedRange<CGFloat>] = [0...56, 66...122, 132...188, 198...254]
        for (room, height) in [(CGFloat(226), CGFloat(226)), (188, 174), (196, 174), (210, 174), (212, 212), (240, 240),
                               (250, 240), (122, 108), (70, 42), (10, 10)] {
            XCTAssertEqual(CappedHeight.cut(rows, room: room), height, accuracy: 0.01, "\(room)")
        }
        XCTAssertEqual(CappedHeight.cut([], room: 90), 90, "no rows known")
    }

    // MARK: Cut text

    /// Text that does not fit ends well into a line, using the padding under it where that shows more. Where only the first
    /// line could be cut, it stays whole and the end fades.
    func testCutTextEndsPartWayThroughALineOrFades() {
        let lines: [ClosedRange<CGFloat>] = (0..<4).map { CGFloat($0) * 60...CGFloat($0) * 60 + 60 }
        for (room, spill, height, fade) in [(CGFloat(240), CGFloat(0), CGFloat(240), CGFloat(0)), (239.8, 0, 239.8, 0),
                                            (180, 0, 159, 0), (209, 0, 159, 0), (210, 0, 210, 0), (232, 0, 219, 0),
                                            (180, 40, 219, 0), (200, 12, 212, 0), (120, 0, 99, 0), (85, 0, 85, 21),
                                            (85, 12, 97, 0), (60, 0, 60, 21), (30, 0, 30, 21), (10, 0, 10, 10)] {
            let end = LineCut.end(of: lines, room: room, spill: spill)
            XCTAssertEqual(end.height, height, accuracy: 0.01, "\(room) + \(spill)")
            XCTAssertEqual(end.fade, fade, accuracy: 0.01, "\(room) + \(spill)")
        }
        XCTAssertEqual(LineCut.end(of: [], room: 90, spill: 12).height, 90, "nothing to read")
        // An empty second row is no line: the end is the first line's, faded, or the third is cut.
        let gap = [lines[0], lines[2], lines[3]]
        for (room, height) in [(CGFloat(120), CGFloat(60)), (100, 60), (52, 60), (40, 52)] {
            XCTAssertEqual(LineCut.end(of: gap, room: room, spill: 12).height, height, accuracy: 0.01, "\(room)")
            XCTAssertEqual(LineCut.end(of: gap, room: room, spill: 12).fade, 21, accuracy: 0.01, "\(room)")
        }
        XCTAssertEqual(LineCut.end(of: gap, room: 160, spill: 0).height, 159, accuracy: 0.01)
    }

    private func story(_ entry: DuoPostures.Entry, _ scaled: CGFloat) -> StoryLayout {
        StoryLayout.make(container: entry.size, safeInsets: entry.safeInsets, scaledDialogueHeight: scaled,
                         chrome: entry.chrome)
    }
}
