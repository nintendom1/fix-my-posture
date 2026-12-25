import XCTest
@testable import PostureAnalysisApp

/// What an upright iPhone does today: rotation, mirroring and the lean that the tilt warning reads.
final class CameraOrientationTests: XCTestCase {
    func testPortraitTurnsCaptureAndPreviewByTheSameAngle() {
        XCTAssertEqual(CameraConnectionSettings.capture, CameraConnectionSettings(rotationAngle: 90, isMirrored: false))
        XCTAssertEqual(CameraConnectionSettings.preview(isMirrored: true),
                       CameraConnectionSettings(rotationAngle: 90, isMirrored: true))
        XCTAssertEqual(CameraConnectionSettings.preview(isMirrored: false),
                       CameraConnectionSettings(rotationAngle: 90, isMirrored: false))
    }

    private final class FakeConnection: CameraConnectionConfigurable {
        var isVideoMirroringSupported = true
        var automaticallyAdjustsVideoMirroring = true
        var isVideoMirrored = false
        var videoRotationAngle: CGFloat = 0
        var supportedAngles: Set<CGFloat> = [0, 90, 180, 270]
        func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool { supportedAngles.contains(angle) }
    }

    func testApplyRotatesAndTurnsAutomaticMirroringOff() {
        let connection = FakeConnection()
        XCTAssertTrue(CameraConnectionSettings.capture.apply(to: connection))
        XCTAssertEqual(connection.videoRotationAngle, 90)
        XCTAssertFalse(connection.isVideoMirrored)
        XCTAssertFalse(connection.automaticallyAdjustsVideoMirroring)
    }

    func testApplyMirrorsExplicitlyForThePreview() {
        let connection = FakeConnection()
        XCTAssertTrue(CameraConnectionSettings.preview(isMirrored: true).apply(to: connection))
        XCTAssertTrue(connection.isVideoMirrored)
        XCTAssertFalse(connection.automaticallyAdjustsVideoMirroring)
        XCTAssertEqual(connection.videoRotationAngle, 90)
    }

    /// A connection can arrive mirrored, as after switching from the front to the back camera.
    func testApplyClearsMirroringThatWasOn() {
        for settings in [CameraConnectionSettings.capture, .preview(isMirrored: false)] {
            let connection = FakeConnection()
            connection.isVideoMirrored = true
            XCTAssertTrue(settings.apply(to: connection))
            XCTAssertFalse(connection.isVideoMirrored)
            XCTAssertFalse(connection.automaticallyAdjustsVideoMirroring)
            XCTAssertEqual(connection.videoRotationAngle, 90)
        }
    }

    func testApplyLeavesMirroringAloneWhenUnsupported() {
        let connection = FakeConnection()
        connection.isVideoMirroringSupported = false
        XCTAssertTrue(CameraConnectionSettings.preview(isMirrored: true).apply(to: connection))
        XCTAssertFalse(connection.isVideoMirrored)
        XCTAssertTrue(connection.automaticallyAdjustsVideoMirroring)
        XCTAssertEqual(connection.videoRotationAngle, 90)
    }

    func testApplyReportsFailureAndKeepsTheRotationWhenTheAngleIsUnsupported() {
        let connection = FakeConnection()
        connection.supportedAngles = [0]
        XCTAssertFalse(CameraConnectionSettings.capture.apply(to: connection))
        XCTAssertEqual(connection.videoRotationAngle, 0)
    }

    func testPitchFromGravity() {
        func pitch(leaningBack degrees: Double) -> Double {
            let radians = degrees * .pi / 180
            return PhoneTilt(gravityY: -cos(radians), gravityZ: -sin(radians)).pitchDegrees
        }
        XCTAssertEqual(PhoneTilt(gravityY: -1, gravityZ: 0).pitchDegrees, 0, accuracy: 1e-9, "upright")
        XCTAssertEqual(pitch(leaningBack: 20), 20, accuracy: 1e-9)
        XCTAssertEqual(pitch(leaningBack: -20), -20, accuracy: 1e-9, "leaning forward")
        XCTAssertEqual(PhoneTilt(gravityY: 0, gravityZ: -1).pitchDegrees, 90, accuracy: 1e-9, "flat, face up")
        XCTAssertEqual(PhoneTilt(gravityY: 0, gravityZ: 1).pitchDegrees, -90, accuracy: 1e-9, "flat, face down")
    }

    /// Literal numbers, because the ghost tests use the same converter for their expected values.
    func testAPortraitPictureOnTheIPhone15ProIsFittedAndCentred() {
        let image = CGSize(width: 1080, height: 1920)
        let screen = CGSize(width: 393, height: 852)
        let rect = CoordinateConverter.aspectFitRect(for: image, in: screen)
        XCTAssertEqual(rect.minX, 0, accuracy: 0.001)
        XCTAssertEqual(rect.minY, 76.6667, accuracy: 0.001)
        XCTAssertEqual(rect.width, 393, accuracy: 0.001)
        XCTAssertEqual(rect.height, 698.6667, accuracy: 0.001)
        let point = CoordinateConverter.normalizedToContainer(normalized: CGPoint(x: 0.25, y: 0.75),
                                                              imageSize: image, containerSize: screen)
        XCTAssertEqual(point.x, 98.25, accuracy: 0.001)
        XCTAssertEqual(point.y, 251.3333, accuracy: 0.001, "y runs up from the bottom in Vision's coordinates")
    }

    func testStoryNumbersOnOrdinaryIPhones() {
        // (screen, safe top, safe bottom) -> dialogue height, floor top, sprite height
        let cases: [(CGSize, CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (CGSize(width: 393, height: 852), 59, 34, 170, 628, 555.263),
            (CGSize(width: 375, height: 667), 20, 0, 170, 465, 440.22),
            (CGSize(width: 430, height: 932), 59, 34, 170, 708, 615.12)
        ]
        for (size, top, bottom, dialogue, floor, sprite) in cases {
            let height = StoryStagingMath.dialogueHeight(scaled: 170, screenHeight: size.height)
            XCTAssertEqual(height, dialogue, accuracy: 0.01, "\(size)")
            let floorTop = StoryStagingMath.floorTop(screenHeight: size.height, safeBottom: bottom, dialogueHeight: height)
            XCTAssertEqual(floorTop, floor, accuracy: 0.01, "\(size)")
            let frame = StoryStagingMath.spriteFrame(in: size, safeTop: top, floorTop: floorTop, aspect: 0.5)
            XCTAssertEqual(frame.height, sprite, accuracy: 0.01, "\(size)")
        }
    }
}
