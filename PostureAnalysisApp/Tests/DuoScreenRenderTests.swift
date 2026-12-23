import Observation
import StoryProgress
import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

private struct ChooserStyleHost: View {
    let style: StoryChoicesStyle
    let entries: [StoryWorkoutEntry]
    var body: some View {
        StoryWorkoutChooser(exercises: entries, page: .quickStart, onLaunch: { _ in }, onNotToday: {})
            .environment(\.storyChoicesStyle, style)
            // The story gives the big chooser a box of its own, as the real layout does.
            .frame(width: 600, height: 700)
    }
}

@Observable
final class ShapeBox {
    var shape: WindowShape = .phone
}

final class Probe {
    var tokens: Set<UUID> = []
}

struct ProbeView: View {
    let probe: Probe
    @State var token = UUID()
    var body: some View {
        Color.clear.frame(height: 30).onAppear { probe.tokens.insert(token) }
    }
}

struct Host: View {
    let box: ShapeBox
    let model: StoryPlayerModel
    let probe: Probe
    var body: some View {
        StoryPlayerView(model: model, safeInsets: EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0),
                        onClose: {}) { ProbeView(probe: probe) }
            .ignoresSafeArea()
            .environment(\.windowShape, box.shape)
    }
}


/// A panel around a probe, floating or not as the box says.
struct PanelHost: View {
    let box: ShapeBox
    let probe: Probe
    let isNarration: Bool
    var body: some View {
        var floats = false
        if case .wide = box.shape { floats = true }
        return ProbeView(probe: probe).modifier(DialoguePanelStyle(isNarration: isNarration, floats: floats))
    }
}

/// Home, the story and the rating screen drawn in each foldable shape. The anchors keep clear of the fold, the gutter
/// and the dock strip, and folding mid-line or at the chooser keeps what the person was doing.
@MainActor
final class DuoScreenRenderTests: XCTestCase {
    private let shortSize = CGSize(width: 466, height: 678)
    private let tentSize = CGSize(width: 678, height: 466)
    private let wideSize = CGSize(width: 951, height: 669)
    private let uprightSize = CGSize(width: 669, height: 951)
    private let fold = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    private let gutter = CGRect(x: 455.5, y: 0, width: 40, height: 669)

