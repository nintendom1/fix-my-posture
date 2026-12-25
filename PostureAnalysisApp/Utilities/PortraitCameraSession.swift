import AVFoundation

/// Shared portrait capture configuration for live pose features.
/// Buffers are rotated upright and explicitly unmirrored; only previews mirror the selfie view.
enum PortraitCameraSession {
    /// Call on the capture queue with the session stopped. Returns a user-facing failure message, or nil on success.
    /// With `allowsShapes`, a foldable's front camera may give a tall or wide picture; any failure there falls back to the
    /// standard camera, so the set never waits on it.
    static func configure(
        session: AVCaptureSession,
        output: AVCaptureVideoDataOutput,
        position: AVCaptureDevice.Position,
        delegate: AVCaptureVideoDataOutputSampleBufferDelegate,
        queue: DispatchQueue,
        allowsShapes: Bool = false
    ) -> String? {
        let planned = plannedPicture(position: position, allowsShapes: allowsShapes)
        if planned != .standard,
           configure(session: session, output: output, position: position, delegate: delegate, queue: queue,
                     picture: planned, publishes: true) == nil {
            return nil
        }
        return configure(session: session, output: output, position: position, delegate: delegate, queue: queue,
                         picture: .standard, publishes: true)
    }

    /// The picture the window wants and this phone can give. Standard on every ordinary iPhone.
    static func plannedPicture(position: AVCaptureDevice.Position, allowsShapes: Bool) -> CameraPictureShape {
        let standard = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
        return CameraCapturePlan.resolve(
            wanted: CameraRotationState.shared.context.picture, position: position, allowsShapes: allowsShapes,
            isFoldable: CameraRotationState.shared.isFoldable(device: standard),
            hasShapedCamera: ShapedCamera.device(position: position) != nil)
    }

    /// One attempt at a picture. A shaped attempt that fails in any step leaves the session for the standard attempt.
    private static func configure(
        session: AVCaptureSession,
        output: AVCaptureVideoDataOutput,
        position: AVCaptureDevice.Position,
        delegate: AVCaptureVideoDataOutputSampleBufferDelegate,
        queue: DispatchQueue,
        picture: CameraPictureShape,
        publishes: Bool
    ) -> String? {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }
        session.outputs.forEach { session.removeOutput($0) }
        // The camera noted for the old inputs goes with them, and a failed attempt leaves none behind.
        CameraRotationState.shared.forgetDevice(for: session)
        var configured = false
        defer { if !configured { CameraRotationState.shared.forgetDevice(for: session) } }

