import AVFoundation
import CoreGraphics

/// The camera's own name for a picture's shape, before the connection's rotation turns it upright.
enum CameraSensorAspect: Equatable {
    case threeByFour
    case fourByThree
}

/// Which picture the capture asks the camera for. Pure, so every case is tested with literal numbers.
enum CameraCapturePlan {
    /// The picture to capture. Only a foldable's front camera ever leaves the standard picture: an ordinary iPhone with a
    /// square-sensor ultra-wide must never switch camera.
    static func resolve(wanted: CameraPictureShape, position: AVCaptureDevice.Position, allowsShapes: Bool,
                        isFoldable: Bool, hasShapedCamera: Bool) -> CameraPictureShape {
        guard allowsShapes, position == .front, isFoldable, hasShapedCamera else { return .standard }
        return wanted
    }

    /// Shapes are named in the sensor's frame. A quarter turn (90 or 270) swaps tall and wide; 0 and 180 keep the name.
    static func sensorAspect(for picture: CameraPictureShape, angle: CGFloat) -> CameraSensorAspect? {
        let quarterTurn = isQuarterTurn(angle)
        switch picture {
        case .standard: return nil
        case .tall: return quarterTurn ? .fourByThree : .threeByFour
        case .wide: return quarterTurn ? .threeByFour : .fourByThree
        }
    }

    /// Width over height of the upright picture, for sizing the stage's contents. The standard picture is the 16:9
    /// sensor turned: portrait at a quarter turn, landscape at 0 or 180.
    static func aspectRatio(of picture: CameraPictureShape, angle: CGFloat) -> CGFloat {
        switch picture {
        case .tall: return 3.0 / 4.0
        case .wide: return 4.0 / 3.0
        case .standard: return isQuarterTurn(angle) ? 9.0 / 16.0 : 16.0 / 9.0
        }
    }

    private static func isQuarterTurn(_ angle: CGFloat) -> Bool {
        Int(angle.rounded()) % 180 == 90
    }
}

extension CameraPictureShape {
    /// Whether a buffer of this size is this picture. The first frames after a switch can still be the old size, and
    /// they are dropped until one matches. The standard picture is whatever is neither 3:4 nor 4:3.
    func accepts(width: Int, height: Int) -> Bool {
        guard width > 0, height > 0 else { return false }
        let ratio = Double(width) / Double(height)
        let isTall = abs(ratio - 0.75) < 0.02
        let isWide = abs(ratio - 4.0 / 3.0) < 0.02
        switch self {
        case .tall: return isTall
        case .wide: return isWide
        case .standard: return !isTall && !isWide
        }
    }
}

/// Waits for the first frame in a newly asked-for picture, but not for ever.
struct PictureSwitchWait {
    enum Outcome: Equatable {
        case wait, arrived, giveUp
    }

    /// Two seconds at the camera's 30 frames a second.
    static let frameLimit = 60

    let picture: CameraPictureShape
    private var dropped = 0

    init(picture: CameraPictureShape) {
        self.picture = picture
    }

    mutating func check(width: Int, height: Int) -> Outcome {
        if picture.accepts(width: width, height: height) { return .arrived }
        dropped += 1
        // Only a shaped picture has something to fall back to; the standard one is taken in whatever size it comes.
        guard dropped >= Self.frameLimit else { return .wait }
        return picture == .standard ? .arrived : .giveUp
    }
}