    private var shapes: [(name: String, shape: WindowShape, size: CGSize, insets: EdgeInsets)] {
        [("short", .short, shortSize, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
         ("wide", .wide(gutter: nil), wideSize, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
         ("book", .wide(gutter: gutter), wideSize, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
         ("laptop", .laptop(fold: fold), uprightSize, EdgeInsets(top: 82, leading: 0, bottom: 34, trailing: 0)),
         ("tent", .shortWide, tentSize, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 84)),
         // Turned the other way: the dock strip is on the left.
         ("tentleft", .shortWide, tentSize, EdgeInsets(top: 0, leading: 84, bottom: 34, trailing: 0))]
    }

    private func save(_ image: UIImage, _ name: String) {
        // Tent pictures are named tent-<screen>, and tentleft-<screen> with the strip on the left.
        var name = name
        if name.contains("-tentleft") {
            name = "tentleft-" + name.replacingOccurrences(of: "-tentleft", with: "")
        } else if name.contains("tent") {
            name = "tent-" + name.replacingOccurrences(of: "-tent", with: "")
        }
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("build/design/duo", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        try? image.pngData()?.write(to: url.appendingPathComponent("\(name).png"), options: .atomic)
    }

    /// A scene where she stands the whole way, with a line before the workout step.
    private static let sceneJSON = #"""
    {
      "id": "duo", "kind": "intro", "order": 0, "title": "Duo", "entry": "d1",
      "nodes": [
        {"type": "stage", "id": "d1", "backdrop": {"visible": true, "focus": 1, "scale": 1.05},
         "sprite": {"visible": true, "expression": "smile", "scale": 1}},
        {"type": "line", "id": "d2", "speaker": "companion", "expression": "smile", "text": "“Hi there.”"},
        {"type": "line", "id": "d3", "speaker": "companion", "text": "“Go on.”"},
        {"type": "workout", "id": "d4"},
        {"type": "end", "id": "d5"}
      ]
    }
    """#

    private func storyModel(at node: String) throws -> StoryPlayerModel {
        let content = try XCTUnwrap(StoryContent.make(
            sceneData: ["duo.json": Data(Self.sceneJSON.utf8)],
            storyData: Data(#"{"order": ["duo"], "grades": [{"letter": "S", "minimumScore": 7}], "placeholder": true, "speakerNames": {"me": "Me", "companion": null}}"#.utf8)))
        let model = StoryPlayerModel(script: content.script, speakerNames: content.speakerNames, storyWorkouts: 5, seed: 3)
        model.revealsInstantly = true
        if node == "n13" {
            // Reached by playing the line before it, so that line is the last one said.
            model.resume(scene: "duo", node: "d3", picks: [:], result: nil)
            model.revealAll()
            _ = model.tap()
        } else {
            model.resume(scene: "duo", node: "d2", picks: [:], result: nil)
            model.revealAll()
        }
        return model
    }

    /// F1: a scene that can't play has its own solid panel wherever the floor steps aside.
    @MainActor
    func testFailedSceneIsSolidWhereFloorStepsAside() throws {
        for item in shapes where ["short", "tent", "tentleft"].contains(item.name) {
            let model = try storyModel(at: "n06")
            model.resume(scene: "gone", node: nil, picks: [:], result: nil)
            guard case .failed = model.phase else { return XCTFail("the scene should fail") }
            let result = try SnapshotHost.render(
                ZStack {
                    RePhaseColors.porcelain.ignoresSafeArea()
                    StoryPlayerView(model: model, safeInsets: item.insets, onClose: {}) { self.chooser() }
                        .ignoresSafeArea()
                }
                .environment(\.windowShape, item.shape),
                frameId: "duo-story-\(item.name)-failed", testCase: self, size: item.size,
                motionPolicy: .reduced, colorScheme: .light)
            let anchors = result.snapshotMeasuredAnchors
            let panel = try XCTUnwrap(anchors["story.problem"], "\(item.name): the problem panel is drawn")
            XCTAssertNotNil(anchors["story.floor.hidden"], "\(item.name): the floor steps aside")
            XCTAssertNil(anchors["story.floor"], "\(item.name): one surface")
            let solid = try XCTUnwrap(anchors["story.problem.solid"], "\(item.name): the panel has its own porcelain")
            XCTAssertEqual(solid.minY, panel.minY, accuracy: 1, item.name)
            XCTAssertEqual(solid.maxY, panel.maxY, accuracy: 1, item.name)
        }
    }

    private func chooser() -> some View {
        StoryWorkoutChooser(today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                            routines: [StoryWorkoutEntry(title: "Upper Body", option: .routine(UUID()))],
                            onLaunch: { _ in }, onNotToday: {})
    }

    /// F6: changing between the standard and big chooser keeps the same scroll view and its offset.
    @MainActor
    func testChooserKeepsItsScrollViewAcrossShapeChanges() throws {
        let entries = (0..<30).map { StoryWorkoutEntry(title: "Exercise \($0)", option: .routine(UUID())) }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 669, height: 951))
        let controller = UIHostingController(rootView: ChooserStyleHost(style: .standard, entries: entries))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        func settle() {
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            window.layoutIfNeeded()
        }
        func scrollViews(_ view: UIView) -> [UIScrollView] {
            (view as? UIScrollView).map { [$0] + [] } ?? view.subviews.flatMap(scrollViews)
        }
        settle()
        window.layoutIfNeeded()
        let before = try XCTUnwrap(scrollViews(controller.view).first)
        before.contentOffset.y = 120
        settle()
        XCTAssertEqual(before.contentOffset.y, 120, accuracy: 0.5, "the list can scroll")
        for style in [StoryChoicesStyle.wide, .tent, .standard] {
            controller.rootView = ChooserStyleHost(style: style, entries: entries)
            controller.view.setNeedsLayout()
            settle()
            settle()
            let after = try XCTUnwrap(scrollViews(controller.view).first)
            if style == .wide {
                XCTAssertGreaterThan(after.frame.height, 400, "the big style applied")
            } else if style == .standard {
                XCTAssertEqual(after.frame.height, 190, accuracy: 1, "the standard style applied")
            }
            XCTAssertTrue(after === before, "\(style) kept the scroll view")
            XCTAssertEqual(after.contentOffset.y, 120, accuracy: 0.5, "\(style) kept the scroll position")
        }
        window.isHidden = true
    }

    // MARK: Home

    func testHomeInEachShape() throws {
        // She is present from day 3, so her size in each shape can be judged.
        var present = TrainHomeFixtures.designWithToday
        present.story = StoryHomeState(cycle: 1, day: 3, filledDays: 2)
        for item in shapes {
            let result = try SnapshotHost.render(
                ZStack {
                    HomeBackground()
                    TrainHomeScreen(state: present, send: { _ in })
                }
                // The dock strip on the right is a safe area on the phone.
                .safeAreaPadding(.trailing, item.insets.trailing)
                .safeAreaPadding(.leading, item.insets.leading)
                .environment(\.windowShape, item.shape),
                frameId: "duo-home-\(item.name)", testCase: self, size: item.size, motionPolicy: .reduced,
                settleSeconds: 0.3)
            save(result.image, "home-\(item.name)")
            let anchors = result.snapshotMeasuredAnchors
            let buttons = ["train.hero.continue", "train.hero.primary", "train.hero.alternative", "train.settings"]
            switch item.shape {
            case .wide(let gap):
                let columnX = gap?.maxX ?? item.size.width / 2
                for name in buttons + ["train.adaptive", "train.quickStart.title"] {
                    guard let frame = anchors[name] else { continue }
                    XCTAssertGreaterThanOrEqual(frame.minX, columnX - 0.5, "\(item.name): \(name) is in the right column")
                    XCTAssertLessThanOrEqual(frame.maxX, item.size.width - 84 + 0.5, "\(item.name): \(name) clears the dock")
                }
                XCTAssertNotNil(anchors["train.hero.continue"], item.name)
            case .shortWide:
                // The phone arrangement: nothing reaches into the dock strip, on either side.
                let low = item.insets.leading, high = item.size.width - item.insets.trailing
                for name in buttons + ["train.adaptive", "train.quickStart.title"] {
                    guard let frame = anchors[name] else { continue }
                    XCTAssertGreaterThanOrEqual(frame.minX, low - 0.5, "\(item.name): \(name) clears the dock")
                    XCTAssertLessThanOrEqual(frame.maxX, high + 0.5, "\(item.name): \(name) clears the dock")
                }
                XCTAssertNotNil(anchors["train.hero.continue"], item.name)
                if let button = anchors["train.hero.continue"] {
                    XCTAssertLessThan(button.maxY, 0.7 * item.size.height, "\(item.name): Continue Story shows at the top")
                }
            case .laptop(let band):
                if let hero = anchors["train.hero"] {
                    XCTAssertLessThanOrEqual(hero.maxY, band.minY - StoryLayout.foldMargin + 0.5,
                                             "the hero ends a margin above the fold: \(hero)")
                }
                for name in buttons {
                    guard let frame = anchors[name] else { continue }
                    XCTAssertFalse(frame.insetBy(dx: 0, dy: -StoryLayout.foldMargin + 0.5).intersects(band),
                                   "\(item.name): \(name) \(frame) is within a margin of the fold")
                    XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.5, "\(name) is a touch target")
                }
                if let adaptive = anchors["train.adaptive"] {
                    XCTAssertGreaterThanOrEqual(adaptive.minY, band.maxY, "training starts below the fold")
                }
            default:
                for name in buttons {
                    guard let frame = anchors[name] else { continue }
                    XCTAssertLessThanOrEqual(frame.maxX, item.size.width - 84 + 0.5, "\(item.name): \(name) clears the dock")
                }
            }
        }
    }

    // MARK: Story

    func testStoryInEachShape() throws {
        for item in shapes {
            for (name, node) in [("line", "n06"), ("workout", "n13")] {
                let model = try storyModel(at: node)
                let result = try SnapshotHost.render(
                    ZStack {
                        RePhaseColors.porcelain.ignoresSafeArea()
                        StoryPlayerView(model: model, safeInsets: item.insets, onClose: {}) { self.chooser() }
                            .ignoresSafeArea()
                    }
                    .environment(\.windowShape, item.shape),
                    frameId: "duo-story-\(item.name)-\(name)", testCase: self, size: item.size,
                    motionPolicy: .reduced, colorScheme: .light)
                save(result.image, "story-\(item.name)-\(name)")
                let anchors = result.snapshotMeasuredAnchors
                let controls = ["story.close", "story.history", "story.auto", "story.speed", "story.skip"]
                let blocks = controls + ["story.dialogue", "story.workout"]
                for id in blocks {
                    guard let frame = anchors[id] else { continue }
                    if case .laptop(let band) = item.shape {
                        XCTAssertFalse(frame.intersects(band), "\(item.name) \(name): \(id) \(frame) crosses the fold")
                    }
                    if case .wide(let gap?) = item.shape {
                        XCTAssertFalse(frame.intersects(gap), "\(item.name) \(name): \(id) crosses the gutter")
                    }
                    // The controls stand in the strip when sideways; everything else clears it.
                    let inStrip: Bool
                    switch item.shape {
                    case .wide, .shortWide, .short: inStrip = controls.contains(id)
                    default: inStrip = false
                    }
                    if case .laptop = item.shape {} else if !inStrip {
                        XCTAssertLessThanOrEqual(frame.maxX, item.size.width - item.insets.trailing + 0.5,
                                                 "\(item.name) \(name): \(id) clears the dock")
                    }
                }
                for id in controls {
                    if let frame = anchors[id] {
                        XCTAssertGreaterThanOrEqual(frame.width, 44 - 0.5, id)
                        XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.5, id)
                    }
                }
                if case .laptop(let band) = item.shape {
                    if name == "workout" {
                        XCTAssertEqual(model.phase, .awaitingWorkout)
                        let dialogue = try XCTUnwrap(anchors["story.dialogue"], "the last line stays up at the chooser")
                        XCTAssertLessThan(dialogue.maxY, band.minY, "the line is in the upright half")
                        let panel = try XCTUnwrap(anchors["story.workout"])
                        XCTAssertGreaterThanOrEqual(panel.minY, band.maxY, "the chooser is on the flat half")
                    } else if let dialogue = anchors["story.dialogue"] {
                        XCTAssertLessThan(dialogue.maxY, band.minY, "the line stays above the fold")
                        XCTAssertLessThanOrEqual(dialogue.height, 110 + 0.5, "the box leaves her the room")
                    }
                }
                if case .shortWide = item.shape {
                    let present = controls.compactMap { id in anchors[id].map { (id, $0) } }
                    // At the chooser the column keeps only Close and History, as in every shape.
                    XCTAssertEqual(present.count, name == "line" ? 5 : 2, "\(item.name) \(name): the controls are drawn")
                    let strip = item.insets.leading > 0
                    for (index, first) in present.enumerated() {
                        let edge = strip ? first.1.minX : first.1.minX - (item.size.width - item.insets.trailing)
                        XCTAssertGreaterThanOrEqual(first.1.minY, 0, "\(item.name) \(name): \(first.0) is on screen")
                        XCTAssertLessThanOrEqual(first.1.maxY, item.size.height, "\(item.name) \(name): \(first.0) is on screen")
                        XCTAssertEqual(edge, 20, accuracy: 1, "\(item.name) \(name): \(first.0) is centred in the strip")
                        for second in present[(index + 1)...] {
                            XCTAssertFalse(first.1.intersects(second.1), "\(item.name) \(name): \(first.0) overlaps \(second.0)")
                        }
                        for id in ["story.dialogue", "story.workout"] {
                            if let block = anchors[id] {
                                XCTAssertFalse(first.1.intersects(block), "\(item.name) \(name): \(first.0) overlaps \(id)")
                            }
                        }
                    }
                    if name == "workout" {
                        let panel = try XCTUnwrap(anchors["story.workout"], "tent: the chooser")
                        XCTAssertLessThanOrEqual(panel.maxY, item.size.height + 0.5)
                        XCTAssertLessThanOrEqual(panel.height, 0.45 * item.size.height + 0.5)
                        let touch = ["story.workout.today", "story.workout.routines", "story.workout.quickStart",
                                     "story.workout.notToday", "story.workout.neverMind"]
                            .compactMap { anchors[$0] }
                        XCTAssertEqual(touch.count, 5, "tent: all five choices are drawn")
                        // The default root card hugs its buttons with the big chooser's 12 pt padding, not a fixed box.
                        let top = touch.map(\.minY).min() ?? 0
                        let bottom = touch.map(\.maxY).max() ?? 0
                        XCTAssertEqual(panel.minY, top - 12, accuracy: 1.5, "tent: the card starts 12 pt above its buttons")
                        XCTAssertEqual(panel.maxY, bottom + 12, accuracy: 1.5, "tent: the card ends 12 pt below its buttons")
                        // One surface: the card carries the porcelain and the floor has stepped aside.
                        XCTAssertNil(anchors["story.floor"], "tent: no floor shows behind the chooser")
                        XCTAssertNotNil(anchors["story.floor.hidden"], "tent: the floor is the one that faded")
                        let solid = try XCTUnwrap(anchors["story.workout.solid"], "tent: the card has its own porcelain")
                        XCTAssertEqual(solid.minY, panel.minY, accuracy: 1)
                        XCTAssertEqual(solid.maxY, panel.maxY, accuracy: 1)
                        for frame in touch {
                            XCTAssertGreaterThanOrEqual(frame.height, 44 - 0.5)
                            XCTAssertFalse(frame.intersects(anchors["story.close"] ?? .null), "tent: clear of the dock column")
                        }
                        if let sprite = anchors["story.sprite"] {
                            XCTAssertLessThanOrEqual(sprite.minY + 0.35 * sprite.height, panel.minY,
                                                     "tent: her face is above the chooser")
                        }
                        XCTAssertNotNil(anchors["story.sprite"], "she stays at the chooser")
                    }
                }
                if case .short = item.shape {
                    // Closed: the controls stand in the dock strip below the clock block (382, 0, 84, 174).
                    let present = controls.compactMap { id in anchors[id].map { (id, $0) } }
                    XCTAssertEqual(present.count, name == "line" ? 5 : 2, "\(item.name) \(name): the controls are drawn")
                    XCTAssertEqual(anchors["story.floor.hidden"] != nil, name == "workout", "closed: the floor fades at the chooser")
                    for (index, first) in present.enumerated() {
                        XCTAssertGreaterThanOrEqual(first.1.minX, 382 - 0.5, "\(first.0) is in the strip")
                        XCTAssertLessThanOrEqual(first.1.maxX, 466 + 0.5, "\(first.0)")
                        XCTAssertGreaterThanOrEqual(first.1.minY, 174 + 12 - 0.5, "\(first.0) is below the clock block")
                        XCTAssertLessThanOrEqual(first.1.maxY, 678 - 34, "\(first.0)")
                        for second in present[(index + 1)...] {
                            XCTAssertFalse(first.1.intersects(second.1), "\(first.0) overlaps \(second.0)")
                        }
                    }
                }
                if case .wide = item.shape {
                    let present = controls.compactMap { id in anchors[id].map { (id, $0) } }
                    XCTAssertEqual(present.count, name == "line" ? 5 : 2, "\(item.name) \(name): the controls are drawn")
                    for (index, first) in present.enumerated() {
                        XCTAssertGreaterThanOrEqual(first.1.minX, item.size.width - 84 - 0.5,
                                                    "\(item.name) \(name): \(first.0) is in the strip")
                        XCTAssertLessThanOrEqual(first.1.maxX, item.size.width + 0.5, "\(first.0)")
                        XCTAssertGreaterThanOrEqual(first.1.minY, 124 + 12 - 0.5,
                                                    "\(item.name) \(name): \(first.0) is below the clock block")
                        XCTAssertLessThanOrEqual(first.1.maxY, item.size.height - 34, "\(first.0)")
                        for second in present[(index + 1)...] {
                            XCTAssertFalse(first.1.intersects(second.1), "\(first.0) overlaps \(second.0)")
                        }
                    }
                    for id in ["story.dialogue", "story.workout"] {
                        if let block = anchors[id] {
                            XCTAssertGreaterThanOrEqual(block.minX, 0.42 * item.size.width - 0.5, "\(item.name) \(name): \(id)")
                            XCTAssertGreaterThanOrEqual(block.minY, 70 - 0.5, "\(item.name) \(name): \(id) is below the cutout")
                        }
                    }
                }
                if case .wide = item.shape, name == "workout" {
                    let panel = try XCTUnwrap(anchors["story.workout"], "wide: the chooser")
                    XCTAssertLessThanOrEqual(panel.height, 0.45 * item.size.height + 0.5, "wide: capped at 45%")
                    XCTAssertGreaterThan(panel.height, 250, "wide: a big box")
                    for id in ["story.workout.today", "story.workout.quickStart"] {
                        if let button = anchors[id] { XCTAssertGreaterThanOrEqual(button.height, 64 - 0.5, id) }
                    }
                    XCTAssertNotNil(anchors["story.sprite"], "she stays on the left at the chooser")
                }
            }
        }
    }

    func testRatingInEachShape() throws {
        let keys = (1...7).map { "2026-11-0\($0)" }
        let week = ArchivedCycle(number: 1, dayKeys: keys, creditedDayKeys: Array(keys.prefix(5)), score: 5, grade: "B")
        let rating = try XCTUnwrap(StoryProgress.weekRating(
            cycleNumber: 1, state: StoryState(archivedCycles: [week]), now: Date(timeIntervalSince1970: 1_800_000_000),
            calendar: Calendar(identifier: .gregorian), config: .placeholderDefault))
        let highlights = [StoryHighlight(exerciseID: "a", exerciseName: "Plank Hold", setSummary: "45 s", kind: .record)]
        for item in shapes {
            let result = try SnapshotHost.render(
                StoryRatingView(rating: rating, highlights: highlights) {}
                    // As the overlay lays it out: through the safe area, the gym filling the window.
                    .safeAreaPadding(.top, item.insets.top)
                    .safeAreaPadding(.bottom, item.insets.bottom)
                    .safeAreaPadding(.trailing, item.insets.trailing)
                    .ignoresSafeArea()
                    .environment(\.reduceMotionRequest, true)
                    .environment(\.windowShape, item.shape),
                frameId: "duo-rating-\(item.name)", testCase: self, size: item.size, colorScheme: .light)
            save(result.image, "rating-\(item.name)")
            if case .wide(let gap) = item.shape, let days = result.snapshotMeasuredAnchors["rating.days"] {
                let left = gap?.maxX ?? 0
                let right = item.size.width - item.insets.trailing
                XCTAssertEqual(days.midX, (left + right) / 2, accuracy: 1, "centred left of the dock, right of any gutter")
                XCTAssertGreaterThanOrEqual(days.minX, left)
                XCTAssertLessThanOrEqual(days.maxX, right)
            }
            if case .laptop(let band) = item.shape {
                for id in ["rating.days", "rating.letter"] {
                    if let frame = result.snapshotMeasuredAnchors[id] {
                        XCTAssertLessThan(frame.maxY, band.minY, "\(id) stays above the fold")
                    }
                }
            }
        }
    }

    // MARK: Folding mid-line and at the chooser

    private func settle() async { try? await Task.sleep(for: .milliseconds(300)) }

    private func hosted(_ model: StoryPlayerModel, _ box: ShapeBox, _ probe: Probe) -> UIWindow {
        let window = UIWindow(frame: CGRect(origin: .zero, size: uprightSize))
        window.rootViewController = UIHostingController(rootView: Host(box: box, model: model, probe: probe))
        window.makeKeyAndVisible()
        return window
    }

    func testFoldingMidLineKeepsTheLineAndItsProgress() async throws {
        let model = try StoryTestFixtures.model(seed: 3)
        model.resume(scene: "fixture", node: "n06", picks: ["n07": 0], result: nil)
        let box = ShapeBox()
        let window = hosted(model, box, Probe())
        await settle()
        let line = model.line?.id
        let typed = model.revealedCount
        for shape: WindowShape in [.laptop(fold: fold), .shortWide, .wide(gutter: nil), .short, .shortWide, .phone] {
            box.shape = shape
            await settle()
            XCTAssertEqual(model.line?.id, line, "\(shape)")
            XCTAssertGreaterThanOrEqual(model.revealedCount, typed, "\(shape): typing is not reset")
        }
        window.isHidden = true
    }

    func testFoldingAtTheChooserKeepsTheChooserAndTheLine() async throws {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.resume(scene: "fixture", node: "n13", picks: ["n07": 0], result: nil)
        model.revealAll()
        let box = ShapeBox()
        let probe = Probe()
        let window = hosted(model, box, probe)
        await settle()
        XCTAssertEqual(model.phase, .awaitingWorkout)
        let line = model.line?.id
        XCTAssertEqual(probe.tokens.count, 1)
        for shape: WindowShape in [.laptop(fold: fold), .shortWide, .phone, .wide(gutter: gutter), .shortWide, .short] {
            box.shape = shape
            await settle()
            XCTAssertEqual(probe.tokens.count, 1, "\(shape): the chooser is the same view, so its page stays")
            XCTAssertEqual(model.line?.id, line, "\(shape)")
            XCTAssertEqual(model.phase, .awaitingWorkout)
        }
        window.isHidden = true
    }

    /// The dialogue's scroll view sits inside this panel: it must be the same view whether the text floats or not, or a
    /// fold or a turn mid-line loses the scroll position (Sol F2).
    func testTheDialogueKeepsItsViewWhenTheTextStartsAndStopsFloating() async throws {
        for isNarration in [false, true] {
            let box = ShapeBox()
            let probe = Probe()
            let controller = UIHostingController(rootView: PanelHost(box: box, probe: probe, isNarration: isNarration))
            let window = UIWindow(frame: CGRect(origin: .zero, size: wideSize))
            window.rootViewController = controller
            window.makeKeyAndVisible()
            try await Task.sleep(nanoseconds: 150_000_000)
            for shape in [WindowShape.wide(gutter: nil), .phone, .wide(gutter: gutter), .shortWide] {
                box.shape = shape
                try await Task.sleep(nanoseconds: 150_000_000)
            }
            XCTAssertEqual(probe.tokens.count, 1, "narration \(isNarration): one view through every change of shape")
            window.isHidden = true
        }
    }
}