        let shaped = picture == .standard ? nil : ShapedCamera.device(position: position)
        session.sessionPreset = shaped == nil ? .high : .inputPriority
        guard let device = shaped ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            return "Camera hardware is unavailable. Try again on an iPhone with a camera."
        }
        session.addInput(input)
        CameraRotationState.shared.noteDevice(device, for: session)
        // The sensor's name for the shape depends on the angle, so the angle is settled first.
        let wantedAngle = CameraRotationState.shared.angle(for: device)
        if shaped != nil {
            guard let aspect = CameraCapturePlan.sensorAspect(for: picture, angle: wantedAngle),
                  ShapedCamera.prepare(device, aspect: aspect) else { return "Shaped capture is unavailable." }
        }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(delegate, queue: queue)
        guard session.canAddOutput(output) else {
            return "Unable to read camera frames. Close this screen and try again."
        }
        session.addOutput(output)
        guard let connection = output.connection(with: .video),
              applyCaptureRotation(to: connection, wanted: wantedAngle) != nil else {
            return "This camera does not support portrait tracking."
        }
        // A refused angle changes the sensor's shape name, so the picture would no longer be the one asked for.
        if shaped != nil, connection.videoRotationAngle != wantedAngle { return "Shaped capture is unavailable." }
        if publishes {
            CameraRotationState.shared.publishApplied(angle: connection.videoRotationAngle, picture: picture, for: session)
        }
        configured = true
        return nil
    }

    /// What `refreshCapture` did.
    struct CaptureRefresh: Equatable {
        /// The camera, picture or angle changed, so frames from before are stale.
        var changed = false
        /// A shaped picture was wanted and could not be given: stop asking for it.
        var shapeFailed = false
        var picture = CameraPictureShape.standard
        /// Even the standard camera could not be set up, so there is no capture left: report it, never `.running`.
        var failure: String?
    }

    /// What `configureWithoutPublishing` did.
    struct ConfigureResult: Equatable {
        var failure: String?
        var picture = CameraPictureShape.standard
    }

    /// Like `configure`, but publishes nothing: the caller announces the picture once its first buffer arrives.
    static func configureWithoutPublishing(
        session: AVCaptureSession,
        output: AVCaptureVideoDataOutput,
        position: AVCaptureDevice.Position,
        delegate: AVCaptureVideoDataOutputSampleBufferDelegate,
        queue: DispatchQueue,
        allowsShapes: Bool
    ) -> ConfigureResult {
        let planned = plannedPicture(position: position, allowsShapes: allowsShapes)
        if planned != .standard,
           configure(session: session, output: output, position: position, delegate: delegate, queue: queue,
                     picture: planned, publishes: false) == nil {
            return ConfigureResult(picture: planned)
        }
        let failure = configure(session: session, output: output, position: position, delegate: delegate, queue: queue,
                                picture: .standard, publishes: false)
        return ConfigureResult(failure: failure)
    }

    /// Brings a running session to the wanted camera, picture and angle. Capture queue only. The preview is told
    /// afterwards through `publishAppliedRotation`, once the status events are queued.
    /// - Parameter current: the picture last asked for. The camera can't be asked: it changes shape a moment later, and
    ///   until then it reports the old one.
    static func refreshCapture(session: AVCaptureSession, output: AVCaptureVideoDataOutput, current: CameraPictureShape,
                               allowsShapes: Bool) -> CaptureRefresh {
        guard let connection = output.connection(with: .video),
              let device = session.inputs.compactMap({ ($0 as? AVCaptureDeviceInput)?.device }).first else {
            return CaptureRefresh()
        }
        let planned = plannedPicture(position: device.position, allowsShapes: allowsShapes)
        // No shape before or after: today's path, which an ordinary iPhone always takes.
        guard planned != .standard || current != .standard else {
            return CaptureRefresh(changed: refreshCaptureRotation(session: session, output: output))
        }
        let shapedDevice = ShapedCamera.device(position: device.position)
        let targetDevice = planned == .standard ? nil : shapedDevice
        let targetAngle = CameraRotationState.shared.angle(for: targetDevice ?? device)
        let unchanged = planned == current && connection.videoRotationAngle == targetAngle
        guard !unchanged, let delegate = output.sampleBufferDelegate, let queue = output.sampleBufferCallbackQueue else {
            return CaptureRefresh(picture: current)
        }
        let failure = configure(session: session, output: output, position: device.position, delegate: delegate,
                                queue: queue, picture: planned, publishes: false)
        if failure == nil { return CaptureRefresh(changed: true, picture: planned) }
        // A refused switch falls back to the standard camera, so the set is never left without a picture.
        let fallback = configure(session: session, output: output, position: device.position, delegate: delegate,
                                 queue: queue, picture: .standard, publishes: false)
        // Both attempts removed the old inputs, so a failed fallback leaves nothing to capture from.
        return CaptureRefresh(changed: true, shapeFailed: planned != .standard, picture: fallback == nil ? .standard : current,
                              failure: fallback)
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

    /// Tells the preview which angle and picture the buffers now have. Call on the capture queue.
    static func publishAppliedRotation(session: AVCaptureSession, output: AVCaptureVideoDataOutput,
                                       picture: CameraPictureShape = .standard) {
        guard let connection = output.connection(with: .video) else { return }
        CameraRotationState.shared.publishApplied(angle: connection.videoRotationAngle, picture: picture, for: session)
    }
}
