import SwiftUI
import PhotosUI

enum PhotoAssessmentLaunchSource: Equatable {
    case chooser
    case camera
    case library
}

struct PhotoAssessmentFlowScreen: View {
    @Environment(\.appRepositories) private var appRepositories
    @Environment(\.dismiss) private var dismiss

    let referenceProvider: PostureReferenceProviding
    let service: any PostureAssessmentService
    let launchSource: PhotoAssessmentLaunchSource

    @AppStorage(PreferenceKey.cameraTiltCompensationEnabled) private var cameraTiltCompensationEnabled = true
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showLibraryPicker = false
    @State private var inputImage: UIImage?
    @State private var currentInputSource: ImageMetadata.ImageSource?
    @State private var isProcessing = false
    @State private var currentAssessment: PostureAssessment?
    @State private var processingTime: TimeInterval = 0
    @State private var errorMessage: String?
    @State private var showCamera = false
    @State private var showEditLandmarks = false
    @State private var showDebugView = false
    @State private var selectedView: PostureView
    @State private var asksToDiscard = false

    init(
        initialView: PostureView = .uncertain,
        launchSource: PhotoAssessmentLaunchSource = .chooser,
        referenceProvider: PostureReferenceProviding = DefaultPostureReferenceProvider(),
        service: (any PostureAssessmentService)? = nil
    ) {
        self.referenceProvider = referenceProvider
        self.service = service ?? LivePostureAssessmentService(estimator: AppleVisionPoseEstimator())
        self.launchSource = launchSource
        _selectedView = State(initialValue: initialView)
    }

    private let palette = ColorTokens.palette(for: .light)

