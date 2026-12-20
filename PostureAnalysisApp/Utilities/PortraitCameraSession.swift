import AVFoundation

/// Shared portrait capture configuration for live pose features.
/// Buffers are rotated upright and explicitly unmirrored; only previews mirror the selfie view.
enum PortraitCameraSession {
    /// Call on the capture queue with the session stopped. Returns a user-facing failure message, or nil on success.
    static func configure(
        session: AVCaptureSession,
        output: AVCaptureVideoDataOutput,
        position: AVCaptureDevice.Position,
        delegate: AVCaptureVideoDataOutputSampleBufferDelegate,
        queue: DispatchQueue
    ) -> String? {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }

        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            return "Camera hardware is unavailable. Try again on an iPhone with a camera."
        }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(delegate, queue: queue)
        guard session.canAddOutput(output) else {
            return "Unable to read camera frames. Close this screen and try again."
        }
        session.addOutput(output)
        guard let connection = output.connection(with: .video),
              applyCaptureRotation(to: connection, device: device) != nil else {
            return "This camera does not support portrait tracking."
        }
        CameraRotationState.shared.publishApplied(angle: connection.videoRotationAngle, for: session)
        return nil
    }

    /// Turns the captured buffers upright for the way the window is held. Call on the capture queue. Returns whether
    /// the angle changed, or nil when the connection can't turn at all. An angle the camera can't do falls back to 90.
    @discardableResult
    static func applyCaptureRotation(to connection: some CameraConnectionConfigurable, device: AVCaptureDevice?) -> Bool? {
        applyCaptureRotation(to: connection, wanted: CameraRotationState.shared.angle(for: device))
    }

    @discardableResult
    static func applyCaptureRotation(to connection: some CameraConnectionConfigurable, wanted: CGFloat) -> Bool? {
        let before = connection.videoRotationAngle
        guard let angle = CameraConnectionSettings.supportedAngle(wanted: wanted, on: connection) else {
            // Still sets the mirroring, and reports that the connection can't turn.
            CameraConnectionSettings.capture.apply(to: connection)
            return nil
        }
        CameraConnectionSettings.capture(rotationAngle: angle).apply(to: connection)
        return connection.videoRotationAngle != before
    }

    /// Re-reads the window's rotation for a running session. Returns true when buffers now turn by a different angle.
    /// Call on the capture queue, then report the change and call `publishAppliedRotation`.
    static func refreshCaptureRotation(session: AVCaptureSession, output: AVCaptureVideoDataOutput) -> Bool {
        guard let connection = output.connection(with: .video) else { return false }
        let device = session.inputs.compactMap { ($0 as? AVCaptureDeviceInput)?.device }.first
        let wanted = CameraRotationState.shared.angle(for: device)
        // Compare what the connection would take, not what was asked: a refused angle falls back to 90 first.
        guard let target = CameraConnectionSettings.supportedAngle(wanted: wanted, on: connection),
              connection.videoRotationAngle != target else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        return applyCaptureRotation(to: connection, wanted: wanted) == true
    }

    /// Tells the preview which angle the buffers now have. Call on the capture queue.
    static func publishAppliedRotation(session: AVCaptureSession, output: AVCaptureVideoDataOutput) {
        guard let connection = output.connection(with: .video) else { return }
        CameraRotationState.shared.publishApplied(angle: connection.videoRotationAngle, for: session)
    }
}
