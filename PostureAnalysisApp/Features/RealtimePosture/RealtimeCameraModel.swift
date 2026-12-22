import AVFoundation
import SwiftUI

typealias RealtimeStateReceiver = @MainActor (UUID, RealtimeCameraState) -> Void

/// Implementations serialize capture work and return generation-tagged events on the main actor.
protocol RealtimeCaptureService: AnyObject {
    var session: AVCaptureSession { get }
    func start(position: AVCaptureDevice.Position, view: PostureView, generation: UUID,
               receive: @escaping RealtimeStateReceiver)
    func stop()
    func configureFeedback(rate: Int, reduceMotion: Bool, compensationEnabled: Bool, horizonMonitor: HorizonMonitoring?, receive: @escaping @MainActor (UUID, ReferencePose?) -> Void)
}

struct FeedbackRefreshGate {
    private var lastTime = -Double.infinity
    mutating func accepts(time: Double, rate: Int) -> Bool {
        let rate = [2, 5, 10].contains(rate) ? rate : 5
        guard time - lastTime + 0.000001 >= 1 / Double(rate) else { return false }
        lastTime = time
        return true
    }
}

@MainActor
public final class RealtimeCameraModel: ObservableObject {
    @Published public private(set) var state: RealtimeCameraState = .initializing
    @Published public private(set) var isFrontCamera = true
    @Published public private(set) var target: ReferencePose?
    @Published public private(set) var horizonReading: HorizonReading?
    @Published public private(set) var isHorizonUnavailable = false

    public let horizonMonitor: HorizonMonitoring
    private var detailsPresented = false
    private var feedbackRate = 5
    private var reduceMotion = false
    private var compensationEnabled = true
    private var horizonTimer: Timer?

    public var captureSession: AVCaptureSession { camera.session }
    public var displayPose: BodyPose? {
        guard case .tracking(let pose, _) = state else { return nil }
        return RealtimePoseProcessing.displayPose(pose, mirrored: isFrontCamera)
    }

    private let camera: RealtimeCaptureService
    private let permission: CameraPermissionProviding
    private var isViewActive = false
    private var isApplicationActive = false
    private var isRequestingPermission = false
    private var postureView: PostureView = .front
    private var generation = UUID()
    private var canCapture: Bool { isViewActive && isApplicationActive && !detailsPresented }

    public convenience init(poseEstimator: FramePoseEstimator = AppleVisionPoseEstimator(), horizonMonitor: HorizonMonitoring = CoreMotionHorizonMonitor()) {
        self.init(camera: RealtimeCameraController(estimator: poseEstimator), permission: SystemCameraPermission(), horizonMonitor: horizonMonitor)
    }

    init(camera: RealtimeCaptureService, permission: CameraPermissionProviding, horizonMonitor: HorizonMonitoring = CoreMotionHorizonMonitor()) {
        self.camera = camera
        self.permission = permission
        self.horizonMonitor = horizonMonitor
    }

    public func setDetailsPresented(_ presented: Bool) {
        detailsPresented = presented
        if presented { stopSession() } else if canCapture { checkPermissionAndSetup() }
    }

    public func setFeedback(rate: Int, reduceMotion: Bool, compensationEnabled: Bool = true) {
        feedbackRate = [2, 5, 10].contains(rate) ? rate : 5
        self.reduceMotion = reduceMotion
        self.compensationEnabled = compensationEnabled
        if canCapture, permission.status == .authorized { startSession() }
    }

    public func onAppear(isApplicationActive: Bool = true) {
        isViewActive = true
        self.isApplicationActive = isApplicationActive
        if canCapture { checkPermissionAndSetup() }
    }

    public func onDisappear() {
        isViewActive = false
        stopSession()
    }

    public func setApplicationActive(_ active: Bool) {
        guard isApplicationActive != active else { return }
        isApplicationActive = active
        if canCapture {
            checkPermissionAndSetup()
        } else {
            stopSession()
        }
    }

    public func setPostureView(_ view: PostureView) {
        guard postureView != view else { return }
        postureView = view
        // Invalidate work already running for the previous view before queuing its replacement.
        generation = UUID()
        guard canCapture, permission.status == .authorized else { return }
        startSession()
    }

