import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// Tent mode: a foldable standing in a V with the outer screen sideways, 678 x 466 pt. Measured on the simulated Duo:
/// turned left (interface orientation 4) the insets are right 84 and bottom 34 with the clock block at
/// (594, 384, 84, 82) and the camera cutout at (612, 400, 37, 37); turned right (3) they are left 84 and bottom 34, the
/// block (0, 0, 84, 82) and the cutout (29, 29, 37, 37). Not yet measured on a phone.
private enum Tent {
    static let window = DuoPostures.tentRight.size
    static let insets = DuoPostures.tentRight.safeInsets
    static let local = DuoPostures.tentRight.chrome.content.size
    static let clock = CGRect(x: 594, y: 384, width: 84, height: 82)
    static let cutout = CGRect(x: 612, y: 400, width: 37, height: 37)
    // Turned right: the strip is on the left.
    static let leftInsets = DuoPostures.tentLeft.safeInsets
    static let leftClock = CGRect(x: 0, y: 0, width: 84, height: 82)
    static let leftCutout = CGRect(x: 29, y: 29, width: 37, height: 37)
    static let leftLayout = WorkoutHUDLayout.make(chrome: DuoPostures.tentLeft.chrome)
    /// Everything beside the strip: 594 pt wide and the window's full height.
    static let stage = CGRect(x: 0, y: 0, width: 594, height: 466)
    static let layout = WorkoutHUDLayout.make(chrome: DuoPostures.tentRight.chrome)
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

