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
    /// The front and back cameras of an ordinary iPhone are mounted sideways, so an upright portrait picture is turned
    /// by 90 degrees. `CameraRotation` gives the angle for the other postures of a foldable.
    static let portraitRotationAngle: CGFloat = CameraRotation.ordinaryAngle

    var rotationAngle: CGFloat
    var isMirrored: Bool

    /// Buffers are upright and never mirrored, so left and right stay the person's own.
    static let capture = CameraConnectionSettings(rotationAngle: portraitRotationAngle, isMirrored: false)

    static func capture(rotationAngle: CGFloat) -> CameraConnectionSettings {
        CameraConnectionSettings(rotationAngle: rotationAngle, isMirrored: false)
    }

    /// Only the preview shows the selfie view.
    static func preview(isMirrored: Bool) -> CameraConnectionSettings {
        CameraConnectionSettings(rotationAngle: portraitRotationAngle, isMirrored: isMirrored)
    }

    static func preview(isMirrored: Bool, rotationAngle: CGFloat) -> CameraConnectionSettings {
        CameraConnectionSettings(rotationAngle: rotationAngle, isMirrored: isMirrored)
    }

    /// The angle a connection can take for `wanted`: that angle, else 90, else nil when it can turn to neither.
    /// Capture and preview both use this, so they land on the same angle.
    static func supportedAngle(wanted: CGFloat, on connection: some CameraConnectionConfigurable) -> CGFloat? {
        if connection.isVideoRotationAngleSupported(wanted) { return wanted }
        if connection.isVideoRotationAngleSupported(portraitRotationAngle) { return portraitRotationAngle }
        return nil
    }

    /// Returns false, leaving the rotation alone, when the connection can't turn to `rotationAngle`.
    @discardableResult
    func apply(to connection: some CameraConnectionConfigurable) -> Bool {
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
        guard connection.isVideoRotationAngleSupported(rotationAngle) else { return false }
        // Turning a data output reconfigures its pipeline, so only change it when it differs.
        if connection.videoRotationAngle != rotationAngle { connection.videoRotationAngle = rotationAngle }
        return true
    }
}
