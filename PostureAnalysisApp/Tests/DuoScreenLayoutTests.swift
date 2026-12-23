import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// Home and the story on a foldable iPhone: literal rectangles for each shape, and the promises they keep.
final class DuoScreenLayoutTests: XCTestCase {
    private let shortSize = CGSize(width: 466, height: 678)
    private let wideSize = CGSize(width: 951, height: 669)
    private let uprightSize = CGSize(width: 669, height: 951)
    private let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    private let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)
    private let inner = EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)
    /// Closed and sideways: the 84 pt dock strip on the right, with its clock block.
    private let docked = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)

    private func assertEqual(_ actual: CGRect, _ expected: CGRect, _ label: String, file: StaticString = #filePath,
                             line: UInt = #line) {
        XCTAssertEqual(actual.minX, expected.minX, accuracy: 0.01, label, file: file, line: line)
        XCTAssertEqual(actual.minY, expected.minY, accuracy: 0.01, label, file: file, line: line)
        XCTAssertEqual(actual.width, expected.width, accuracy: 0.01, label, file: file, line: line)
        XCTAssertEqual(actual.height, expected.height, accuracy: 0.01, label, file: file, line: line)
    }

    // MARK: Story, short

    func testShortStoryKeepsTheGroundToAboutThirtyPercent() {
        let height = shortSize.height
        let standard = StoryLayout.make(container: shortSize, safeInsets: EdgeInsets(), scaledDialogueHeight: 170,
                                        shape: .short)
        XCTAssertEqual(standard.text.height, 170, accuracy: 0.01)
        XCTAssertLessThanOrEqual(standard.ground.height, 0.31 * height)
        // A large text size is held to the share, and the line scrolls.
        let large = StoryLayout.make(container: shortSize, safeInsets: EdgeInsets(), scaledDialogueHeight: 400,
                                     shape: .short)
        XCTAssertEqual(large.text.height, 171.4, accuracy: 0.01)
        XCTAssertEqual(large.ground.height, 0.3 * height, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(large.text.height, StoryLayout.minimumShortDialogue)
        XCTAssertGreaterThanOrEqual(large.controls.height, 44)
        XCTAssertLessThanOrEqual(large.controls.maxY, large.ground.minY)
        let closed = StoryLayout.make(container: shortSize, safeInsets: docked, scaledDialogueHeight: 170, shape: .short)
        XCTAssertEqual(closed.text.maxX, 364, accuracy: 0.01, "the text stops a margin short of the 84 pt dock")
        XCTAssertEqual(closed.trailingInset, 84, accuracy: 0.01)
        XCTAssertEqual(closed.controlsAxis, .vertical, "closed: the controls are a column in the strip")
    }

    /// Closed: the five controls form a column in the dock strip below the clock block (382, 0, 84, 174).
    func testClosedDuoPutsTheControlsInTheDockStrip() {
        let clock = CGRect(x: 382, y: 0, width: 84, height: 174)
        for shape in [WindowShape.phone, .short] {
            for scaled in [CGFloat(170), 900] {
                let layout = StoryLayout.make(container: shortSize, safeInsets: docked, scaledDialogueHeight: scaled,
                                              shape: shape, clock: clock)
                let label = "\(shape) \(scaled)"
                XCTAssertEqual(layout.controlsAxis, .vertical, label)
                assertEqual(layout.controls, CGRect(x: 402, y: 186, width: 44, height: 268), label)
                XCTAssertGreaterThanOrEqual(layout.controls.minX, 382, label)
                XCTAssertLessThanOrEqual(layout.controls.maxX, 466, label)
                XCTAssertGreaterThanOrEqual(layout.controls.minY, 174 + 12, label)
                XCTAssertLessThanOrEqual(layout.controls.maxY, 678 - 34, label)
                XCTAssertFalse(layout.controls.intersects(clock), label)
                XCTAssertLessThanOrEqual(layout.text.maxX, 382, "the text stops short of the strip: \(label)")
                XCTAssertLessThanOrEqual(layout.menu.maxX, 382, label)
            }
        }
        // With no clock reported the closed entry's clock, 174 pt as measured on the phone, is used.
        let fallback = StoryLayout.make(container: shortSize, safeInsets: docked, scaledDialogueHeight: 170,
                                        shape: .phone)
        assertEqual(fallback.controls, CGRect(x: 402, y: 186, width: 44, height: 268), "fallback")
        assertEqual(fallback.controls, DuoPostures.closed.chrome.dockColumn(count: 5) ?? .zero, "the chrome's column")
    }

    /// An ordinary iPhone has no side inset and keeps the row above the text box.
    func testOrdinaryPhoneKeepsTheControlsRow() {
        let layout = StoryLayout.make(container: CGSize(width: 390, height: 844),
                                      safeInsets: EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0),
                                      scaledDialogueHeight: 170, shape: .phone)
        XCTAssertEqual(layout.controlsAxis, .horizontal)
        XCTAssertNil(layout.controlsBox)
        XCTAssertEqual(layout.controls.height, 44)
        XCTAssertEqual(layout.controls.width, 390 - 2 * StoryLayout.margin, accuracy: 0.01)
        XCTAssertLessThanOrEqual(layout.controls.maxY, layout.ground.minY)
    }

    // MARK: Story, wide

    /// The five controls stand in the dock strip below the clock block (867, 0, 84, 124), and the text floats right of her.
    private func assertControlsInTheStrip(_ layout: StoryLayout, file: StaticString = #filePath, line: UInt = #line) {
        let clock = CGRect(x: 867, y: 0, width: 84, height: 124)
        XCTAssertEqual(layout.controlsAxis, .vertical, file: file, line: line)
        XCTAssertGreaterThanOrEqual(layout.controls.minX, 867, file: file, line: line)
        XCTAssertLessThanOrEqual(layout.controls.maxX, 951, file: file, line: line)
        XCTAssertEqual(layout.controls.midX, 909, accuracy: 0.01, "centred in the strip", file: file, line: line)
        XCTAssertGreaterThanOrEqual(layout.controls.minY, clock.maxY + 12, "below the clock", file: file, line: line)
        XCTAssertLessThanOrEqual(layout.controls.maxY, 669 - 34 - 12, "above the bottom margin", file: file, line: line)
        XCTAssertFalse(layout.controls.intersects(clock), file: file, line: line)
        XCTAssertEqual(layout.controls.width, 44, file: file, line: line)
        XCTAssertEqual(layout.controls.height, 5 * 44 + 4 * 12, "five 44 pt targets, 12 pt apart", file: file, line: line)
    }

    func testWideStoryPutsHerLargeOnTheLeftTheControlsInTheStripAndTheTextFloating() {
        let layout = StoryLayout.make(container: wideSize, safeInsets: docked, scaledDialogueHeight: 170,
                                      shape: .wide(gutter: nil))
        assertEqual(layout.stage, CGRect(x: 0, y: 0, width: 475.5, height: 669), "stage")
        assertEqual(layout.scene, CGRect(origin: .zero, size: wideSize), "the scene spans the window")
        assertEqual(layout.backdrop, CGRect(origin: .zero, size: wideSize), "backdrop")
        XCTAssertEqual(layout.spriteFloorTop, 669, "she stands to the window's bottom")
        XCTAssertTrue(layout.floatsText)
        assertEqual(layout.controls, CGRect(x: 887, y: 136, width: 44, height: 268), "the column in the strip")
        assertControlsInTheStrip(layout)
        assertEqual(layout.text, CGRect(x: 418.44, y: 457, width: 430.56, height: 170), "floats over the lower picture")
        XCTAssertGreaterThanOrEqual(layout.text.minX, 0.42 * 951)
        XCTAssertLessThanOrEqual(layout.text.maxX, 867 - 18, "left of the strip")
        assertEqual(layout.choices, CGRect(x: 418.44, y: 326, width: 430.56, height: 301),
                    "the chooser box grows up from the text box's bottom edge to 45% of 669")
        XCTAssertNil(layout.menuSlot.height, "the box is sized by the layout, not by a slot")
        XCTAssertEqual(layout.choicesStyle, .wide)
        XCTAssertEqual(layout.choicesStyle.buttonHeight, 64)
        XCTAssertEqual(layout.choices.maxY, layout.text.maxY)
        XCTAssertEqual(layout.choices.minX, layout.text.minX)
        XCTAssertEqual(layout.choices.width, layout.text.width)
        XCTAssertEqual(layout.menuSlot.layoutHeight, 170, "the chooser leaves the text box's own place")
        XCTAssertEqual(layout.menuSlot.offset.height, 0, accuracy: 0.01, "it ends where the text ends")
        XCTAssertEqual(layout.controlsOffset.width, 468.56, accuracy: 0.01)
        XCTAssertEqual(layout.controlsOffset.height, -257, accuracy: 0.01)
        assertEqual(layout.advancePad, CGRect(origin: .zero, size: wideSize), "advance")
        XCTAssertEqual(layout.pad, .zero)
        XCTAssertGreaterThanOrEqual(layout.menu.minY, 62, "below the cutout (y 22...62)")
        XCTAssertFalse(layout.text.intersects(layout.controls))
        XCTAssertFalse(layout.menu.intersects(layout.controls))
        // Her head is in the upper half and on screen.
        let sprite = layout.spriteFrame(aspect: 0.5)
        XCTAssertEqual(sprite.height, 667.55, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(sprite.maxY, 669, "her cut edge is at or below the bottom")
        XCTAssertGreaterThanOrEqual(sprite.minY, 0)
        let eyes = sprite.minY + StoryStagingMath.faceAnchor.y * sprite.height
        XCTAssertEqual(eyes, 320.5, accuracy: 0.5)
        XCTAssertLessThan(eyes, 0.5 * 669, "her eyes are in the upper half")
        XCTAssertLessThanOrEqual(sprite.maxX, layout.stage.maxX)
        XCTAssertEqual(sprite.midX, layout.stage.midX, accuracy: 0.01)
    }

    func testWideStoryUsesTheSystemsClockBlockWhenItReportsOne() {
        let clock = CGRect(x: 867, y: 0, width: 84, height: 160)
        let layout = StoryLayout.make(container: wideSize, safeInsets: docked, scaledDialogueHeight: 170,
                                      shape: .wide(gutter: nil), clock: clock)
        XCTAssertEqual(layout.controls.minY, 172, accuracy: 0.01, "a gap under the reported block")
    }

    func testWideStoryStaysClearOfAGutter() {
        let layout = StoryLayout.make(container: wideSize, safeInsets: docked, scaledDialogueHeight: 170,
                                      shape: .wide(gutter: gutter))
        assertEqual(layout.stage, CGRect(x: 0, y: 0, width: 455.5, height: 669), "stage")
        assertEqual(layout.text, CGRect(x: 513.5, y: 457, width: 335.5, height: 170), "text")
        assertEqual(layout.choices, CGRect(x: 513.5, y: 326, width: 335.5, height: 301), "the box stays right of the gutter")
        assertEqual(layout.controls, CGRect(x: 887, y: 136, width: 44, height: 268), "controls")
        assertControlsInTheStrip(layout)
        for rect in [layout.text, layout.menu, layout.column] {
            XCTAssertFalse(rect.intersects(gutter), "\(rect) crosses the gutter")
            XCTAssertGreaterThanOrEqual(rect.minX, gutter.maxX)
        }
        XCTAssertGreaterThanOrEqual(layout.text.minX, gutter.maxX + 18)
        XCTAssertLessThanOrEqual(layout.spriteFrame(aspect: 0.5).maxX, gutter.minX)
    }

    func testTheWideStoryKeepsEveryPartApartAtLargeTextSizes() {
        for scaled in [140, 170, 300, 900] as [CGFloat] {
            let layout = StoryLayout.make(container: wideSize, safeInsets: docked, scaledDialogueHeight: scaled,
                                          shape: .wide(gutter: nil))
            XCTAssertFalse(layout.text.intersects(layout.controls), "\(scaled)")
            XCTAssertFalse(layout.menu.intersects(layout.controls), "\(scaled)")
            XCTAssertEqual(layout.choices.height, 301, "\(scaled): the box does not follow the text size")
            XCTAssertLessThanOrEqual(layout.choices.height, 0.45 * 669, "\(scaled)")
            XCTAssertGreaterThanOrEqual(layout.text.minY, 70, "\(scaled): below the cutout")
            XCTAssertLessThanOrEqual(layout.text.maxY, 669, "\(scaled)")
            XCTAssertGreaterThanOrEqual(layout.text.minY, layout.ground.minY, "\(scaled)")
            assertControlsInTheStrip(layout)
        }
    }

    func testTheClockBlockIsTheNarrowRegionAgainstASideEdge() {
        let clock = CGRect(x: 867, y: 0, width: 84, height: 124)
        let cutout = CGRect(x: 659, y: 22, width: 62, height: 40)
        func dockClock(_ frames: [CGRect], _ size: CGSize) -> CGRect? {
            WindowChrome(size: size, safeInsets: EdgeInsets(), divisions: [],
                         occlusions: WindowChrome.classify(frames.map { .init(frame: $0) }, size: size),
                         source: .system).dockClock
        }
        XCTAssertEqual(dockClock([cutout, clock], wideSize), clock)
        XCTAssertEqual(dockClock([CGRect(x: 0, y: 0, width: 84, height: 82)], CGSize(width: 678, height: 466)),
                       CGRect(x: 0, y: 0, width: 84, height: 82))
        XCTAssertNil(dockClock([cutout], wideSize), "a cutout in the middle is not the strip")
        XCTAssertNil(dockClock([], wideSize))
    }

    // MARK: Story, laptop

    func testLaptopStoryPutsTheSceneAboveTheFoldAndAPadBelow() {
        let layout = StoryLayout.make(container: uprightSize, safeInsets: inner, scaledDialogueHeight: 170,
                                      shape: .laptop(fold: fold))
        let upright = CGRect(x: 0, y: 0, width: 669, height: 455.5)
        assertEqual(layout.scene, upright, "scene")
        assertEqual(layout.backdrop, upright, "backdrop")
        assertEqual(layout.stage, upright, "stage")
        assertEqual(layout.advancePad, upright, "advance")
        assertEqual(layout.ground, CGRect(x: 0, y: 313.5, width: 669, height: 142), "ground")
        assertEqual(layout.text, CGRect(x: 18, y: 325.5, width: 633, height: 110), "text")
        assertEqual(layout.controls, CGRect(x: 18, y: 865, width: 633, height: 44), "controls")
        assertEqual(layout.pad, CGRect(x: 18, y: 515.5, width: 633, height: 337.5), "pad")
        assertEqual(layout.menu, layout.pad, "the chooser takes the pad's place")
        XCTAssertEqual(layout.controlsOffset.height, 603.5, accuracy: 0.01)
        XCTAssertEqual(layout.controlsOffset.width, 0, accuracy: 0.01)
        XCTAssertEqual(layout.menuSlot.height ?? 0, 337.5, accuracy: 0.01)
        XCTAssertEqual(layout.menuSlot.layoutHeight, 0)
        XCTAssertEqual(layout.menuSlot.offset.height, 417.5, accuracy: 0.01)
        XCTAssertTrue(layout.keepsTextAtMenu)
        XCTAssertGreaterThanOrEqual(layout.spriteSafeTop, 82, "clear of the clock and battery block")
        let sprite = layout.spriteFrame(aspect: 0.7)
        XCTAssertGreaterThan(sprite.height, 200, "her head and shoulders fill the space above the text")
        XCTAssertLessThanOrEqual(sprite.minY + sprite.height, layout.ground.minY + StoryStagingMath.cutOverlap + 0.01)
    }

    func testNothingReadableOrTappableCrossesTheFold() {
        let band = fold
        for scaled in [140, 170, 300, 900] as [CGFloat] {
            let layout = StoryLayout.make(container: uprightSize, safeInsets: inner, scaledDialogueHeight: scaled,
                                          shape: .laptop(fold: fold))
            for (name, rect) in [("text", layout.text), ("controls", layout.controls), ("pad", layout.pad),
                                 ("menu", layout.menu)] {
                XCTAssertFalse(rect.insetBy(dx: 0, dy: 0.01).intersects(band), "\(name) at \(scaled) crosses the fold")
                // The margin on each side of the fold.
                let nearest = min(abs(rect.maxY - band.minY), abs(rect.minY - band.maxY))
                if rect.maxY <= band.minY || rect.minY >= band.maxY {
                    XCTAssertGreaterThanOrEqual(nearest, StoryLayout.foldMargin - 0.01, "\(name) at \(scaled)")
                }
            }
            XCTAssertLessThanOrEqual(layout.ground.maxY, band.minY + 0.01)
            XCTAssertGreaterThanOrEqual(layout.controls.height, 44)
            XCTAssertGreaterThanOrEqual(layout.pad.height, 44)
            XCTAssertGreaterThanOrEqual(layout.pad.width, 44)
        }
    }

    func testTheShapesDoNotChangeThePhone() {
        let size = CGSize(width: 393, height: 852)
        let insets = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let phone = StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: 170)
        XCTAssertEqual(StoryLayout.make(container: size, safeInsets: insets, scaledDialogueHeight: 170, shape: .phone),
                       phone)
        XCTAssertEqual(phone.column, CGRect(origin: .zero, size: size))
        XCTAssertEqual(phone.pad, .zero)
        XCTAssertEqual(phone.controlsOffset, .zero)
        XCTAssertEqual(phone.menuSlot, .natural)
        XCTAssertFalse(phone.keepsTextAtMenu)
    }

    // MARK: Rating

    func testRatingCardSitsOnTheUprightHalfWithItsButtonBelow() {
        let frame = CGRect(x: 0, y: 82, width: 669, height: 835)
        let laptop = StoryRatingLayout.make(frame: frame, shape: .laptop(fold: fold))
        XCTAssertEqual(laptop.bottomReserve, 481.5, accuracy: 0.01)
        assertEqual(laptop.continueButton, CGRect(x: 18, y: 433.5, width: 633, height: 54), "continue")
        XCTAssertGreaterThanOrEqual(laptop.continueButton.height, 44)
        let global = laptop.continueButton.offsetBy(dx: 0, dy: frame.minY)
        XCTAssertFalse(global.intersects(fold))
        XCTAssertGreaterThanOrEqual(global.minY, fold.maxY + StoryLayout.foldMargin - 0.01)

        let wide = StoryRatingLayout.make(frame: CGRect(origin: .zero, size: wideSize), shape: .wide(gutter: nil))
        XCTAssertEqual(wide.maxContentWidth, 560)
        XCTAssertEqual(wide.continueButton, .zero)
        XCTAssertEqual(wide.leadingReserve, 0)
        let book = StoryRatingLayout.make(frame: CGRect(origin: .zero, size: wideSize), shape: .wide(gutter: gutter))
        XCTAssertEqual(book.leadingReserve, 495.5, "centred right of the gutter")
        for shape in [WindowShape.phone, .short] {
            let layout = StoryRatingLayout.make(frame: frame, shape: shape)
            XCTAssertNil(layout.maxContentWidth)
            XCTAssertEqual(layout.bottomReserve, 0)
            XCTAssertEqual(layout.continueButton, .zero)
        }
    }

    // MARK: Home

    func testShortHomeScalesTheHeroToTheHeight() {
        let layout = HomeLayout.make(shape: .short, isAccessibilitySize: false,
                                     window: HomeWindow(size: shortSize, safeTop: 0))
        XCTAssertEqual(layout.heroHeight, 224)
        XCTAssertEqual(layout.spriteHeight, 200)
        XCTAssertEqual(layout.stackedPictureHeight, 173)
        XCTAssertEqual(layout.heroLift, 100)
        XCTAssertEqual(layout.pictureHeight, 324)
        XCTAssertEqual(layout.columnLeading, 0)
        XCTAssertFalse(layout.pinsPicture)
        XCTAssertEqual(layout.tileColumns, 2)
    }

    func testWideHomePinsThePictureLeftAndScrollsTheColumnRight() {
        let flat = HomeLayout.make(shape: .wide(gutter: nil), isAccessibilitySize: false,
                                   window: HomeWindow(size: wideSize, safeTop: 0))
        XCTAssertEqual(flat.columnLeading, 475.5)
        XCTAssertEqual(flat.pictureWidth, 475.5)
        XCTAssertEqual(flat.pictureHeight, 669)
        XCTAssertEqual(flat.spriteHeight, 636, "she stands large, her head in the upper half")
        XCTAssertEqual(flat.spriteWidthShare, 0.9)
        XCTAssertEqual(flat.heroHeight, 270, "the 70 pt that clears the camera cutout plus the heading, Day strip and button")
        XCTAssertTrue(flat.hugsHero, "no empty hero between the heading and the Day strip")
        XCTAssertEqual(flat.headerClearance, 70)
        // Continue Story ends in the top 45% of the window, and Today's session starts on the first screen.
        XCTAssertLessThan(flat.heroHeight, 0.45 * 669)
        XCTAssertLessThan(flat.heroHeight + HomeStyle.sectionSpacing * 2, 669 / 2)
        XCTAssertTrue(flat.pinsPicture)
        XCTAssertEqual(flat.contentTopGap, 0)
        let book = HomeLayout.make(shape: .wide(gutter: gutter), isAccessibilitySize: false,
                                   window: HomeWindow(size: wideSize, safeTop: 0))
        XCTAssertEqual(book.columnLeading, 495.5, "the column starts past the gutter")
        XCTAssertEqual(book.pictureWidth, 455.5, "the picture ends before it")
    }

    func testLaptopHomeEndsTheHeroAboveTheFoldAndStartsTheSectionsBelow() {
        let layout = HomeLayout.make(shape: .laptop(fold: fold), isAccessibilitySize: false,
                                     window: HomeWindow(size: uprightSize, safeTop: 82))
        XCTAssertEqual(layout.heroHeight, 353.5)
        XCTAssertEqual(layout.spriteHeight, 316)
        let heroBottom = 82 + layout.heroHeight
        XCTAssertLessThanOrEqual(heroBottom, fold.minY - StoryLayout.foldMargin + 0.01)
        let sectionsTop = heroBottom + HomeStyle.sectionSpacing + layout.contentTopGap
        XCTAssertEqual(sectionsTop, 515.5, accuracy: 0.01)
        XCTAssertEqual(layout.contentTopGap, 80 - HomeStyle.sectionSpacing, accuracy: 0.01)
        XCTAssertEqual(layout.columnLeading, 0)
        XCTAssertFalse(layout.pinsPicture)
    }

    func testTheCameraCutoutIsClearedOnlyWhenTheTopInsetIsZero() {
        let withInset = HomeLayout.make(shape: .wide(gutter: nil), isAccessibilitySize: false,
                                        window: HomeWindow(size: wideSize, safeTop: 70))
        XCTAssertEqual(withInset.headerClearance, 0)
        XCTAssertEqual(withInset.heroHeight, 200)
    }

    func testHomeWithoutAMeasuredWindowIsThePhone() {
        for shape in [WindowShape.short, .wide(gutter: nil), .laptop(fold: fold)] {
            XCTAssertEqual(HomeLayout.make(shape: shape, isAccessibilitySize: false),
                           HomeLayout.make(isAccessibilitySize: false))
        }
    }
}
