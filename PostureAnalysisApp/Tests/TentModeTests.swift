import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// Tent mode: a foldable standing in a V with the outer screen sideways, 678 x 466 pt. Measured on the simulated Duo:
/// turned left (interface orientation 4) the insets are right 84 and bottom 34 with the clock block at
/// (594, 384, 84, 82) and the camera cutout at (612, 400, 37, 37); turned right (3) they are left 84 and bottom 34, the
/// block (0, 0, 84, 82) and the cutout (29, 29, 37, 37). Not yet measured on a phone.
private enum Tent {
    static let window = CGSize(width: 678, height: 466)
    static let insets = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
    static let local = CGSize(width: 594, height: 432)
    static let clock = CGRect(x: 594, y: 384, width: 84, height: 82)
    static let cutout = CGRect(x: 612, y: 400, width: 37, height: 37)
    // Turned right: the strip is on the left.
    static let leftInsets = EdgeInsets(top: 0, leading: 84, bottom: 34, trailing: 0)
    static let leftClock = CGRect(x: 0, y: 0, width: 84, height: 82)
    static let leftCutout = CGRect(x: 29, y: 29, width: 37, height: 37)
    static let leftLayout = WorkoutHUDLayout.make(size: window, safeInsets: leftInsets, shape: .shortWide)
    /// The stage: 52% of the 594 pt the strip leaves (309 pt), full height, ending where the strip begins.
    static let stage = CGRect(x: 285, y: 0, width: 309, height: 466)
    static let layout = WorkoutHUDLayout.make(size: window, safeInsets: insets, shape: .shortWide)
}

final class TentModeTests: XCTestCase {
    // MARK: Shape

    func testShortWideNeedsWiderThanTallUnderFiveHundredAndNoFold() {
        XCTAssertEqual(WindowShape.resolve(size: Tent.window, fold: nil), .shortWide)
        XCTAssertEqual(WindowShape.resolve(size: CGSize(width: 700, height: 499), fold: nil), .shortWide)
        XCTAssertEqual(WindowShape.resolve(size: CGSize(width: 700, height: 500), fold: nil), .wide(gutter: nil))
        XCTAssertEqual(WindowShape.resolve(size: CGSize(width: 951, height: 669), fold: nil), .wide(gutter: nil))
        XCTAssertEqual(WindowShape.resolve(size: CGSize(width: 466, height: 678), fold: nil), .short)
        // A usable fold keeps the book, however short the window.
        let band = CGRect(x: 319, y: 0, width: 40, height: 466)
        XCTAssertEqual(WindowShape.resolve(size: Tent.window, fold: band), .wide(gutter: band))
        // A fold too near an edge is ignored, which leaves a short wide window.
        XCTAssertEqual(WindowShape.resolve(size: Tent.window, fold: CGRect(x: 100, y: 0, width: 40, height: 466)), .shortWide)
        XCTAssertEqual(WindowShape.resolve(size: .zero, fold: nil), .phone)
    }

    func testShortWideWantsTheTallPicture() {
        XCTAssertEqual(WindowShape.shortWide.cameraPicture, .tall)
    }

    // MARK: Turning

    func testOrdinaryPhonesAllowPortraitOnlyAndFoldablesAlsoBothLandscapes() {
        XCTAssertEqual(OrientationPolicy.supported(isFoldable: false), .portrait)
        XCTAssertEqual(OrientationPolicy.supported(isFoldable: true), [.portrait, .landscapeLeft, .landscapeRight])
        XCTAssertFalse(OrientationPolicy.supported(isFoldable: true).contains(.portraitUpsideDown))
    }

