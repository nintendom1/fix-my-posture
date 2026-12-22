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
                                             queuedAt: TimeInterval)>()
    private var isDeliveryScheduled = false

    // The remaining mutable fields belong exclusively to queue.
    private var generation: UUID?
    private var receive: PoseFrameReceiver?
    private var gate = FeedbackRefreshGate()
    private var interrupted = false
    /// Counts accepted samples for the lifetime of the controller, so dropped deliveries show as gaps.
    private var sequence = 0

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
            _ = PortraitCameraSession.refreshCaptureRotation(session: controller.session, output: controller.output)
            if !controller.session.isRunning { controller.session.startRunning() }
            controller.publish(.running)
        }
        observe(.AVCaptureSessionRuntimeError) { controller, _ in
            controller.interrupted = true
            controller.session.stopRunning()
            controller.publish(.failed("The camera stopped unexpectedly. Close this screen and try again."))
        }
        // Folding or turning the phone changes the picture's angle. Pausing and resuming resets tracking, which the
        // old angle's joints would otherwise confuse.
        observers.append(NotificationCenter.default.addObserver(forName: CameraRotationState.didChange, object: nil,
                                                                queue: nil) { [weak self] _ in
            self?.queue.async { self?.rotationChanged() }
        })
    }

    private func rotationChanged() {
        guard let generation, isCurrent(generation), !interrupted, session.isRunning else { return }
        // Frames wait while the angle changes. An unchanged angle, as on any ordinary iPhone, pauses nothing.
        interrupted = true
        let changed = PortraitCameraSession.refreshCaptureRotation(session: session, output: output)
        interrupted = false
        guard changed else { return }
        publish(.interrupted(reason: nil))
        publish(.running)
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        let captureSession = session
        queue.async { if captureSession.isRunning { captureSession.stopRunning() } }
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
            if let failure = PortraitCameraSession.configure(session: self.session, output: self.output,
                    position: .front, delegate: self, queue: self.queue) {
                self.publish(.failed(failure))
                return
            }
            guard self.isCurrent(generation) else { return }
            self.session.startRunning()
            self.publish(self.session.isRunning ? .running : .failed("Unable to start the camera."))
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
            self.output.setSampleBufferDelegate(nil, queue: nil)
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let generation, isCurrent(generation), !interrupted, let receive,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let presentationTime = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        let time = presentationTime.isValid ? presentationTime.seconds : ProcessInfo.processInfo.systemUptime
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
        pendingLock.lock()
        if case .frame = event {
            pending.appendFrame((generation, event, receive, queuedAt))
        } else {
            pending.appendStatus((generation, event, receive, queuedAt))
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
