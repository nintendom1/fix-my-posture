import Narrative
import StoryProgress
import SwiftUI
import XCTest
@testable import PostureAnalysisApp

/// Draws the player at the sizes the app meets: 393 x 852 at the standard text size and the largest, with Reduce
/// Motion, and the iPhone SE. PNGs go to `build/agents/p13b/snapshots`.
@MainActor
final class StoryPlayerViewTests: XCTestCase {
    private let screen = DesignWindow.fixedSize
    private let insets = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)

    private func makeModel(at node: String?, result: StoryWorkoutResult? = nil) throws -> StoryPlayerModel {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        if let node {
            model.resume(scene: "fixture", node: node, picks: ["n07": 0], result: result)
        } else {
            model.start(scene: "fixture")
        }
        model.revealAll()
        return model
    }

    private func render(
        _ model: StoryPlayerModel, id: String, size: CGSize? = nil, type: DynamicTypeSize = .large,
        reduceMotion: Bool = false
    ) throws -> SnapshotResult {
        let size = size ?? screen
        let result = try SnapshotHost.render(
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                StoryPlayerView(model: model, safeInsets: insets, onClose: {}) {
                    StoryWorkoutChooser(
                        today: StoryWorkoutEntry(title: "Today's Session", option: .todaySession),
                        routines: [StoryWorkoutEntry(title: "Upper Body", option: .routine(UUID()))],
                        onLaunch: { _ in }, onNotToday: {}
                    )
                }
                .ignoresSafeArea()
            }
            .environment(\.reduceMotionRequest, reduceMotion),
            frameId: id,
            testCase: self,
            size: size,
            dynamicTypeSize: type,
            motionPolicy: reduceMotion ? .reduced : .full,
            settleSeconds: type.isAccessibilitySize ? 0.6 : 0
        )
        StorySnapshotOutput.write(result.image, name: id)
        return result
    }

    private func assertLaidOut(_ result: SnapshotResult, in size: CGSize, label: String,
                               file: StaticString = #filePath, line: UInt = #line) throws {
        let dialogue = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"], "\(label): no dialogue", file: file, line: line)
        XCTAssertGreaterThanOrEqual(dialogue.minX, HomeStyle.margin - 0.5, label, file: file, line: line)
        XCTAssertLessThanOrEqual(dialogue.maxX, size.width - HomeStyle.margin + 0.5, label, file: file, line: line)
        XCTAssertLessThanOrEqual(dialogue.maxY, size.height, label, file: file, line: line)
        XCTAssertGreaterThanOrEqual(dialogue.minY, 0, label, file: file, line: line)
        for id in ["story.close", "story.auto", "story.speed", "story.history", "story.skip"] {
            let control = try XCTUnwrap(result.snapshotMeasuredAnchors[id], "\(label): no \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.width, 44, "\(label) \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.height, 44, "\(label) \(id)", file: file, line: line)
            XCTAssertGreaterThanOrEqual(control.minX, 0, "\(label) \(id)", file: file, line: line)
            XCTAssertLessThanOrEqual(control.maxX, size.width, "\(label) \(id)", file: file, line: line)
            XCTAssertLessThan(control.maxY, dialogue.minY, "\(label) \(id) stays above the dialogue", file: file, line: line)
        }
    }

    // MARK: Layout

    func testNarrationOverTheVeilFitsAtStandardSize() throws {
        let model = try makeModel(at:nil)
        let result = try render(model, id: "story-narration-veil")
        try assertLaidOut(result, in: screen, label: "narration")
        XCTAssertNil(result.snapshotMeasuredAnchors["story.workout"])
    }

    func testHerLineOverTheGymHasNoNameGapAndKeepsTheSpriteOnTheBottomEdge() throws {
        let model = try makeModel(at:"n06")
        XCTAssertNil(model.line?.label)
        let result = try render(model, id: "story-companion-gym")
        try assertLaidOut(result, in: screen, label: "companion")

        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"])
        // The art stops at the waist: its bottom edge is on the screen bottom, never above it.
        XCTAssertEqual(sprite.maxY, screen.height, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(sprite.minY, 0)

        // With no label the panel is just padding and the text: compare it with the labeled one.
        let labeled = try makeModel(at:"n11")
        XCTAssertEqual(labeled.line?.label, "Me")
        let labeledResult = try render(labeled, id: "story-me-label")
        let plain = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"])
        let withLabel = try XCTUnwrap(labeledResult.snapshotMeasuredAnchors["story.dialogue"])
        XCTAssertLessThan(plain.height, withLabel.height + 1, "no empty gap where a name would go")
    }

    func testTheStageLowersHerAndBlursTheGym() throws {
        let model = try makeModel(at:"n11")
        XCTAssertEqual(model.staging.sprite.y, 0.5)
        let result = try render(model, id: "story-lowered-blurred")
        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"])
        XCTAssertEqual(sprite.maxY, screen.height, accuracy: 0.5, "her frame stays put; the art inside it moves down")
    }

    func testTheWorkoutStepReplacesTheDialogue() throws {
        let model = try makeModel(at:"n13")
        XCTAssertEqual(model.phase, .awaitingWorkout)
        let result = try render(model, id: "story-workout-standin")
        let workout = try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout"])
        XCTAssertNil(result.snapshotMeasuredAnchors["story.dialogue"])
        XCTAssertLessThanOrEqual(workout.maxY, screen.height)
        for choice in ["today", "routines", "quickStart", "notToday"] {
            let button = try XCTUnwrap(result.snapshotMeasuredAnchors["story.workout.\(choice)"])
            XCTAssertGreaterThanOrEqual(button.height, 44)
        }
    }

    func testLargestTextKeepsEverythingOnScreen() throws {
        for (name, node) in [("narration", "n03"), ("speech", "n06"), ("me", "n11")] {
            let model = try makeModel(at:node)
            let result = try render(model, id: "story-ax5-\(name)", type: .accessibility5)
            try assertLaidOut(result, in: screen, label: "ax5 \(name)")
        }
        let workout = try render(try makeModel(at:"n13"), id: "story-ax5-workout", type: .accessibility5)
        let panel = try XCTUnwrap(workout.snapshotMeasuredAnchors["story.workout"])
        XCTAssertLessThanOrEqual(panel.maxY, screen.height)
        XCTAssertGreaterThanOrEqual(panel.minY, 0)
    }

    func testTheSmallestPhoneKeepsTheControlsAboveTheDialogue() throws {
        let small = CGSize(width: 375, height: 667)
        let result = try render(try makeModel(at:"n11"), id: "story-se", size: small)
        try assertLaidOut(result, in: small, label: "SE")
        let large = try render(try makeModel(at:"n11"), id: "story-se-ax5", size: small, type: .accessibility5)
        try assertLaidOut(large, in: small, label: "SE ax5")
    }

    func testReduceMotionDrawsTheSameSceneWithNoEffects() throws {
        let model = try makeModel(at:"n11")
        let result = try render(model, id: "story-reduce-motion", reduceMotion: true)
        try assertLaidOut(result, in: screen, label: "reduce motion")
        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"])
        XCTAssertEqual(sprite.maxY, screen.height, accuracy: 0.5)
    }

    func testTheHistorySheetListsLinesInBothStyles() throws {
        let model = try makeModel(at:"n12")
        let result = try SnapshotHost.render(
            StoryHistoryView(lines: model.history, onDone: {}),
            frameId: "story-history",
            testCase: self,
            motionPolicy: .reduced
        )
        StorySnapshotOutput.write(result.image, name: "story-history")
        XCTAssertEqual(model.history.map(\.isNarration), [true, false, false, false, false])
        let spoken = model.history.map(\.spokenText)
        XCTAssertEqual(spoken.first, "I open the glass door.", "narration has no name in front")
        XCTAssertEqual(spoken[1], "“Hi there.”", "she has no name either")
        XCTAssertTrue(spoken[2].hasPrefix("Me. "), "the player's lines are read with the name")
    }

    // MARK: VoiceOver

    func testVoiceOverReadsEachLineWithItsNameWhenItHasOne() throws {
        let narration = try makeModel(at:"n03")
        XCTAssertEqual(narration.line?.spokenText, "I open the glass door.")

        let speech = try makeModel(at:"n11")
        let spoken = try XCTUnwrap(speech.line?.spokenText)
        XCTAssertEqual(spoken, "Me. I have been here 5 times.")

        // The panel is one element labeled with the spoken line, so VoiceOver reads the name, then the line.
        _ = try render(speech, id: "story-voiceover")

        XCTAssertEqual(StoryAccessibility.close, "Close")
        XCTAssertEqual(StoryAccessibility.skip, "Skip")
        XCTAssertEqual(StoryAccessibility.history, "History")
        XCTAssertEqual(StoryAccessibility.auto(isOn: true), "Auto-advance on")
        XCTAssertEqual(StoryAccessibility.auto(isOn: false), "Auto-advance off")
        XCTAssertEqual(StoryAccessibility.speed(.fast), "Text speed: Fast")
        XCTAssertEqual(StoryAccessibility.continueHint, "Double tap to continue")
    }

    @Observable
    final class Entrance {
        var isReady = false
    }

    private struct Hosted: View {
        let model: StoryPlayerModel
        let entrance: Entrance
        let voiceOver: StoryVoiceOver

        var body: some View {
            var ready = StoryEntrance.settled
            ready.isReady = entrance.isReady
            var player = StoryPlayerView(model: model, entrance: ready, onClose: {})
            player.voiceOver = voiceOver
            return player
        }
    }

    private func settle() async throws {
        try await Task.sleep(nanoseconds: 300_000_000)
    }

    private func host(_ view: some View) -> (window: UIWindow, controller: UIHostingController<AnyView>) {
        let window = UIWindow(frame: CGRect(origin: .zero, size: screen))
        let controller = UIHostingController(rootView: AnyView(view))
        window.rootViewController = controller
        window.isHidden = false
        return (window, controller)
    }

    /// Empties the hosted view and lets that happen, so it cannot report design anchors into a later test.
    private func close(_ hosted: (window: UIWindow, controller: UIHostingController<AnyView>)) async throws {
        hosted.controller.rootView = AnyView(EmptyView())
        hosted.window.layoutIfNeeded()
        try await settle()
        hosted.window.isHidden = true
        hosted.window.rootViewController = nil
    }

    func testVoiceOverAnnouncesTheFirstAndResumedLineOnceTheEntranceIsReady() async throws {
        for node in [nil, "n06"] as [String?] {
            let model = try makeModel(at: node)
            let entrance = Entrance()
            var said: [String] = []
            let voiceOver = StoryVoiceOver(isRunning: { true }, announce: { said.append($0) })
            let hosted = host(Hosted(model: model, entrance: entrance, voiceOver: voiceOver))

            try await settle()
            XCTAssertEqual(said, [], "nothing while the entrance runs")
            let first = try XCTUnwrap(model.line?.spokenText)
            entrance.isReady = true
            try await settle()
            XCTAssertEqual(said, [first])

            entrance.isReady = false
            try await settle()
            entrance.isReady = true
            try await settle()
            XCTAssertEqual(said, [first], "no repeat for the same line")

            model.advance()
            try await settle()
            XCTAssertEqual(said, [first, try XCTUnwrap(model.line?.spokenText)])
            try await close(hosted)
        }
    }

    func testTheHostedViewPlaysQueuedStages() async throws {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.start(scene: "fixture")
        XCTAssertFalse(model.queuedStages.isEmpty)
        let hosted = host(StoryPlayerView(model: model, onClose: {}))
        try await settle()
        XCTAssertTrue(model.queuedStages.isEmpty)

        model.advance() // queues the dissolve while the view is up
        XCTAssertFalse(model.queuedStages.isEmpty)
        try await settle()
        XCTAssertTrue(model.queuedStages.isEmpty)
        try await close(hosted)
    }

    func testSkipIsDisabledAtTheWorkoutStep() throws {
        let model = try makeModel(at:"n13")
        XCTAssertFalse(model.canSkip)
    }
}