    @MainActor
    func testTheSceneDelegateAllowsPortraitOnlyUntilAFoldableIsKnown() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.1, *) else { throw XCTSkip("Turning needs iOS 27.1") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        XCTAssertEqual(TurningSceneDelegate().supportedInterfaceOrientations(for: scene),
                       OrientationPolicy.supported(isFoldable: FoldableProbe.shared.cachedAnswer ?? false))
        #endif
    }

    // MARK: Camera angle

    func testTheOuterScreenTurnsTheFrontCameraWhenSideways() {
        let duoFront = CameraMountAngles(portrait: 270, portraitUpsideDown: 90, landscapeRight: 180, landscapeLeft: 0)
        XCTAssertEqual(CameraRotation.angle(interface: .landscapeLeft, isInnerScreen: false, mount: duoFront), 0)
        XCTAssertEqual(CameraRotation.angle(interface: .landscapeRight, isInnerScreen: false, mount: duoFront), 180)
        let duoBack = CameraMountAngles(portrait: 90, portraitUpsideDown: 270, landscapeRight: 0, landscapeLeft: 180)
        // The Duo's back camera follows its mount on the outer screen once the phone is known to be a foldable.
        XCTAssertEqual(CameraRotation.angle(interface: .portrait, isInnerScreen: false, mount: duoBack, isFoldableDevice: true), 90)
        XCTAssertEqual(CameraRotation.angle(interface: .landscapeLeft, isInnerScreen: false, mount: duoBack, isFoldableDevice: true), 180)
        XCTAssertEqual(CameraRotation.angle(interface: .landscapeRight, isInnerScreen: false, mount: duoBack, isFoldableDevice: true), 0)
        // An ordinary iPhone has the same mount numbers but is never told it is foldable: always 90.
        for interface in [UIInterfaceOrientation.portrait, .landscapeLeft, .landscapeRight] {
            XCTAssertEqual(CameraRotation.angle(interface: interface, isInnerScreen: false, mount: duoBack), 90)
        }
        XCTAssertEqual(CameraRotation.angle(interface: .landscapeRight, isInnerScreen: false, mount: nil), 90)
    }

    // MARK: Tilt

    func testTentModeWarnsAboveThirtyAndClearsBelowTwentyFive() {
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .shortWide).tilted, 30)
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .shortWide).upright, 25)
        for shape in [WindowShape.phone, .short, .tall, .wide(gutter: nil), .laptop(fold: .zero)] {
            XCTAssertEqual(PhoneTiltPolicy.limits(for: shape).tilted, 15, "\(shape)")
            XCTAssertEqual(PhoneTiltPolicy.limits(for: shape).upright, 10, "\(shape)")
            XCTAssertEqual(PhoneTiltPolicy.message(for: shape), "The phone is tilted. Stand it upright.")
        }
        XCTAssertEqual(PhoneTiltPolicy.message(for: .shortWide), "Fold the phone a little more")

        var tent = PhoneTiltDetector()
        XCTAssertFalse(tent.update(pitchDegrees: 20, at: 0, shape: .shortWide))
        XCTAssertFalse(tent.update(pitchDegrees: 20, at: 5, shape: .shortWide), "20 degrees is the V's own lean")
        XCTAssertFalse(tent.update(pitchDegrees: 31, at: 6, shape: .shortWide))
        XCTAssertTrue(tent.update(pitchDegrees: 31, at: 7.1, shape: .shortWide))
        XCTAssertTrue(tent.update(pitchDegrees: 26, at: 8, shape: .shortWide), "still above 25")
        XCTAssertFalse(tent.update(pitchDegrees: 24, at: 9, shape: .shortWide))

        var ordinary = PhoneTiltDetector()
        XCTAssertFalse(ordinary.update(pitchDegrees: 20, at: 0))
        XCTAssertTrue(ordinary.update(pitchDegrees: 20, at: 1.1))
    }

    // MARK: Workout layout

    func testTheStageIsFiftyTwoPercentOfWhatTheStripLeavesAndNeverUnderTheStrip() {
        let layout = Tent.layout
        XCTAssertEqual(layout.kind, .book)
        XCTAssertTrue(layout.isTent)
        XCTAssertFalse(layout.slimBar)
        XCTAssertEqual(layout.gutter, CGRect(x: 285, y: 0, width: 0, height: 466))
        let regions = layout.regions(in: Tent.local)
        XCTAssertEqual(regions.stage, Tent.stage)
        XCTAssertEqual(regions.stage.maxX, Tent.clock.minX, "the stage ends where the strip begins")
        XCTAssertFalse(regions.stage.intersects(Tent.clock))
        XCTAssertFalse(regions.stage.intersects(Tent.cutout))
        XCTAssertEqual(regions.stage.width / 594, 0.52, accuracy: 0.001)
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 0, width: 277, height: 432), "an 8 pt gap before the stage")
        XCTAssertEqual(layout.primarySize, 96)
        XCTAssertEqual(layout.countFontSize(showsMeasurements: true), 72)
        XCTAssertEqual(layout.countFontSize(showsMeasurements: false), 110)
    }

    func testThePanelHoldsEveryElementInItsOwnPlace() throws {
        let slots = try XCTUnwrap(Tent.layout.slots(in: Tent.local))
        XCTAssertEqual(slots.buttonsAxis, .vertical)
        XCTAssertEqual(slots.buttons, CGRect(x: 233, y: 12, width: 44, height: 408), "eight 44 pt buttons, 8 pt apart")
        XCTAssertEqual(slots.pause, CGRect(x: 20, y: 324, width: 96, height: 96), "lower left")
        XCTAssertEqual(slots.progress, CGRect(x: 124, y: 410, width: 101, height: 10))
        XCTAssertEqual(slots.tooHard, CGRect(x: 124, y: 360, width: 101, height: 44), "beside Pause, above the bar")
        XCTAssertEqual(slots.setLine, CGRect(x: 20, y: 286, width: 205, height: 34), "full width above Pause")
        XCTAssertEqual(slots.title, CGRect(x: 20, y: 12, width: 202, height: 44))
        XCTAssertEqual(slots.chips, CGRect(x: 20, y: 64, width: 205, height: 64))
        XCTAssertEqual(slots.measurements, CGRect(x: 20, y: 242, width: 205, height: 40))
        XCTAssertEqual(slots.count, CGRect(x: 20, y: 132, width: 205, height: 106), "fills what is free")
        XCTAssertEqual(slots.cardRoom, CGRect(x: 12, y: 12, width: 213, height: 304), "12 pt from the edge, 8 from the buttons")
        let bare = try XCTUnwrap(Tent.layout.slots(in: Tent.local, showsMeasurements: false))
        XCTAssertEqual(bare.measurements.height, 0, "no room reserved while the row is hidden")
        XCTAssertEqual(bare.count, CGRect(x: 20, y: 132, width: 205, height: 146))

        let panel: [(String, CGRect)] = [("title", slots.title), ("chips", slots.chips), ("count", slots.count),
                                         ("measurements", slots.measurements), ("pause", slots.pause),
                                         ("setLine", slots.setLine), ("tooHard", slots.tooHard),
                                         ("progress", slots.progress), ("buttons", slots.buttons)]
        for (index, first) in panel.enumerated() {
            XCTAssertLessThanOrEqual(first.1.maxX, 277, "\(first.0) is left of the stage")
            XCTAssertLessThanOrEqual(first.1.maxY, 432, "\(first.0) is inside the safe area")
            for second in panel[(index + 1)...] {
                XCTAssertFalse(first.1.intersects(second.1), "\(first.0) \(first.1) overlaps \(second.0) \(second.1)")
            }
        }
        for target in [slots.tooHard, slots.pause, slots.title] {
            XCTAssertGreaterThanOrEqual(target.height, 44)
        }
        // The cue stays on the stage, clear of the clock block.
        XCTAssertFalse(slots.cue.intersects(Tent.clock))
        XCTAssertGreaterThanOrEqual(slots.cue.minX, Tent.stage.minX)
        XCTAssertLessThanOrEqual(slots.cue.maxX, Tent.stage.maxX, "on the visible stage")
        XCTAssertEqual(Tent.layout.overlayRoom(in: Tent.local), CGRect(x: 0, y: 0, width: 225, height: 432),
                       "large overlays never cover the buttons or the stage")
    }

    func testTheCountAndTheRestClockFitUntruncated() throws {
        let slots = try XCTUnwrap(Tent.layout.slots(in: Tent.local))
        let size = Tent.layout.countFontSize
        let digits = UIFont.systemFont(ofSize: size, weight: .heavy).rounded
        let target = UIFont.systemFont(ofSize: size * 0.3, weight: .bold).rounded
        for (number, suffix) in [("15", " /15"), ("0:58", ""), ("10", " /15"), ("15", " /15")] {
            let width = (number as NSString).size(withAttributes: [.font: digits]).width
                + (suffix as NSString).size(withAttributes: [.font: target]).width
            // "0:58" and "15/15" shrink a little to fit, never below 80% of 110 pt (the panel is 205 pt wide).
            XCTAssertLessThanOrEqual(width * 0.8, slots.count.width, "\(number)\(suffix) at \(size) pt")
        }
    }

    func testOrdinaryAndBookLayoutsAreUnchanged() {
        XCTAssertFalse(Posture.book.isTent)
        XCTAssertEqual(Posture.book.regions(in: CGSize(width: 867, height: 635)).controls.width, 435.5, "20 pt fold margin")
        XCTAssertEqual(Posture.book.primarySize, 110)
        XCTAssertEqual(Posture.book.countFontSize, 130)
        XCTAssertFalse(WorkoutHUDLayout.classic.isTent)
    }

    // MARK: Complete

    func testWithTheStripOnTheLeftTheWholePanelMirrorsAndTheStageGoesLeft() throws {
        let layout = Tent.leftLayout
        XCTAssertTrue(layout.isTent)
        XCTAssertTrue(layout.isMirrored)
        XCTAssertFalse(Tent.layout.isMirrored)
        // Local space starts at window x 84: the stage is window 84...393, which is local 0...309.
        let regions = layout.regions(in: Tent.local)
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 309, height: 466), "right of the strip")
        XCTAssertEqual(regions.controls, CGRect(x: 317, y: 0, width: 277, height: 432), "an 8 pt gap after the stage")
        let slots = try XCTUnwrap(layout.slots(in: Tent.local, showsMeasurements: false))
        XCTAssertEqual(slots.buttons, CGRect(x: 317, y: 12, width: 44, height: 408), "beside the stage")
        XCTAssertEqual(slots.pause, CGRect(x: 478, y: 324, width: 96, height: 96), "outer lower right")
        XCTAssertEqual(slots.tooHard, CGRect(x: 369, y: 360, width: 101, height: 44))
        XCTAssertEqual(slots.progress, CGRect(x: 369, y: 410, width: 101, height: 10))
        XCTAssertEqual(slots.title, CGRect(x: 372, y: 12, width: 202, height: 44))
        XCTAssertEqual(slots.chips, CGRect(x: 369, y: 64, width: 205, height: 64))
        XCTAssertEqual(slots.count, CGRect(x: 369, y: 132, width: 205, height: 146))
        XCTAssertEqual(slots.cardRoom, CGRect(x: 369, y: 12, width: 213, height: 304))
        // The same panel, mirrored: every slot's width and height match the strip-on-the-right panel.
        let right = try XCTUnwrap(Tent.layout.slots(in: Tent.local, showsMeasurements: false))
        for (a, b) in [(right.buttons, slots.buttons), (right.pause, slots.pause), (right.count, slots.count),
                       (right.title, slots.title), (right.tooHard, slots.tooHard), (right.cardRoom, slots.cardRoom)] {
            XCTAssertEqual(a.size, b.size)
            XCTAssertEqual(a.minX + b.maxX, 594, accuracy: 0.001, "a mirror image across the local width")
        }
        // Window space: nothing readable or tappable under the clock block or the cutout.
        func window(_ rect: CGRect) -> CGRect { rect.offsetBy(dx: 84, dy: 0) }
        for (name, rect) in [("buttons", slots.buttons), ("pause", slots.pause), ("title", slots.title),
                             ("chips", slots.chips), ("count", slots.count), ("tooHard", slots.tooHard),
                             ("cue", slots.cue)] {
            XCTAssertFalse(window(rect).intersects(Tent.leftClock), "\(name) \(window(rect))")
            XCTAssertFalse(window(rect).intersects(Tent.leftCutout), name)
            XCTAssertGreaterThanOrEqual(window(rect).minX, name == "cue" ? 84 : 84 + 309 + 8 - 0.001, name)
        }
        // The cue is on the stage and below the block (82), with a gap.
        XCTAssertEqual(window(slots.cue), CGRect(x: 96, y: 90, width: 285, height: WorkoutHUDLayout.cueHeight))
        // Turned left: the cue is at the stage's top and clear of the block and the cutout at the bottom right.
        let rightCue = try XCTUnwrap(Tent.layout.slots(in: Tent.local)).cue
        XCTAssertEqual(rightCue.minY, 12)
        XCTAssertFalse(rightCue.intersects(Tent.clock))
        XCTAssertFalse(rightCue.intersects(Tent.cutout))
        XCTAssertEqual(layout.topScrimHeight, 82 + 24)
        XCTAssertEqual(layout.bottomScrimHeight, 0)
        XCTAssertEqual(Tent.layout.topScrimHeight, 0)
        XCTAssertEqual(Tent.layout.bottomScrimHeight, 82 + 24)
    }

    func testCompleteMirrorsWithTheStripOnTheLeft() {
        // Turned right the frame starts after the strip: the results beside it, the buttons on the other side.
        let frame = CGRect(x: 84, y: 0, width: 594, height: 432)
        let layout = WorkoutCompleteLayout.make(frame: frame, shape: .shortWide, rowCount: 3, offersHistory: true)
        let right = WorkoutCompleteLayout.make(frame: CGRect(x: 0, y: 0, width: 594, height: 432), shape: .shortWide,
                                               rowCount: 3, offersHistory: true)
        XCTAssertEqual(layout.results.width, right.results.width, accuracy: 0.001)
        XCTAssertEqual(layout.done.width, right.done.width, accuracy: 0.001)
        XCTAssertEqual(layout.done.height, right.done.height, accuracy: 0.001)
        XCTAssertEqual(layout.results.minX + right.results.maxX, 594, accuracy: 0.001)
        XCTAssertEqual(layout.done.minX + right.done.maxX, 594, accuracy: 0.001)
        XCTAssertLessThanOrEqual(layout.results.maxX, layout.done.minX - 8)
        XCTAssertGreaterThanOrEqual(layout.results.minX, 0)
        XCTAssertLessThanOrEqual(layout.done.maxX, 594)
    }

    func testCompleteUsesTheBookPage() throws {
        let frame = CGRect(x: 0, y: 0, width: 594, height: 432)
        let layout = WorkoutCompleteLayout.make(frame: frame, shape: .shortWide, rowCount: 3, offersHistory: true)
        XCTAssertTrue(layout.isSplit)
        // Buttons on the left, results on the right of a line 38% across, with an 8 pt gap.
        let line = 594 * WorkoutCompleteLayout.tentButtonsShare
        XCTAssertLessThanOrEqual(layout.done.maxX, line - 8)
        XCTAssertLessThanOrEqual(layout.history.maxX, line - 8)
        XCTAssertGreaterThanOrEqual(layout.results.minX, line + 8)
        XCTAssertLessThanOrEqual(layout.results.maxX, 594)
        XCTAssertGreaterThanOrEqual(layout.done.height, 44)
        XCTAssertGreaterThanOrEqual(layout.history.height, 44)
        XCTAssertEqual(layout.results.height, 432)
        // The ordinary wide window keeps its single page.
        XCTAssertFalse(WorkoutCompleteLayout.make(frame: frame, shape: .wide(gutter: nil), rowCount: 3,
                                                  offersHistory: true).isSplit)
    }

    // MARK: Story and Home

    func testTentStoryIsThePortraitArrangementWithTheControlsAgainstTheStrip() {
        XCTAssertEqual(StoryLayout.widePictureShare, 0.5)
        let right = StoryLayout.make(container: Tent.window, safeInsets: Tent.insets, scaledDialogueHeight: 130,
                                     shape: .shortWide)
        let left = StoryLayout.make(container: Tent.window, safeInsets: Tent.leftInsets, scaledDialogueHeight: 130,
                                    shape: .shortWide)
        XCTAssertEqual(right.controlsAxis, .vertical)
        // 5 x 44 plus four gaps of 12, centred in the strip: above the clock block at the bottom of the right strip,
        // below the one at the top of the left strip.
        XCTAssertEqual(right.controls, CGRect(x: 614, y: 104, width: 44, height: 268))
        XCTAssertEqual(left.controls, CGRect(x: 20, y: 94, width: 44, height: 268))
        XCTAssertGreaterThanOrEqual(right.controls.minX, 594)
        XCTAssertLessThanOrEqual(right.controls.maxY, 384 - 12)
        XCTAssertLessThanOrEqual(left.controls.maxX, 84)
        XCTAssertGreaterThanOrEqual(left.controls.minY, 82 + 12)
        XCTAssertEqual(right.stage, CGRect(x: 0, y: 0, width: 594, height: 466), "she is centred in what the strip leaves")
        XCTAssertEqual(left.stage, CGRect(x: 84, y: 0, width: 594, height: 466))
        for (layout, clock) in [(right, Tent.clock), (left, Tent.leftClock)] {
            XCTAssertFalse(layout.text.intersects(layout.controls))
            XCTAssertFalse(layout.text.intersects(clock))
            XCTAssertFalse(layout.ground.intersects(layout.controls))
            XCTAssertFalse(layout.controls.intersects(clock))
            XCTAssertGreaterThanOrEqual(layout.controls.width, 44)
            XCTAssertEqual(layout.text.height, 118, "the ground keeps to about 30% of the height")
            let sprite = layout.spriteFrame(aspect: 0.6)
            XCTAssertEqual(sprite.midX, layout.stage.midX, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(sprite.minY, 0, "her head stays on screen")
            XCTAssertGreaterThanOrEqual(sprite.height, 300, "she stands large")
        }
        XCTAssertEqual(right.text.minX, 18)
        XCTAssertEqual(right.text.maxX, 576, "a margin short of the strip")
        XCTAssertEqual(left.text.minX, 102)
        XCTAssertEqual(left.text.maxX, 660)
        XCTAssertEqual(right.controlsOffset.width, 596, accuracy: 0.01, "the column is moved from the flow's own place")
        let reported = StoryLayout.make(container: Tent.window, safeInsets: Tent.insets, scaledDialogueHeight: 130,
                                        shape: .shortWide, clock: CGRect(x: 594, y: 350, width: 84, height: 116))
        XCTAssertEqual(reported.controls.maxY, 350 - 12, accuracy: 0.01, "above the reported clock block")
    }

    func testTentChooserIsATallBoxThatGrowsFromTheTextBox() {
        for insets in [Tent.insets, Tent.leftInsets] {
            for scaled in [130, 900] as [CGFloat] {
                let layout = StoryLayout.make(container: Tent.window, safeInsets: insets, scaledDialogueHeight: scaled,
                                              shape: .shortWide)
                XCTAssertEqual(layout.choicesStyle, .tent)
                XCTAssertEqual(layout.choicesStyle.buttonHeight, 56)
                XCTAssertEqual(layout.choices.height, 200, "about 43% of 466, at either text size")
                XCTAssertLessThanOrEqual(layout.choices.height, 0.45 * 466, "capped at 45%")
                XCTAssertEqual(layout.choices.maxY, layout.text.maxY, accuracy: 0.01, "it grows up from the text's bottom")
                XCTAssertEqual(layout.choices.minX, layout.text.minX)
                XCTAssertEqual(layout.choices.width, layout.text.width)
                XCTAssertGreaterThan(layout.choices.height, layout.text.height)
                XCTAssertEqual(layout.menuSlot.layoutHeight, layout.text.height, "the ground does not grow")
                XCTAssertNil(layout.menuSlot.height)
                XCTAssertFalse(layout.choices.intersects(layout.controls), "the dock column stays clear")
            }
        }
        let right = StoryLayout.make(container: Tent.window, safeInsets: Tent.insets, scaledDialogueHeight: 130,
                                     shape: .shortWide)
        let left = StoryLayout.make(container: Tent.window, safeInsets: Tent.leftInsets, scaledDialogueHeight: 130,
                                    shape: .shortWide)
        XCTAssertEqual(right.choices.size, left.choices.size, "the same box either way up")
    }

    func testTentHomeIsThePhoneArrangementScaledToTheWindow() {
        let home = HomeLayout.make(shape: .shortWide, isAccessibilitySize: false,
                                   window: HomeWindow(size: Tent.window, safeTop: 0))
        XCTAssertEqual(home.heroHeight, 256, "about 55% of 466")
        XCTAssertEqual(home.columnLeading, 0)
        XCTAssertFalse(home.pinsPicture)
        XCTAssertFalse(home.hugsHero)
        let wideHome = HomeLayout.make(shape: .wide(gutter: nil), isAccessibilitySize: false,
                                       window: HomeWindow(size: CGSize(width: 951, height: 669), safeTop: 0))
        XCTAssertEqual(wideHome.columnLeading, 475.5, accuracy: 0.01)
        XCTAssertTrue(wideHome.hugsHero)
    }

    private enum Posture {
        static let book = WorkoutHUDLayout.make(
            size: CGSize(width: 951, height: 669), safeInsets: EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84),
            shape: .wide(gutter: CGRect(x: 455.5, y: 0, width: 40, height: 669)))
    }
}

