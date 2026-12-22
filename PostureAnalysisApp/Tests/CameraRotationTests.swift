import XCTest
@testable import PostureAnalysisApp

/// Literal numbers for every posture of the Duo, from `docs/foldable.md`.
final class CameraRotationTests: XCTestCase {
    private let front = CameraMountAngles(portrait: 270, portraitUpsideDown: 90, landscapeRight: 0, landscapeLeft: 180)
    private let back = CameraMountAngles(portrait: 90, portraitUpsideDown: 270, landscapeRight: 0, landscapeLeft: 180)

    private func angle(_ interface: UIInterfaceOrientation, inner: Bool, _ mount: CameraMountAngles?) -> CGFloat {
        CameraRotation.angle(interface: interface, isInnerScreen: inner, mount: mount)
    }

    func testFrontCameraInEveryMeasuredPosture() {
        XCTAssertEqual(angle(.portrait, inner: false, front), 270, "closed")
        XCTAssertEqual(angle(.portrait, inner: true, front), 0, "laptop")
        XCTAssertEqual(angle(.landscapeLeft, inner: true, front), 270, "flat landscape or split")
    }

    func testFrontCameraInTheUnmeasuredInnerPostures() {
        XCTAssertEqual(angle(.landscapeRight, inner: true, front), 90, "interface 3 is device portraitUpsideDown")
        XCTAssertEqual(angle(.portraitUpsideDown, inner: true, front), 180, "interface 2 is device landscapeLeft")
    }

    func testFrontCameraOnTheOuterScreenFollowsTheInterface() {
        XCTAssertEqual(angle(.portraitUpsideDown, inner: false, front), 90)
        XCTAssertEqual(angle(.landscapeRight, inner: false, front), 0)
        XCTAssertEqual(angle(.landscapeLeft, inner: false, front), 180)
    }

    func testBackCameraInEveryPosture() {
        XCTAssertEqual(angle(.portrait, inner: false, back), 90, "closed")
        XCTAssertEqual(angle(.portrait, inner: true, back), 0, "laptop")
        XCTAssertEqual(angle(.landscapeLeft, inner: true, back), 90, "flat landscape or split")
        XCTAssertEqual(angle(.landscapeRight, inner: true, back), 270)
        XCTAssertEqual(angle(.portraitUpsideDown, inner: true, back), 180)
    }

    func testOrdinaryIPhonesKeep90() {
        XCTAssertEqual(angle(.portrait, inner: false, nil), 90, "before iOS 27")
        XCTAssertEqual(angle(.landscapeLeft, inner: true, nil), 90, "unreadable angles")
        // An ordinary iPhone on iOS 27 reports 90 in portrait, and never reports an inner screen.
        let ordinary = CameraMountAngles(portrait: 90, portraitUpsideDown: 270, landscapeRight: 0, landscapeLeft: 180)
        for interface in [UIInterfaceOrientation.portrait, .portraitUpsideDown, .landscapeLeft, .landscapeRight] {
            XCTAssertEqual(angle(interface, inner: false, ordinary), 90)
        }
    }

    func testCaptureAndPreviewShareTheStateAndReapplyingChangesNothing() {
        XCTAssertEqual(CameraRotationState.shared.angle(for: nil), 90)
        final class Connection: CameraConnectionConfigurable {
            var isVideoMirroringSupported = false
            var automaticallyAdjustsVideoMirroring = true
            var isVideoMirrored = false
            var videoRotationAngle: CGFloat = 90
            func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool { true }
        }
        let connection = Connection()
        XCTAssertEqual(PortraitCameraSession.applyCaptureRotation(to: connection, device: nil), false)
        XCTAssertEqual(connection.videoRotationAngle, 90)
    }

