import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class HomeLayoutTests: XCTestCase {
    private let standard = DesignWindow.fixedSize
    private let compact = DesignWindow.compactSize
    /// The sections that stack down Home, in order. None of their frames may overlap.
    private let stackedSections = [
        "train.title", "train.hero", "train.adaptive", "train.cycleRecord", "train.quickStart.title"
    ]

    // MARK: 393 x 852 at standard text size

    func testEverythingThroughTheFirstQuickStartRowFitsWithoutScrolling() throws {
        let states: [(String, TrainHomeState)] = [
            ("today", TrainHomeFixtures.designWithToday),
            ("routine", TrainHomeFixtures.design)
        ]
        for (name, state) in states {
            let result = try render(state, id: "home-standard-\(name)", motionPolicy: .full)

            let tabBarTop = standard.height - 83
            for index in 0..<2 {
                let tile = try XCTUnwrap(result.snapshotMeasuredAnchors["train.quickStart.tile\(index)"], "\(name) tile \(index)")
                let dump = result.snapshotMeasuredAnchors.sorted { $0.key < $1.key }
                    .map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
                XCTAssertLessThanOrEqual(tile.maxY, tabBarTop, "\(name): the first Quick Start row ends at \(tile.maxY), tab bar starts at \(tabBarTop). \(dump)")
            }
            try assertStacked(result, in: standard, label: "\(name) standard")
        }
    }

    func testHeroIsTheFullSpriteOverTheGymAndFillsTheContentWidth() throws {
        let result = try render(TrainHomeFixtures.designWithToday, id: "home-hero-frame")
        let hero = try XCTUnwrap(result.snapshotMeasuredAnchors["train.hero"])

        XCTAssertEqual(hero.minX, HomeStyle.margin, accuracy: 0.5)
        XCTAssertEqual(hero.width, standard.width - 2 * HomeStyle.margin, accuracy: 0.5)
        XCTAssertEqual(hero.height, HomeCompanionHeroView.height, accuracy: 0.5)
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
        let model = OpeningModel()
        model.hold(at: 3.5)
        let sliding = try SnapshotHost.render(
            TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday, opening: model),
            frameId: "opening-layers-t3.5", testCase: self, motionPolicy: .full
        )
        let resting = try render(TrainHomeFixtures.designWithToday, id: "opening-layers-rest", motionPolicy: .full)

        // The title (layer 0) is offset sideways mid-opening; its resting frame is the Home layout.
        let slidingTitle = try XCTUnwrap(sliding.snapshotMeasuredAnchors["train.title"])
        let restingTitle = try XCTUnwrap(resting.snapshotMeasuredAnchors["train.title"])
        XCTAssertEqual(slidingTitle.minY, restingTitle.minY, accuracy: 0.5)
        XCTAssertNotEqual(slidingTitle.minX, restingTitle.minX)

        model.finish()
        let settled = try SnapshotHost.render(
            TrainHomeFixtures.tabView(TrainHomeFixtures.designWithToday, opening: model),
            frameId: "opening-layers-settled", testCase: self, motionPolicy: .full
        )
        XCTAssertEqual(settled.snapshotMeasuredAnchors["train.title"], restingTitle)
    }

    // MARK: helpers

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
            motionPolicy: motionPolicy
        )
        HomeSnapshotOutput.write(result.image, name: id)
        return result
    }

    /// The stacked sections exist, sit inside the screen, and none overlaps another.
    private func assertStacked(_ result: SnapshotResult, in size: CGSize, label: String) throws {
        var frames: [(String, CGRect)] = []
        for name in stackedSections {
            let frame = try XCTUnwrap(result.snapshotMeasuredAnchors[name], "\(label): no frame for \(name)")
            XCTAssertGreaterThanOrEqual(frame.minX, -0.5, "\(label): \(name) leaves the left edge")
            XCTAssertLessThanOrEqual(frame.maxX, size.width + 0.5, "\(label): \(name) leaves the right edge")
            XCTAssertGreaterThan(frame.height, 0, "\(label): \(name) has no height")
            frames.append((name, frame))
        }
        for first in frames.indices {
            for second in frames.indices where second > first {
                XCTAssertFalse(
                    frames[first].1.overlapsInterior(of: frames[second].1),
                    "\(label): \(frames[first].0) \(frames[first].1) overlaps \(frames[second].0) \(frames[second].1)"
                )
            }
        }
        for (name, frame) in frames where name.hasPrefix("train.quickStart.tile") {
            XCTAssertGreaterThanOrEqual(frame.minY, 0, label)
        }
    }
}
