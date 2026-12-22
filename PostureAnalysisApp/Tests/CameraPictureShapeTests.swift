import AVFoundation
import XCTest
@testable import PostureAnalysisApp

/// Which picture the workout camera captures and how the stage fills it. Literal numbers from `docs/foldable.md`.
final class CameraPictureShapeTests: XCTestCase {
    private func resolve(_ wanted: CameraPictureShape, position: AVCaptureDevice.Position = .front, allows: Bool = true,
                         foldable: Bool = true, shaped: Bool = true) -> CameraPictureShape {
        CameraCapturePlan.resolve(wanted: wanted, position: position, allowsShapes: allows, isFoldable: foldable,
                                  hasShapedCamera: shaped)
    }

    func testOnlyAFoldablesFrontCameraSwitches() {
        XCTAssertEqual(resolve(.tall), .tall)
        XCTAssertEqual(resolve(.wide), .wide)
        XCTAssertEqual(resolve(.tall, foldable: false), .standard, "an ordinary iPhone with a square-sensor camera")
        XCTAssertEqual(resolve(.wide, foldable: false), .standard)
        XCTAssertEqual(resolve(.tall, position: .back), .standard, "the back camera keeps today's picture")
        XCTAssertEqual(resolve(.tall, allows: false), .standard, "Realtime Posture")
        XCTAssertEqual(resolve(.tall, shaped: false), .standard)
        XCTAssertEqual(resolve(.standard), .standard)
    }

    func testOrdinaryAndFoldableAreToldApartByTheMountAngles() {
        let ordinary = CameraMountAngles(portrait: 90, portraitUpsideDown: 270, landscapeRight: 0, landscapeLeft: 180)
        let duoFront = CameraMountAngles(portrait: 270, portraitUpsideDown: 90, landscapeRight: 0, landscapeLeft: 180)
        XCTAssertFalse(CameraRotation.isFoldable(isInnerScreen: false, mount: ordinary))
        XCTAssertFalse(CameraRotation.isFoldable(isInnerScreen: false, mount: nil))
        XCTAssertFalse(CameraRotation.isFoldable(isInnerScreen: true, mount: nil), "before iOS 27")
        XCTAssertTrue(CameraRotation.isFoldable(isInnerScreen: true, mount: ordinary))
        XCTAssertTrue(CameraRotation.isFoldable(isInnerScreen: false, mount: duoFront), "closed")
    }

