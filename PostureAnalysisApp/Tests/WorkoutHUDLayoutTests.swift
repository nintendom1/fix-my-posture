import CoreGraphics
import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

/// The Duo's inner screen held upright: 669 x 951 with a 82 pt top and 34 pt bottom safe area, and the fold band the
/// phone reported while half open.
private enum Duo {
    static let window = CGSize(width: 669, height: 951)
    static let insets = EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)
    static let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    static let local = CGSize(width: 669, height: 835)
    /// The same screen turned on its side with an 84 pt strip down the trailing edge.
    static let landscape = CGSize(width: 951, height: 669)
    static let dockInsets = EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)
    static let dockLocal = CGSize(width: 867, height: 635)
    /// The vertical fold of the flat screen held sideways, and the shape it makes.
    static let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)
    /// The closed outer screen, 466 x 678, with the same 84 pt strip.
    static let closed = CGSize(width: 466, height: 678)
    static let closedLocal = CGSize(width: 382, height: 644)
    /// The camera's cutout in the sideways window, and the clock block beside it.
    static let sidewaysCutout = DuoPostures.flatCutout
    static let sidewaysClock = DuoPostures.flat.chrome.clock ?? .zero
}

/// One posture of the phone, with the window it fills and the shape that window has.
private struct Posture {
    let name: String
    let window: CGSize
    let insets: EdgeInsets
    let shape: WindowShape

    static let closed = Posture(name: "closed", window: Duo.closed, insets: Duo.dockInsets, shape: .short)
    static let tall = Posture(name: "tall", window: Duo.window, insets: Duo.insets, shape: .tall)
    static let wide = Posture(name: "wide", window: Duo.landscape, insets: Duo.dockInsets, shape: .wide(gutter: nil))
    static let book = Posture(name: "book", window: Duo.landscape, insets: Duo.dockInsets, shape: .wide(gutter: Duo.gutter))
    static let laptop = Posture(name: "laptop", window: Duo.window, insets: Duo.insets, shape: .laptop(fold: Duo.fold))
    static let all = [closed, tall, wide, book, laptop]

    var local: CGSize {
        CGSize(width: window.width - insets.leading - insets.trailing,
               height: window.height - insets.top - insets.bottom)
    }
    var layout: WorkoutHUDLayout { WorkoutHUDLayout.make(size: window, safeInsets: insets, shape: shape) }
}

final class WorkoutHUDLayoutTests: XCTestCase {
    // MARK: Resolution

