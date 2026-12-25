import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Pins Home, Story and the workout camera on ordinary iPhones, so layouts for other window shapes can't move them.
@MainActor
final class LayoutGoldenTests: XCTestCase {
    private struct Phone {
        var size: CGSize
        var insets: EdgeInsets
        var name: String { "\(Int(size.width))x\(Int(size.height))" }
    }

    private let phones = [
        Phone(size: DesignWindow.fixedSize, insets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)),
        Phone(size: DesignWindow.compactSize, insets: EdgeInsets(top: 20, leading: 0, bottom: 0, trailing: 0)),
        Phone(size: CGSize(width: 430, height: 932), insets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0))
    ]

    func testRecordingIsRefusedOnCIAndOtherwiseOnlyOnRequest() {
        XCTAssertEqual(LayoutGoldens.mode(environment: [:]), .compare)
        XCTAssertEqual(LayoutGoldens.mode(environment: ["CI": "true"]), .compare)
        XCTAssertEqual(LayoutGoldens.mode(environment: ["FMP_RECORD_LAYOUT": "1"]), .record)
        XCTAssertEqual(LayoutGoldens.mode(environment: ["FMP_RECORD_LAYOUT": "1", "FMP_CI": "1"]), .recordingRefused)
        XCTAssertEqual(LayoutGoldens.mode(environment: ["FMP_RECORD_LAYOUT": "1", "CI": "true"]), .recordingRefused)
        XCTAssertEqual(LayoutGoldens.mode(environment: ["FMP_RECORD_LAYOUT": "1", "GITHUB_ACTIONS": "true"]), .recordingRefused)
    }

    func testHome() throws {
        var away = TrainHomeFixtures.designWithToday
        away.story = StoryHomeState(cycle: 1, day: 1, filledDays: 0)
        var present = TrainHomeFixtures.designWithToday
        present.story = StoryHomeState(cycle: 1, day: 3, filledDays: 2)
        for (name, state) in [("routine", TrainHomeFixtures.design), ("today-away", away), ("today-present", present)] {
            try check("home-\(name)") { _ in TrainHomeFixtures.tabView(state) }
        }
    }

    func testStory() throws {
        for (name, node) in [("line", "n06"), ("workout", "n13")] {
            let model = try storyModel(at: node)
            try check("story-\(name)") { phone in
                ZStack {
                    RePhaseColors.porcelain.ignoresSafeArea()
                    StoryPlayerView(model: model, safeInsets: phone.insets, onClose: {}) {
                        StoryWorkoutChooser(
                            today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                            routines: [StoryWorkoutEntry(title: "Upper Body", option: .routine(UUID()))],
                            onLaunch: { _ in }, onNotToday: {}
                        )
                    }
                    .ignoresSafeArea()
                }
            }
        }
    }

    func testContinueStory() throws {
        let model = try storyModel(at: "n06")
        let frame = StoryTransitionTimeline.frame(at: StoryTransitionTimeline.readyAt)
        try check("continue-story") { phone in
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                ContinueStoryFrameView(frame: frame) { entrance in
                    StoryPlayerView(model: model, entrance: entrance, safeInsets: phone.insets, onClose: {})
                }
                .ignoresSafeArea()
            }
        }
    }

    func testWorkoutCamera() throws {
        for id in WorkoutCameraFixtures.ids.sorted() {
            try check(id) { _ in WorkoutCameraFixtures.screen(frameID: id) }
        }
    }

    // MARK: Tip placement input

    /// Tips keep clear of these, so they must follow the real groups: top bar, bottom panel and "Too hard?".
    func testHUDRectsMatchTheControlsTheyStandFor() throws {
        for phone in phones {
            let box = HUDRectBox()
            let result = try SnapshotHost.render(cameraScreen(hudRects: box), frameId: "hud-rects-\(phone.name)",
                                                 size: phone.size, pinsSafeArea: true)
            // Reported in the stage's space, which starts below the top safe area.
            let rects = box.rects.map { $0.offsetBy(dx: 0, dy: phone.insets.top) }.sorted { $0.minY < $1.minY }
            XCTAssertEqual(rects.count, 3, phone.name)
            guard rects.count == 3 else { continue }
            for (rect, anchors) in zip(rects, [["camera.micChip", "camera.statePill"], ["camera.tooHard"],
                                               ["camera.setSummary", "camera.primary", "camera.progressBar"]]) {
                for anchor in anchors {
                    guard let frame = result.snapshotMeasuredAnchors[anchor] else {
                        // An active set shows no instruction pill.
                        XCTAssertEqual(anchor, "camera.statePill", phone.name)
                        continue
                    }
                    XCTAssertTrue(rect.insetBy(dx: -0.5, dy: -0.5).contains(frame),
                                  "\(phone.name): \(anchor) \(frame) is outside \(rect)")
                }
            }
            XCTAssertLessThan(rects[0].maxY, rects[1].minY, phone.name)
            XCTAssertLessThanOrEqual(rects[1].maxY, rects[2].minY + 0.5, "\(phone.name): Too hard? covers the panel")
        }
    }

    // MARK: Orientation

    func testOrdinaryIPhonesStayInPortrait() {
        let info = Bundle.main.infoDictionary
        let orientations = info?["UISupportedInterfaceOrientations~iphone"] ?? info?["UISupportedInterfaceOrientations"]
        XCTAssertEqual(orientations as? [String], ["UIInterfaceOrientationPortrait"])
    }

    // MARK: Helpers

    private func check<Content: View>(_ id: String, @ViewBuilder content: (Phone) -> Content) throws {
        for phone in phones {
            let key = "\(id)@\(phone.name)"
            let result = try SnapshotHost.render(content(phone), frameId: key, size: phone.size,
                                                 pinsSafeArea: true)
            XCTAssertEqual(result.hostSafeAreaInsets.top, phone.insets.top, accuracy: 0.5, key)
            XCTAssertEqual(result.hostSafeAreaInsets.bottom, phone.insets.bottom, accuracy: 0.5, key)
            try LayoutGoldens.check(result.snapshotMeasuredAnchors, key: key, screen: phone.size)
        }
    }

    private func storyModel(at node: String) throws -> StoryPlayerModel {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.resume(scene: "fixture", node: node, picks: ["n07": 0], result: nil)
        model.revealAll()
        return model
    }

    private func cameraScreen(hudRects: HUDRectBox) -> some View {
        WorkoutCameraScreen(state: WorkoutCameraFixtures.viewState(frameID: "camera-active"),
                            scheduler: ManualScheduler(clock: ManualClock()),
                            isVoiceOverRunning: { false },
                            onIntent: { _ in })
            .coordinateSpace(name: WorkoutCoachView.coordinateSpace)
            .onPreferenceChange(WorkoutHUDRects.self) { hudRects.rects = $0 }
    }
}

private final class HUDRectBox {
    var rects: [CGRect] = []
}