    func testSensorShapesAreNamedBeforeTheRotation() {
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .tall, angle: 270), .fourByThree)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .tall, angle: 90), .fourByThree)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .wide, angle: 270), .threeByFour)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .wide, angle: 90), .threeByFour)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .tall, angle: 0), .threeByFour)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .tall, angle: 180), .threeByFour)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .wide, angle: 0), .fourByThree)
        XCTAssertEqual(CameraCapturePlan.sensorAspect(for: .wide, angle: 180), .fourByThree)
        XCTAssertNil(CameraCapturePlan.sensorAspect(for: .standard, angle: 270))
    }

    func testOldSizedFramesAreDroppedUntilTheNewPictureArrives() {
        var wait = PictureSwitchWait(picture: .tall)
        XCTAssertEqual(wait.check(width: 1280, height: 960), .wait)
        XCTAssertEqual(wait.check(width: 1080, height: 1920), .wait)
        XCTAssertEqual(wait.check(width: 960, height: 1280), .arrived)
    }

    func testAPictureThatNeverArrivesIsGivenUpAfterTwoSeconds() {
        var shaped = PictureSwitchWait(picture: .wide)
        for _ in 1..<60 { XCTAssertEqual(shaped.check(width: 960, height: 1280), .wait) }
        XCTAssertEqual(shaped.check(width: 960, height: 1280), .giveUp)
        // The standard picture ends its wait too; it is never claimed without a frame.
        var standard = PictureSwitchWait(picture: .standard)
        for _ in 1..<60 { XCTAssertEqual(standard.check(width: 960, height: 1280), .wait) }
        XCTAssertEqual(standard.check(width: 960, height: 1280), .giveUp)
    }

    func testBufferSizesTellPicturesApart() {
        XCTAssertTrue(CameraPictureShape.tall.accepts(width: 1080, height: 1440))
        XCTAssertFalse(CameraPictureShape.tall.accepts(width: 1440, height: 1080))
        XCTAssertTrue(CameraPictureShape.wide.accepts(width: 1440, height: 1080))
        XCTAssertFalse(CameraPictureShape.wide.accepts(width: 1080, height: 1920))
        XCTAssertTrue(CameraPictureShape.standard.accepts(width: 1080, height: 1920))
        XCTAssertTrue(CameraPictureShape.standard.accepts(width: 1920, height: 1080), "laptop angle")
        XCTAssertFalse(CameraPictureShape.standard.accepts(width: 1440, height: 1080), "the old size after a switch")
        XCTAssertFalse(CameraPictureShape.standard.accepts(width: 0, height: 0))
    }

    func testAspectRatioOfEachPicture() {
        XCTAssertEqual(CameraCapturePlan.aspectRatio(of: .tall, angle: 270), 0.75, accuracy: 0.0001)
        XCTAssertEqual(CameraCapturePlan.aspectRatio(of: .wide, angle: 0), 4.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(CameraCapturePlan.aspectRatio(of: .standard, angle: 90), 0.5625, accuracy: 0.0001)
        XCTAssertEqual(CameraCapturePlan.aspectRatio(of: .standard, angle: 0), 16.0 / 9.0, accuracy: 0.0001)
    }

    // MARK: - Applied picture

    func testAShapeChangeIsATurnWithItsOwnRevision() {
        let state = CameraRotationState()
        let session = AVCaptureSession()
        let first = state.publishApplied(angle: 270, picture: .tall, for: session)
        let same = state.publishApplied(angle: 270, picture: .tall, for: session)
        let next = state.publishApplied(angle: 270, picture: .standard, for: session)
        XCTAssertEqual(same.revision, first.revision)
        XCTAssertGreaterThan(next.revision, first.revision, "the picture changed with the angle unchanged")
        XCTAssertEqual(state.applied(for: session)?.picture, .standard)
        XCTAssertEqual(state.acknowledged(for: session)?.picture, .tall, "the stage keeps the old picture until acknowledged")
    }

    func testAnOrdinaryFirstReportStaysQuiet() {
        let state = CameraRotationState()
        let session = AVCaptureSession()
        var posted = 0
        let observer = NotificationCenter.default.addObserver(forName: CameraRotationState.appliedDidChange, object: session,
                                                              queue: nil) { _ in posted += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        state.publishApplied(angle: 90, picture: .standard, for: session)
        XCTAssertEqual(posted, 0)
    }

    @MainActor func testAcknowledgingAPictureTellsTheStage() {
        let state = CameraRotationState()
        let session = AVCaptureSession()
        state.publishApplied(angle: 270, picture: .standard, for: session)
        let turned = state.publishApplied(angle: 270, picture: .wide, for: session)
        var posted = 0
        let observer = NotificationCenter.default.addObserver(forName: CameraRotationState.acknowledgedDidChange,
                                                              object: session, queue: nil) { _ in posted += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        state.acknowledge(turned, for: session)
        state.acknowledge(turned, for: session)
        XCTAssertEqual(state.acknowledged(for: session)?.picture, .wide)
        XCTAssertEqual(posted, 1, "once, and not again for the same turn")
    }

    // MARK: - Fill

    private func fill(_ picture: CameraPictureShape, _ aspect: CGFloat, stage: CGSize, window: WindowShape = .phone) -> CGSize {
        WorkoutStageFill.contentSize(picture: picture, aspect: aspect, stage: stage, window: window)
    }

    func testATallPictureCoversAWideStage() {
        // Book: right half of 951x669 is 475.5 wide and 669 tall; 3:4 covers it by width.
        let size = fill(.tall, 0.75, stage: CGSize(width: DuoPostures.book.size.width / 2, height: DuoPostures.book.size.height))
        XCTAssertEqual(size.width, 501.75, accuracy: 0.01)
        XCTAssertEqual(size.height, 669, accuracy: 0.01)
        let wideStage = fill(.tall, 0.75, stage: DuoPostures.book.size)
        XCTAssertEqual(wideStage.width, 951, accuracy: 0.01)
        XCTAssertEqual(wideStage.height, 1268, accuracy: 0.01)
    }

    func testAWidePictureCoversAnUpperHalf() {
        let size = fill(.wide, 4.0 / 3.0, stage: CGSize(width: DuoPostures.laptop.size.width, height: DuoPostures.laptop.size.height / 2))
        XCTAssertEqual(size.width, 669, accuracy: 0.01)
        XCTAssertEqual(size.height, 501.75, accuracy: 0.01)
    }

    func testStandardStaysFittedExceptInATallWindow() {
        let stage = DuoPostures.laptop.size
        XCTAssertEqual(fill(.standard, 16.0 / 9.0, stage: stage, window: .phone), stage)
        XCTAssertEqual(fill(.standard, 16.0 / 9.0, stage: stage, window: .wide(gutter: nil)), stage)
        XCTAssertEqual(fill(.standard, 16.0 / 9.0, stage: stage, window: DuoPostures.laptop.shape), stage)
        // 16:9 fits 669 wide by 376.3 tall, leaving 574.7; half of that is 287.3.
        let grown = fill(.standard, 16.0 / 9.0, stage: stage, window: .tall)
        XCTAssertEqual(grown.height, 663.65, accuracy: 0.05)
        XCTAssertEqual(grown.width, 1179.8, accuracy: 0.1)
        // 9:16 already fills the height of a tall window; nothing is missing.
        XCTAssertEqual(fill(.standard, 9.0 / 16.0, stage: stage, window: .tall), stage)
    }

    func testZeroStageIsLeftAlone() {
        XCTAssertEqual(fill(.tall, 0.75, stage: .zero), .zero)
    }
}