    public func checkPermissionAndSetup() {
        guard canCapture else { return }
        switch permission.status {
        case .authorized:
            startSession()
        case .notDetermined:
            guard !isRequestingPermission else { return }
            isRequestingPermission = true
            permission.request { [weak self] granted in
                guard let self else { return }
                self.isRequestingPermission = false
                guard self.canCapture else { return }
                if granted {
                    self.startSession()
                } else {
                    self.state = .notAuthorized
                }
            }
        default:
            generation = UUID()
            camera.stop()
            stopHorizonUpdates()
            state = .notAuthorized
        }
    }

    private func startSession() {
        generation = UUID()
        state = .starting
        target = nil
        startHorizonUpdates()

        camera.configureFeedback(rate: feedbackRate, reduceMotion: reduceMotion, compensationEnabled: compensationEnabled, horizonMonitor: horizonMonitor) { [weak self] token, target in
            guard let self, self.canCapture, self.generation == token,
                  case .tracking = self.state else { return }
            self.target = target
        }
        camera.start(position: isFrontCamera ? .front : .back, view: postureView, generation: generation) {
            [weak self] token, state in
            guard let self, self.canCapture, self.generation == token else { return }
            self.state = state
            if case .tracking = state {} else { self.target = nil }
            switch state {
            case .interrupted, .failed, .notAuthorized:
                self.stopHorizonUpdates()
            case .searchingForBody where self.horizonTimer == nil:
                self.startHorizonUpdates()
            default:
                break
            }
        }
    }

    private func updateHorizonDisplay() {
        let reading = horizonMonitor.latestReading.map { reading in
            HorizonReading(
                angleDegrees: HorizonGeometry.realtimeImageAngle(reading.angleDegrees, isFrontCamera: isFrontCamera),
                timestamp: reading.timestamp,
                gravityMagnitude: reading.gravityMagnitude
            )
        }
        if compensationEnabled {
            if let reading {
                horizonReading = reading
                isHorizonUnavailable = false
            } else {
                horizonReading = nil
                isHorizonUnavailable = true
            }
        } else {
            horizonReading = reading
            isHorizonUnavailable = false
        }
    }

    public func switchCamera() {
        guard canCapture, permission.status == .authorized else { return }
        isFrontCamera.toggle()
        startSession()
    }

    public func stopSession() {
        generation = UUID()
        target = nil
        stopHorizonUpdates()
        state = .interrupted
        camera.stop()
    }

    private func startHorizonUpdates() {
        horizonMonitor.startUpdates()
        horizonTimer?.invalidate()
        horizonTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.updateHorizonDisplay() }
        }
    }

    private func stopHorizonUpdates() {
        horizonTimer?.invalidate()
        horizonTimer = nil
        horizonMonitor.stopUpdates()
        horizonReading = nil
        isHorizonUnavailable = false
    }
}

/// Display transforms never alter the unmirrored pose used for measurement geometry.
enum RealtimePoseProcessing {
    static func smoothedTarget(_ target: ReferencePose, previous: ReferencePose?, imageWidth: CGFloat, reduceMotion: Bool) -> ReferencePose {
        guard !reduceMotion, let previous else { return target }
        var result = target
        for (joint, point) in target.jointLocations {
            if let old = previous.jointLocations[joint], hypot(point.x - old.x, point.y - old.y) < imageWidth * 0.025 {
                result.jointLocations[joint] = CGPoint(x: old.x + (point.x - old.x) * 0.4, y: old.y + (point.y - old.y) * 0.4)
            }
        }
        return result
    }

    /// Live landmarks below this confidence are dropped before any measurement.
    static let liveConfidenceFloor = 0.3

    static func reliablePose(_ pose: BodyPose) -> BodyPose {
        split(pose).reliable
    }

    /// The pose with only reliable landmarks, and the landmarks the floor removed.
    static func split(_ pose: BodyPose) -> (reliable: BodyPose, low: [LandmarkType: Landmark]) {
        var reliable = pose
        reliable.landmarks = pose.landmarks.filter { $0.value.confidence >= liveConfidenceFloor }
        return (reliable, pose.landmarks.filter { $0.value.confidence < liveConfidenceFloor })
    }