    func testShortWideWantsTheWidePicture() {
        XCTAssertEqual(WindowShape.shortWide.cameraPicture, .wide)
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
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .tent).tilted, 30)
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .tent).upright, 25)
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .handheld).tilted, 15)
        XCTAssertEqual(PhoneTiltPolicy.limits(for: .handheld).upright, 10)
        XCTAssertEqual(PhoneTiltPolicy.message(for: .handheld), "The phone is tilted. Stand it upright.")
        XCTAssertEqual(PhoneTiltPolicy.message(for: .tent), "Fold the phone a little more")

        var tent = PhoneTiltDetector()
        XCTAssertFalse(tent.update(pitchDegrees: 20, at: 0, stand: .tent))
        XCTAssertFalse(tent.update(pitchDegrees: 20, at: 5, stand: .tent), "20 degrees is the V's own lean")
        XCTAssertFalse(tent.update(pitchDegrees: 31, at: 6, stand: .tent))
        XCTAssertTrue(tent.update(pitchDegrees: 31, at: 7.1, stand: .tent))
        XCTAssertTrue(tent.update(pitchDegrees: 26, at: 8, stand: .tent), "still above 25")
        XCTAssertFalse(tent.update(pitchDegrees: 24, at: 9, stand: .tent))

        var ordinary = PhoneTiltDetector()
        XCTAssertFalse(ordinary.update(pitchDegrees: 20, at: 0))
        XCTAssertTrue(ordinary.update(pitchDegrees: 20, at: 1.1))
    }

    func testOnlyTheShortWideShapeStandsInATent() {
        XCTAssertEqual(WorkoutCoachModel.phoneStand(for: .shortWide), .tent)
        for shape in [WindowShape.phone, .short, .tall, .wide(gutter: nil), .laptop(fold: .zero)] {
            XCTAssertEqual(WorkoutCoachModel.phoneStand(for: shape), .handheld, "\(shape)")
        }
    }

    // MARK: Workout layout

    func testATentDocksLikeAFlatScreenWithTheCameraAcrossEverythingBesideTheStrip() {
        let layout = Tent.layout
        XCTAssertEqual(layout.kind, .dock)
        XCTAssertTrue(layout.isTent)
        XCTAssertFalse(layout.isMirrored)
        XCTAssertTrue(layout.slimBar)
        XCTAssertNil(layout.slots(in: Tent.local), "the controls float over the picture")
        let regions = layout.regions(in: Tent.local)
        XCTAssertEqual(regions.stage, Tent.stage)
        XCTAssertEqual(regions.stage.maxX, Tent.clock.minX, "the stage ends where the strip begins")
        XCTAssertEqual(regions.controls, CGRect(origin: .zero, size: Tent.local))
        // Five buttons, hugging the clock block at the strip's bottom.
        XCTAssertEqual(regions.dock, CGRect(x: 594, y: 114, width: 84, height: 260))
        XCTAssertEqual(layout.primarySize, 56)
        XCTAssertEqual(layout.topInset, 12, "no upright clock block to drop below")
        XCTAssertEqual(layout.cardTopClearance, 0)
    }

    func testFiveButtonsStandInAShortStripClearOfTheClockAtEitherEnd() throws {
        for (layout, clock, insets) in [(Tent.layout, Tent.clock, Tent.insets),
                                        (Tent.leftLayout, Tent.leftClock, Tent.leftInsets)] {
            let column = try WorkoutHUDLayout.Control.allCases.map {
                let center = try XCTUnwrap(layout.dockedControlCenter($0, in: Tent.local))
                return CGRect(x: center.x - 22 + insets.leading, y: center.y - 22 + insets.top, width: 44, height: 44)
            }
            for (first, second) in zip(column, column.dropFirst()) {
                XCTAssertEqual(second.minY - first.maxY, 10, accuracy: 0.001)
            }
            for rect in column {
                XCTAssertGreaterThanOrEqual(rect.minY, 20)
                XCTAssertLessThanOrEqual(rect.maxY, 466 - max(20, insets.bottom))
                XCTAssertFalse(rect.intersects(clock.insetBy(dx: -8, dy: -7.99)), "\(rect) by \(clock)")
            }
        }
    }

    func testWithTheStripOnTheLeftTheColumnAndPauseMirror() {
        let layout = Tent.leftLayout
        XCTAssertEqual(layout.kind, .dock)
        XCTAssertTrue(layout.isMirrored)
        // The screen's space starts after the strip, so the strip is left of it, below the block (82) and a gap.
        XCTAssertEqual(layout.regions(in: Tent.local).dock, CGRect(x: -84, y: 92, width: 84, height: 260))
        XCTAssertEqual(layout.regions(in: Tent.local).stage, Tent.stage)
        XCTAssertEqual(layout.cardTopClearance, 91, "cards start a point below the block and its clearance")
        let place = layout.tooHardPlacement(in: Tent.local)
        XCTAssertEqual(place.alignment, .leading)
        XCTAssertEqual(place.padding.leading, 16)
        XCTAssertEqual(Tent.layout.tooHardPlacement(in: Tent.local).alignment, .trailing)
    }

    func testATentDrawsItsCountLargeAndGivesTheTitleRoom() {
        XCTAssertEqual(Tent.layout.slimCountSize, 72)
        XCTAssertEqual(Tent.leftLayout.slimCountSize, 72)
        XCTAssertEqual(Tent.layout.titleBox, CGSize(width: 226, height: 56))
        let flat = WorkoutHUDLayout.make(chrome: DuoPostureFixtures.chrome(
            CGSize(width: 678, height: 500), Tent.insets, shape: .wide(gutter: nil)))
        XCTAssertEqual(flat.slimCountSize, 40)
        XCTAssertEqual(flat.titleBox, CGSize(width: 202, height: 44))
    }

    func testAStripTooShortForTheButtonsKeepsThemOffIt() {
        let tall = WindowChrome.Occlusion(kind: .clock,
                                          region: .init(frame: CGRect(x: 594, y: 0, width: 84, height: 220)),
                                          isFallback: false)
        let chrome = WindowChrome.resolved(size: Tent.window, safeInsets: Tent.insets, divisions: [],
                                           occlusions: [tall], shape: .shortWide)
        let layout = WorkoutHUDLayout.make(chrome: chrome)
        XCTAssertEqual(layout.kind, .classic, "under 260 pt is left between the block and the cutout")
        XCTAssertNil(layout.dockedControlCenter(.close, in: Tent.local))
    }

    /// The stage is landscape, so it takes the 4:3 picture: a standing body keeps its whole height, where the 3:4 one
    /// would be cropped to little more than half.
    func testTheTentPictureKeepsItsWholeHeight() {
        let size = WorkoutStageFill.contentSize(picture: WindowShape.shortWide.cameraPicture, aspect: 4.0 / 3.0,
                                                stage: Tent.stage.size, window: .shortWide)
        XCTAssertEqual(size.height, 466, accuracy: 0.001)
        XCTAssertEqual(size.width, 466 * 4.0 / 3.0, accuracy: 0.001)
    }

    func testOrdinaryAndBookLayoutsAreNotTents() {
        XCTAssertFalse(Posture.book.isTent)
        XCTAssertEqual(Posture.book.regions(in: CGSize(width: 867, height: 635)).controls.width, 435.5, "20 pt fold margin")
        XCTAssertEqual(Posture.book.primarySize, 110)
        XCTAssertEqual(Posture.book.countFontSize, 130)
        XCTAssertFalse(WorkoutHUDLayout.classic.isTent)
    }

    // MARK: Complete

    func testCompleteMirrorsWithTheStripOnTheLeft() {
        // Turned right the frame starts after the strip: the results beside it, the buttons on the other side.
        let frame = DuoPostures.tentLeft.chrome.content
        let layout = WorkoutCompleteLayout.make(frame: frame, shape: .shortWide, isMirrored: true, rowCount: 3,
                                                offersHistory: true)
        let right = WorkoutCompleteLayout.make(frame: DuoPostures.tentRight.chrome.content, shape: .shortWide,
                                               isMirrored: false, rowCount: 3, offersHistory: true)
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
        let frame = DuoPostures.tentRight.chrome.content
        let layout = WorkoutCompleteLayout.make(frame: frame, shape: .shortWide, isMirrored: false, rowCount: 3,
                                                offersHistory: true)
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
        XCTAssertFalse(WorkoutCompleteLayout.make(frame: frame, shape: .wide(gutter: nil), isMirrored: false,
                                                  rowCount: 3, offersHistory: true).isSplit)
    }

    // MARK: Story and Home

    func testTentStoryIsThePortraitArrangementWithTheControlsAgainstTheStrip() {
        XCTAssertEqual(StoryLayout.widePictureShare, 0.5)
        let right = StoryLayout.make(container: Tent.window, safeInsets: Tent.insets, scaledDialogueHeight: 130,
                                     chrome: DuoPostures.tentRight.chrome)
        let left = StoryLayout.make(container: Tent.window, safeInsets: Tent.leftInsets, scaledDialogueHeight: 130,
                                    chrome: DuoPostures.tentLeft.chrome)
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
            XCTAssertFalse(layout.panel.intersects(layout.controls))
            XCTAssertFalse(layout.controls.intersects(clock))
            XCTAssertGreaterThanOrEqual(layout.controls.width, 44)
            XCTAssertEqual(layout.text.height, 118, "the sheet keeps to about 30% of the height")
            let sprite = layout.spriteFrame(aspect: 0.6)
            XCTAssertEqual(sprite.midX, layout.stage.midX, accuracy: 0.01)
            XCTAssertGreaterThanOrEqual(sprite.minY, 0, "her head stays on screen")
            XCTAssertGreaterThanOrEqual(sprite.height, 300, "she stands large")
        }
        XCTAssertEqual(right.text.minX, 18)
        XCTAssertEqual(right.text.maxX, 576, "a margin short of the strip")
        XCTAssertEqual(left.text.minX, 102)
        XCTAssertEqual(left.text.maxX, 660)
        let reported = StoryLayout.make(container: Tent.window, safeInsets: Tent.insets, scaledDialogueHeight: 130,
                                        chrome: DuoPostureFixtures.chrome(
                                            Tent.window, Tent.insets, shape: .shortWide,
                                            clock: CGRect(x: 594, y: 350, width: 84, height: 116)))
        XCTAssertEqual(reported.controls.maxY, 350 - 12, accuracy: 0.01, "above the reported clock block")
    }

    func testTentChooserIsTheSheetGrownUpward() {
        for posture in [DuoPostures.tentRight, DuoPostures.tentLeft] {
            let insets = posture.safeInsets
            for scaled in [130, 900] as [CGFloat] {
                let layout = StoryLayout.make(container: Tent.window, safeInsets: insets, scaledDialogueHeight: scaled,
                                              chrome: posture.chrome)
                XCTAssertEqual(layout.panel, CGRect(x: insets.leading, y: 294, width: 594, height: 172))
                // Title, one row of 56 pt choices and the ways out: 178 pt with their gaps and padding.
                XCTAssertEqual(layout.panel(choicesHeight: 178), CGRect(x: insets.leading, y: 234, width: 594, height: 232))
                XCTAssertEqual(layout.panel(choicesHeight: 5000).height, 256.3, accuracy: 0.01, "at most 55% of 466")
                XCTAssertFalse(layout.panel(choicesHeight: 5000).intersects(layout.controls), "the column stays clear")
            }
        }
    }

    func testTentHomeIsThePhoneArrangementScaledToTheWindow() {
        let home = HomeLayout.make(chrome: DuoPostures.tentRight.chrome, isAccessibilitySize: false)
        XCTAssertEqual(home.heroHeight, 256, "about 55% of 466")
        XCTAssertEqual(home.columnLeading, 0)
        XCTAssertFalse(home.pinsPicture)
        XCTAssertFalse(home.hugsHero)
        let wideHome = HomeLayout.make(chrome: DuoPostures.flat.chrome, isAccessibilitySize: false)
        XCTAssertEqual(wideHome.columnLeading, 475.5, accuracy: 0.01)
        XCTAssertTrue(wideHome.hugsHero)
    }

    private enum Posture {
        static let book = WorkoutHUDLayout.make(chrome: DuoPostures.book.chrome)
    }
}

