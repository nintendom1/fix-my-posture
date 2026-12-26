import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class ContinueStoryOverlayTests: XCTestCase {
    private let screen = DesignWindow.fixedSize

    func testTheCloseControlKeepsItsAccessibilityLabel() {
        XCTAssertEqual(HomeAccessibility.closeStory, "Close")
    }

    func testReadySceneHidesTheCutEdgeBehindTheFloorAndKeepsTheDialogueOnScreen() throws {
        let frame = StoryTransitionTimeline.frame(at: StoryTransitionTimeline.readyAt)
        let result = try render(frame, id: "continue-story-ready")

        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"])
        let dialogue = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"])
        let close = try XCTUnwrap(result.snapshotMeasuredAnchors["story.close"])

        // The art stops at the waist: its bottom edge is inside the floor under the text box.
        let floor = try XCTUnwrap(result.snapshotMeasuredAnchors["story.floor"])
        XCTAssertGreaterThanOrEqual(sprite.maxY, floor.minY + 22)
        XCTAssertGreaterThanOrEqual(floor.maxY, screen.height - 0.5)
        XCTAssertGreaterThanOrEqual(sprite.minY, 0)
        XCTAssertGreaterThanOrEqual(dialogue.minX, 0)
        XCTAssertLessThanOrEqual(dialogue.maxX, screen.width)
        XCTAssertLessThanOrEqual(dialogue.maxY, screen.height)
        XCTAssertGreaterThanOrEqual(close.height, 44)
        XCTAssertGreaterThanOrEqual(close.width, 44)
        XCTAssertLessThan(close.maxY, dialogue.minY, "Close sits above the dialogue, not inside it")
    }

    func testTheTransitionDrawsAtOneAndOneAndAHalfSeconds() throws {
        for (time, id) in [(1.0, "continue-story-t1.0"), (1.5, "continue-story-t1.5")] {
            let frame = StoryTransitionTimeline.frame(at: time)
            let result = try render(frame, id: id)
            XCTAssertNotNil(result.snapshotMeasuredAnchors["story.sprite"], id)
        }
        // At 1.0 s Home has gone, the veil is clearing and the gym is coming into focus.
        let frame = StoryTransitionTimeline.frame(at: 1.0)
        XCTAssertEqual(frame.homeOpacity, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(frame.veilOpacity, 0)
        XCTAssertGreaterThan(frame.gymBlur, 0)
    }

    func testReduceMotionDrawsTheSameSceneWithoutEffects() throws {
        let frame = StoryTransitionTimeline.frame(at: 0.2, reduced: true)
        XCTAssertEqual(frame.veilOpacity, 0)
        XCTAssertEqual(frame.flareOpacity, 0)
        XCTAssertEqual(frame.gymBlur, 0)
        XCTAssertEqual(frame.gymScale, 1)
        _ = try render(frame, id: "continue-story-reduced")
    }

    func testThePlayerRidesTheTransitionAndTheSceneBackdropWaitsForReady() {
        let early = StoryEntrance(frame: StoryTransitionTimeline.frame(at: 0.5))
        XCTAssertFalse(early.isReady)
        XCTAssertEqual(early.backdropOpacity, 0, "the transition's own gym shows until it is ready")

        let ready = StoryEntrance(frame: StoryTransitionTimeline.frame(at: StoryTransitionTimeline.readyAt))
        XCTAssertTrue(ready.isReady)
        XCTAssertEqual(ready.backdropOpacity, 1)
        XCTAssertEqual(ready.dialogueOpacity, 1, accuracy: 0.0001)
        XCTAssertEqual(ready.companionOpacity, 1, accuracy: 0.0001)
    }

    func testASceneThatOpensWithoutTheGymFadesInThePlainGroundInstead() throws {
        let frame = StoryTransitionTimeline.frame(at: StoryTransitionTimeline.readyAt)
        let images = try [false, true].map { opensWithoutGym in
            try SnapshotHost.render(
                ContinueStoryFrameView(frame: frame, opensWithoutGym: opensWithoutGym) { _ in Color.clear }
                    .ignoresSafeArea(),
                frameId: "continue-story-ground-\(opensWithoutGym)",
                testCase: self,
                motionPolicy: .full,
                imageScale: 1
            ).image
        }
        XCTAssertNotEqual(images[0].pngData(), images[1].pngData())
        StorySnapshotOutput.write(images[1], name: "continue-story-plain-ground")
    }

    func testClosingTheOverlayThroughTheRouterReturnsHome() {
        let router = AppRouter()
        router.openStory()
        XCTAssertTrue(router.isStoryOpen)

        router.closeStory()

        XCTAssertFalse(router.isStoryOpen)
        XCTAssertEqual(router.selectedTab, .train)
        XCTAssertNil(router.presentedFullScreenRoute)
    }

    private func render(_ frame: StoryTransitionTimeline.Frame, id: String) throws -> SnapshotResult {
        let model = try StoryTestFixtures.model(seed: 3)
        model.revealsInstantly = true
        model.resume(scene: "fixture", node: "n06", picks: [:], result: nil)
        model.revealAll()
        let result = try SnapshotHost.render(
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                ContinueStoryFrameView(frame: frame) { entrance in
                    StoryPlayerView(model: model, entrance: entrance,
                                    safeInsets: EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0), onClose: {})
                }
                .ignoresSafeArea()
            },
            frameId: id,
            testCase: self,
            motionPolicy: .full
        )
        StorySnapshotOutput.write(result.drawn, name: id)
        return result
    }
}