    private final class Connection: CameraConnectionConfigurable {
        var isVideoMirroringSupported = false
        var automaticallyAdjustsVideoMirroring = true
        var isVideoMirrored = false
        var videoRotationAngle: CGFloat
        var supported: Set<CGFloat>
        init(angle: CGFloat, supported: Set<CGFloat>) {
            videoRotationAngle = angle
            self.supported = supported
        }
        func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool { supported.contains(angle) }
    }

    func testARefusedAngleAfterASupportedOneFallsBackTo90ForCaptureAndPreview() {
        let connection = Connection(angle: 0, supported: [0, 90])
        XCTAssertEqual(CameraConnectionSettings.supportedAngle(wanted: 270, on: connection), 90)
        XCTAssertEqual(PortraitCameraSession.applyCaptureRotation(to: connection, wanted: 270), true)
        XCTAssertEqual(connection.videoRotationAngle, 90)
        // Asked again, the same answer is no change, so nothing pauses a second time.
        XCTAssertEqual(PortraitCameraSession.applyCaptureRotation(to: connection, wanted: 270), false)
    }

    func testAConnectionThatTakesNeitherTheWantedAngleNorNinetyStaysPut() {
        let connection = Connection(angle: 0, supported: [0])
        XCTAssertNil(CameraConnectionSettings.supportedAngle(wanted: 270, on: connection))
        XCTAssertNil(PortraitCameraSession.applyCaptureRotation(to: connection, wanted: 270))
        XCTAssertEqual(connection.videoRotationAngle, 0)
    }

    func testAnOrdinaryIPhonePublishesNoChange() {
        let session = NSObject()
        var posts = 0
        let observer = NotificationCenter.default.addObserver(
            forName: CameraRotationState.appliedDidChange, object: session, queue: nil) { _ in posts += 1 }
        defer {
            NotificationCenter.default.removeObserver(observer)
            CameraRotationState.shared.clearApplied(for: session)
        }
        let connection = Connection(angle: 90, supported: [0, 90, 180, 270])
        XCTAssertEqual(PortraitCameraSession.applyCaptureRotation(to: connection, wanted: 90), false)
        let first = CameraRotationState.shared.publishApplied(angle: 90, for: session)
        XCTAssertEqual(first.angle, 90)
        CameraRotationState.shared.publishApplied(angle: 90, for: session)
        XCTAssertEqual(posts, 0)
        XCTAssertEqual(CameraRotationState.shared.applied(for: session), first, "The same angle again is no turn.")
    }

