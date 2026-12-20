import AVFoundation

/// The part of an `AVCaptureConnection` that the settings drive, so tests can stand in for it.
protocol CameraConnectionConfigurable: AnyObject {
    var isVideoMirroringSupported: Bool { get }
    var automaticallyAdjustsVideoMirroring: Bool { get set }
    var isVideoMirrored: Bool { get set }
    var videoRotationAngle: CGFloat { get set }
    func isVideoRotationAngleSupported(_ angle: CGFloat) -> Bool
}

extension AVCaptureConnection: CameraConnectionConfigurable {}

/// How a camera connection turns and flips its picture. Capture and preview use the same rotation, so the overlays
/// drawn from captured buffers line up with the preview.
struct CameraConnectionSettings: Equatable {
    /// The front and back cameras are mounted sideways, so an upright portrait picture is turned by 90 degrees.
    static let portraitRotationAngle: CGFloat = 90

    var rotationAngle: CGFloat
    var isMirrored: Bool

    /// Buffers are upright and never mirrored, so left and right stay the person's own.
    static let capture = CameraConnectionSettings(rotationAngle: portraitRotationAngle, isMirrored: false)

    /// Only the preview shows the selfie view.
    static func preview(isMirrored: Bool) -> CameraConnectionSettings {
        CameraConnectionSettings(rotationAngle: portraitRotationAngle, isMirrored: isMirrored)
    }

    /// Returns false, leaving the rotation alone, when the connection can't turn to `rotationAngle`.
    @discardableResult
    func apply(to connection: some CameraConnectionConfigurable) -> Bool {
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
        guard connection.isVideoRotationAngleSupported(rotationAngle) else { return false }
        connection.videoRotationAngle = rotationAngle
        return true
    }
}