    static func displayPose(_ pose: BodyPose, mirrored: Bool) -> BodyPose {
        guard mirrored else { return pose }
        var result = pose
        result.landmarks = pose.landmarks.mapValues { landmark in
            var result = landmark
            result.normalizedLocation.x = 1 - landmark.normalizedLocation.x
            result.imageLocation = CoordinateConverter.normalizedToImagePixel(
                normalized: result.normalizedLocation, imageWidth: pose.imageWidth, imageHeight: pose.imageHeight)
            return result
        }
        return result
    }
}

/// All session configuration and synchronous inference run on one serial queue.
/// No per-frame Tasks retain buffers while the UI is busy; AVFoundation drops late frames.
private final class RealtimeCameraController: NSObject, RealtimeCaptureService, AVCaptureVideoDataOutputSampleBufferDelegate {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.postureanalysis.realtimeCapture", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private let estimator: FramePoseEstimator
    private let analyzer = PostureAnalyzer()
    private var observers: [NSObjectProtocol] = []

    // Only the request generation crosses queues, protected by this lock.
    private let requestLock = NSLock()
    private var requestedGeneration: UUID?
    // The remaining mutable fields belong exclusively to queue.
    private var generation: UUID?
    private var view: PostureView = .front
    private var receive: RealtimeStateReceiver?
    private var gate = FeedbackRefreshGate()
    private var feedbackRate = 5
    private var reduceMotion = false
    private var compensationEnabled = true
    private var horizonMonitor: HorizonMonitoring?
    private var previousTarget: ReferencePose?
    private var referenceReceiver: (@MainActor (UUID, ReferencePose?) -> Void)?
    private var cameraPosition: AVCaptureDevice.Position = .front

    func configureFeedback(rate: Int, reduceMotion: Bool, compensationEnabled: Bool, horizonMonitor: HorizonMonitoring?, receive: @escaping @MainActor (UUID, ReferencePose?) -> Void) {
        queue.async {
            self.feedbackRate = rate
            self.reduceMotion = reduceMotion
            self.compensationEnabled = compensationEnabled
            self.horizonMonitor = horizonMonitor
            self.referenceReceiver = receive
        }
    }
    private var interrupted = false
    /// Samples taken before the picture turned are at the old angle and are dropped.
    private let rotationGate = RotationFrameGate()

    init(estimator: FramePoseEstimator) {
        self.estimator = estimator
        super.init()
        observe(.AVCaptureSessionWasInterrupted) { controller in
            controller.interrupted = true
            controller.publish(.interrupted)
        }
        observe(.AVCaptureSessionInterruptionEnded) { controller in
            controller.interrupted = false
            // The phone may have been folded or unfolded while the screens swapped.
            let turned = controller.applyRotation()
            if !controller.session.isRunning { controller.session.startRunning() }
            controller.publish(.searchingForBody)
            if turned { controller.announceRotation() }
        }
        observe(.AVCaptureSessionRuntimeError) { controller in
            controller.interrupted = true
            controller.session.stopRunning()
            controller.publish(.failed("The camera stopped unexpectedly. Close this screen and try again."))
        }
        // A new angle makes the old joints wrong: show "searching" until the next frame is read in the new angle.
        observers.append(NotificationCenter.default.addObserver(forName: CameraRotationState.didChange, object: nil,
                                                                queue: nil) { [weak self] _ in
            self?.queue.async { self?.rotationChanged() }
        })
    }

    /// Turns the buffers to the wanted angle. Capture queue only. Returns whether the angle changed.
    private func applyRotation() -> Bool {
        guard PortraitCameraSession.refreshCaptureRotation(session: session, output: output) else { return false }
        rotationGate.rotationApplied()
        previousTarget = nil
        return true
    }

    /// The preview follows only after "searching" is queued, so no old overlay is left over a turned picture.
    private func announceRotation() {
        PortraitCameraSession.publishAppliedRotation(session: session, output: output)
    }

    private func rotationChanged() {
        guard let generation, isCurrent(generation), !interrupted, session.isRunning else { return }
        interrupted = true
        let changed = applyRotation()
        interrupted = false
        if changed {
            publish(.searchingForBody)
            announceRotation()
        }
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        // The model normally stops on disappearance. This also covers unexpected teardown.
        let captureSession = session
        queue.async {
            if captureSession.isRunning { captureSession.stopRunning() }
            CameraRotationState.shared.clearApplied(for: captureSession)
        }
    }