    func testAChangedAngleIsPublishedWithANewRevisionAndClearedOnStop() {
        let session = NSObject()
        var posts = 0
        let observer = NotificationCenter.default.addObserver(
            forName: CameraRotationState.appliedDidChange, object: session, queue: nil) { _ in posts += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let first = CameraRotationState.shared.publishApplied(angle: 270, for: session)
        XCTAssertEqual(posts, 1, "A first angle other than 90 differs from what a preview shows with no capture.")
        XCTAssertGreaterThan(CameraRotationState.shared.publishApplied(angle: 0, for: session).revision, first.revision)
        XCTAssertEqual(posts, 2)
        CameraRotationState.shared.clearApplied(for: session)
        XCTAssertNil(CameraRotationState.shared.applied(for: session))
    }

    func testALayoutPassBetweenTheTurnAndItsAcknowledgementKeepsTheOldPreviewAngle() {
        let session = NSObject()
        defer { CameraRotationState.shared.clearApplied(for: session) }
        // Capture starts at 270; the preview may show that at once, before any overlay exists.
        CameraRotationState.shared.publishApplied(angle: 270, for: session)
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 270)
        // The capture queue turns to 0 and publishes. The pause is still queued on the main actor, so a layout pass
        // here must not turn the preview over the old skeleton.
        CameraRotationState.shared.publishApplied(angle: 0, for: session)
        XCTAssertEqual(CameraRotationState.shared.applied(for: session)?.angle, 0)
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 270)
        // The ordered main-queue callback acknowledges, and only then does the preview turn.
        let turned = CameraRotationState.shared.applied(for: session)!
        MainActor.assumeIsolated { CameraRotationState.shared.acknowledge(turned, for: session) }
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 0)
        // A second turn waits for its own acknowledgement.
        CameraRotationState.shared.publishApplied(angle: 90, for: session)
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 0)
    }

    func testFoldingTwiceQuicklyAcknowledgesOneTurnAtATime() {
        let state = CameraRotationState.shared
        let session = NSObject()
        defer { state.clearApplied(for: session) }
        state.publishApplied(angle: 270, for: session)
        let first = state.publishApplied(angle: 0, for: session)
        let second = state.publishApplied(angle: 180, for: session)
        // The first callback runs after capture's second turn, whose pause is still queued.
        MainActor.assumeIsolated { state.acknowledge(first, for: session) }
        XCTAssertEqual(state.previewAngle(for: session, device: nil), 0)
        MainActor.assumeIsolated { state.acknowledge(second, for: session) }
        XCTAssertEqual(state.previewAngle(for: session, device: nil), 180)
        // A callback left over from before a stop changes nothing.
        state.clearApplied(for: session)
        MainActor.assumeIsolated { state.acknowledge(second, for: session) }
        XCTAssertNil(state.acknowledged(for: session))
        // Nor does it after a restart at another angle.
        state.publishApplied(angle: 90, for: session)
        MainActor.assumeIsolated { state.acknowledge(second, for: session) }
        XCTAssertEqual(state.previewAngle(for: session, device: nil), 90)
    }

    func testAFirstReportLeftOverFromBeforeARestartIsIgnored() {
        let state = CameraRotationState.shared
        let session = NSObject()
        defer { state.clearApplied(for: session) }
        let old = state.publishApplied(angle: 270, for: session)
        state.clearApplied(for: session)
        state.publishApplied(angle: 90, for: session)
        MainActor.assumeIsolated { state.acknowledge(old, for: session) }
        XCTAssertEqual(state.previewAngle(for: session, device: nil), 90)
    }

    func testAStoppedSessionFallsBackToTheWantedAngleAndARestartCannotKeepAStaleOne() {
        let session = NSObject()
        defer { CameraRotationState.shared.clearApplied(for: session) }
        CameraRotationState.shared.publishApplied(angle: 270, for: session)
        CameraRotationState.shared.publishApplied(angle: 0, for: session)
        CameraRotationState.shared.clearApplied(for: session)
        XCTAssertNil(CameraRotationState.shared.acknowledged(for: session))
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 90, "No capture: the wanted angle.")
        // A restart at another angle shows that angle from its first report, not the one before the stop.
        CameraRotationState.shared.publishApplied(angle: 270, for: session)
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 270)
    }

    func testAnOrdinaryIPhoneStaysAt90FromTheFirstFrame() {
        let session = NSObject()
        defer { CameraRotationState.shared.clearApplied(for: session) }
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 90)
        CameraRotationState.shared.publishApplied(angle: 90, for: session)
        XCTAssertEqual(CameraRotationState.shared.previewAngle(for: session, device: nil), 90)
    }

    func testFramesBeforeATurnAreStaleAndStatusesAreNot() {
        let gate = RotationFrameGate()
        let queued = gate.currentRevision
        XCTAssertTrue(gate.shouldDeliver(revision: queued, isFrame: true))
        gate.rotationApplied(at: 100)
        XCTAssertFalse(gate.shouldDeliver(revision: queued, isFrame: true))
        XCTAssertTrue(gate.shouldDeliver(revision: queued, isFrame: false))
        XCTAssertTrue(gate.shouldDeliver(revision: gate.currentRevision, isFrame: true))
        XCTAssertFalse(gate.acceptsCapture(at: 99.9), "taken before the turn, handed over after it")
        XCTAssertTrue(gate.acceptsCapture(at: 100))
    }
}