    func testOrdinaryShapesStayClassic() {
        let phone = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let size = CGSize(width: 393, height: 852)
        for shape in [WindowShape.phone, .short, .tall, .wide(gutter: nil)] {
            XCTAssertEqual(WorkoutHUDLayout.make(size: size, safeInsets: phone, shape: shape).kind, .classic, "\(shape)")
        }
        // A strip narrower than the minimum stays classic too.
        let narrowStrip = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: WindowChrome.stripMinimum - 1)
        XCTAssertEqual(WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: narrowStrip,
                                             shape: .wide(gutter: nil)).kind, .classic)
    }

    func testOnlyShortTallAndFlatWideShapesGetTheSlimBar() {
        let phone = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let size = CGSize(width: 393, height: 852)
        XCTAssertFalse(WorkoutHUDLayout.make(size: size, safeInsets: phone, shape: .phone).slimBar)
        XCTAssertFalse(WorkoutHUDLayout.classic.slimBar)
        for shape in [WindowShape.short, .tall, .wide(gutter: nil)] {
            XCTAssertTrue(WorkoutHUDLayout.make(size: size, safeInsets: phone, shape: shape).slimBar, "\(shape)")
        }
        XCTAssertFalse(Posture.laptop.layout.slimBar)
        XCTAssertFalse(Posture.book.layout.slimBar)
    }

    func testDockStartsAtTheStripMinimum() {
        XCTAssertEqual(WindowChrome.stripMinimum, 52)
        let strip = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 52)
        XCTAssertEqual(WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: strip,
                                             shape: .wide(gutter: nil)).kind, .dock)
        // The closed screen (466x678) and the right split (469x669) are not wide, and dock all the same.
        for shape in [WindowShape.short, .phone] {
            XCTAssertEqual(WorkoutHUDLayout.make(size: CGSize(width: 466, height: 678), safeInsets: strip,
                                                 shape: shape).kind, .dock)
        }
        // An ordinary phone has no strip.
        XCTAssertEqual(WorkoutHUDLayout.make(size: CGSize(width: 393, height: 852),
                                             safeInsets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0),
                                             shape: .phone).kind, .classic)
    }

    func testBottomClearanceIsTheLongStandingValueAndFollowsTheSlimBar() {
        XCTAssertEqual(WorkoutHUDLayout.bottomControlsClearance, 196)
        XCTAssertEqual(WorkoutHUDLayout.classic.cardClearance, 196)
        // The slim bar is 80 pt, 104 pt while resting, and 6 pt above the edge.
        XCTAssertEqual(WorkoutHUDLayout.slimBarHeight, 80)
        XCTAssertEqual(WorkoutHUDLayout.slimBarRestingHeight, 104)
        for posture in [Posture.closed, .tall, .wide] {
            XCTAssertEqual(posture.layout.cardClearance, 110, posture.name)
        }
    }

    // MARK: Classic

    func testClassicRegionsFillTheScreenWithNoDock() {
        let regions = WorkoutHUDLayout.classic.regions(in: CGSize(width: 393, height: 852))
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 393, height: 852))
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 0, width: 393, height: 852))
        XCTAssertNil(regions.dock)
    }

    func testClassicToolbarCentreWhenVisibleAndHidden() {
        let size = CGSize(width: 393, height: 852)
        XCTAssertEqual(WorkoutHUDLayout.classic.toolbarCenter(in: size, isVisible: true), CGPoint(x: 357, y: 424))
        XCTAssertEqual(WorkoutHUDLayout.classic.toolbarCenter(in: size, isVisible: false), CGPoint(x: 365, y: 424))
    }

    func testClassicInsetsAndSizes() {
        let layout = WorkoutHUDLayout.classic
        XCTAssertEqual(layout.topInset, 4)
        XCTAssertEqual(layout.topScrimHeight, 220)
        XCTAssertEqual(layout.bottomScrimHeight, 330)
        XCTAssertEqual(layout.primarySize, 84)
        XCTAssertEqual(layout.repCardTrailingReserve, 0)
        XCTAssertEqual(layout.cardsTop, 0)
        XCTAssertFalse(layout.pinsToolbar)
        XCTAssertNil(layout.slots(in: CGSize(width: 393, height: 852)))
        XCTAssertNil(layout.dockedControlCenter(.close, in: CGSize(width: 393, height: 852)), "the bar keeps it")
        // "Too hard?" stays at the bottom leading corner, 20 pt in and 196 pt up.
        let place = layout.tooHardPlacement(in: CGSize(width: 393, height: 852))
        XCTAssertEqual(place.alignment, .bottomLeading)
        XCTAssertEqual(place.padding.leading, 20)
        XCTAssertEqual(place.padding.bottom, 196)
        XCTAssertEqual(place.offset, .zero)
    }

    // MARK: Slim bar

    func testSlimShapesFloatTooHardAtFiftyFivePercentOfTheHeight() {
        // Tall (669 x 835 local, no strip): clear of the auto-hiding toolbar, 14 + 44 + 8 pt from the edge.
        let tall = Posture.tall.layout.tooHardPlacement(in: Duo.local)
        XCTAssertEqual(tall.alignment, .trailing)
        XCTAssertEqual(tall.padding.trailing, 66)
        XCTAssertEqual(tall.offset.height, 41.75, accuracy: 0.01, "centre 459.25 of 835")
        // Flat wide (867 x 635 local): the strip is outside the local space, so the button sits 16 pt in.
        let wide = Posture.wide.layout.tooHardPlacement(in: Duo.dockLocal)
        XCTAssertEqual(wide.padding.trailing, 16)
        XCTAssertEqual(wide.offset.height, 31.75, accuracy: 0.01, "centre 349.25 of 635")
        // The closed screen (382 x 644 local).
        let closed = Posture.closed.layout.tooHardPlacement(in: Duo.closedLocal)
        XCTAssertEqual(closed.padding.trailing, 16)
        XCTAssertEqual(closed.offset.height, 32.2, accuracy: 0.01)
    }

    @MainActor
    func testTheSlimBarIsOneShortRowWithALargePause() throws {
        for posture in [Posture.closed, .tall, .wide] {
            let result = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: posture.shape,
                                                                 insets: posture.insets),
                                    id: "r2-\(posture.name)-active", size: posture.window)
            let anchors = result.snapshotMeasuredAnchors
            let bar = try XCTUnwrap(anchors["camera.setSummary"], posture.name)
            XCTAssertEqual(bar.height, 80, accuracy: 1.5, "\(posture.name): \(bar)")
            XCTAssertEqual(bar.maxY, posture.window.height - posture.insets.bottom - 6, accuracy: 1, posture.name)
            let primary = try XCTUnwrap(anchors["camera.primary"], posture.name)
            XCTAssertGreaterThanOrEqual(primary.width, 56, posture.name)
            XCTAssertTrue(bar.insetBy(dx: -0.5, dy: -0.5).contains(primary), "\(posture.name): Pause is on the bar")
            let progress = try XCTUnwrap(anchors["camera.progressBar"], posture.name)
            XCTAssertTrue(bar.contains(progress), posture.name)
            XCTAssertLessThanOrEqual(progress.height, 12, posture.name)
            try assertTargets(anchors, id: posture.name)
            // "Too hard?" keeps its size and centres at 55% of the window's local height, clear of the bar and the strip.
            let tooHard = try XCTUnwrap(anchors["camera.tooHard"], posture.name)
            XCTAssertEqual(tooHard.midY - posture.insets.top, 0.55 * posture.local.height, accuracy: 1, posture.name)
            XCTAssertFalse(tooHard.intersects(bar), posture.name)
            XCTAssertLessThanOrEqual(tooHard.maxX, posture.window.width - posture.insets.trailing + 0.5, posture.name)
            XCTAssertGreaterThanOrEqual(tooHard.height, 52 - 0.5, posture.name)
            if let toolbar = anchors["camera.toolbar"], posture.name == "tall" {
                // The auto-hiding toolbar, shown, must not sit on it.
                XCTAssertFalse(tooHard.intersects(toolbar), "tall: \(tooHard) \(toolbar)")
            }
        }
    }

    @MainActor
    func testTheSlimBarGrowsOnlyWhileResting() throws {
        let active = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: .tall, insets: Duo.insets),
                                id: "r2-tall-active", size: Duo.window)
        let rest = try render(WorkoutCameraFixtures.screen(frameID: "camera-rest-coach-muted", shape: .tall,
                                                           insets: Duo.insets),
                              id: "r2-tall-rest", size: Duo.window)
        let activeBar = try XCTUnwrap(active.snapshotMeasuredAnchors["camera.setSummary"])
        let restBar = try XCTUnwrap(rest.snapshotMeasuredAnchors["camera.setSummary"])
        XCTAssertEqual(activeBar.height, 80, accuracy: 1.5)
        XCTAssertEqual(restBar.height, 104, accuracy: 2)
        XCTAssertLessThanOrEqual(restBar.height + 6, WorkoutHUDLayout.slimBarRestingHeight + 6 + 2)
    }

    @MainActor
    func testClassicStaysWhereItWasOnAnOrdinaryPhone() throws {
        for (size, insets) in phones {
            let plain = try render(WorkoutCameraFixtures.screen(frameID: "camera-active"), id: "classic-\(Int(size.width))", size: size,
                                pinsSafeArea: true)
            let same = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: .phone, insets: insets),
                                  id: "shape", size: size, pinsSafeArea: true)
            for name in ["camera.close", "camera.primary", "camera.setSummary", "camera.toolbar"] {
                XCTAssertEqual(same.snapshotMeasuredAnchors[name], plain.snapshotMeasuredAnchors[name], "\(size) \(name)")
            }
        }
    }

    // MARK: Split (laptop)

    func testSplitStageIsTheWholeUpperHalfFromTheWindowsTopEdge() {
        let layout = Posture.laptop.layout
        XCTAssertEqual(layout.kind, .split)
        // The fold is 82 pt lower in the window than in the safe area.
        XCTAssertEqual(layout.fold, CGRect(x: 0, y: 373.5, width: 669, height: 40))
        let regions = layout.regions(in: Duo.local)
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: -82, width: 669, height: 455.5))
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 433.5, width: 669, height: 401.5))
        XCTAssertNil(regions.dock)
        XCTAssertEqual(layout.cardsTop, 433.5)
        XCTAssertEqual(layout.primarySize, 110)
        XCTAssertTrue(layout.pinsToolbar)
        XCTAssertNil(layout.dockedControlCenter(.microphone, in: Duo.local), "a split's row keeps it")
        XCTAssertEqual(layout.bottomScrimHeight, 0, "no scrim darkens the control half")
        XCTAssertEqual(layout.topScrimHeight, 106, "only the clock's top")
    }

    func testSplitSlotsHaveThreeRowsInTheFlatHalf() throws {
        let layout = Posture.laptop.layout
        let slots = try XCTUnwrap(layout.slots(in: Duo.local))
        let flat = layout.regions(in: Duo.local).controls
        XCTAssertEqual(slots.buttonsAxis, .horizontal)
        XCTAssertEqual(slots.buttons, CGRect(x: 20, y: 777, width: 629, height: 48))
        XCTAssertEqual(slots.pause.size, CGSize(width: 110, height: 110))
        XCTAssertEqual(slots.pause.maxX, 649)
        XCTAssertEqual(slots.progress, CGRect(x: 20, y: 737, width: 629, height: 10))
        XCTAssertEqual(slots.pause.minY, 621, "Pause sits on the progress bar")
        XCTAssertEqual(slots.count, CGRect(x: 20, y: 493.5, width: 270, height: 237.5), "the count starts under the title")
        XCTAssertEqual(slots.count.minY - slots.title.maxY, 4, "no gap under the title row")
        XCTAssertEqual(slots.title.minY, 445.5)
        // Name first, count and Pause next, then the buttons.
        XCTAssertLessThanOrEqual(slots.title.maxY, slots.count.minY)
        XCTAssertLessThan(slots.pause.maxY, slots.progress.minY)
        XCTAssertLessThan(slots.progress.maxY, slots.buttons.minY)
        XCTAssertGreaterThan(slots.tooHard.minX, slots.count.maxX - 1, "Too hard? sits beside the count")
        XCTAssertLessThan(slots.tooHard.maxX, slots.pause.minX)
        for rect in [slots.title, slots.chips, slots.count, slots.tooHard, slots.pause, slots.progress, slots.setLine,
                     slots.buttons, slots.cardRoom] {
            XCTAssertTrue(flat.contains(rect), "\(rect) leaves the flat half")
        }
        // The cue is on the stage, below the clock block (82 pt) and above the fold.
        XCTAssertEqual(slots.cue.minY, 8)
        XCTAssertGreaterThanOrEqual(slots.cue.minY + 82, DuoPostures.laptopClock.maxY)
        XCTAssertLessThan(slots.cue.maxY, 373.5)
        XCTAssertEqual(slots.cue.height, 130)
        // Cards open above the count row and below the fold's margin.
        XCTAssertEqual(slots.cardRoom.minY, 433.5)
        XCTAssertEqual(slots.cardRoom.maxY, 613)
    }

    @MainActor
    func testSplitPutsOnlyTheCueOnThePictureAndKeepsEverythingOffTheFold() throws {
        let fold = Duo.fold
        for id in ["camera-active", "camera-ready", "camera-rest-coach-muted"] {
            let result = try render(WorkoutCameraFixtures.screen(frameID: id, shape: .laptop(fold: fold),
                                                                 insets: Duo.insets),
                                    id: "r2-laptop-\(id)", size: Duo.window)
            let anchors = result.snapshotMeasuredAnchors
            // The container is the whole screen the layout was made for, not a part of it.
            for (name, frame) in anchors where name.hasPrefix("camera.") && name != "camera.container" {
                XCTAssertFalse(frame.intersects(fold), "\(id): \(name) \(frame) crosses the fold")
                if name == "camera.statePill" || name == "camera.cardRoom" { continue }
                XCTAssertGreaterThanOrEqual(frame.minY, fold.maxY + 20 - 0.5, "\(id): \(name) is not in the flat half")
            }
            if let pill = anchors["camera.statePill"] {
                XCTAssertFalse(pill.intersects(DuoPostures.laptopClock), "\(id): the cue covers the clock")
                XCTAssertLessThanOrEqual(pill.maxY, fold.minY, "\(id): the cue is on the picture")
            }
            for name in ["camera.close", "camera.speaker", "camera.mic", "camera.title", "camera.primary",
                         "camera.progressBar", "camera.repCount", "camera.controlStrip", "camera.tooHard"] {
                guard let frame = anchors[name] else {
                    XCTAssertEqual(name, "camera.tooHard", "\(id): missing \(name)")
                    continue
                }
                XCTAssertGreaterThanOrEqual(frame.minY, fold.maxY + 20 - 0.5, "\(id): \(name)")
                XCTAssertLessThanOrEqual(frame.maxY, 951 - 34 + 0.5, "\(id): \(name) is below the safe area")
            }
            try assertTargets(anchors, id: id)
            let primary = try XCTUnwrap(anchors["camera.primary"])
            XCTAssertEqual(primary.width, 110, accuracy: 0.5, id)
            let strip = try XCTUnwrap(anchors["camera.controlStrip"])
            XCTAssertGreaterThanOrEqual(strip.height, 44, id)
            XCTAssertGreaterThan(strip.width, 600, "the buttons spread over the width")
        }
    }

    // MARK: Book

    func testBookStageIsTheRightHalfAndTheControlsEndTwentyPointsBeforeTheFold() throws {
        let layout = Posture.book.layout
        XCTAssertEqual(layout.kind, .book)
        XCTAssertFalse(layout.slimBar)
        XCTAssertEqual(layout.gutter, Duo.gutter)
        let regions = layout.regions(in: Duo.dockLocal)
        XCTAssertEqual(regions.stage, CGRect(x: 495.5, y: 0, width: 455.5, height: 669))
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 0, width: 435.5, height: 635))
        // All five stand in the strip below the clock block, where they stand when flat.
        XCTAssertEqual(regions.dock, CGRect(x: 867, y: 134, width: 84, height: 260))
        XCTAssertEqual(layout.dockedControlCenter(.close, in: Duo.dockLocal), CGPoint(x: 909, y: 156))
        XCTAssertEqual(layout.dockedControlCenter(.microphone, in: Duo.dockLocal), CGPoint(x: 909, y: 264))
        XCTAssertEqual(layout.dockedControlCenter(.nextSet, in: Duo.dockLocal), CGPoint(x: 909, y: 372))
        XCTAssertEqual(layout.primarySize, 110)
        XCTAssertEqual(layout.overlayRoom(in: Duo.dockLocal), CGRect(x: 0, y: 0, width: 435.5, height: 635), "20 pt before the fold")
        let slots = try XCTUnwrap(layout.slots(in: Duo.dockLocal))
        XCTAssertEqual(slots.buttonsAxis, .vertical)
        XCTAssertEqual(slots.buttons, .zero, "no column by the fold")
        XCTAssertEqual(slots.pause, CGRect(x: 20, y: 509, width: 110, height: 110), "lower left corner")
        XCTAssertEqual(slots.progress.minX, 146)
        XCTAssertEqual(slots.progress.midY, slots.pause.midY)
        for rect in [slots.title, slots.chips, slots.count, slots.tooHard, slots.pause, slots.progress, slots.setLine,
                     slots.measurements, slots.buttons, slots.cardRoom] {
            XCTAssertLessThanOrEqual(rect.maxX, 435.5, "\(rect) is within 20 pt of the fold")
        }
        XCTAssertGreaterThan(slots.tooHard.minX, slots.count.maxX - 1, "Too hard? sits beside the count")
        XCTAssertLessThanOrEqual(slots.tooHard.maxX, 435.5)
        XCTAssertEqual(slots.count.width, 190)
        XCTAssertGreaterThanOrEqual(slots.count.minY, slots.chips.maxY, "the count is clear of the title and chips")
        XCTAssertLessThanOrEqual(slots.count.maxY, slots.measurements.minY)
        XCTAssertEqual(slots.setLine.height, 56, "room to stack the set and next lines")
        XCTAssertLessThan(slots.setLine.maxY, slots.progress.minY)
        // The cue is on the stage, below the clock block (124 pt) and the cutout (62 pt).
        XCTAssertGreaterThanOrEqual(slots.cue.minY, 132)
        XCTAssertGreaterThanOrEqual(slots.cue.minX, 495.5)
        XCTAssertLessThanOrEqual(slots.cue.maxX, 867, "the cue ends before the strip")
        XCTAssertFalse(slots.cue.intersects(Duo.sidewaysClock))
        XCTAssertFalse(slots.cue.intersects(Duo.sidewaysCutout))
        // Without a strip the five stand in a column by the fold, and the rest ends short of it.
        let tall = WindowChrome.Occlusion(kind: .clock,
                                          region: .init(frame: CGRect(x: 867, y: 0, width: 84, height: 500)),
                                          isFallback: false)
        let bare = WorkoutHUDLayout.make(chrome: .resolved(size: Duo.landscape, safeInsets: Duo.dockInsets,
                                                          divisions: [.init(region: .init(frame: Duo.gutter), isActive: true,
                                                                             isFallback: false)],
                                                          occlusions: [tall],
                                                          shape: .wide(gutter: Duo.gutter)))
        let column = try XCTUnwrap(bare.slots(in: Duo.dockLocal))
        XCTAssertEqual(column.buttons, CGRect(x: 391.5, y: 12, width: 44, height: 611))
        XCTAssertEqual(bare.overlayRoom(in: Duo.dockLocal)?.width, 383.5)
        XCTAssertLessThan(column.tooHard.maxX, column.buttons.minX)
    }

    @MainActor
    func testBookKeepsTheControlsOnTheLeftAndTheCueOnTheRight() throws {
        for id in ["camera-active", "camera-ready", "camera-rest-coach-muted"] {
            let result = try render(WorkoutCameraFixtures.screen(frameID: id, shape: .wide(gutter: Duo.gutter),
                                                                 insets: Duo.dockInsets),
                                    id: "r2-book-\(id)", size: Duo.landscape)
            let anchors = result.snapshotMeasuredAnchors
            // The container is the whole screen the layout was made for, not a part of it.
            let docked = ["camera.close", "camera.speaker", "camera.mic", "camera.tool.exerciseGuide",
                          "camera.tool.nextSet", "camera.toolbar"]
            for (name, frame) in anchors where name.hasPrefix("camera.") && name != "camera.container" {
                XCTAssertFalse(frame.intersects(Duo.gutter), "\(id): \(name) \(frame) crosses the fold")
                if name == "camera.statePill" || name == "camera.cardRoom" || docked.contains(name) { continue }
                XCTAssertLessThanOrEqual(frame.maxX, 435.5 + 0.5, "\(id): \(name) \(frame) is not on the left half")
            }
            for name in docked {
                let frame = try XCTUnwrap(anchors[name], "\(id): \(name)")
                XCTAssertTrue(CGRect(x: 867, y: 134, width: 84, height: 260).contains(frame), "\(id): \(name) \(frame)")
            }
            if let pill = anchors["camera.statePill"] {
                XCTAssertGreaterThanOrEqual(pill.minX, 495.5 - 0.5, id)
                XCTAssertFalse(pill.intersects(Duo.sidewaysClock), "\(id) \(pill) ")
                XCTAssertFalse(pill.intersects(Duo.sidewaysCutout), id)
                XCTAssertLessThanOrEqual(pill.maxX, 867, "\(id): the cue is in the strip")
            }
            let primary = try XCTUnwrap(anchors["camera.primary"])
            XCTAssertEqual(primary.width, 110, accuracy: 0.5, id)
            XCTAssertLessThan(primary.midX, 200, "Pause is in the lower left corner")
            XCTAssertGreaterThan(primary.midY, 669 / 2, "Pause is in the lower half")
            XCTAssertNil(anchors["camera.controlStrip"], "\(id): no second set of buttons by the fold")
            try assertTargets(anchors, id: id)
        }
    }

    // MARK: Light text, big count, tall stage

    func testOnlySplitAndBookUseLightTextOnTheBlackHalf() {
        XCTAssertTrue(Posture.laptop.layout.usesLightText)
        XCTAssertTrue(Posture.book.layout.usesLightText)
        for posture in [Posture.closed, .tall, .wide] {
            XCTAssertFalse(posture.layout.usesLightText, posture.name)
        }
        XCTAssertFalse(WorkoutHUDLayout.classic.usesLightText)
        // The light colour is white and its secondary is 75% white, each at least 4.5:1 on the black half. The glass
        // layouts keep CameraGlass.ink, which is not light.
        XCTAssertEqual(luminance(WorkoutHUDLayout.lightText), 1, accuracy: 0.001)
        for colour in [WorkoutHUDLayout.lightText, WorkoutHUDLayout.lightSecondaryText] {
            XCTAssertGreaterThanOrEqual((luminance(colour) + 0.05) / 0.05, 4.5)
        }
        XCTAssertLessThan((luminance(CameraGlass.ink) + 0.05) / 0.05, 4.5, "ink on black is the unreadable pairing")
        // The empty track is visible against black.
        XCTAssertGreaterThanOrEqual((luminance(WorkoutHUDLayout.lightTrack) + 0.05) / 0.05, 1.5)
    }

    func testTheCountIsHugeInSplitAndBook() {
        XCTAssertEqual(Posture.laptop.layout.countFontSize, 150)
        XCTAssertEqual(Posture.book.layout.countFontSize, 130)
    }

    func testTallPutsThePictureBehindTheClock() {
        let layout = Posture.tall.layout
        XCTAssertTrue(layout.stageBehindClock)
        XCTAssertEqual(layout.regions(in: Duo.local).stage, CGRect(x: 0, y: -82, width: 669, height: 917))
        // The top bar stays where it was.
        XCTAssertEqual(layout.topInset, 4 + 0)
        XCTAssertEqual(layout.regions(in: Duo.local).controls, CGRect(x: 0, y: 0, width: 669, height: 835))
        // Closed, flat and ordinary windows keep the safe-area stage.
        XCTAssertEqual(Posture.closed.layout.regions(in: Duo.closedLocal).stage, CGRect(x: 0, y: 0, width: 382, height: 644))
        XCTAssertEqual(Posture.wide.layout.regions(in: Duo.dockLocal).stage, CGRect(x: 0, y: 0, width: 867, height: 635))
    }

    @MainActor
    func testTheCountFillsItsRoomWithoutTouchingTooHardOrPause() throws {
        for (posture, fontSize) in [(Posture.laptop, 150.0), (Posture.book, 130.0)] {
            for id in ["camera-active", "camera-rest-coach-muted"] {
                let result = try render(WorkoutCameraFixtures.screen(frameID: id, shape: posture.shape, insets: posture.insets),
                                        id: "r2-\(posture.name)-count-\(id)", size: posture.window)
                let anchors = result.snapshotMeasuredAnchors
                let slots = try XCTUnwrap(posture.layout.slots(in: posture.local))
                let room = slots.count.offsetBy(dx: posture.insets.leading, dy: posture.insets.top)
                let count = try XCTUnwrap(anchors["camera.repCount"], "\(posture.name) \(id)")
                XCTAssertTrue(room.insetBy(dx: -1, dy: -1).contains(count), "\(posture.name) \(id): \(count) leaves \(room)")
                XCTAssertGreaterThanOrEqual(count.height, fontSize * 0.7, "\(posture.name) \(id): the digits are big")
                if let hard = anchors["camera.tooHard"] { XCTAssertFalse(count.intersects(hard), "\(posture.name) \(id)") }
                let pause = try XCTUnwrap(anchors["camera.primary"])
                XCTAssertFalse(count.intersects(pause), "\(posture.name) \(id)")
                let title = try XCTUnwrap(anchors["camera.title"])
                XCTAssertFalse(count.intersects(title), "\(posture.name) \(id)")
            }
        }
    }

    @MainActor
    func testBookStacksTheSetLineInsteadOfTruncatingIt() throws {
        let result = try render(WorkoutCameraFixtures.screen(frameID: "camera-rest-coach-muted", shape: Posture.book.shape,
                                                             insets: Posture.book.insets),
                                id: "r2-book-rest-lines", size: Duo.landscape)
        let slots = try XCTUnwrap(Posture.book.layout.slots(in: Duo.dockLocal))
        let line = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.setLine"])
        // Two lines or more: taller than one 18 pt row, and inside its 233.5 pt slot.
        XCTAssertGreaterThan(line.height, 30)
        XCTAssertLessThanOrEqual(line.width, slots.setLine.width + 0.5)
    }

    private func luminance(_ colour: Color) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(colour).getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ c: CGFloat) -> Double { let v = Double(c * a); return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    // MARK: Dock

    func testDockPutsTheControlsInTheTrailingStrip() {
        let layout = Posture.wide.layout
        XCTAssertEqual(layout.kind, .dock)
        let regions = layout.regions(in: Duo.dockLocal)
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 867, height: 635))
        // Flat, the column starts 10 pt below the flat clock block (124 pt, `DuoPostures.flat`).
        XCTAssertEqual(regions.dock, CGRect(x: 867, y: 134, width: 84, height: 260))
        XCTAssertEqual(layout.dockedControlCenter(.close, in: Duo.dockLocal), CGPoint(x: 909, y: 156))
        XCTAssertEqual(layout.dockedControlCenter(.speaker, in: Duo.dockLocal), CGPoint(x: 909, y: 210))
        XCTAssertEqual(layout.dockedControlCenter(.microphone, in: Duo.dockLocal), CGPoint(x: 909, y: 264))
        XCTAssertEqual(layout.toolbarCenter(in: Duo.dockLocal, isVisible: false), CGPoint(x: 909, y: 345))
        // Closed, below the closed one (174 pt).
        XCTAssertEqual(Posture.closed.layout.regions(in: Duo.closedLocal).dock,
                       CGRect(x: 382, y: 184, width: 84, height: 260))
        XCTAssertEqual(layout.primarySize, 56, "the slim bar's Pause")
        XCTAssertTrue(layout.pinsToolbar)
    }

    // MARK: Rendered

    private let phones = [(size: CGSize(width: 393, height: 852), insets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
                          (size: CGSize(width: 375, height: 667), insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0))]

    @MainActor
    func testDockKeepsTheControlsInTheStrip() throws {
        let result = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: .wide(gutter: nil),
                                                             insets: Duo.dockInsets),
                                id: "r2-wide-active", size: Duo.landscape)
        let anchors = result.snapshotMeasuredAnchors
        // Below the flat clock block (`DuoPostures.flat`, 124 pt).
        let strip = CGRect(x: 867, y: 124, width: 84, height: 545)
        for name in ["camera.close", "camera.speaker", "camera.mic", "camera.toolbar"] {
            let frame = try XCTUnwrap(anchors[name], name)
            XCTAssertTrue(strip.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(name) \(frame) is outside the strip")
            XCTAssertGreaterThanOrEqual(frame.minY, 124, "\(name) is above the clock block's bottom")
        }
        let primary = try XCTUnwrap(anchors["camera.primary"])
        XCTAssertLessThanOrEqual(primary.maxX, 867)
        XCTAssertGreaterThan(primary.minX, 867 / 2, "Pause is on the right")
        try assertTargets(anchors, id: "dock")
    }

    @MainActor
    func testCardsOpenInTheControlHalf() throws {
        let cases: [(Posture, CGRect)] = [
            (.laptop, CGRect(x: 0, y: 515.5, width: 669, height: 179.5)),
            (.book, CGRect(x: 0, y: 12, width: 435.5, height: 489)),
        ]
        for (posture, expected) in cases {
            let layout = posture.layout
            let effort = EffortCardView(state: EffortCardState(id: UUID(), unit: .reps, setCount: 1, amount: 8),
                                        showsVoiceHint: true, onAdjust: { _ in }, onRate: { _ in }, onSkip: {},
                                        layout: layout)
            let tooHard = TooHardOfferView(state: TooHardOfferState(id: UUID(), easierVersion: .init(name: "Wall Push-Up",
                                                                                                      amountLabel: "5 reps")),
                                           onStopHere: {}, onEasierVersion: {}, onDismiss: {}, layout: layout)
            let bonus = BonusOfferView(state: BonusOfferState(id: UUID(), offered: .reps(1)), showsVoiceHint: true,
                                       onAccept: {}, onDecline: {}, layout: layout)
            for (name, anchor, card) in [("effort", "camera.effortCard", AnyView(effort)),
                                         ("bonus", "camera.bonusCard", AnyView(bonus)),
                                         ("tooHard", "camera.tooHardCard", AnyView(tooHard))] {
                let result = try render(inWindow(card, size: posture.window, insets: posture.insets),
                                        id: "\(posture.name)-card-\(name)", size: posture.window)
                let content = try XCTUnwrap(result.snapshotMeasuredAnchors[anchor], "\(posture.name) \(name)")
                let room = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.cardRoom"], "\(posture.name) \(name)")
                let windowRoom = expected.offsetBy(dx: posture.insets.leading, dy: posture.insets.top - (posture.name == "laptop" ? 82 : 0))
                XCTAssertEqual(room.minY, windowRoom.minY, accuracy: 0.5, "\(posture.name) \(name) \(room)")
                XCTAssertEqual(room.height, expected.height, accuracy: 0.5, "\(posture.name) \(name) \(room)")
                XCTAssertEqual(room.width, expected.width, accuracy: 0.5, "\(posture.name) \(name) \(room)")
                // At the default text size every card fits its room, so nothing scrolls and nothing is cut off.
                XCTAssertGreaterThanOrEqual(content.minY, room.minY - 0.5, "\(posture.name) \(name) \(content)")
                XCTAssertLessThanOrEqual(content.maxY, room.maxY + 0.5, "\(posture.name) \(name) \(content)")
                // Never over the camera, never on the fold.
                if posture.name == "laptop" {
                    XCTAssertGreaterThanOrEqual(content.minY, Duo.fold.maxY + 20 - 0.5, "\(name) \(content)")
                } else {
                    XCTAssertLessThanOrEqual(content.maxX, 435.5 + 0.5, "\(name) \(content)")
                }
            }
        }
    }

    @MainActor
    func testHUDRectsFollowTheCueInASplit() throws {
        let layout = Posture.laptop.layout
        let box = RectBox()
        let screen = WorkoutCameraScreen(state: WorkoutCameraFixtures.viewState(frameID: "camera-ready"),
                                         scheduler: ManualScheduler(clock: ManualClock()),
                                         isVoiceOverRunning: { false }, layout: layout, onIntent: { _ in })
            .coordinateSpace(name: WorkoutCoachView.coordinateSpace)
            .onPreferenceChange(WorkoutHUDRects.self) { box.rects = $0 }
        let result = try render(inWindow(AnyView(screen), size: Duo.window, insets: Duo.insets), id: "split-rects",
                                size: Duo.window)
        // Only the cue is on the picture, so only it keeps tips away.
        XCTAssertEqual(box.rects.count, 1)
        let rect = try XCTUnwrap(box.rects.first).offsetBy(dx: 0, dy: 82)
        let pill = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.statePill"])
        XCTAssertTrue(rect.insetBy(dx: -0.5, dy: -0.5).contains(pill), "\(pill) is outside \(rect)")
        XCTAssertLessThanOrEqual(rect.height, WorkoutHUDLayout.cueHeight + 0.5, "tips must avoid the cue, not the whole screen")
    }

    func testScreenRectsMoveIntoTheStagesOwnCoordinates() {
        let bar = [CGRect(x: 100, y: 30, width: 200, height: 44)]
        // A stage behind an 82 pt clock inset, and a book's right half.
        XCTAssertEqual(WorkoutHUDLayout.onStage(bar, stage: CGRect(x: 0, y: -82, width: 669, height: 999)),
                       [CGRect(x: 100, y: 112, width: 200, height: 44)])
        XCTAssertEqual(WorkoutHUDLayout.onStage(bar, stage: CGRect(x: 495.5, y: 0, width: 455.5, height: 669)),
                       [CGRect(x: -395.5, y: 30, width: 200, height: 44)])
        XCTAssertEqual(WorkoutHUDLayout.onStage(bar, stage: CGRect(x: 0, y: 0, width: 393, height: 759)), bar)
    }

    /// Renders the real stage with the production hand-over (applied picture, `onStage` rects) and checks where the tip
    /// actually lands: inside the stage, clear of the cue. A stage that starts above the window (tall) or right of its
    /// left edge (the book's right half) breaks this the moment the screen-to-stage conversion is skipped.
    @MainActor
    func testTipsLandClearOfTheCueOnStagesThatDoNotStartAtTheWindowOrigin() throws {
        let cases: [(Posture, CameraPictureShape)] = [(.tall, .tall), (.tall, .wide), (.book, .wide), (.book, .tall)]
        var placedTips = 0
        for (posture, picture) in cases {
            let label = "\(posture.name) \(picture)"
            let stage = posture.layout.regions(in: posture.local).stage
            XCTAssertTrue(stage.minY < 0 || stage.minX > 0, "\(label): needs an offset stage, got \(stage)")
            let result = try render(WorkoutCameraFixtures.screen(frameID: "camera-tip", shape: posture.shape,
                                                                 insets: posture.insets, picture: picture),
                                    id: "tip-stage-\(posture.name)-\(picture)", size: posture.window)
            // The pinned cases must place a bubble; the others may leave no clear spot, and then the tip is only spoken.
            let pinned = (posture.name == "tall" && picture == .tall) || (posture.name == "book" && picture == .wide)
            if pinned {
                XCTAssertNotNil(result.snapshotMeasuredAnchors["tip.bubble"], "\(label): the pinned case must place a bubble")
            }
            guard let tip = result.snapshotMeasuredAnchors["tip.bubble"] else { continue }
            placedTips += 1
            let cue = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.statePill"], label)
            // The fixture draws the window's local space at the safe-area offset.
            let visible = stage.offsetBy(dx: posture.insets.leading, dy: posture.insets.top)
            XCTAssertTrue(visible.insetBy(dx: -1, dy: -1).contains(tip), "\(label): tip \(tip) outside stage \(visible)")
            XCTAssertFalse(tip.insetBy(dx: 1, dy: 1).intersects(cue), "\(label): tip \(tip) covers the cue \(cue)")
            // Where the tip really lands. The tall stage starts 82 pt above the window, so skipping the conversion moves
            // the reserved cue 82 pt up and the tip with it (362.9 instead of 444.9).
            if posture.name == "tall", picture == .tall {
                XCTAssertEqual(tip.minX, 8, accuracy: 1.5, label)
                XCTAssertEqual(tip.minY, 444.9, accuracy: 1.5, label)
            }
            // The book's right half starts 495.5 pt in: the tip sits in its lower right, in window coordinates.
            if posture.name == "book", picture == .wide {
                XCTAssertEqual(tip.minX, 597.9, accuracy: 1.5, label)
                XCTAssertEqual(tip.minY, 609, accuracy: 1.5, label)
            }
        }
        XCTAssertGreaterThanOrEqual(placedTips, 2, "the check must actually place tips")
    }

    @MainActor
    func testTheChooserAndCompleteCardStayInTheControlHalf() throws {
        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil,
                                     plan: WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        }))
        _ = session.handle(.opened, at: 0)
        let chooser = { (layout: WorkoutHUDLayout) in
            AnyView(ExerciseChooserOverlay(session: session, voiceActive: true, onSelect: { _ in }, onCancel: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))
        }
        let complete = { (layout: WorkoutHUDLayout) in
            AnyView(ExerciseCompleteCard(session: session, onAnotherRound: {}, onChooseExercise: {}, onEndWorkout: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))
        }
        for (label, anchor, make) in [("chooser", "camera.chooser", chooser), ("complete", "camera.complete", complete)] {
            let book = try render(inWindow(make(Posture.book.layout), size: Duo.landscape, insets: Duo.dockInsets),
                                  id: "book-\(label)", size: Duo.landscape)
            let left = try XCTUnwrap(book.snapshotMeasuredAnchors[anchor], label)
            XCTAssertLessThanOrEqual(left.maxX, 435.5 + 0.5, "\(label) \(left) is within 20 pt of the fold")
            XCTAssertFalse(left.intersects(Duo.gutter), label)
            let laptop = try render(inWindow(make(Posture.laptop.layout), size: Duo.window, insets: Duo.insets),
                                    id: "laptop-\(label)", size: Duo.window)
            let split = try XCTUnwrap(laptop.snapshotMeasuredAnchors[anchor], label)
            XCTAssertFalse(split.intersects(Duo.fold), "\(label) \(split) crosses the fold")
            XCTAssertGreaterThanOrEqual(split.minY, 495.5 - 0.5, "\(label) \(split) is not in the flat half")
        }
    }

    @MainActor
    func testAnOrdinaryPhoneKeepsTheChooserWhereItWas() throws {
        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil, plan: nil)
        _ = session.handle(.opened, at: 0)
        let size = CGSize(width: 393, height: 852)
        let bare = try render(ExerciseChooserOverlay(session: session, voiceActive: true, onSelect: { _ in }, onCancel: {}),
                              id: "classic-chooser", size: size)
        let wrapped = try render(ExerciseChooserOverlay(session: session, voiceActive: true, onSelect: { _ in }, onCancel: {})
                                    .modifier(WorkoutOverlayRoom(layout: .classic)),
                                 id: "classic-chooser-wrapped", size: size)
        XCTAssertEqual(wrapped.snapshotMeasuredAnchors["camera.chooser"], bare.snapshotMeasuredAnchors["camera.chooser"])
        XCTAssertNotNil(bare.snapshotMeasuredAnchors["camera.chooser"])
    }

    // MARK: Snapshots

    /// Every posture in every state. Set TEST_RUNNER_FMP_SNAPSHOT_DIR to write the PNGs.
    @MainActor
    func testSnapshotsOfEveryPostureAndState() throws {
        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil,
                                     plan: WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        }))
        _ = session.handle(.opened, at: 0)
        for posture in Posture.all {
            let layout = posture.layout
            let screen = { (frame: String) in
                WorkoutCameraFixtures.screen(frameID: frame, shape: posture.shape, insets: posture.insets)
            }
            for (state, frame) in [("active", "camera-active"), ("ready", "camera-ready"), ("rest", "camera-rest-coach-muted")] {
                _ = try render(screen(frame), id: "r2-\(posture.name)-\(state)", size: posture.window)
            }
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
            for (state, card) in cards {
                let combined = ZStack {
                    screen("camera-active")
                    inWindow(card, size: posture.window, insets: posture.insets)
                }
                _ = try render(combined, id: "r2-\(posture.name)-\(state)", size: posture.window)
            }
        }
    }

    // MARK: Live fold

    /// Folding mid-set moves the parts; it must not rebuild the screen, restart the camera or end the session.
    @MainActor
    func testChangingTheShapeOnALiveHostKeepsTheSession() async throws {
        // The first-time guide holds the camera back, so mark every guide seen.
        let preferences = InMemoryPreferences()
        for exercise in ExerciseCatalog.all { preferences.setGuideSeen(true, for: exercise.id.rawValue) }
        let harness = WorkoutCoachHarness.make(preferences: preferences)
        let box = HUDShapeBox()
        let host = UIHostingController(rootView: LiveCoach(model: harness.model, box: box, preferences: preferences))
        let window = DesignWindow(size: Duo.window)
        window.rootViewController = host
        host.view.frame = window.bounds
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        settle(window, host)
        for _ in 0..<100 where harness.camera.starts == 0 {
            try await Task.sleep(nanoseconds: 20_000_000)
            settle(window, host)
        }
        let starts = harness.camera.starts
        let stops = harness.camera.stops
        XCTAssertEqual(starts, 1)
        let session = harness.model.session

        for shape in [WindowShape.laptop(fold: Duo.fold), .phone, .wide(gutter: Duo.gutter), .tall, .laptop(fold: Duo.fold)] {
            box.shape = shape
            settle(window, host)
            XCTAssertEqual(harness.camera.starts, starts, "\(shape)")
            XCTAssertEqual(harness.camera.stops, stops, "\(shape)")
            XCTAssertEqual(harness.model.session.phase, session.phase, "\(shape)")
            XCTAssertEqual(harness.model.session.repCount, session.repCount, "\(shape)")
        }
    }

    // MARK: Helpers

    @MainActor
    private func settle(_ window: UIWindow, _ host: UIViewController) {
        for _ in 0..<12 {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        }
    }

    @MainActor
    private func render<Content: View>(_ content: Content, id: String, size: CGSize,
                                       pinsSafeArea: Bool = false) throws -> SnapshotResult {
        try SnapshotHost.render(content, frameId: id, size: size, pinsSafeArea: pinsSafeArea)
    }

    /// Draws `content` under a safe area named by the test, so it never depends on the simulator.
    private func inWindow(_ content: AnyView, size: CGSize, insets: EdgeInsets) -> some View {
        content
            .frame(width: size.width - insets.leading - insets.trailing, height: size.height - insets.top - insets.bottom)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .offset(x: insets.leading, y: insets.top)
            .ignoresSafeArea()
    }

    private func assertTargets(_ anchors: [String: CGRect], id: String) throws {
        for name in ["camera.close", "camera.speaker", "camera.mic", "camera.primary"] {
            let frame = try XCTUnwrap(anchors[name], "\(id): \(name)")
            XCTAssertGreaterThanOrEqual(frame.width, 43.99, "\(id): \(name)")
            XCTAssertGreaterThanOrEqual(frame.height, 43.99, "\(id): \(name)")
        }
        if let tooHard = anchors["camera.tooHard"] {
            XCTAssertGreaterThanOrEqual(tooHard.height, 44, id)
        }
        if let toolbar = anchors["camera.toolbar"] {
            XCTAssertGreaterThanOrEqual(toolbar.width, 44, id)
            XCTAssertGreaterThanOrEqual(toolbar.height, 2 * 44 + 10, id)
        }
    }
}

private final class RectBox {
    var rects: [CGRect] = []
}

@MainActor
private final class HUDShapeBox: ObservableObject {
    @Published var shape: WindowShape = .phone
}

@MainActor
private struct LiveCoach: View {
    let model: WorkoutCoachModel
    @ObservedObject var box: HUDShapeBox
    let preferences: any AppPreferencesStoring

    var body: some View {
        WorkoutCoachView(model: model, savesHistory: false)
            .environment(\.preferences, preferences)
            // A test window has no active scene, and a backgrounded coach would not start the camera.
            .environment(\.scenePhase, .active)
            .environment(\.windowShape, box.shape)
    }
}