// MARK: Pictures and measured anchors

@MainActor
final class TentModeRenderTests: XCTestCase {
    private func save(_ image: UIImage?, _ name: String) {
        guard SnapshotHost.wantsPictures, let image else { return }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? image.pngData()?.write(to: url.appendingPathComponent("tent-\(name).png"), options: .atomic)
    }

    private func screen(_ frame: String) -> some View {
        WorkoutCameraFixtures.screen(frameID: frame, chrome: DuoPostures.tentRight.chrome)
    }

    /// Draws `content` under the tent's safe area, so it never depends on the simulator.
    private func inWindow(_ content: AnyView) -> some View {
        content
            .frame(width: Tent.local.width, height: Tent.local.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .ignoresSafeArea()
    }

    /// The strip's buttons stand in the strip and clear of the clock and cutout; everything else stays beside it.
    func testEveryStatePutsTheButtonsInTheStripAndTheRestBesideIt() throws {
        let buttons = ["camera.close", "camera.speaker", "camera.mic", "camera.tool.exerciseGuide",
                       "camera.tool.nextSet"]
        let turns: [(String, DuoPostures.Entry, CGRect, CGRect, CGRect)] = [
            ("tent", DuoPostures.tentRight, CGRect(x: 594, y: 0, width: 84, height: 466), Tent.clock, Tent.cutout),
            ("tent-left", DuoPostures.tentLeft, CGRect(x: 0, y: 0, width: 84, height: 466), Tent.leftClock,
             Tent.leftCutout)]
        for (turn, posture, strip, clock, cutout) in turns {
            for (name, frame) in [("active", "camera-active"), ("ready", "camera-ready"),
                                  ("rest", "camera-rest-coach-muted"), ("paused", "camera-paused"),
                                  ("tilt", "camera-tilt"), ("tip", "camera-tip")] {
                let view = WorkoutCameraFixtures.screen(frameID: frame, chrome: posture.chrome, picture: .wide)
                let result = try SnapshotHost.render(view, frameId: "\(turn)-\(name)", size: Tent.window)
                save(result.drawn, turn == "tent" ? name : "left-\(name)")
                let anchors = result.snapshotMeasuredAnchors
                for id in buttons + ["camera.primary"] {
                    let rect = try XCTUnwrap(anchors[id], "\(turn) \(name): \(id)")
                    XCTAssertGreaterThanOrEqual(rect.width, 43.99, "\(turn) \(name): \(id)")
                    XCTAssertGreaterThanOrEqual(rect.height, 43.99, "\(turn) \(name): \(id)")
                    XCTAssertEqual(strip.insetBy(dx: -0.5, dy: -0.5).contains(rect), id != "camera.primary",
                                   "\(turn) \(name): \(id) \(rect)")
                }
                for (id, rect) in anchors where id.hasPrefix("camera.") && id != "camera.container" {
                    XCTAssertFalse(rect.intersects(clock), "\(turn) \(name): \(id) \(rect) is under the clock block")
                    XCTAssertFalse(rect.intersects(cutout), "\(turn) \(name): \(id) \(rect) is under the cutout")
                }
                if let pill = anchors["camera.statePill"] {
                    XCTAssertFalse(pill.intersects(strip), "\(turn) \(name): the cue \(pill) is in the strip")
                }
                let pause = try XCTUnwrap(anchors["camera.primary"])
                XCTAssertEqual(pause.midX < Tent.window.width / 2, turn == "tent-left",
                               "\(turn) \(name): Pause is on the strip's side \(pause)")
            }
        }
    }

    func testTheLargeCountFitsTheBarWithoutGrowingIt() throws {
        var hold = ShoulderPressExercise.definition()
        hold.doseUnit = .seconds
        hold.targetReps = 600...600
        // A target past the count keeps the set running.
        var press = ShoulderPressExercise.definition()
        press.targetReps = 150...150
        var curl = HammerCurlExercise.definition()
        curl.targetReps = 150...150
        let cases: [(String, String, ExerciseDefinition?, Int)] = [
            ("count", "camera-active", nil, 6), ("count105", "camera-active", press, 105),
            ("sides", "camera-active", curl, 105),
            ("hold", "camera-ready", hold, 6), ("restLarge", "camera-rest-coach-muted", nil, 6),
        ]
        for (turn, posture) in [("tent", DuoPostures.tentRight), ("tent-left", DuoPostures.tentLeft)] {
            for (name, frame, lead, reps) in cases {
                let view = WorkoutCameraFixtures.screen(frameID: frame, chrome: posture.chrome, picture: .wide,
                                                        lead: lead, reps: reps)
                let result = try SnapshotHost.render(view, frameId: "\(turn)-\(name)", size: Tent.window)
                save(result.drawn, turn == "tent" ? name : "left-\(name)")
                let anchors = result.snapshotMeasuredAnchors
                let bar = try XCTUnwrap(anchors["camera.setSummary"])
                let count = try XCTUnwrap(anchors["camera.repCount"])
                let line = try XCTUnwrap(anchors["camera.progressBar"])
                let pause = try XCTUnwrap(anchors["camera.primary"])
                let resting = frame == "camera-rest-coach-muted"
                XCTAssertEqual(bar.height, resting ? 104 : 80, accuracy: 0.5, "\(turn) \(name)")
                XCTAssertGreaterThanOrEqual(count.height, 80 * 0.9, "\(turn) \(name): 72 pt digits \(count)")
                XCTAssertGreaterThanOrEqual(line.width, 120, "\(turn) \(name): \(line)")
                XCTAssertEqual(pause.width, 56, accuracy: 0.5, "\(turn) \(name)")
                XCTAssertTrue(bar.insetBy(dx: -0.5, dy: -3.5).contains(count), "\(turn) \(name): \(count) \(bar)")
                XCTAssertFalse(count.intersects(line), "\(turn) \(name): \(count) \(line)")
                XCTAssertFalse(count.intersects(pause), "\(turn) \(name): \(count) \(pause)")
                XCTAssertEqual(count.midX > line.midX, turn == "tent-left", "\(turn) \(name): mirrored")
            }
        }
    }

    /// The strip is a side of the hardware, so a right-to-left language must not move the dock's buttons.
    func testTheDocksButtonsKeepTheirPlacesRightToLeft() throws {
        let controls: [(String, WorkoutHUDLayout.Control)] = [
            ("camera.close", .close), ("camera.speaker", .speaker), ("camera.mic", .microphone),
        ]
        let tools = ["camera.tool.exerciseGuide", "camera.tool.nextSet"]
        for posture in [DuoPostures.tentRight, DuoPostures.tentLeft, DuoPostures.closed] {
            let chrome = posture.chrome
            let layout = WorkoutHUDLayout.make(chrome: chrome)
            let local = chrome.content.size
            let strip = try XCTUnwrap(layout.regions(in: local).dock, posture.name)
            let origin = CGPoint(x: chrome.safeInsets.leading, y: chrome.safeInsets.top)
            let view = WorkoutCameraFixtures.screen(frameID: "camera-active", chrome: chrome, direction: .rightToLeft)
            let result = try SnapshotHost.render(view, frameId: "rtl-\(posture.name)", chrome: chrome)
            save(result.drawn, "rtl-\(posture.name)")
            let anchors = result.snapshotMeasuredAnchors
            for (id, control) in controls {
                let drawn = try XCTUnwrap(anchors[id], "\(posture.name): \(id)")
                let planned = try XCTUnwrap(layout.dockedControlCenter(control, in: local), id)
                XCTAssertEqual(drawn.midX, origin.x + planned.x, accuracy: 1, "\(posture.name): \(id) \(drawn)")
                XCTAssertEqual(drawn.midY, origin.y + planned.y, accuracy: 1, "\(posture.name): \(id) \(drawn)")
            }
            for id in tools {
                let drawn = try XCTUnwrap(anchors[id], "\(posture.name): \(id)")
                XCTAssertEqual(drawn.midX, origin.x + strip.midX, accuracy: 1, "\(posture.name): \(id) \(drawn)")
            }
        }
    }

    /// The ghost stands clear of the title and the bar until it is fitted to the user.
    func testTheUnfittedGhostStandsBetweenTheTitleAndTheBar() throws {
        for posture in [DuoPostures.tentRight, DuoPostures.tentLeft] {
            let layout = WorkoutHUDLayout.make(chrome: posture.chrome)
            let local = posture.chrome.content.size
            let stage = layout.regions(in: local).stage
            let clear = try XCTUnwrap(layout.ghostClear(in: local), posture.name)
            for picture in [CameraPictureShape.standard, .wide] {
                let aspect = CameraCapturePlan.aspectRatio(of: picture, angle: CameraRotation.ordinaryAngle)
                let size = WorkoutStageFill.contentSize(picture: picture, aspect: aspect, stage: stage.size,
                                                        window: posture.shape)
                let shift = CGPoint(x: (stage.width - size.width) / 2, y: (stage.height - size.height) / 2)
                for exercise in ExerciseCatalog.all {
                    let motion = exercise.guide.motion
                    for sample in [motion.startSample, motion.topSample] {
                        let figure = WorkoutGhostGeometry.ideal(
                            overlay: nil, motion: motion, cameraView: exercise.cameraView, containerSize: size,
                            sample: sample, clear: clear.offsetBy(dx: -shift.x, dy: -shift.y))
                        let ys = figure.joints.values.map { $0.y + shift.y }
                        let label = "\(posture.name) \(picture) \(exercise.id.rawValue)"
                        XCTAssertGreaterThanOrEqual(try XCTUnwrap(ys.min(), label), clear.minY - 0.5, label)
                        XCTAssertLessThanOrEqual(try XCTUnwrap(ys.max(), label), clear.maxY + 0.5, label)
                    }
                }
            }
        }
        XCTAssertNil(WorkoutHUDLayout.classic.ghostClear(in: CGSize(width: 393, height: 759)))
    }

    /// The stage hands the clear part on to the ghost: the title's and the bar's rows stay black.
    func testTheStageDrawsTheUnfittedGhostOnlyInTheClearPart() throws {
        let chrome = DuoPostures.tentRight.chrome
        let layout = WorkoutHUDLayout.make(chrome: chrome)
        let stage = layout.regions(in: chrome.content.size).stage.size
        let clear = try XCTUnwrap(layout.ghostClear(in: chrome.content.size))
        let exercise = ShoulderPressExercise.definition()
        let view = WorkoutStageView(
            visual: WorkoutCameraFixtures.viewState(frameID: "camera-ready", shape: .shortWide).visual,
            exercise: exercise, overlay: nil, ghostFitOverlay: nil, guideMetrics: nil, thresholds: [:],
            holdProgress: { nil }, tip: nil, hudRects: [], tipProtectedRects: { _ in [] }, picture: .wide,
            pictureAspect: 4.0 / 3.0, ghostClear: clear) { Color.black }
            .environment(\.windowShape, .shortWide)
            .frame(width: stage.width, height: stage.height)
        let renderer = ImageRenderer(content: view.environment(\.motionPolicy, .reduced))
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        var bytes = [UInt8](repeating: 0, count: image.width * image.height)
        let context = try XCTUnwrap(CGContext(data: &bytes, width: image.width, height: image.height,
                                              bitsPerComponent: 8, bytesPerRow: image.width,
                                              space: CGColorSpaceCreateDeviceGray(),
                                              bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let lit = (0..<image.height).filter { row in
            bytes[(row * image.width)..<((row + 1) * image.width)].contains { $0 > 20 }
        }
        XCTAssertGreaterThanOrEqual(CGFloat(try XCTUnwrap(lit.first, "no ghost drawn")), clear.minY - 12)
        XCTAssertLessThanOrEqual(CGFloat(try XCTUnwrap(lit.last)), clear.maxY + 12)
    }

    /// The clock is dark over a sheet or a finish page and light over the camera; an ordinary iPhone is left alone.
    func testTheClockFollowsTheWorkoutsPage() throws {
        func check(_ label: String, _ scheme: ColorScheme, _ harness: WorkoutCoachHarness) {
            for posture in [DuoPostures.tentRight, DuoPostures.tall, DuoPostures.closed, DuoPostures.laptop] {
                XCTAssertEqual(WorkoutCoachView.statusBarScheme(shape: posture.shape, model: harness.model), scheme,
                               "\(label) \(posture.name)")
            }
            XCTAssertNil(WorkoutCoachView.statusBarScheme(shape: .phone, model: harness.model), label)
        }

        let during = try workout(planned: false)
        check("during a set", .dark, during)
        during.model.send(.showGuide)
        check("guide up", .light, during)
        during.model.send(.hideGuide)
        during.model.send(.showVoiceHelp)
        check("help up", .light, during)
        during.model.send(.hideVoiceHelp)
        check("help closed", .dark, during)
        during.model.send(.endWorkout)
        XCTAssertEqual(during.model.session.phase, .ended)
        check("ended by hand", .light, during)

        let routine = try workout(planned: true)
        finishExercise(routine)
        check("plan finished", .light, routine)

        let single = try workout(planned: false)
        finishExercise(single)
        check("single exercise finished", .dark, single)
    }

    /// A coach counting its first set of the shoulder press, alone or as a one-set routine.
    private func workout(planned: Bool) throws -> WorkoutCoachHarness {
        let exercise = ShoulderPressExercise.definition()
        let plan = planned ? WorkoutPlan(name: "One", items: [
            WorkoutPlanItem(id: UUID(), exerciseID: exercise.id, sets: 1, targetReps: exercise.targetReps)
        ]) : nil
        let harness = WorkoutCoachHarness.make(preferences: InMemoryPreferences(), initialExercise: exercise.id,
                                               plan: plan)
        let variant = try XCTUnwrap(ReadyPoseFixtures.variants(for: exercise).first { $0.name == "full" })
        harness.model.onAppear(isApplicationActive: true)
        harness.camera.emit(.running)
        for _ in 0..<20 where harness.model.session.phase != .ready {
            harness.camera.emit(.frame(ReadyPoseFixtures.frame(variant, at: harness.clock.now)))
            harness.clock.advance(by: 0.1)
        }
        harness.model.send(.start)
        XCTAssertEqual(harness.model.session.phase, .exercising)
        return harness
    }

    private func finishExercise(_ harness: WorkoutCoachHarness) {
        for _ in 0..<8 where harness.model.session.phase != .exerciseComplete {
            harness.model.send(.nextSet)
            if harness.model.session.phase == .resting { harness.model.send(.start) }
        }
        harness.model.skipEffort()
        harness.model.declineBonus()
        XCTAssertTrue(harness.model.showsCompletionCard)
    }

    func testTheTiltCueUsesTheTentWording() {
        let tent = WorkoutCameraFixtures.viewState(frameID: "camera-tilt", shape: .shortWide)
        XCTAssertEqual(tent.presentation.instructionText, "Fold the phone a little more")
        let phone = WorkoutCameraFixtures.viewState(frameID: "camera-tilt")
        XCTAssertEqual(phone.presentation.instructionText, "The phone is tilted. Stand it upright.")
    }

    func testCardsOpenClearOfTheStripAndTheBar() throws {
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
            save(result.drawn, name)
            if name == "complete" {
                let drawn = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.complete"])
                XCTAssertGreaterThanOrEqual(drawn.minY, -0.5, "it scrolls rather than run off the top \(drawn)")
            }
            let anchor = ["effort": "camera.effortCard", "bonus": "camera.bonusCard",
                          "tooHard": "camera.tooHardCard"][name]
            guard let anchor else { continue }
            let drawn = try XCTUnwrap(result.snapshotMeasuredAnchors[anchor], name)
            XCTAssertGreaterThanOrEqual(drawn.minY, -0.5, "\(name): \(drawn)")
            XCTAssertLessThanOrEqual(drawn.maxY, 432 - 110 + 0.5, "\(name): clear of the slim bar \(drawn)")
            XCTAssertLessThanOrEqual(drawn.maxX, 594 + 0.5, "\(name): beside the strip \(drawn)")
        }
    }

    func testTheFinishPageSplitsLeftAndRight() throws {
        let model = WorkoutCompleteViewModel(record: WorkoutCompleteFixtures.record, router: AppRouter())
        let result = try SnapshotHost.render(
            WorkoutCompleteScreen(viewModel: model, onDone: {})
                .safeAreaPadding(.bottom, Tent.insets.bottom)
                .safeAreaPadding(.trailing, Tent.insets.trailing)
                .ignoresSafeArea()
                .windowChrome(DuoPostures.tentRight.chrome),
            frameId: "tent-finish", testCase: self, size: Tent.window, colorScheme: .light)
        save(result.drawn, "finish")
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

    /// Turned the other way, the screen itself sees that its frame starts after the strip and swaps the sides.
    func testTheFinishPageMirrorsWithTheStripOnTheLeft() throws {
        let posture = DuoPostures.tentLeft
        let model = WorkoutCompleteViewModel(record: WorkoutCompleteFixtures.record, router: AppRouter())
        let result = try SnapshotHost.render(
            WorkoutCompleteScreen(viewModel: model, onDone: {})
                .safeAreaPadding(.bottom, posture.safeInsets.bottom)
                .safeAreaPadding(.leading, posture.safeInsets.leading)
                .ignoresSafeArea()
                .windowChrome(posture.chrome),
            frameId: "tent-left-finish", testCase: self, size: posture.size, colorScheme: .light)
        save(result.drawn, "left-finish")
        let done = try XCTUnwrap(result.snapshotMeasuredAnchors["complete.done"])
        let title = try XCTUnwrap(result.snapshotMeasuredAnchors["complete.title"])
        XCTAssertLessThan(title.maxX, done.minX, "the results are on the strip's side, the buttons on the other")
        XCTAssertGreaterThanOrEqual(title.minX, posture.safeInsets.leading - 0.5, "clear of the strip")
    }
}