private extension UIFont {
    var rounded: UIFont {
        guard let descriptor = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}

// MARK: Pictures and measured anchors

@MainActor
final class TentModeRenderTests: XCTestCase {
    private func save(_ image: UIImage, _ name: String) {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? image.pngData()?.write(to: url.appendingPathComponent("tent-\(name).png"), options: .atomic)
    }

    private func screen(_ frame: String) -> some View {
        WorkoutCameraFixtures.screen(frameID: frame, shape: .shortWide, insets: Tent.insets)
    }

    /// Draws `content` under the tent's safe area, so it never depends on the simulator.
    private func inWindow(_ content: AnyView) -> some View {
        content
            .frame(width: Tent.local.width, height: Tent.local.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
    }

    /// Turned right: the strip and the clock block are on the left, so the stage goes left and the panel right.
    func testTurnedRightThePanelStandsOnTheRightAndNothingIsUnderTheClock() throws {
        for (name, frame) in [("active", "camera-active"), ("rest", "camera-rest-coach-muted"),
                              ("effort", "camera-effort"), ("tilt", "camera-tilt")] {
            let view = WorkoutCameraFixtures.screen(frameID: frame, shape: .shortWide, insets: Tent.leftInsets)
            let result = try SnapshotHost.render(view, frameId: "tent-left-\(name)", size: Tent.window)
            save(result.image, "left-\(name)")
            for (id, rect) in result.snapshotMeasuredAnchors where id.hasPrefix("camera.") && id != "camera.container" {
                if id == "camera.cardRoom" { continue }
                XCTAssertFalse(rect.intersects(Tent.leftClock), "\(name): \(id) \(rect) is under the clock block")
                XCTAssertFalse(rect.intersects(Tent.leftCutout), "\(name): \(id) \(rect) is under the cutout")
                if id != "camera.statePill" {
                    XCTAssertGreaterThanOrEqual(rect.minX, 84 + 309 + 8 - 0.5, "\(name): \(id) \(rect) is on the stage")
                }
            }
            if let pause = result.snapshotMeasuredAnchors["camera.primary"] {
                XCTAssertEqual(pause.maxX, 658, accuracy: 1, "\(name): Pause is at the outer lower right")
            }
        }
    }

    func testEveryStateKeepsThePanelApartFromTheStageAndTheClock() throws {
        for (name, frame) in [("active", "camera-active"), ("ready", "camera-ready"), ("rest", "camera-rest-coach-muted"),
                              ("paused", "camera-paused"), ("tilt", "camera-tilt"), ("tip", "camera-tip")] {
            let result = try SnapshotHost.render(screen(frame), frameId: "tent-\(name)", size: Tent.window)
            save(result.image, name)
            let anchors = result.snapshotMeasuredAnchors
            for (id, rect) in anchors where id.hasPrefix("camera.") && id != "camera.container" {
                if id == "camera.statePill" {
                    XCTAssertGreaterThanOrEqual(rect.minX, Tent.stage.minX - 0.5, "\(name): the cue is on the stage")
                    XCTAssertLessThanOrEqual(rect.maxX, Tent.stage.maxX + 0.5, "\(name): the cue ends before the strip")
                }
                if id == "camera.cardRoom" { continue }
                XCTAssertFalse(rect.intersects(Tent.clock), "\(name): \(id) \(rect) is under the clock block")
                if id != "camera.statePill" {
                    XCTAssertLessThanOrEqual(rect.maxX, 277 + 0.5, "\(name): \(id) \(rect) is left of the stage")
                }
            }
            let panel = ["camera.title", "camera.micChip", "camera.repCount", "camera.tooHard", "camera.primary",
                         "camera.progressBar", "camera.setLine", "camera.controlStrip"]
            let present = panel.compactMap { id in anchors[id].map { (id, $0) } }
            XCTAssertGreaterThanOrEqual(present.count, 6, name)
            for (index, first) in present.enumerated() {
                for second in present[(index + 1)...] {
                    XCTAssertFalse(first.1.insetBy(dx: 0.5, dy: 0.5).intersects(second.1),
                                   "\(name): \(first.0) \(first.1) overlaps \(second.0) \(second.1)")
                }
            }
            let strip = try XCTUnwrap(anchors["camera.controlStrip"], name)
            XCTAssertGreaterThanOrEqual(strip.height, 8 * 44, "\(name): eight 44 pt buttons in one column")
            for id in ["camera.close", "camera.speaker", "camera.mic", "camera.primary"] {
                let target = try XCTUnwrap(anchors[id], "\(name): \(id)")
                XCTAssertGreaterThanOrEqual(target.width, 43.99, "\(name): \(id)")
                XCTAssertGreaterThanOrEqual(target.height, 43.99, "\(name): \(id)")
            }
            if let hard = anchors["camera.tooHard"] {
                XCTAssertGreaterThanOrEqual(hard.height, 43.99, name)
                XCTAssertLessThanOrEqual(hard.height, 46, "\(name): \"Too hard?\" is on one line")
                XCTAssertLessThanOrEqual(hard.width, 101 + 0.5, name)
            }
            let count = try XCTUnwrap(anchors["camera.repCount"], name)
            let slots = try XCTUnwrap(Tent.layout.slots(in: Tent.local, showsMeasurements: false))
            XCTAssertTrue(slots.count.insetBy(dx: -1, dy: -1).contains(count), "\(name): \(count) leaves \(slots.count)")
            XCTAssertGreaterThanOrEqual(count.height, 110 * 0.8, "\(name): the digits are big enough for 2-3 m")
        }
    }

    func testTheTiltCueUsesTheTentWording() {
        let tent = WorkoutCameraFixtures.viewState(frameID: "camera-tilt", shape: .shortWide)
        XCTAssertEqual(tent.presentation.instructionText, "Fold the phone a little more")
        let phone = WorkoutCameraFixtures.viewState(frameID: "camera-tilt")
        XCTAssertEqual(phone.presentation.instructionText, "The phone is tilted. Stand it upright.")
    }

    func testCardsOpenOverThePanelAndNeverTheStage() throws {
        let layout = Tent.layout
        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil,
                                     plan: WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        }))
        _ = session.handle(.opened, at: 0)
        let cards: [(String, AnyView)] = [
            ("effort", AnyView(EffortCardView(state: EffortCardState(id: UUID(), unit: .reps, setCount: 1, amount: 8),
                                              showsVoiceHint: true, onAdjust: { _ in }, onRate: { _ in },
                                              onSkip: {}, layout: layout))),
            ("bonus", AnyView(BonusOfferView(state: BonusOfferState(id: UUID(), offered: .reps(1)),
                                             showsVoiceHint: true, onAccept: {}, onDecline: {}, layout: layout))),
            ("tooHard", AnyView(TooHardOfferView(state: TooHardOfferState(id: UUID(), easierVersion: .init(
                                                     name: "Wall Push-Up", amountLabel: "5 reps")),
                                                 onStopHere: {}, onEasierVersion: {}, onDismiss: {}, layout: layout))),
            ("chooser", AnyView(ExerciseChooserOverlay(session: session, voiceActive: true,
                                                       onSelect: { _ in }, onCancel: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))),
            ("complete", AnyView(ExerciseCompleteCard(session: session, onAnotherRound: {}, onChooseExercise: {},
                                                      onEndWorkout: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))),
        ]
        for (name, card) in cards {
            let combined = ZStack {
                screen("camera-active")
                inWindow(card)
            }
            let result = try SnapshotHost.render(combined, frameId: "tent-\(name)", size: Tent.window)
            save(result.image, name)
            if name == "chooser" || name == "complete" { continue }
            if let room = result.snapshotMeasuredAnchors["camera.cardRoom"] {
                XCTAssertGreaterThanOrEqual(room.minX, 12 - 0.5, "\(name): 12 pt from the edge")
                XCTAssertLessThanOrEqual(room.maxX, 225 + 0.5, "\(name): 8 pt from the buttons")
            }
        }
    }

    func testTheFinishPageSplitsLeftAndRight() throws {
        let model = WorkoutCompleteViewModel(record: WorkoutCompleteFixtures.record, router: AppRouter())
        let result = try SnapshotHost.render(
            WorkoutCompleteScreen(viewModel: model, onDone: {})
                .safeAreaPadding(.bottom, Tent.insets.bottom)
                .safeAreaPadding(.trailing, Tent.insets.trailing)
                .ignoresSafeArea()
                .environment(\.windowShape, .shortWide),
            frameId: "tent-finish", testCase: self, size: Tent.window, colorScheme: .light)
        save(result.image, "finish")
        let anchors = result.snapshotMeasuredAnchors
        for id in ["complete.done", "complete.history", "complete.close"] {
            let frame = try XCTUnwrap(anchors[id], id)
            XCTAssertLessThanOrEqual(frame.maxX, 594 * 0.38 - 8 + 0.5, "\(id) is left of the results")
        }
        for id in ["complete.title", "complete.stats", "complete.exercises"] {
            let frame = try XCTUnwrap(anchors[id], id)
            XCTAssertGreaterThanOrEqual(frame.minX, 594 * 0.38 + 8 - 0.5, "\(id) is right of the line")
            XCTAssertLessThanOrEqual(frame.maxX, 594 + 0.5, "\(id) clears the dock strip")
        }
    }
}
