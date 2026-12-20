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
    /// The right pane: 20 pt clear of the gutter, to the dock strip's edge.
    static let pane = CGRect(x: 515.5, y: 0, width: 351.5, height: 669)
}

final class WorkoutHUDLayoutTests: XCTestCase {
    // MARK: Resolution

    func testOrdinaryShapesStayClassic() {
        let phone = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let size = CGSize(width: 393, height: 852)
        for shape in [WindowShape.phone, .short, .wide(gutter: nil), .wide(gutter: CGRect(x: 300, y: 0, width: 40, height: 600))] {
            XCTAssertEqual(WorkoutHUDLayout.make(size: size, safeInsets: phone, shape: shape).kind, .classic, "\(shape)")
        }
        // A strip narrower than the minimum stays classic too.
        let narrowStrip = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 59)
        XCTAssertEqual(WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: narrowStrip,
                                             shape: .wide(gutter: nil)).kind, .classic)
    }

    func testDockStartsAtSixtyPoints() {
        XCTAssertEqual(WorkoutHUDLayout.dockMinimumInset, 60)
        let strip = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 60)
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

    func testBottomClearanceIsTheLongStandingValue() {
        XCTAssertEqual(WorkoutHUDLayout.bottomControlsClearance, 196)
        XCTAssertEqual(WorkoutHUDLayout.classic.cardClearance, 196)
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
        XCTAssertEqual(layout.tooHardLeading, 20)
        XCTAssertEqual(layout.topScrimHeight, 220)
        XCTAssertEqual(layout.bottomScrimHeight, 330)
        XCTAssertEqual(layout.primarySize, 84)
        XCTAssertEqual(layout.repCardTrailingReserve, 0)
        XCTAssertEqual(layout.cardsTop, 0)
        XCTAssertFalse(layout.pinsToolbar)
        XCTAssertEqual(layout.topBarOffset(.close, in: CGSize(width: 393, height: 852)), .zero)
    }

    // MARK: Split

    func testSplitPutsTheStageAboveTheFoldAndTheControlsBelow() {
        let layout = WorkoutHUDLayout.make(size: Duo.window, safeInsets: Duo.insets, shape: .laptop(fold: Duo.fold))
        XCTAssertEqual(layout.kind, .split)
        // The fold is 82 pt lower in the window than in the safe area.
        XCTAssertEqual(layout.fold, CGRect(x: 0, y: 373.5, width: 669, height: 40))
        let regions = layout.regions(in: Duo.local)
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 669, height: 353.5))
        XCTAssertEqual(regions.controls, CGRect(x: 0, y: 433.5, width: 669, height: 401.5))
        XCTAssertNil(regions.dock)
        XCTAssertEqual(layout.cardsTop, 433.5)
        XCTAssertEqual(layout.topInset, 4)
        XCTAssertEqual(layout.primarySize, 96)
        XCTAssertEqual(layout.repCardTrailingReserve, 64)
        XCTAssertTrue(layout.pinsToolbar)
        XCTAssertEqual(layout.toolbarCenter(in: Duo.local, isVisible: false), CGPoint(x: 633, y: 634.25))
        XCTAssertEqual(layout.topBarOffset(.microphone, in: Duo.local), .zero)
    }

    func testSplitClearsTheClockBlockWhenTheSafeAreaIsShorter() {
        let thin = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)
        let layout = WorkoutHUDLayout.make(size: Duo.window, safeInsets: thin, shape: .laptop(fold: Duo.fold))
        XCTAssertEqual(layout.topInset, 27)
    }

    // MARK: Dock

    func testDockPutsTheControlsInTheTrailingStrip() {
        let layout = WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: Duo.dockInsets, shape: .wide(gutter: nil))
        XCTAssertEqual(layout.kind, .dock)
        let regions = layout.regions(in: Duo.dockLocal)
        XCTAssertEqual(regions.stage, CGRect(x: 0, y: 0, width: 867, height: 635))
        XCTAssertEqual(regions.dock, CGRect(x: 867, y: 196, width: 84, height: 473))
        XCTAssertEqual(layout.dockedControlCenter(.close, in: Duo.dockLocal), CGPoint(x: 909, y: 228))
        XCTAssertEqual(layout.dockedControlCenter(.speaker, in: Duo.dockLocal), CGPoint(x: 909, y: 282))
        XCTAssertEqual(layout.dockedControlCenter(.microphone, in: Duo.dockLocal), CGPoint(x: 909, y: 336))
        XCTAssertEqual(layout.toolbarCenter(in: Duo.dockLocal, isVisible: false), CGPoint(x: 909, y: 498))
        XCTAssertEqual(layout.topBarOffset(.close, in: Duo.dockLocal), CGSize(width: 632.5, height: 120))
        XCTAssertEqual(layout.primarySize, 96)
        XCTAssertEqual(layout.repCardTrailingReserve, 0)
        XCTAssertTrue(layout.pinsToolbar)
    }

    // MARK: Rendered

    private let phones = [(size: CGSize(width: 393, height: 852), insets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
                          (size: CGSize(width: 375, height: 667), insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0))]

    @MainActor
    func testSplitKeepsEveryControlOffTheFold() throws {
        let fold = Duo.fold
        for id in ["camera-active", "camera-ready", "camera-rest-coach-muted"] {
            let result = try render(WorkoutCameraFixtures.screen(frameID: id, shape: .laptop(fold: fold),
                                                                 insets: Duo.insets),
                                    id: "split-\(id)", size: Duo.window)
            let anchors = result.snapshotMeasuredAnchors
            for (name, frame) in anchors where name.hasPrefix("camera.") {
                XCTAssertFalse(frame.intersects(fold), "\(id): \(name) \(frame) crosses the fold")
                XCTAssertFalse(frame.intersects(WorkoutHUDLayout.clockBlock), "\(id): \(name) covers the clock")
            }
            for name in ["camera.setSummary", "camera.primary", "camera.toolbar"] {
                let frame = try XCTUnwrap(anchors[name], "\(id): \(name)")
                XCTAssertGreaterThanOrEqual(frame.minY, fold.maxY + 20 - 0.5, "\(id): \(name) is not in the flat half")
            }
            for name in ["camera.close", "camera.speaker", "camera.mic", "camera.title"] {
                let frame = try XCTUnwrap(anchors[name], "\(id): \(name)")
                XCTAssertLessThanOrEqual(frame.maxY, fold.minY - 20 + 0.5, "\(id): \(name) is not above the fold")
            }
            if let tooHard = anchors["camera.tooHard"] {
                XCTAssertGreaterThanOrEqual(tooHard.minY, fold.maxY + 20 - 0.5, id)
            }
            try assertTargets(anchors, id: id)
            // The toolbar and the rep card sit side by side, never over one another.
            let toolbar = try XCTUnwrap(anchors["camera.toolbar"])
            let card = try XCTUnwrap(anchors["camera.setSummary"])
            XCTAssertFalse(toolbar.intersects(card), "\(id): toolbar \(toolbar) overlaps the rep card \(card)")
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(anchors["camera.primary"]).width, 96, id)
        }
    }

    @MainActor
    func testDockKeepsTheControlsInTheStrip() throws {
        let result = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: .wide(gutter: nil),
                                                             insets: Duo.dockInsets),
                                id: "dock-camera-active", size: Duo.landscape)
        let anchors = result.snapshotMeasuredAnchors
        let strip = CGRect(x: 867, y: 196, width: 84, height: 473)
        for name in ["camera.close", "camera.speaker", "camera.mic", "camera.toolbar"] {
            let frame = try XCTUnwrap(anchors[name], name)
            XCTAssertTrue(strip.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(name) \(frame) is outside the strip")
            XCTAssertGreaterThanOrEqual(frame.minY, 196, "\(name) is above the clock block's bottom")
        }
        let primary = try XCTUnwrap(anchors["camera.primary"])
        XCTAssertGreaterThanOrEqual(primary.width, 96)
        XCTAssertLessThanOrEqual(primary.maxX, 867)
        XCTAssertGreaterThan(primary.minX, 867 / 2, "Pause is on the right")
        try assertTargets(anchors, id: "dock")
    }

    @MainActor
    func testClassicStaysWhereItWasOnOtherShapes() throws {
        for (size, insets) in phones {
            let plain = try render(WorkoutCameraFixtures.screen(frameID: "camera-active"), id: "classic-\(Int(size.width))", size: size,
                                pinsSafeArea: true)
            for shape in [WindowShape.phone, .short] {
                let same = try render(WorkoutCameraFixtures.screen(frameID: "camera-active", shape: shape,
                                                                   insets: insets),
                                      id: "shape", size: size, pinsSafeArea: true)
                for name in ["camera.close", "camera.primary", "camera.setSummary", "camera.toolbar"] {
                    XCTAssertEqual(same.snapshotMeasuredAnchors[name], plain.snapshotMeasuredAnchors[name], "\(size) \(name)")
                }
            }
        }
    }

    @MainActor
    func testCardsStayInTheFlatHalfOfASplit() throws {
        let layout = WorkoutHUDLayout.make(size: Duo.window, safeInsets: Duo.insets, shape: .laptop(fold: Duo.fold))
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
            let result = try render(inWindow(card, size: Duo.window, insets: Duo.insets), id: "split-\(name)", size: Duo.window)
            let content = try XCTUnwrap(result.snapshotMeasuredAnchors[anchor], name)
            let room = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.cardRoom"], name)
            XCTAssertGreaterThanOrEqual(room.minY, Duo.fold.maxY + 20 - 0.5, "\(name) \(room)")
            XCTAssertLessThanOrEqual(room.maxY, 951 - 34 - WorkoutHUDLayout.bottomControlsClearance + 0.5, "\(name) \(room)")
            XCTAssertFalse(room.intersects(Duo.fold), name)
            // At the default text size every card fits its room, so nothing scrolls and nothing is cut off.
            XCTAssertGreaterThanOrEqual(content.minY, room.minY - 0.5, name)
            XCTAssertLessThanOrEqual(content.maxY, room.maxY + 0.5, name)
            // The toolbar column sits at the trailing edge, and the room ends before it.
            XCTAssertLessThanOrEqual(room.maxX, 669 - WorkoutHUDLayout.toolbarColumn + 0.5, name)
        }
    }

    @MainActor
    func testHUDRectsFollowTheSplitControls() throws {
        let layout = WorkoutHUDLayout.make(size: Duo.window, safeInsets: Duo.insets, shape: .laptop(fold: Duo.fold))
        let box = RectBox()
        let screen = WorkoutCameraScreen(state: WorkoutCameraFixtures.viewState(frameID: "camera-active"),
                                         scheduler: ManualScheduler(clock: ManualClock()),
                                         isVoiceOverRunning: { false }, layout: layout, onIntent: { _ in })
            .coordinateSpace(name: WorkoutCoachView.coordinateSpace)
            .onPreferenceChange(WorkoutHUDRects.self) { box.rects = $0 }
        let result = try render(inWindow(AnyView(screen), size: Duo.window, insets: Duo.insets), id: "split-rects",
                                size: Duo.window)
        let rects = box.rects.map { $0.offsetBy(dx: 0, dy: 82) }.sorted { $0.minY < $1.minY }
        XCTAssertEqual(rects.count, 3)
        guard rects.count == 3 else { return }
        for (rect, names) in zip(rects, [["camera.micChip", "camera.statePill"], ["camera.tooHard"],
                                         ["camera.setSummary", "camera.primary", "camera.progressBar"]]) {
            for name in names {
                guard let frame = result.snapshotMeasuredAnchors[name] else { continue }
                XCTAssertTrue(rect.insetBy(dx: -0.5, dy: -0.5).contains(frame), "\(name) \(frame) is outside \(rect)")
            }
        }
        XCTAssertGreaterThanOrEqual(rects[1].minY, Duo.fold.maxY + 20 - 0.5)
        // The rep card ends before the toolbar column, at every height.
        let toolbar = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.toolbar"])
        XCTAssertLessThanOrEqual(rects[2].maxX, toolbar.minX, "rep card rect \(rects[2]) reaches the toolbar \(toolbar)")
        // The toolbar is centred in the flat half.
        XCTAssertEqual(toolbar.midY, (Duo.fold.maxY + 20 + 951 - 34) / 2, accuracy: 0.5)
    }

    // MARK: Open flat with a gutter

    func testAGutterKeepsTheRightPaneBetweenItAndTheDock() {
        let layout = WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: Duo.dockInsets,
                                           shape: .wide(gutter: Duo.gutter))
        XCTAssertEqual(layout.kind, .dock)
        XCTAssertEqual(layout.gutter, Duo.gutter)
        XCTAssertEqual(layout.rightPane(in: Duo.dockLocal), CGRect(x: 515.5, y: 0, width: 351.5, height: 635))
        XCTAssertEqual(layout.overlayRoom(in: Duo.dockLocal), layout.rightPane(in: Duo.dockLocal))
        XCTAssertEqual(layout.cardsLeading, 515.5)
        XCTAssertEqual(layout.tooHardLeading, 515.5)
        // The title's natural centre is the screen's: it moves to the pane's centre, 691.25.
        XCTAssertEqual(layout.titleOffset(in: Duo.dockLocal), 257.75)
        // Without a gutter nothing moves, and the stage stays full width either way.
        let plain = WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: Duo.dockInsets, shape: .wide(gutter: nil))
        XCTAssertNil(plain.rightPane(in: Duo.dockLocal))
        XCTAssertNil(plain.overlayRoom(in: Duo.dockLocal))
        XCTAssertEqual(plain.cardsLeading, 0)
        XCTAssertEqual(plain.titleOffset(in: Duo.dockLocal), 0)
        XCTAssertEqual(layout.regions(in: Duo.dockLocal).stage, CGRect(x: 0, y: 0, width: 867, height: 635))
        // The right split (469x669, fold at x 0 to 13.5, not wide) and the closed screen keep their look.
        let split = WorkoutHUDLayout.make(size: CGSize(width: 469, height: 669), safeInsets: Duo.dockInsets,
                                          shape: .phone)
        XCTAssertNil(split.overlayRoom(in: CGSize(width: 385, height: 635)))
        XCTAssertEqual(split.titleOffset(in: CGSize(width: 385, height: 635)), 0)
        XCTAssertNil(WorkoutHUDLayout.classic.overlayRoom(in: CGSize(width: 393, height: 852)))
    }

    @MainActor
    func testOpenFlatKeepsTheTitleOffTheGutter() throws {
        for id in ["camera-active", "camera-ready"] {
            let result = try render(WorkoutCameraFixtures.screen(frameID: id, shape: .wide(gutter: Duo.gutter),
                                                                 insets: Duo.dockInsets),
                                    id: "dock-wide-\(id == "camera-active" ? "active" : id)", size: Duo.landscape)
            let title = try XCTUnwrap(result.snapshotMeasuredAnchors["camera.title"], id)
            XCTAssertFalse(title.intersects(Duo.gutter), "\(id): title \(title) crosses the gutter")
            XCTAssertGreaterThanOrEqual(title.minX, 515.5 - 0.5, "\(id): title \(title)")
            XCTAssertLessThanOrEqual(title.maxX, 867 + 0.5, "\(id): title \(title)")
            for name in ["camera.close", "camera.speaker", "camera.mic", "camera.toolbar"] {
                let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[name], name)
                XCTAssertFalse(frame.intersects(Duo.gutter), "\(id): \(name) \(frame) crosses the gutter")
            }
        }
    }

    @MainActor
    func testOpenFlatCardsLieWhollyInTheRightPane() throws {
        let layout = WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: Duo.dockInsets,
                                           shape: .wide(gutter: Duo.gutter))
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
            let screen = ZStack {
                WorkoutCameraFixtures.screen(frameID: "camera-active", shape: .wide(gutter: Duo.gutter),
                                             insets: Duo.dockInsets)
                inWindow(card, size: Duo.landscape, insets: Duo.dockInsets)
            }
            let result = try render(screen, id: "dock-wide-\(name)", size: Duo.landscape)
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[anchor], name)
            XCTAssertFalse(frame.intersects(Duo.gutter), "\(name) \(frame) crosses the gutter")
            XCTAssertGreaterThanOrEqual(frame.minX, 515.5 - 0.5, "\(name) \(frame)")
            XCTAssertLessThanOrEqual(frame.maxX, 867 + 0.5, "\(name) \(frame) reaches the dock strip")
        }
    }

    @MainActor
    func testTheChooserAndCompleteCardStayOffTheFoldInBothPostures() throws {
        let exercises = [ShoulderPressExercise.definition(), HammerCurlExercise.definition()]
        var session = WorkoutSession(exercises: exercises, initialExercise: nil,
                                     plan: WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        }))
        _ = session.handle(.opened, at: 0)
        let flat = WorkoutHUDLayout.make(size: Duo.landscape, safeInsets: Duo.dockInsets, shape: .wide(gutter: Duo.gutter))
        let laptop = WorkoutHUDLayout.make(size: Duo.window, safeInsets: Duo.insets, shape: .laptop(fold: Duo.fold))
        let chooser = { (layout: WorkoutHUDLayout) in
            AnyView(ExerciseChooserOverlay(session: session, voiceActive: true, onSelect: { _ in }, onCancel: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))
        }
        let complete = { (layout: WorkoutHUDLayout) in
            AnyView(ExerciseCompleteCard(session: session, onAnotherRound: {}, onChooseExercise: {}, onEndWorkout: {})
                .modifier(WorkoutOverlayRoom(layout: layout)))
        }
        // Open flat: right pane. Half open like a laptop: flat half below the fold band.
        for (label, anchor, make) in [("chooser", "camera.chooser", chooser), ("complete", "camera.complete", complete)] {
            let flatResult = try render(inWindow(make(flat), size: Duo.landscape, insets: Duo.dockInsets),
                                        id: "dock-wide-\(label)", size: Duo.landscape)
            let frame = try XCTUnwrap(flatResult.snapshotMeasuredAnchors[anchor], label)
            XCTAssertFalse(frame.intersects(Duo.gutter), "\(label) \(frame) crosses the gutter")
            XCTAssertGreaterThanOrEqual(frame.minX, 515.5 - 0.5, "\(label) \(frame)")
            XCTAssertLessThanOrEqual(frame.maxX, 867 + 0.5, "\(label) \(frame)")
            let laptopResult = try render(inWindow(make(laptop), size: Duo.window, insets: Duo.insets),
                                          id: "split-\(label)", size: Duo.window)
            let split = try XCTUnwrap(laptopResult.snapshotMeasuredAnchors[anchor], label)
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

        for shape in [WindowShape.laptop(fold: Duo.fold), .phone, .laptop(fold: Duo.fold)] {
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
            XCTAssertGreaterThanOrEqual(frame.width, 44, "\(id): \(name)")
            XCTAssertGreaterThanOrEqual(frame.height, 44, "\(id): \(name)")
        }
        if let tooHard = anchors["camera.tooHard"] {
            XCTAssertGreaterThanOrEqual(tooHard.height, 44, id)
        }
        if let toolbar = anchors["camera.toolbar"] {
            XCTAssertGreaterThanOrEqual(toolbar.width, 44, id)
            XCTAssertGreaterThanOrEqual(toolbar.height, 5 * 44, id)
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
