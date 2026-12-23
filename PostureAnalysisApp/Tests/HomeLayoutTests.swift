import SwiftUI
import UIKit
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class HomeLayoutTests: XCTestCase {
    private let standard = DesignWindow.fixedSize
    private let compact = DesignWindow.compactSize
    /// The sections that stack down Home, in order. None of their frames may overlap. The heading, cycle record and
    /// Continue Story live inside the hero, so they are checked against it instead.
    private let stackedSections = ["train.hero", "train.adaptive", "train.quickStart.title"]
    private let insideHero = ["train.title", "train.settings", "train.cycleRecord", "train.hero.continue"]

    // MARK: 393 x 852 at standard text size

    /// The hero is 270-300 pt tall and edge to edge; Quick Start may fall below the fold (#213), so nothing here
    /// requires it above the tab bar. The adaptive training card, though, is on the first screen.
    func testTheHeroIsTallAndTrainingIsOnTheFirstScreen() throws {
        let states: [(String, TrainHomeState)] = [
            ("today", TrainHomeFixtures.designWithToday),
            ("routine", TrainHomeFixtures.design)
        ]
        for (name, state) in states {
            let result = try render(state, id: "home-standard-\(name)", motionPolicy: .full)

            let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"], name)
            XCTAssertGreaterThanOrEqual(hero.height, 270, name)
            XCTAssertLessThanOrEqual(hero.height, 300, name)
            let adaptive = try XCTUnwrap(result.snapshotMeasuredAnchors["train.adaptive"], name)
            XCTAssertLessThan(adaptive.minY, standard.height - 83, "\(name): training starts above the tab bar")
            try assertStacked(result, in: standard, label: "\(name) standard")
            try assertInsideHero(result, label: "\(name) standard")
        }
    }

    func testHeroFillsTheScreenWidthAndKeepsTheContentMargins() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-hero-frame")
        let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"])
        XCTAssertEqual(hero.minX, 0, accuracy: 0.5)
        XCTAssertEqual(hero.width, standard.width, accuracy: 0.5)
        XCTAssertEqual(hero.height, HomeLayout.make(chrome: .unknown, isAccessibilitySize: false).heroHeight, accuracy: 0.5)

        let adaptive = try XCTUnwrap(result.snapshotMeasuredAnchors["train.adaptive"])
        XCTAssertEqual(adaptive.minX, HomeStyle.margin, accuracy: 0.5)
        XCTAssertEqual(adaptive.width, standard.width - 2 * HomeStyle.margin, accuracy: 0.5)
        XCTAssertTrue((16...20).contains(HomeStyle.margin))
        XCTAssertTrue((20...24).contains(HomeStyle.sectionSpacing))
    }

    func testContinueStoryIsNearlyFullWidthAndFiftyTwoToFiftySixPointsHigh() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-continue")
        let button = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.continue"])
        XCTAssertGreaterThanOrEqual(button.width, standard.width - 2 * 20 - 0.5)
        XCTAssertGreaterThanOrEqual(button.height, 52)
        XCTAssertLessThanOrEqual(button.height, 56)
    }

    func testTrainingIsOneFullWidthButtonWithTheAlternativeOnItsOwnRow() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-training-rows")
        let primary = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.primary"])
        let alternative = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.alternative"])
        let card = try XCTUnwrap(result.snapshotMeasuredAnchors["train.adaptive"])

        XCTAssertGreaterThanOrEqual(primary.height, 48)
        XCTAssertLessThanOrEqual(primary.height, 52)
        XCTAssertGreaterThan(primary.width, card.width - 2 * 16, "the button spans the card")
        XCTAssertGreaterThanOrEqual(alternative.height, 44)
        XCTAssertGreaterThanOrEqual(alternative.minY, primary.maxY - 0.5, "the alternative sits below the button")
        XCTAssertEqual(TrainHomeScreen.shortActionTitle(for: .findStartingPoint), "Start Calibration")
        XCTAssertEqual(TrainHomeScreen.shortActionTitle(for: .startTodaySession), "Start")
    }

    func testCalibrationLabelStaysOnOneLine() throws {
        var calibration = TrainHomeFixtures.design
        calibration.todayHero = TrainTodayHeroPresentation(
            kind: .needsCalibration, eyebrow: "ADAPTIVE TRAINING", title: "Find your starting point",
            subtitle: "A short session to get started.",
            action: .findStartingPoint, actionTitle: "Find your starting point"
        )
        let result = try render(calibration, id: "home-calibration-button")
        let primary = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.primary"])
        XCTAssertLessThanOrEqual(primary.height, 52, "one line of text, not three")
    }

    func testTheCompanionIsAwayOnDayOneAndHereFromDayTwo() throws {
        XCTAssertFalse(StoryHomeState.placeholder.isCompanionPresent)
        XCTAssertFalse(StoryHomeState(cycle: 1, day: 1, filledDays: 0).isCompanionPresent)
        XCTAssertTrue(StoryHomeState(cycle: 1, day: 2, filledDays: 1).isCompanionPresent)
        XCTAssertTrue(StoryHomeState(cycle: 1, day: 1, filledDays: 0, isCompanionPresent: true).isCompanionPresent)

        for (name, story) in [
            ("away", StoryHomeState(cycle: 1, day: 1, filledDays: 0)),
            ("present", StoryHomeState(cycle: 1, day: 3, filledDays: 2))
        ] {
            var state = TrainHomeFixtures.designWithToday
            state.story = story
            let result = try render(state, id: "home-companion-\(name)", motionPolicy: .full)
            let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"])
            XCTAssertEqual(hero.height, HomeLayout.make(chrome: .unknown, isAccessibilitySize: false).heroHeight, accuracy: 0.5, name)
            try assertInsideHero(result, label: name)
            let button = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.continue"])
            XCTAssertEqual(button.minX, HomeStyle.margin, accuracy: 0.5, "\(name): Continue Story keeps its place")
        }
    }

    func testTodayIsRingedAndCompletedDaysAreFilled() throws {
        // The dots are drawn from `isFilled` (a completed day) and `isToday` (the ringed one); they are independent.
        let story = StoryHomeState(cycle: 1, day: 4, filledDays: 3)
        XCTAssertEqual(story.filledDays, 3)
        XCTAssertEqual(story.day, 4)
        XCTAssertGreaterThan(story.day, story.filledDays, "today is not one of the completed days")
        var state = TrainHomeFixtures.designWithToday
        state.story = story
        _ = try render(state, id: "home-cycle-day-4")
    }

    func testTheSettingsButtonIsInsideTheHeroAboveTheGym() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-settings-in-hero")
        let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"])
        let settings = try XCTUnwrap(result.snapshotMeasuredAnchors["train.settings"])
        XCTAssertTrue(hero.contains(settings))
    }

    func testTheCompanionSpriteNeverRisesAboveItsBottomEdge() {
        for scale in [CGFloat(1), 1.6] {
            XCTAssertEqual(CompanionSpriteView.bottomEdgeShift(scale: scale, offsetY: -40), 0)
            XCTAssertEqual(CompanionSpriteView.clampedOffset(CGSize(width: 12, height: -40)).height, 0)
        }
    }

    // MARK: largest text and iPhone SE

    func testNoOverlapAtTheLargestAccessibilityTextSize() throws {
        for (name, state) in [("today", TrainHomeFixtures.designWithToday), ("routine", TrainHomeFixtures.design)] {
            let result = try render(state, id: "home-largest-text-\(name)", dynamicTypeSize: .accessibility5)
            try assertStacked(result, in: standard, label: "\(name) accessibility5")
        }
    }

    func testNoOverlapOnIPhoneSE() throws {
        for size in [DynamicTypeSize.large, .accessibility5] {
            for (name, state) in [("today", TrainHomeFixtures.designWithToday), ("routine", TrainHomeFixtures.design)] {
                let result = try render(
                    state, id: "home-se-\(size == .large ? "large" : "ax5")-\(name)", size: compact, dynamicTypeSize: size
                )
                try assertStacked(result, in: compact, label: "SE \(size) \(name)")
            }
        }
    }

    func testReduceMotionHomeRendersTheSameLayout() throws {
        let full = try render(TrainHomeFixtures.designWithToday, id: "home-motion-full", motionPolicy: .full)
        let reduced = try render(TrainHomeFixtures.designWithToday, id: "home-reduce-motion", motionPolicy: .reduced)

        for name in stackedSections {
            XCTAssertEqual(full.snapshotMeasuredAnchors[name], reduced.snapshotMeasuredAnchors[name], name)
        }
    }

    // MARK: states and controls

    /// SwiftUI builds its accessibility tree only when an assistive technology asks, so a unit-test host exposes none.
    /// The label parity check therefore runs on `HomeAccessibility` (HomeViewModelTests), which the views read their
    /// labels from; the bridge's `layout` command reports the labels of the live screen.
    func testEveryControlTheStateOffersHasATapTargetInTheLayout() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-targets")

        for name in ["train.settings", "train.hero.primary"] where result.snapshotMeasuredAnchors[name] != nil {
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[name])
            XCTAssertGreaterThanOrEqual(frame.height, 44, name)
        }
        let settings = try XCTUnwrap(result.snapshotMeasuredAnchors["train.settings"])
        XCTAssertGreaterThanOrEqual(settings.width, 44)
        let all = try XCTUnwrap(result.snapshotMeasuredAnchors["train.quickStart.all"])
        XCTAssertGreaterThanOrEqual(all.height, 44)
    }

    func testPersonaIntroAndLastWorkoutAndEmptyStatesRender() throws {
        var persona = TrainHomeFixtures.design
        persona.showsPersonaIntro = true
        _ = try render(persona, id: "home-persona-intro")

        let empty = TrainHomeState(
            dateLabel: "Tuesday, Dec 15", heroRoutine: nil, routineChoices: [], isRoutinePickerPresented: false,
            exercises: TrainHomeFixtures.design.exercises, lastWorkout: nil
        )
        _ = try render(empty, id: "home-empty")

        var completed = TrainHomeFixtures.design
        completed.todayHero = TrainTodayHeroPresentation(
            kind: .completed, eyebrow: "TODAY'S SESSION", title: "Done for today", subtitle: "Nice work.",
            action: nil, actionTitle: nil
        )
        _ = try render(completed, id: "home-completed")

        var calibration = TrainHomeFixtures.design
        calibration.todayHero = TrainTodayHeroPresentation(
            kind: .needsCalibration, eyebrow: "ADAPTIVE TRAINING", title: "Find your starting point",
            subtitle: "A few tiny samples, then a short session each day.",
            action: .findStartingPoint, actionTitle: "Find your starting point"
        )
        _ = try render(calibration, id: "home-needs-calibration")
    }

    // MARK: opening

    func testOpeningFramesRenderOverHomeAtOneThreeAndAHalfAndFourPointTwoSeconds() throws {
        for time in [1.0, 3.5, 4.2] {
            let model = OpeningModel()
            model.hold(at: time)
            let frame = model.frame(at: Date(), reduced: false)
            let content = ZStack {
                TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday, opening: model)
                OpeningFrameView(frame: frame).ignoresSafeArea()
            }
            let result = try SnapshotHost.render(
                content, frameId: "opening-t\(time)", testCase: self, motionPolicy: .full
            )
            HomeSnapshotOutput.write(result.image, name: "opening-t\(time)")
            XCTAssertEqual(frame, OpeningTimeline.frame(at: time))
        }
    }

    func testTheOpeningSlidesLayersInByIndexAndSettlesToTheRestingLayout() throws {
        // Sideways positions come from the title's magenta marker in the picture: the anchor registry does not always
        // report a position-only change, which is all a slide is.
        func render(opening model: OpeningModel?, id: String) throws -> (marker: CGPoint, title: CGRect) {
            let result = try SnapshotHost.render(
                TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday, opening: model),
                frameId: id, testCase: self, markerAnchor: "train.title", motionPolicy: .full
            )
            return (try XCTUnwrap(result.magentaMarkerFrame, id).origin,
                    try XCTUnwrap(result.snapshotMeasuredAnchors["train.title"], id))
        }
        let model = OpeningModel()
        model.hold(at: 3.5)
        let sliding = try render(opening: model, id: "opening-layers-t3.5")
        let resting = try render(opening: nil, id: "opening-layers-rest")

        // The title (layer 0) is mid-slide from the left; its resting position is the Home layout. The slide's blur
        // softens the marker's edge by about a point, so the sideways gap must be more than that.
        XCTAssertEqual(sliding.title.minY, resting.title.minY, accuracy: 0.5)
        XCTAssertLessThan(sliding.marker.x, resting.marker.x - 1.5)

        model.finish()
        let settled = try render(opening: model, id: "opening-layers-settled")
        XCTAssertEqual(settled.marker.x, resting.marker.x, accuracy: 0.5)
        XCTAssertEqual(settled.marker.y, resting.marker.y, accuracy: 0.5)
        XCTAssertEqual(settled.title.size, resting.title.size)
    }

    // MARK: touches after the opening

    /// Proves the controls are back at their resting frames and that a hit-test at each one lands inside the window,
    /// after a skip and after natural completion. It does NOT prove a touch fires the control: a unit-test host cannot
    /// dispatch a real touch to SwiftUI buttons, and this fixture uses inert send closures without the production
    /// `TabChangeModifier`. Whether Settings, Continue Story and Start answer a tap is checked on the phone (see
    /// "Device check" in docs/presentation.md).
    ///
    /// Background: the dead Settings button was caused by
    /// the opening's per-layer wrappers (a `TimelineView` with offset, blur
    /// and opacity) staying around the live controls after the opening had finished, so their touch areas stayed where
    /// the slide had left them until a scroll re-laid them out. The same hosting controller is kept across the change,
    /// as on the phone: a fresh host would rebuild everything and hide the problem.
    func testControlsReturnToTheirRestingFramesAndHaveHitTargetsOnceTheOpeningSettles() throws {
        // Positions are read from a magenta marker the anchor draws at its top leading corner and found in the
        // picture: the anchor registry only hears about size changes reliably, and a settle is a position change.
        for name in ["train.settings", "train.hero.continue", "train.hero.primary"] {
            let resting = try SnapshotHost.render(
                TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday),
                frameId: "touch-resting-\(name)", testCase: self, markerAnchor: name, motionPolicy: .full
            )
            let restingOrigin = try XCTUnwrap(resting.magentaMarkerFrame, "\(name) at rest").origin

            for how in ["tap", "finish"] {
                let model = OpeningModel()
                model.hold(at: 3.5) // mid-slide: the layers are offset sideways
                let window = DesignWindow(size: standard)
                let controller = UIHostingController(rootView:
                    TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday, opening: model)
                        .environment(\.motionPolicy, .full)
                        .environment(\.dynamicTypeSize, .large)
                        .environment(\.designAnchorMarkerName, name)
                        .preferredColorScheme(.light)
                )
                DesignAnchorRegistry.shared.reset()
                window.rootViewController = controller
                controller.view.frame = window.bounds
                window.makeKeyAndVisible()
                defer { window.isHidden = true }
                pump(window, controller)

                XCTAssertTrue(model.isActive, "\(how): the opening is still playing")

                if how == "tap" { model.skip() } else { model.finish() }
                pump(window, controller, seconds: 0.8)

                let settled = try XCTUnwrap(markerOrigin(in: window), "\(how): \(name) after settling")
                XCTAssertEqual(settled.x, restingOrigin.x, accuracy: 1, "\(how): \(name) did not return to its place")
                XCTAssertEqual(settled.y, restingOrigin.y, accuracy: 1, "\(how): \(name) did not return to its place")
                let inside = CGPoint(x: settled.x + 10, y: settled.y + 10)
                XCTAssertTrue(window.bounds.contains(inside), "\(how): \(name) is on screen")
                XCTAssertNotNil(window.hitTest(inside, with: nil), "\(how): a hit-test at \(name) finds a view (not proof the control fires)")
                if name == "train.hero.continue" {
                    let image = UIGraphicsImageRenderer(size: standard).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    HomeSnapshotOutput.write(image, name: "touch-settled-\(how)")
                }
            }
        }
    }

    /// Where the anchor's magenta marker is in the picture of `window`, in points.
    private func markerOrigin(in window: UIWindow) -> CGPoint? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return SnapshotResult(
            image: image, anchors: [:], snapshotMeasuredAnchors: [:], window: window,
            hostSafeAreaInsets: .zero, hostFrameInWindow: .zero
        ).magentaMarkerFrame?.origin
    }

    /// Nothing wraps a settled layer: the decision that `OpeningLayerModifier` and `StoryDissolveModifier` make is a
    /// plain function of the model, so settled and never-played openings both leave Home with no transform at all.
    func testASettledOrNeverPlayedOpeningWrapsNoLayer() {
        let settled = OpeningModel()
        settled.hold(at: 1)
        settled.skip()
        let playing = OpeningModel()
        playing.hold(at: 1)
        XCTAssertTrue(OpeningLayerWrapping.wraps(playing), "while it plays, the layers move")
        XCTAssertFalse(OpeningLayerWrapping.wraps(settled), "once settled, no layer is wrapped")
        XCTAssertFalse(OpeningLayerWrapping.wraps(OpeningModel(playsOnLaunch: false)))
        XCTAssertFalse(OpeningLayerWrapping.wraps(nil))
        playing.finish()
        XCTAssertFalse(OpeningLayerWrapping.wraps(playing), "finishing unwraps them too")
        XCTAssertFalse(settled.isActive)
        XCTAssertFalse(OpeningModel(playsOnLaunch: false).isActive)
        for index in 0...6 {
            XCTAssertEqual(settled.layer(index, at: Date(), reduced: false), OpeningTimeline.Layer(opacity: 1, xOffset: 0, blur: 0))
        }
        XCTAssertEqual(ShellMotion.incomingOffset(from: 0, to: 0, reduced: false), 0)
    }

    // MARK: helpers

    /// Lays the hosted screen out repeatedly for `seconds` of wall-clock time, so a layout that eases into place (the
    /// header's 0.18 s change when the opening settles) has finished before anything is measured.
    private func pump(_ window: UIWindow, _ controller: UIViewController, seconds: TimeInterval = 0.2) {
        let end = Date(timeIntervalSinceNow: seconds)
        repeat {
            window.setNeedsLayout()
            window.layoutIfNeeded()
            controller.view.setNeedsLayout()
            controller.view.layoutIfNeeded()
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.02))
        } while Date() < end
    }

    private func render(
        _ state: TrainHomeState,
        id: String,
        size: CGSize = DesignWindow.fixedSize,
        dynamicTypeSize: DynamicTypeSize = .large,
        motionPolicy: MotionPolicy = .reduced
    ) throws -> SnapshotResult {
        let result = try SnapshotHost.render(
            TrainHomeFixtures.tabView(state),
            frameId: id,
            testCase: self,
            size: size,
            dynamicTypeSize: dynamicTypeSize,
            motionPolicy: motionPolicy,
            settleSeconds: dynamicTypeSize.isAccessibilitySize ? 0.6 : 0
        )
        HomeSnapshotOutput.write(result.image, name: id)
        return result
    }

    /// The heading, Settings, cycle record and Continue Story sit inside the hero and the screen.
    private func assertInsideHero(_ result: SnapshotResult, label: String) throws {
        let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"], label)
        for name in insideHero {
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[name], "\(label): no frame for \(name)")
            XCTAssertGreaterThanOrEqual(frame.minX, -0.5, "\(label): \(name) leaves the left edge")
            XCTAssertLessThanOrEqual(frame.maxX, hero.maxX + 0.5, "\(label): \(name) leaves the right edge")
            XCTAssertTrue(
                hero.insetBy(dx: -1, dy: -1).contains(frame) || name == "train.title",
                "\(label): \(name) \(frame) is not inside the hero \(hero)"
            )
        }
        let title = try XCTUnwrap(result.snapshotMeasuredAnchors["train.title"], label)
        let cycle = try XCTUnwrap(result.snapshotMeasuredAnchors["train.cycleRecord"], label)
        let button = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero.continue"], label)
        XCTAssertLessThanOrEqual(title.maxY, cycle.minY + 0.5, "\(label): the heading is above the cycle record")
        XCTAssertLessThanOrEqual(cycle.maxY, button.minY + 0.5, "\(label): the cycle record is above Continue Story")
    }

    /// The stacked sections exist, sit inside the screen, and none overlaps another.
    private func assertStacked(_ result: SnapshotResult, in size: CGSize, label: String) throws {
        var frames: [(String, CGRect)] = []
        for name in stackedSections {
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[name], "\(label): no frame for \(name)")
            let dump = result.snapshotMeasuredAnchors.sorted { $0.key < $1.key }
                .map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
            XCTAssertGreaterThanOrEqual(frame.minX, -0.5, "\(label): \(name) leaves the left edge. \(dump)")
            XCTAssertLessThanOrEqual(frame.maxX, size.width + 0.5, "\(label): \(name) leaves the right edge. \(dump)")
            XCTAssertGreaterThan(frame.height, 0, "\(label): \(name) has no height")
            frames.append((name, frame))
        }
        for first in frames.indices {
            for second in frames.indices where second > first {
                XCTAssertFalse(
                    frames[first].1.overlapsInterior(of: frames[second].1),
                    "\(label): \(frames[first].0) \(frames[first].1) overlaps \(frames[second].0) \(frames[second].1). "
                        + result.snapshotMeasuredAnchors.sorted { $0.key < $1.key }
                        .map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
                )
            }
        }
        for (name, frame) in frames where name.hasPrefix("train.quickStart.tile") {
            XCTAssertGreaterThanOrEqual(frame.minY, 0, label)
        }
    }
}

