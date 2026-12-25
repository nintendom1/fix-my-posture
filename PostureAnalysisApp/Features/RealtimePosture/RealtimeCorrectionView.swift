import SwiftUI
import AVFoundation
import CoreGraphics
import CoreVideo

/// Camera and tracking lifecycle states for realtime posture correction.
public enum RealtimeCameraState: Equatable {
    case initializing
    case starting
    case tracking(BodyPose, PostureAssessment)
    case searchingForBody
    case notAuthorized
    case interrupted
    case failed(String)
}

/// Realtime posture correction view displaying live camera selfie feed with pose alignment overlay and live metrics.
public struct RealtimeCorrectionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var cameraModel = RealtimeCameraModel()
    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @AppStorage(PreferenceKey.feedbackRefreshRate) private var feedbackRate = 5
    @AppStorage(PreferenceKey.cameraTiltCompensationEnabled) private var cameraTiltCompensationEnabled = true
    @AppStorage(PreferenceKey.showHorizonLine) private var showHorizonLine = true
    @AppStorage(PreferenceKey.showAlignmentTargets) private var showTargets = true
    @State private var controlRects: [CGRect] = []
    @State private var detailsTarget: ReferencePose?
    @State private var showOverlay: Bool = true
    @State private var showCallouts: Bool = true
    @State private var showDetails: Bool = false
    @State private var detailsAssessment: PostureAssessment?
    @State private var selectedView: PostureView = .front
    private let referenceProvider: PostureReferenceProviding

    public init(referenceProvider: PostureReferenceProviding = DefaultPostureReferenceProvider()) {
        self.referenceProvider = referenceProvider
    }

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch cameraModel.state {
            case .notAuthorized:
                unauthorizedView
            case .failed(let message):
                failureView(message: message)
            default:
                cameraContentView
            }
        }
        .onAppear {
            cameraModel.setFeedback(rate: feedbackRate, reduceMotion: reduceMotion, compensationEnabled: cameraTiltCompensationEnabled)
            cameraModel.onAppear(isApplicationActive: scenePhase == .active)
        }
        .onDisappear {
            cameraModel.onDisappear()
        }
        .onChange(of: selectedView) { _, newView in
            cameraModel.setPostureView(newView)
        }
        .onChange(of: scenePhase) { _, phase in
            cameraModel.setApplicationActive(phase == .active)
        }
        .onChange(of: feedbackRate) { _, rate in cameraModel.setFeedback(rate: rate, reduceMotion: reduceMotion, compensationEnabled: cameraTiltCompensationEnabled) }
        .onChange(of: reduceMotion) { _, value in cameraModel.setFeedback(rate: feedbackRate, reduceMotion: value, compensationEnabled: cameraTiltCompensationEnabled) }
        .onChange(of: cameraTiltCompensationEnabled) { _, value in cameraModel.setFeedback(rate: feedbackRate, reduceMotion: reduceMotion, compensationEnabled: value) }
        .sheet(isPresented: $showDetails, onDismiss: {
            cameraModel.setDetailsPresented(false)
        }) {
            detailsSheet
                .fullWidthSheet()
        }
    }

    // MARK: - Camera Live Overlay View

    private var cameraContentView: some View {
        GeometryReader { geo in
            ZStack {
                // Live camera preview filling container with aspect-fit geometry matching overlay
                RealtimeCameraPreview(session: cameraModel.captureSession, isMirrored: cameraModel.isFrontCamera)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)
                    .clipped()

                // Pose Landmark Skeleton Overlay
                if showOverlay, let pose = cameraModel.displayPose {
                    LandmarkOverlayView(
                        pose: pose,
                        containerSize: geo.size,
                        distanceEmphasis: true,
                        feedback: jointFeedback
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                    .allowsHitTesting(false)
                }

                if showHorizonLine, let reading = cameraModel.horizonReading {
                    HorizonOverlayView(
                        reading: reading,
                        isCompensationApplied: cameraTiltCompensationEnabled,
                        isMirrored: cameraModel.isFrontCamera,
                        imageSize: cameraModel.displayPose.map { CGSize(width: $0.imageWidth, height: $0.imageHeight) } ?? geo.size,
                        containerSize: geo.size
                    )
                    .allowsHitTesting(false)
                }

                if showTargets, let target = cameraModel.target, let pose = cameraModel.displayPose {
                    AlignmentTargetOverlayView(reference: target, imageSize: CGSize(width: pose.imageWidth, height: pose.imageHeight), mirrored: cameraModel.isFrontCamera)
                }

                if showCallouts,
                   let pose = cameraModel.displayPose,
                   case .tracking(_, let assessment) = cameraModel.state {
                    PostureCalloutOverlayView(
                        measurements: assessment.measurements,
                        pose: pose,
                        view: assessment.view,
                        profile: referenceProvider.profile(for: assessment.view),
                        sourcePose: assessment.pose,
                        horizonContext: assessment.horizonContext,
                        targetRects: showTargets ? AlignmentTargetOverlayView.rects(reference: cameraModel.target,
                            imageSize: CGSize(width: pose.imageWidth, height: pose.imageHeight), containerSize: geo.size, mirrored: cameraModel.isFrontCamera) : [],
                        reservedRects: controlRects.isEmpty ? [
                            CGRect(x: 0, y: 0, width: geo.size.width, height: 78),
                            CGRect(x: 0, y: max(0, geo.size.height - 112), width: geo.size.width, height: 112)
                        ] : controlRects
                    )
                    .frame(width: geo.size.width, height: geo.size.height)
                }

                // HUD Controls & Metrics
                VStack {
                    // Top Control Bar
                    HStack {
                        TapButton(cue: .menuBack, action: {
                            cameraModel.onDisappear()
                            dismiss()
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundColor(CameraGlass.ink)
                                .background(Circle().fill(CameraGlass.fill).padding(-6))
                        }
                        .buttonStyle(.tap(.icon))
                        .accessibilityIdentifier("closeRealtimeButton")
                        .accessibilityLabel("Close realtime correction")

                        Spacer()

                        Text("Realtime Posture Selfie")
                            .font(.headline)
                            .foregroundColor(CameraGlass.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(CameraGlass.fill)
                            .cornerRadius(20)

                        Spacer()

                        HStack(spacing: 12) {
                            Menu {
                                Toggle("Camera tilt compensation", isOn: $cameraTiltCompensationEnabled)
                                Toggle("Horizon line", isOn: $showHorizonLine)
                                Toggle("Alignment targets", isOn: $showTargets)
                                Picker("Feedback refresh rate", selection: $feedbackRate) {
                                    Text("2 / sec").tag(2)
                                    Text("5 / sec").tag(5)
                                    Text("10 / sec").tag(10)
                                }
                            } label: {
                                Image(systemName: "gearshape.fill")
                                    .font(.title2)
                                    .foregroundColor(CameraGlass.ink)
                                    .background(Circle().fill(CameraGlass.fill).padding(-6))
                            }
                            .accessibilityLabel("Feedback settings")
                            .accessibilityIdentifier("realtimeFeedbackSettingsMenu")

                            TapButton(action: { cameraModel.switchCamera() }) {
                                Image(systemName: "camera.rotate.fill")
                                    .font(.title)
                                    .foregroundColor(CameraGlass.ink)
                                    .background(Capsule().fill(CameraGlass.fill).padding(-6))
                            }
                            .buttonStyle(.tap(.icon))
                            .accessibilityIdentifier("switchCameraButton")
                            .accessibilityLabel("Switch camera")
                        }
                    }
                    .padding()
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: RealtimeControlRects.self, value: [proxy.frame(in: .named("realtimeOverlay"))])
                    })

                    Spacer()

                    // Compact controls preserve the camera and floating feedback area.
                    VStack(spacing: 8) {
                        if cameraTiltCompensationEnabled, cameraModel.isHorizonUnavailable {
                            Text("Horizon unavailable—hold the phone upright and closer to portrait.")
                                .font(.caption)
                                .foregroundColor(CameraGlass.warning)
                                .multilineTextAlignment(.center)
                        }

                        HStack {
                            Label(realtimeStatusLabel, systemImage: realtimeStatusSymbol)
                                .font(.subheadline.bold())
                                .foregroundStyle(CameraGlass.ink)
                                .lineLimit(1)

                            Spacer()

                            if case .tracking(_, let assessment) = cameraModel.state {
                                TapButton("Details") {
                                    detailsAssessment = assessment
                                    detailsTarget = cameraModel.target
                                    cameraModel.setDetailsPresented(true)
                                    showDetails = true
                                }
                                .buttonStyle(.bordered)
                                .tint(CameraGlass.ink)
                                .accessibilityIdentifier("realtimeDetailsButton")
                            }
                        }

                        HStack(spacing: 10) {
                            Toggle("Skeleton", isOn: $showOverlay)
                                .toggleStyle(SwitchToggleStyle(tint: .blue))
                                .foregroundColor(CameraGlass.ink)
                                .accessibilityIdentifier("realtimeOverlayToggle")

                            Toggle("Callouts", isOn: $showCallouts)
                                .toggleStyle(SwitchToggleStyle(tint: .green))
                                .foregroundColor(CameraGlass.ink)
                                .accessibilityIdentifier("realtimeCalloutToggle")

                            Picker("View", selection: $selectedView) {
                                ForEach([PostureView.front, .leftSide, .rightSide]) { v in
                                    Text(v.displayName).tag(v)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(CameraGlass.ink)
                            .accessibilityIdentifier("realtimeViewPicker")
                        }
                    }
                    .padding(8)
                    .background(CameraGlass.fill)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .environment(\.colorScheme, .light)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: RealtimeControlRects.self, value: [proxy.frame(in: .named("realtimeOverlay"))])
                    })
                }
            }
            .coordinateSpace(name: "realtimeOverlay")
            .onPreferenceChange(RealtimeControlRects.self) { controlRects = $0 }
        }
    }

    private var jointFeedback: [LandmarkType: MeasurementFeedback] {
        guard case .tracking(let pose, let assessment) = cameraModel.state else { return [:] }
        return MeasurementPresentation.jointFeedback(measurements: assessment.measurements, pose: pose,
            view: assessment.view, profile: referenceProvider.profile(for: assessment.view))
    }

    private var realtimeStatusLabel: String {
        switch cameraModel.state {
        case .tracking: return "Tracking"
        case .searchingForBody: return "Show full body"
        case .starting, .initializing: return "Starting camera"
        case .interrupted: return "Camera paused"
        case .notAuthorized: return "Camera unavailable"
        case .failed: return "Camera error"
        }
    }

    private var realtimeStatusSymbol: String {
        switch cameraModel.state {
        case .tracking: return "figure.stand"
        case .searchingForBody, .starting, .initializing: return "viewfinder"
        case .interrupted: return "pause.fill"
        case .notAuthorized, .failed: return "exclamationmark.triangle.fill"
        }
    }

    private var detailsSheet: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    Text(MeasurementPresentation.convention).font(.footnote)
                    if let reason = detailsTarget?.unavailabilityReason { Text(reason).font(.footnote) }
                    if let assessment = detailsAssessment {
                        ForEach(assessment.measurements) { measurement in
                            PostureMeasurementCard(
                                measurement: measurement,
                                feedback: MeasurementFeedbackEvaluator().feedback(
                                    for: measurement,
                                    view: assessment.view,
                                    profile: referenceProvider.profile(for: assessment.view)
                                ),
                                explanation: MeasurementPresentation.explanation(measurement),
                                reading: MeasurementPresentation.reading(measurement, pose: assessment.pose, view: assessment.view,
                                    horizonContext: assessment.horizonContext)
                            )
                        }
                    }
                }
                .padding()
            }
            .lightMenuScreen()
            .navigationTitle("Measurements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    TapButton("Done", cue: .menuBack) { showDetails = false }
                }
            }
        }
    }

    // MARK: - Unauthorized & Failure Views

    private var unauthorizedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill.badge.ellipsis")
                .font(.system(size: 60))
                .foregroundColor(CameraGlass.muted)
            Text("Camera Access Required")
                .font(.title2)
                .bold()
                .foregroundColor(CameraGlass.ink)
            Text("Please enable camera access in Settings to view realtime posture alignment.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundColor(CameraGlass.muted)
                .padding(.horizontal)

            HStack(spacing: 16) {
                TapButton("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)

                TapButton("Close", cue: .menuBack) {
                    dismiss()
                }
                .buttonStyle(.bordered)
                .foregroundColor(CameraGlass.ink)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .lightMenuScreen()
    }

    private func failureView(message: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 60))
                .foregroundColor(CameraGlass.warning)
            Text("Camera Error")
                .font(.title2)
                .bold()
                .foregroundColor(CameraGlass.ink)
            Text(message)
                .font(.subheadline)
                .foregroundColor(CameraGlass.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            TapButton("Close", cue: .menuBack) {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .lightMenuScreen()
    }
}

// MARK: - Camera Preview UIViewControllerRepresentable

public struct RealtimeCameraPreview: UIViewRepresentable {
    public let session: AVCaptureSession
    public let isMirrored: Bool

    public init(session: AVCaptureSession, isMirrored: Bool = true) {
        self.session = session
        self.isMirrored = isMirrored
    }

    public func makeUIView(context: Context) -> CameraPreviewUIView {
        let view = CameraPreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspect
        view.isMirrored = isMirrored
        view.configureConnection()
        return view
    }

    public func updateUIView(_ uiView: CameraPreviewUIView, context: Context) {
        // Handing over the same session again would still take the camera's locks.
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
        uiView.isMirrored = isMirrored
        uiView.configureConnection()
    }
}

public class CameraPreviewUIView: UIView {
    var isMirrored = true
    private var rotationObserver: NSObjectProtocol?
    private var windowObserver: NSObjectProtocol?
    private var isConfiguring = false
    private var needsConfiguring = false

    /// The angle last asked for, before any fallback.
    private var configuredAngle: CGFloat?

    public override func didMoveToWindow() {
        super.didMoveToWindow()
        // The preview is how the app learns how the window is held, for capture and preview alike.
        if let window { CameraRotationState.shared.update(from: window) }
        if window != nil, rotationObserver == nil {
            // The preview turns when capture has, not when the window does, so both always show the same angle. Hopping
            // through the main queue keeps it behind the capture queue's own status events.
            rotationObserver = NotificationCenter.default.addObserver(
                forName: CameraRotationState.appliedDidChange, object: nil, queue: nil) { [weak self] note in
                let session = note.object as AnyObject?
                let rotation = note.userInfo?[CameraRotationState.appliedRotationKey] as? AppliedCameraRotation
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let self, session == nil || session === self.previewLayer.session else { return }
                        // This block is queued behind the status events, so the overlays are already cleared.
                        if let session, let rotation { CameraRotationState.shared.acknowledge(rotation, for: session) }
                        self.configureConnection()
                    }
                }
            }
            // With no capture running there is nothing applied to follow, so the window's own angle rules.
            windowObserver = NotificationCenter.default.addObserver(
                forName: CameraRotationState.didChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.configureConnection() }
            }
        } else if window == nil, let observer = rotationObserver {
            NotificationCenter.default.removeObserver(observer)
            rotationObserver = nil
            if let windowObserver { NotificationCenter.default.removeObserver(windowObserver) }
            windowObserver = nil
        }
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        if let window { CameraRotationState.shared.update(from: window) }
        configureConnection()
    }

    /// The preview's connection, as tests can stand in for it.
    var connection: (any CameraConnectionConfigurable)? { previewLayer.connection }

    /// Turning the preview makes the camera lay this view out again at once, while it holds the layer's lock. The
    /// session, starting on its own queue, holds its lock and waits for the layer's. So nothing here may ask the session
    /// for anything (its `inputs` froze the app that way), and that inner layout leaves the turn to the outer one.
    func configureConnection() {
        guard !isConfiguring else {
            needsConfiguring = true
            return
        }
        guard let connection else { return }
        isConfiguring = true
        defer {
            isConfiguring = false
            if needsConfiguring {
                needsConfiguring = false
                // The inner call may have come with a new window angle. Settles, as an unchanged angle turns nothing.
                if CameraRotationState.shared.previewAngle(for: previewLayer.session) != configuredAngle {
                    DispatchQueue.main.async { [weak self] in self?.configureConnection() }
                }
            }
        }
        // Follow what capture applied and the main queue acknowledged. With no capture running, use the wanted angle.
        let wanted = CameraRotationState.shared.previewAngle(for: previewLayer.session)
        configuredAngle = wanted
        let angle = CameraConnectionSettings.supportedAngle(wanted: wanted, on: connection)
            ?? CameraConnectionSettings.portraitRotationAngle
        CameraConnectionSettings.preview(isMirrored: isMirrored, rotationAngle: angle).apply(to: connection)
    }

    public override class var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }

    public var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }
}

private struct RealtimeControlRects: SwiftUI.PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) {
        value.append(contentsOf: nextValue())
    }
}
