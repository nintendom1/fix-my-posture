import AVFoundation

/// The front ultra-wide camera, whose square sensor can output a tall or wide picture. Everything here needs iOS 26 and
/// the newer SDK; without either, nothing is available and the standard camera is used.
enum ShapedCamera {
    /// Where the Duo's unbinned square format stops being useful: 1280x1280 is the smallest that gives a sharp 3:4.
    private static let squareSide: Int32 = 1280

    static func device(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        guard position == .front else { return nil }
        #if compiler(>=6.4)
        if #available(iOS 26.0, *) {
            return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .front)
        }
        #endif
        return nil
    }

    /// Picks the square format, corrects distortion and sets the shape. Call inside the session's configuration, with the
    /// device already an input. Returns false, leaving the camera as it was found, when any step is refused.
    static func prepare(_ device: AVCaptureDevice, aspect: CameraSensorAspect) -> Bool {
        #if compiler(>=6.4)
        if #available(iOS 26.0, *) {
            let wanted: AVCaptureDevice.AspectRatio = aspect == .threeByFour ? .ratio3x4 : .ratio4x3
            guard let format = squareFormat(of: device, supporting: wanted), (try? device.lockForConfiguration()) != nil else {
                return false
            }
            defer { device.unlockForConfiguration() }
            if device.activeFormat != format { device.activeFormat = format }
            if device.isGeometricDistortionCorrectionSupported { device.isGeometricDistortionCorrectionEnabled = true }
            if device.dynamicAspectRatio != wanted { device.setDynamicAspectRatio(wanted) { _, _ in } }
            return true
        }
        #endif
        return false
    }

    #if compiler(>=6.4)
    @available(iOS 26.0, *)
    private static func squareFormat(of device: AVCaptureDevice,
                                     supporting ratio: AVCaptureDevice.AspectRatio) -> AVCaptureDevice.Format? {
        device.formats.first { format in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return size.width == squareSide && size.height == squareSide && !format.isVideoBinned
                && format.supportedDynamicAspectRatios.contains(ratio)
                && format.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= Double(WorkoutCameraController.frameRate) }
        }
    }
    #endif
}