/// The hero and tile numbers as pure values, with literal expectations.
final class HomeLayoutValueTests: XCTestCase {
    func testPhoneNumbersAtStandardTextSize() {
        let layout = HomeLayout.make(chrome: .unknown, isAccessibilitySize: false)
        XCTAssertEqual(layout.heroHeight, 285)
        XCTAssertEqual(layout.heroLift, 100)
        XCTAssertEqual(layout.spriteHeight, 255)
        XCTAssertEqual(layout.spriteWidthShare, 0.6)
        XCTAssertFalse(layout.stacksHero)
        XCTAssertEqual(layout.tileColumns, 2)
    }

    func testAccessibilitySizesStackTheHeroAndUseOneColumn() {
        let layout = HomeLayout.make(chrome: .unknown, isAccessibilitySize: true)
        XCTAssertTrue(layout.stacksHero)
        XCTAssertEqual(layout.stackedPictureHeight, 220)
        XCTAssertEqual(layout.tileColumns, 1)
    }

    func testEveryShapeResolvesToThePhoneLayout() {
        let shapes: [WindowShape] = [.short, .wide(gutter: nil), DuoPostures.laptop.shape]
        for large in [false, true] {
            for shape in shapes {
                XCTAssertEqual(HomeLayout.make(chrome: DuoPostureFixtures.chrome(.zero, shape: shape),
                                               isAccessibilitySize: large),
                               HomeLayout.make(chrome: .unknown, isAccessibilitySize: large), "nothing measured yet")
            }
        }
    }

    /// Where the sections would show the edge her art is cut at, she stands behind Continue Story.
    func testHerCutEdgeIsBehindContinueOnlyWhereItWouldShow() throws {
        for (name, raise) in [("closed", HomeLayout.behindContinue), ("splitFlat", HomeLayout.behindContinue),
                              ("laptop", HomeLayout.behindContinue), ("flat", 0), ("book", 0), ("tall", 0),
                              ("tentRight", 0), ("tentLeft", 0)] {
            let entry = try XCTUnwrap(DuoPostures.all.first { $0.name == name }, name)
            for large in [false, true] {
                let layout = HomeLayout.make(chrome: entry.chrome, isAccessibilitySize: large)
                XCTAssertEqual(layout.spriteRaise, raise, name)
            }
        }
        let phone = try XCTUnwrap(DuoPostureFixtures.named("pro"))
        XCTAssertEqual(HomeLayout.make(chrome: phone.chrome, isAccessibilitySize: false).spriteRaise, 0)
    }
}
