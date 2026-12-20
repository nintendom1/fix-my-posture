import AVFoundation
import CoreVideo
import Foundation

/// Front-camera pose capture for the workout coach.
/// Configuration and synchronous inference run on one serial queue at 10 Hz. Frames reach the main actor
/// through a short queue shared with status events: at most one hop is in flight, a hop delivers everything
/// waiting in capture order, and no camera buffers are retained. A main-thread stall delays analysis instead of
/// dropping frames, so a rep in progress survives it. Each frame carries its `deliveryDelay`: how long it waited,
/// on the uptime clock, from entering the queue until it was handed over.
final class WorkoutCameraController: NSObject, PoseFrameSource, CameraPreviewProviding, AVCaptureVideoDataOutputSampleBufferDelegate {
    static let frameRate = 10

    let session = AVCaptureSession()
    @MainActor var previewSession: AVCaptureSession? { session }
    private let queue = DispatchQueue(label: "com.postureanalysis.workoutCapture", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private let estimator: FramePoseEstimator
    private var observers: [NSObjectProtocol] = []

    // The request generation and the pending deliveries cross queues under these locks.
    private let requestLock = NSLock()
    private var requestedGeneration: UUID?
    private let pendingLock = NSLock()
    private var pending = PendingFrameQueue<(generation: UUID, event: PoseFrameSourceEvent, receive: PoseFrameReceiver,
                                             queuedAt: TimeInterval, rotation: Int)>()
    /// Frames queued before the picture turned are at the old angle and never reach the model.
    private let rotationGate = RotationFrameGate()
    private var isDeliveryScheduled = false

    // The remaining mutable fields belong exclusively to queue.
    private var generation: UUID?
    private var receive: PoseFrameReceiver?
    private var gate = FeedbackRefreshGate()
    private var interrupted = false
    /// Counts accepted samples for the lifetime of the controller, so dropped deliveries show as gaps.
    private var sequence = 0
    /// The picture requested, the one applied and the wait between them. Idle on an ordinary iPhone, always.
    private var pictureSwitch = PictureSwitch()
    /// `.interrupted` went out for a switch, so `.running` is owed once its first matching buffer arrives.
    private var runningOwed = false
    private static let stoppedMessage = "The camera stopped unexpectedly. Close this screen and try again."
    /// A shaped picture was refused once; the standard camera stays for this run.
    private var shapesFailed = false

    init(estimator: FramePoseEstimator = AppleVisionPoseEstimator()) {
        self.estimator = estimator
        super.init()
        observe(.AVCaptureSessionWasInterrupted) { controller, notification in
            controller.interrupted = true
            let reason = (notification.userInfo?[AVCaptureSessionInterruptionReasonKey] as? NSNumber)?.intValue
            controller.publish(.interrupted(reason: reason))
        }
        observe(.AVCaptureSessionInterruptionEnded) { controller, _ in
            controller.interrupted = false
            // The phone may have been folded or unfolded while the screens swapped.
            let result = controller.applyRotation()
            if !controller.session.isRunning { controller.session.startRunning() }
            controller.finishTurn(result, alreadyPaused: true)
        }
        observe(.AVCaptureSessionRuntimeError) { controller, _ in
            controller.interrupted = true
            controller.pictureSwitch.cancel()
            controller.session.stopRunning()
            controller.publish(.failed(WorkoutCameraController.stoppedMessage))
        }
        // Folding or turning the phone changes the picture's angle. Pausing and resuming resets tracking, which the
        // old angle's joints would otherwise confuse.
        observers.append(NotificationCenter.default.addObserver(forName: CameraRotationState.didChange, object: nil,
                                                                queue: nil) { [weak self] _ in
            self?.queue.async { self?.rotationChanged() }
        })
    }

    private enum TurnResult {
        case unchanged
        case turned(PictureSwitch.Begin)
        case failed(String)
    }

    /// Turns the buffers to the wanted angle, camera and picture. Capture queue only.
    private func applyRotation() -> TurnResult {
        let refresh = PortraitCameraSession.refreshCapture(session: session, output: output,
                                                           current: pictureSwitch.requested, allowsShapes: !shapesFailed)
        if refresh.shapeFailed { shapesFailed = true }
        if let failure = refresh.failure {
            // Nothing is left to capture from: no picture is published, and no wait outlives it.
            pictureSwitch.cancel()
            return .failed(failure)
        }
        guard refresh.changed else { return .unchanged }
        // From here, anything captured or queued at the old angle is stale.
        rotationGate.rotationApplied()
        // Frames at the old size may still be in flight, so a new shape waits for one at the new size.
        return .turned(pictureSwitch.request(refresh.picture))
    }

    /// Reports a turn. A held switch announces nothing yet: the stage and preview keep the last acknowledged picture, and
    /// `.running` and the new picture come together with the first matching buffer.
    private func finishTurn(_ result: TurnResult, alreadyPaused: Bool) {
        switch result {
        case .unchanged:
            guard alreadyPaused else { return }
            // Interrupted while a first picture was still on its way: `.running` comes with that picture.
            if pictureSwitch.isWaiting { runningOwed = true } else { publish(.running) }
        case .failed(let message):
            interrupted = true
            runningOwed = false
            publish(.failed(message))
        case .turned(.publishNow):
            if !alreadyPaused { publish(.interrupted(reason: nil)) }
            runningOwed = false
            publish(.running)
            announceApplied()
        case .turned(.hold(let ticket)):
            if !alreadyPaused { publish(.interrupted(reason: nil)) }
            runningOwed = true
            scheduleTimeLimit(for: ticket)
        }
    }

    /// The preview follows only after the pause and reset are queued, so no old overlay is left over a turned picture.
    private func announceApplied() {
        PortraitCameraSession.publishAppliedRotation(session: session, output: output, picture: pictureSwitch.applied)
    }

    /// The first buffer of the new picture is here: now it is the applied one.
    private func pictureArrived() {
        if runningOwed {
            runningOwed = false
            publish(.running)
        }
        announceApplied()
    }

    private func scheduleTimeLimit(for ticket: Int) {
        queue.asyncAfter(deadline: .now() + PictureSwitch.timeLimit) { [weak self] in self?.switchTimedOut(ticket) }
    }

    /// Frames can stop altogether, so a wait also ends by the clock.
    private func switchTimedOut(_ ticket: Int) {
        guard let generation, isCurrent(generation) else { return }
        // A system interruption stops frames for a reason the shape didn't cause.
        if interrupted, pictureSwitch.ticket == ticket, pictureSwitch.isWaiting {
            scheduleTimeLimit(for: ticket)
            return
        }
        switch pictureSwitch.timeout(ticket: ticket) {
        case .ignore: break
        case .giveUp: giveUpShape()
        case .fail: standardNeverCame()
        }
    }

    /// Even the standard camera sends nothing usable, so a set that looked running would count nothing.
    private func standardNeverCame() {
        interrupted = true
        runningOwed = false
        pictureSwitch.cancel()
        session.stopRunning()
        publish(.failed(Self.stoppedMessage))
    }

    /// The shape never came. Go back to the standard camera so the set can carry on.
    private func giveUpShape() {
        shapesFailed = true
        reconfigure()
    }

    /// Frames wait while the angle changes. An unchanged angle, as on any ordinary iPhone, pauses nothing.
    private func reconfigure() {
        guard let generation, isCurrent(generation), !interrupted, session.isRunning else { return }
        interrupted = true
        let result = applyRotation()
        if case .failed = result {} else { interrupted = false }
        finishTurn(result, alreadyPaused: false)
    }

    private func rotationChanged() {
        reconfigure()
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        let captureSession = session
        queue.async {
            if captureSession.isRunning { captureSession.stopRunning() }
            CameraRotationState.shared.clearApplied(for: captureSession)
        }
    }

    func start(generation: UUID, receive: @escaping PoseFrameReceiver) {
        request(generation)
        queue.async { [weak self] in
            guard let self, self.isCurrent(generation) else { return }
            self.generation = generation
            self.receive = receive
            self.gate = FeedbackRefreshGate()
            self.interrupted = false
            if self.session.isRunning { self.session.stopRunning() }
            self.runningOwed = false
            self.pictureSwitch.cancel()
            let configured = PortraitCameraSession.configureWithoutPublishing(
                session: self.session, output: self.output, position: .front, delegate: self, queue: self.queue,
                allowsShapes: !self.shapesFailed)
            if let failure = configured.failure {
                self.publish(.failed(failure))
                return
            }
            guard self.isCurrent(generation) else { return }
            // A first shaped picture is published with its first buffer; the stage shows the standard fit until then.
            let begin = self.pictureSwitch.begin(picture: configured.picture)
            self.announceApplied()
            self.session.startRunning()
            guard self.session.isRunning else {
                self.pictureSwitch.cancel()
                self.publish(.failed("Unable to start the camera."))
                return
            }
            switch begin {
            case .publishNow:
                self.publish(.running)
            case .hold(let ticket):
                // `.running` comes with the first matching buffer, as after a fold.
                self.runningOwed = true
                self.scheduleTimeLimit(for: ticket)
            }
        }
    }

    func stop() {
        request(nil)
        pendingLock.lock()
        pending.removeAll()
        pendingLock.unlock()
        queue.async { [weak self] in
            guard let self else { return }
            self.generation = nil
            self.receive = nil
            self.runningOwed = false
            self.pictureSwitch.cancel()
            self.output.setSampleBufferDelegate(nil, queue: nil)
            if self.session.isRunning { self.session.stopRunning() }
            CameraRotationState.shared.clearApplied(for: self.session)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let generation, isCurrent(generation), !interrupted, let receive,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let time = presentationTime.isValid ? presentationTime.seconds : ProcessInfo.processInfo.systemUptime
        // A sample the camera took before the picture turned is still at the old angle.
        guard rotationGate.acceptsCapture(at: time) else { return }
        // A switch of picture is not instant: a frame at the old size would put the skeleton off the body.
        switch pictureSwitch.frame(width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer)) {
        case .drop:
            return
        case .giveUp:
            giveUpShape()
            return
        case .fail:
            standardNeverCame()
            return
        case .arrived:
            pictureArrived()
        case .deliver:
            break
        }
        guard gate.accepts(time: time, rate: Self.frameRate) else { return }
        sequence += 1
        let sequence = sequence
        autoreleasepool {
            let pose: BodyPose
            var lowConfidence: [LandmarkType: Landmark] = [:]
            do {
                let split = RealtimePoseProcessing.split(try estimator.estimatePose(in: buffer))
                pose = split.reliable
                lowConfidence = split.low
            } catch {
                // An empty pose reads as tracking loss rather than reusing stale joints.
                pose = BodyPose(landmarks: [:], imageWidth: CGFloat(CVPixelBufferGetWidth(buffer)),
                                imageHeight: CGFloat(CVPixelBufferGetHeight(buffer)))
            }
            deliver(.frame(PoseFrame(pose: pose, timestamp: time, sequence: sequence, lowConfidenceLandmarks: lowConfidence)),
                    generation: generation, receive: receive)
        }
    }

    // MARK: - Delivery

    private func deliver(_ event: PoseFrameSourceEvent, generation: UUID, receive: @escaping PoseFrameReceiver) {
        let queuedAt = ProcessInfo.processInfo.systemUptime
        let rotation = rotationGate.currentRevision
        pendingLock.lock()
        if case .frame = event {
            pending.appendFrame((generation, event, receive, queuedAt, rotation))
        } else {
            pending.appendStatus((generation, event, receive, queuedAt, rotation))
        }
        let shouldSchedule = !isDeliveryScheduled
        isDeliveryScheduled = true
        pendingLock.unlock()
        guard shouldSchedule else { return }
        DispatchQueue.main.async { [weak self] in self?.drainPendingFrames() }
    }

    private func drainPendingFrames() {
        pendingLock.lock()
        let waiting = pending.drain()
        isDeliveryScheduled = false
        pendingLock.unlock()
        for next in waiting {
            // Anything handled earlier in this batch can stop or restart capture.
            guard isCurrent(next.generation) else { continue }
            var event = next.event
            var isFrame = false
            if case .frame = event { isFrame = true }
            guard rotationGate.shouldDeliver(revision: next.rotation, isFrame: isFrame) else { continue }
            if case .frame(var frame) = event {
                // Measured just before handing over, so time spent on earlier frames in the batch counts.
                frame.deliveryDelay = max(0, ProcessInfo.processInfo.systemUptime - next.queuedAt)
                event = .frame(frame)
            }
            MainActor.assumeIsolated { next.receive(next.generation, event) }
        }
    }

    /// Status events share the frames' queue, so they arrive in capture order with them.
    private func publish(_ event: PoseFrameSourceEvent) {
        guard let generation, isCurrent(generation), let receive else { return }
        deliver(event, generation: generation, receive: receive)
    }

    // MARK: - Generations

    private func observe(_ name: Notification.Name,
                         action: @escaping (WorkoutCameraController, Notification) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) {
            [weak self] notification in
            self?.queue.async { [weak self] in
                guard let self, let generation = self.generation, self.isCurrent(generation) else { return }
                action(self, notification)
            }
        })
    }

    private func request(_ token: UUID?) {
        requestLock.lock()
        requestedGeneration = token
        requestLock.unlock()
    }

    private func isCurrent(_ token: UUID) -> Bool {
        requestLock.lock()
        defer { requestLock.unlock() }
        return requestedGeneration == token
    }
}