    private func observe(_ name: Notification.Name, action: @escaping (RealtimeCameraController) -> Void) {
        observers.append(NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) {
            [weak self] _ in
            self?.queue.async { [weak self] in
                guard let self, let generation = self.generation, self.isCurrent(generation) else { return }
                action(self)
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

    func start(position: AVCaptureDevice.Position, view: PostureView, generation: UUID,
               receive: @escaping RealtimeStateReceiver) {
        request(generation)
        queue.async { [weak self] in
            guard let self, self.isCurrent(generation) else { return }
            self.generation = generation
            self.view = view
            self.cameraPosition = position
            self.receive = receive
            self.gate = FeedbackRefreshGate()
            self.previousTarget = nil
            self.interrupted = false
            if self.session.isRunning { self.session.stopRunning() }
            if let failure = PortraitCameraSession.configure(session: self.session, output: self.output,
                    position: position, delegate: self, queue: self.queue) {
                self.publish(.failed(failure))
                return
            }
            guard self.isCurrent(generation) else { return }
            self.session.startRunning()
            self.publish(self.session.isRunning ? .searchingForBody : .failed("Unable to start the camera."))
        }
    }

    func stop() {
        request(nil)
        queue.async { [weak self] in
            guard let self else { return }
            self.generation = nil
            self.receive = nil
            self.output.setSampleBufferDelegate(nil, queue: nil)
            if self.session.isRunning { self.session.stopRunning() }
            CameraRotationState.shared.clearApplied(for: self.session)
        }
    }

    private func publish(_ state: RealtimeCameraState) {
        guard let generation, isCurrent(generation), let receive else { return }
        if case .tracking = state {} else { previousTarget = nil }
        let target = previousTarget
        let referenceReceiver = referenceReceiver
        Task { @MainActor in
            receive(generation, state)
            referenceReceiver?(generation, target)
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let generation, isCurrent(generation), !interrupted,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let captured = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        guard rotationGate.acceptsCapture(at: captured.isValid ? captured.seconds : RotationFrameGate.hostTime),
              gate.accepts(time: now, rate: feedbackRate) else { return }
        autoreleasepool {
            do {
                let pose = RealtimePoseProcessing.reliablePose(try estimator.estimatePose(in: buffer))
                let metadata = ImageMetadata(width: pose.imageWidth, height: pose.imageHeight, source: .camera)

                let reading = horizonMonitor?.latestReading.map { reading in
                    HorizonReading(
                        angleDegrees: HorizonGeometry.realtimeImageAngle(reading.angleDegrees, isFrontCamera: cameraPosition == .front),
                        timestamp: reading.timestamp,
                        gravityMagnitude: reading.gravityMagnitude
                    )
                }
                let horizonContext: HorizonContext?
                if compensationEnabled, let reading {
                    horizonContext = HorizonContext(angleDegrees: reading.angleDegrees, source: .deviceMotion, isCompensationApplied: true)
                } else if compensationEnabled, reading == nil {
                    horizonContext = HorizonContext(angleDegrees: 0, source: .deviceMotion, isCompensationApplied: false)
                } else {
                    horizonContext = reading.map { HorizonContext(angleDegrees: $0.angleDegrees, source: .deviceMotion, isCompensationApplied: false) }
                }

                let assessment = analyzer.analyze(pose: pose, imageMetadata: metadata, view: view, horizonContext: horizonContext)
                let result = ReferencePoseGenerator().generateStaticReference(for: pose, view: view,
                    profile: DefaultPostureReferenceProvider().profile(for: view), horizonContext: horizonContext)
                previousTarget = RealtimePoseProcessing.smoothedTarget(result.staticReference, previous: previousTarget,
                    imageWidth: pose.imageWidth, reduceMotion: reduceMotion)
                publish(assessment.measurements.isEmpty ? .searchingForBody : .tracking(pose, assessment))
            } catch {
                // Discard the last overlay and measurements immediately on tracking failure.
                publish(.searchingForBody)
            }
        }
    }
}