    var body: some View {
        Group {
            if isProcessing {
                VStack(spacing: 16) {
                    ProgressView("Analyzing Posture...")
                        .scaleEffect(1.2)
                    Text("Detecting body landmarks on device...")
                        .font(HomeStyle.caption)
                        .foregroundStyle(palette.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let assessment = currentAssessment, let image = inputImage {
                resultScreen(assessment: assessment, image: image)
            } else {
                sourcePicker
            }
        }
        .lightMenuScreen()
        .photosPicker(isPresented: $showLibraryPicker, selection: $selectedPhotoItem, matching: .images)
        .onChange(of: selectedPhotoItem) { _, item in
            Task { await loadPhoto(item) }
        }
        .onAppear {
            switch launchSource {
            case .chooser: break
            case .camera: showCamera = true
            case .library: showLibraryPicker = true
            }
        }
        .navigationTitle(currentAssessment == nil ? "Photo Assessment" : "Assessment Results")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(currentAssessment != nil)
        .toolbar {
            if currentAssessment != nil {
                ToolbarItem(placement: .topBarLeading) {
                    // An assessment on screen is never saved yet: saving closes it.
                    TapButton("Close", cue: .menuBack) { asksToDiscard = true }
                        .accessibilityIdentifier("closeAssessmentButton")
                        .accessibilityHint("Returns to Posture without saving the assessment")
                }
            }
        }
        .alert("Close without saving?", isPresented: $asksToDiscard) {
            Button("Keep Reviewing", role: .cancel) {}
            Button("Discard", role: .destructive, action: closeCurrentAssessment)
        } message: {
            Text("This assessment isn’t saved: its measurements and landmark edits are discarded, and the app "
                + "keeps no copy of the photo. Assessments you saved earlier stay.")
        }
        .sheet(isPresented: $showCamera) {
            CameraPickerView { capturedImage, isCamera, reading in
                processImage(capturedImage, isCamera: isCamera, horizonReading: reading)
            }
        }
        .sheet(isPresented: $showEditLandmarks) {
            if let assessment = currentAssessment, let image = inputImage {
                LandmarkEditingView(
                    pose: Binding(
                        get: { currentAssessment?.pose ?? assessment.pose },
                        set: { updatedPose in reanalyze(with: assessment.view, customPose: updatedPose) }
                    ),
                    image: image,
                    onSave: { updatedPose in
                        reanalyze(with: assessment.view, customPose: updatedPose)
                        showEditLandmarks = false
                    },
                    onCancel: { showEditLandmarks = false }
                )
                .dockAwareSheet()
            }
        }
        .sheet(isPresented: $showDebugView) {
            if let assessment = currentAssessment {
                DeveloperDebugView(assessment: assessment, processingDuration: processingTime)
                    .dockAwareSheet()
            }
        }
    }

    private var sourcePicker: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "figure.stand")
                .font(.system(size: 54, weight: .medium))
                .foregroundStyle(palette.tabPostureActive)
            Text("Choose a standing photo")
                .font(HomeStyle.storyHeading)
                .foregroundStyle(palette.textPrimary)
                .multilineTextAlignment(.center)
            Text("Use a full-body front or side view. Photos are analyzed on this iPhone.")
                .font(HomeStyle.body)
                .foregroundStyle(palette.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            if let errorMessage {
                Text(errorMessage)
                    .font(HomeStyle.metadata)
                    .foregroundStyle(palette.danger)
                    .padding()
                    .background(palette.danger.opacity(0.12), in: RePhasePanelShape())
                    .padding(.horizontal)
            }
            Spacer()
            VStack(spacing: 12) {
                TapButton(action: { showCamera = true }) {
                    Label("Take Standing Photo", systemImage: "camera")
                        .frame(minHeight: 56)
                }
                .buttonStyle(.rePhasePrimary)
                .accessibilityIdentifier("takePhotoButton")

                TapButton(action: { showLibraryPicker = true }) {
                    Label("Choose from Library", systemImage: "photo.on.rectangle")
                        .font(HomeStyle.button)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .foregroundStyle(palette.textPrimary)
                        .homeGlass(opacity: 0.6)
                        .contentShape(RePhasePanelShape())
                }
                .buttonStyle(.tap(.card))
                .accessibilityIdentifier("choosePhotoButton")
            }
            .padding(.horizontal, Metrics.Spacing.screenMargin)
            .padding(.bottom, 28)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func resultScreen(assessment: PostureAssessment, image: UIImage) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                PostureReportView(
                    image: image,
                    pose: assessment.pose,
                    view: assessment.view,
                    measurements: assessment.measurements,
                    horizonContext: assessment.horizonContext,
                    referenceProvider: referenceProvider
                )

                if currentInputSource == .camera, assessment.horizonContext != nil {
                    Toggle("Compensate camera tilt", isOn: Binding(
                        get: { currentAssessment?.horizonContext?.isCompensationApplied ?? false },
                        set: { newValue in
                            currentAssessment?.horizonContext?.isCompensationApplied = newValue
                            reanalyze(with: assessment.view)
                        }
                    ))
                    .padding(.horizontal)
                    .accessibilityIdentifier("compensateCameraTiltToggle")
                } else if currentInputSource == .camera {
                    Text("Camera horizon was unavailable. Measurements use the image axes without tilt compensation.")
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.warning)
                        .padding(.horizontal)
                } else {
                    Text("Camera tilt was not evaluated for library photos.")
                        .font(HomeStyle.metadata)
                        .foregroundStyle(palette.textSecondary)
                        .padding(.horizontal)
                }

                HStack {
                    Text("View:")
                        .font(HomeStyle.sans(.subheadline, weight: .medium))
                        .foregroundStyle(palette.textPrimary)
                    Picker("View", selection: Binding(
                        get: { assessment.view },
                        set: { reanalyze(with: $0) }
                    )) {
                        ForEach(PostureView.allCases) { view in
                            Text(view.displayName).tag(view)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("postureViewPicker")

                    Spacer()

                    TapButton(action: { showEditLandmarks = true }) {
                        Label("Edit Points", systemImage: "pencil.circle")
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("editLandmarksButton")
                }
                .padding(.horizontal)

                if !assessment.warnings.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Image Quality Warnings", systemImage: "exclamationmark.triangle.fill")
                            .font(HomeStyle.serif(.headline, weight: .medium))
                            .foregroundStyle(palette.warning)
                        ForEach(assessment.warnings, id: \.self) { warning in
                            Text("• " + warning)
                                .font(HomeStyle.metadata)
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                    .padding()
                    .background(palette.warning.opacity(0.1), in: RePhasePanelShape())
                    .padding(.horizontal)
                }

                Text("Measurements are geometric observations from this photo.")
                    .font(HomeStyle.caption)
                    .foregroundStyle(palette.textSubtle)
                    .padding(.horizontal)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Objective Measurements")
                        .font(HomeStyle.sectionHeading)
                        .foregroundStyle(palette.textPrimary)

                    ForEach(assessment.measurements) { measurement in
                        let feedback = MeasurementFeedbackEvaluator().feedback(
                            for: measurement,
                            view: assessment.view,
                            profile: referenceProvider.profile(for: assessment.view)
                        )
                        PostureMeasurementCard(
                            measurement: measurement,
                            feedback: feedback,
                            explanation: MeasurementPresentation.explanation(measurement),
                            reading: MeasurementPresentation.reading(
                                measurement,
                                pose: assessment.pose,
                                view: assessment.view,
                                horizonContext: assessment.horizonContext
                            ),
                            glass: true
                        )
                    }
                }
                .padding(.horizontal)

                HStack(spacing: 12) {
                    TapButton(action: saveCurrentAssessment) {
                        Label("Save Assessment", systemImage: "square.and.arrow.down")
                            .frame(minHeight: HomeStyle.continueButtonHeight)
                    }
                    .buttonStyle(.rePhasePrimary)
                    .accessibilityIdentifier("saveAssessmentButton")

                    TapButton(action: { showDebugView = true }) {
                        Image(systemName: "ladybug")
                            .frame(width: 48, height: 48)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("developerDebugButton")
                }
                .padding(.horizontal)
                .padding(.bottom, 18)
            }
        }
        .scrollIndicators(.hidden)
    }

    @MainActor
    private func loadPhoto(_ item: PhotosPickerItem?) async {
        guard let data = try? await item?.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else {
            if item != nil { errorMessage = "The selected photo could not be opened." }
            return
        }
        processImage(image)
    }

    private func processImage(_ image: UIImage, isCamera: Bool = false, horizonReading: HorizonReading? = nil) {
        let normalizedImage = ImageNormalizer.normalizeToUpright(image)
        guard let cgImage = normalizedImage.cgImage else {
            errorMessage = "The selected photo could not be opened."
            return
        }
        inputImage = normalizedImage
        currentInputSource = isCamera ? .camera : .photoLibrary
        isProcessing = true
        errorMessage = nil
        let startTime = CFAbsoluteTimeGetCurrent()
        let horizonContext: HorizonContext? = {
            guard isCamera, let horizonReading else { return nil }
            return HorizonContext(
                angleDegrees: horizonReading.angleDegrees,
                source: .deviceMotion,
                isCompensationApplied: cameraTiltCompensationEnabled
            )
        }()
        let metadata = ImageMetadata(
            width: CGFloat(cgImage.width),
            height: CGFloat(cgImage.height),
            source: isCamera ? .camera : .photoLibrary
        )
        let requestedView = selectedView == .uncertain ? nil : selectedView

        Task {
            do {
                let assessment = try await service.analyze(
                    in: cgImage,
                    metadata: metadata,
                    selectedView: requestedView,
                    horizonContext: horizonContext
                )
                await MainActor.run {
                    processingTime = CFAbsoluteTimeGetCurrent() - startTime
                    currentAssessment = assessment
                    self.selectedView = assessment.view
                    isProcessing = false
                }
            } catch {
                await MainActor.run {
                    errorMessage = "Failed to process photo: \(error.localizedDescription)"
                    isProcessing = false
                }
            }
        }
    }

    private func reanalyze(with newView: PostureView, customPose: BodyPose? = nil) {
        guard let image = inputImage, let cgImage = image.cgImage else { return }
        let pose = customPose ?? currentAssessment?.pose ?? BodyPose(
            landmarks: [:],
            imageWidth: CGFloat(cgImage.width),
            imageHeight: CGFloat(cgImage.height)
        )
        let metadata = ImageMetadata(
            width: CGFloat(cgImage.width),
            height: CGFloat(cgImage.height),
            source: currentInputSource ?? .photoLibrary
        )
        var updated = PostureAnalyzer().analyze(
            pose: pose,
            imageMetadata: metadata,
            view: newView,
            horizonContext: currentAssessment?.horizonContext
        )
        updated.pose = pose
        currentAssessment = updated
        selectedView = newView
    }

    private func closeCurrentAssessment() {
        showEditLandmarks = false
        showDebugView = false
        currentAssessment = nil
        inputImage = nil
        currentInputSource = nil
        selectedPhotoItem = nil
        processingTime = 0
        errorMessage = nil
        dismiss()
    }

    private func saveCurrentAssessment() {
        guard let assessment = currentAssessment, let image = inputImage else { return }
        guard let appRepositories else {
            errorMessage = "Failed to save assessment: local storage is unavailable."
            return
        }
        do {
            let relativePath = try appRepositories.images.saveImage(image)
            try appRepositories.assessments.save(assessment, imageRelativePath: relativePath)
            closeCurrentAssessment()
        } catch {
            errorMessage = "Failed to save assessment: \(error.localizedDescription)"
        }
    }
}
