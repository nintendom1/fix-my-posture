import SwiftUI
import XCTest
@testable import PostureAnalysisApp

@MainActor
final class ContinueStoryOverlayTests: XCTestCase {
    private let screen = DesignWindow.fixedSize

    func testThePlaceholderSceneIsOneBracketedLine() {
        XCTAssertEqual(ContinueStoryFrameView.placeholderLine, "[A moment of recognition.]")
        XCTAssertTrue(ContinueStoryFrameView.placeholderLine.hasPrefix("["))
        XCTAssertTrue(ContinueStoryFrameView.placeholderLine.hasSuffix("]"))
        XCTAssertEqual(HomeAccessibility.closeStory, "Close")
    }

    func testReadySceneKeepsTheSpriteOnTheBottomEdgeAndTheDialogueOnScreen() throws {
        let frame = StoryTransitionTimeline.frame(at: StoryTransitionTimeline.readyAt)
        let result = try render(frame, id: "continue-story-ready")

        let sprite = try XCTUnwrap(result.snapshotMeasuredAnchors["story.sprite"])
        let dialogue = try XCTUnwrap(result.snapshotMeasuredAnchors["story.dialogue"])
        let close = try XCTUnwrap(result.snapshotMeasuredAnchors["story.close"])

        // The art stops at the waist: its bottom edge is on the screen bottom, never above it.
        XCTAssertEqual(sprite.maxY, screen.height, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(sprite.minY, 0)
        XCTAssertGreaterThanOrEqual(dialogue.minX, 0)
        XCTAssertLessThanOrEqual(dialogue.maxX, screen.width)
        XCTAssertLessThanOrEqual(dialogue.maxY, screen.height)
        XCTAssertGreaterThanOrEqual(close.height, 44)
        XCTAssertGreaterThanOrEqual(close.width, 44)
        XCTAssertTrue(dialogue.contains(close))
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
        let result = try SnapshotHost.render(
            ZStack {
                RePhaseColors.porcelain.ignoresSafeArea()
                ContinueStoryFrameView(frame: frame).ignoresSafeArea()
            },
            frameId: id,
            testCase: self,
            motionPolicy: .full
        )
        HomeSnapshotOutput.write(result.image, name: id)
        return result
    }
}
