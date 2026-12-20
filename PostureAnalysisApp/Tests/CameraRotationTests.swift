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
        XCTAssertEqual(CameraRotationState.shared.publishApplied(angle: 90, for: session),
                       AppliedCameraRotation(angle: 90, revision: 0))
        CameraRotationState.shared.publishApplied(angle: 90, for: session)
        XCTAssertEqual(posts, 0)
        XCTAssertEqual(CameraRotationState.shared.applied(for: session)?.revision, 0)
    }

    func testAChangedAngleIsPublishedWithANewRevisionAndClearedOnStop() {
        let session = NSObject()
        var posts = 0
        let observer = NotificationCenter.default.addObserver(
            forName: CameraRotationState.appliedDidChange, object: session, queue: nil) { _ in posts += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        CameraRotationState.shared.publishApplied(angle: 270, for: session)
        XCTAssertEqual(posts, 1, "A first angle other than 90 differs from what a preview shows with no capture.")
        XCTAssertEqual(CameraRotationState.shared.publishApplied(angle: 0, for: session).revision, 1)
        XCTAssertEqual(posts, 2)
        CameraRotationState.shared.clearApplied(for: session)
        XCTAssertNil(CameraRotationState.shared.applied(for: session))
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
