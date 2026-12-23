import SwiftUI
@testable import PostureAnalysisApp

enum WorkoutCameraFixtures {
    static let ids: Set<String> = [
        "camera-ready", "camera-active", "camera-paused", "camera-tip",
        "camera-rest-coach-muted", "camera-lost-mic-off", "camera-tilt"
    ]

    @MainActor
    static func screen(frameID: String) -> some View {
        WorkoutCameraDesignFixture(frameID: frameID, shape: .phone, insets: nil)
    }

    /// The same screen on a window of another shape. `insets` stands in for the window's safe area, which the whole
    /// window is drawn under, so the test names it rather than reading the simulator's.
    @MainActor
    /// `picture` is the camera's applied picture, as production hands it to the stage; its synthetic pose is made in the
    /// same aspect so overlays and picture agree.
    static func screen(frameID: String, shape: WindowShape, insets: EdgeInsets,
                       picture: CameraPictureShape = .standard, lead: ExerciseDefinition? = nil,
                       reps: Int = 6) -> some View {
        WorkoutCameraDesignFixture(frameID: frameID, shape: shape, insets: insets, picture: picture,
                                   lead: lead, reps: reps)
    }

    /// The screen in a posture's window, laid out from its chrome as `WorkoutCoachView` does. `lead` replaces the
    /// first exercise and `reps` the six reference reps (the audit's long-name and three-digit variants).
    /// `tooHardOfferIsOpen` is set where the audit draws that offer, whose card replaces the button, and
    /// `questionCardIsOpen` where it draws the effort or bonus card. `direction` is what the screen inherits; the
    /// window it sits in stays as the hardware has it.
    @MainActor
    static func screen(frameID: String, chrome: WindowChrome, lead: ExerciseDefinition? = nil,
                       reps: Int = 6, tooHardOfferIsOpen: Bool = false, questionCardIsOpen: Bool = false,
                       direction: LayoutDirection = .leftToRight,
                       isVoiceOverRunning: @escaping () -> Bool = { false },
                       isSwitchControlRunning: @escaping () -> Bool = { false }, alone: Bool = false,
                       fanStartsOpen: Bool = false,
                       onIntent: @escaping (WorkoutIntent) -> Void = { _ in }) -> some View {
        WorkoutCameraDesignFixture(frameID: frameID, shape: chrome.shape, insets: chrome.safeInsets, chrome: chrome,
                                   lead: lead, reps: reps, tooHardOfferIsOpen: tooHardOfferIsOpen,
                                   questionCardIsOpen: questionCardIsOpen, direction: direction,
                                   isVoiceOverRunning: isVoiceOverRunning,
                                   isSwitchControlRunning: isSwitchControlRunning, alone: alone, fanStartsOpen: fanStartsOpen,
                                   onIntent: onIntent)
    }

    static func viewState(frameID: String, shape: WindowShape = .phone, lead: ExerciseDefinition? = nil,
                          reps: Int = 6, alone: Bool = false) -> WorkoutHUDViewState {
        let press = lead ?? ShoulderPressExercise.definition()
        let row = DumbbellRowExercise.definition()
        let curl = HammerCurlExercise.definition()
        let triceps = TricepsExtensionExercise.definition()
        let exercises = alone ? [press] : [press, row, curl, triceps]
        let plan = WorkoutPlan(name: "Upper Body", items: exercises.map {
            WorkoutPlanItem(id: UUID(), exerciseID: $0.id, sets: 2, targetReps: $0.targetReps)
        })
        var session = WorkoutSession(exercises: exercises, initialExercise: alone ? press.id : nil,
                                     plan: alone ? nil : plan)
        _ = session.handle(.opened, at: 0)
        _ = session.handle(.framingChanged(FramingStatus(isReliable: true, guidance: nil)), at: 1)

        switch frameID {
        case "camera-ready":
            break
        case "camera-rest-coach-muted":
            _ = session.handle(.command(.start), at: 2)
            _ = session.handle(.command(.nextSet), at: 3)
        case "camera-paused":
            _ = session.handle(.command(.start), at: 2)
            addReferenceReps(to: &session, count: reps)
            _ = session.handle(.command(.pause), at: 3)
        default:
            _ = session.handle(.command(.start), at: 2)
            if frameID != "camera-ready" { addReferenceReps(to: &session, count: reps) }
        }

        let now: TimeInterval = frameID == "camera-rest-coach-muted" ? 35 : 4
        let isTilted = frameID == "camera-tilt"
        let hasPose = frameID != "camera-lost-mic-off"
        let activeTip: WorkoutVisualTip? = frameID == "camera-tip"
            ? WorkoutVisualTip(id: 1, kind: .corrective, text: "Press all the way up.")
            : nil
        let visualInputs = WorkoutVisualInputs(session: session, now: now,
                                               isPhoneTilted: isTilted,
                                               activeTip: activeTip,
                                               hasPose: hasPose)
        let visual = WorkoutVisualState.derive(visualInputs)
        let isMicMuted = frameID == "camera-lost-mic-off"
        let micStatus: VoiceStatus = isMicMuted ? .off : .listening
        // The model words the tilt cue by shape; so does the fixture.
        var hudInputs = WorkoutHUDInputs(session: session, visual: visualInputs, voiceCommandsAvailable: !isMicMuted)
        hudInputs.tiltInstruction = PhoneTiltPolicy.message(for: shape)
        let presentation = WorkoutHUDPresenter.derive(hudInputs)

        return WorkoutHUDViewState(
            presentation: presentation,
            visual: visual,
            exercise: WorkoutHUDInputs(session: session, visual: visualInputs,
                                       voiceCommandsAvailable: !isMicMuted).exercise,
            exerciseID: session.exerciseID,
            exerciseOptions: exercises.map { .init(id: $0.id, displayName: $0.displayName) },
            planName: session.plan?.name,
            isFollowingPlan: session.isFollowingPlan,
            repCount: session.repCount,
            sideReps: session.sideReps,
            currentWeights: [:],
            readings: [:],
            thresholds: [:],
            formReadings: [],
            isPhoneTilted: isTilted,
            micStatus: micStatus,
            isMicMuted: isMicMuted,
            heardPhrase: nil,
            isCoachMuted: frameID == "camera-rest-coach-muted",
            showsMeasurements: false
        )
    }

    private static func addReferenceReps(to session: inout WorkoutSession, count: Int = 6) {
        for rep in 1...max(1, count) {
            let time = 2 + Double(rep) * (count > 6 ? 0.005 : 0.1)
            _ = session.handle(.repCompleted(RepEvent(epoch: session.analyzerEpoch,
                                                       timestamp: time,
                                                       sides: [.left, .right])), at: time)
        }
    }

    static func overlay(picture: CameraPictureShape = .standard) -> WorkoutOverlayState {
        // The standard picture keeps the fixture's long-standing size so existing goldens hold.
        let size: CGSize
        switch picture {
        case .standard: size = CGSize(width: 390, height: 360)
        case .tall: size = CGSize(width: 360, height: 480)
        case .wide: size = CGSize(width: 480, height: 360)
        }
        let locations: [LandmarkType: CGPoint] = [
            .nose: CGPoint(x: 0.5, y: 0.91),
            .neck: CGPoint(x: 0.5, y: 0.79),
            .leftShoulder: CGPoint(x: 0.32, y: 0.72),
            .rightShoulder: CGPoint(x: 0.68, y: 0.72),
            .leftElbow: CGPoint(x: 0.27, y: 0.52),
            .rightElbow: CGPoint(x: 0.73, y: 0.52),
            .leftWrist: CGPoint(x: 0.34, y: 0.34),
            .rightWrist: CGPoint(x: 0.66, y: 0.34),
            .root: CGPoint(x: 0.5, y: 0.36),
            .leftHip: CGPoint(x: 0.42, y: 0.37),
            .rightHip: CGPoint(x: 0.58, y: 0.37)
        ]
        let poseLandmarks = Dictionary(uniqueKeysWithValues: locations.map { type, point in
            (type, Landmark(type: type,
                            normalizedLocation: point,
                            imageLocation: CGPoint(x: point.x * size.width, y: point.y * size.height),
                            confidence: 1))
        })
        let pose = BodyPose(landmarks: poseLandmarks, imageWidth: size.width, imageHeight: size.height)
        let joints = locations.mapValues { OverlayJoint(location: $0, isStale: false) }
        return WorkoutOverlayState(imageSize: size,
                                   joints: joints,
                                   segments: ShoulderPressExercise.definition().focusSegments,
                                   endPositionSides: [],
                                   pose: pose)
    }

    static func tip() -> CoachingTip {
        CoachingTip(id: 1, cue: .corrective(.init(rawValue: "press.full_extension"),
                                             "Press all the way up.", trigger: .perRep,
                                             priority: 1, joints: [.leftElbow, .rightElbow]))
    }
}

@MainActor
private struct WorkoutCameraDesignFixture: View {
    let frameID: String
    let shape: WindowShape
    /// Nil keeps the window's own safe area; set, the fixture draws under it and applies these instead.
    let insets: EdgeInsets?
    var picture: CameraPictureShape = .standard
    /// Set, the layout comes from this chrome fitted to the window, as in the app.
    var chrome: WindowChrome?
    var lead: ExerciseDefinition?
    var reps = 6
    var tooHardOfferIsOpen = false
    var questionCardIsOpen = false
    var direction = LayoutDirection.leftToRight
    var isVoiceOverRunning: () -> Bool = { false }
    var isSwitchControlRunning: () -> Bool = { false }
    /// One exercise and no plan.
    var alone = false
    var fanStartsOpen = false
    var onIntent: (WorkoutIntent) -> Void = { _ in }

    @State private var hudRects: [CGRect] = []

    private var state: WorkoutHUDViewState {
        var state = WorkoutCameraFixtures.viewState(frameID: frameID, shape: shape, lead: lead, reps: reps,
                                                      alone: alone)
        state.tooHardOfferIsOpen = tooHardOfferIsOpen
        return state
    }
    private var exercise: ExerciseDefinition { lead ?? ShoulderPressExercise.definition() }
    private var overlay: WorkoutOverlayState { WorkoutCameraFixtures.overlay(picture: picture) }
    private var metrics: GuideMetrics { GuideMetrics(upperArm: 82, forearm: 72) }
    /// Held back until the HUD's measured rects have arrived, so the tip is always placed against the real exclusions
    /// and never keeps a slot chosen while they were still empty.
    private var coachingTip: CoachingTip? {
        frameID == "camera-tip" && !hudRects.isEmpty ? WorkoutCameraFixtures.tip() : nil
    }

    var body: some View {
        if let insets {
            GeometryReader { window in
                let local = CGSize(width: window.size.width - insets.leading - insets.trailing,
                                   height: window.size.height - insets.top - insets.bottom)
                stage(in: local, insets: insets, window: window.size)
                    .frame(width: local.width, height: local.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .offset(x: insets.leading, y: insets.top)
            }
            .ignoresSafeArea()
            .environment(\.motionPolicy, .reduced)
        } else {
            GeometryReader { geometry in
                stage(in: geometry.size, insets: geometry.safeAreaInsets, window: nil)
            }
            .environment(\.motionPolicy, .reduced)
        }
    }

    private func stage(in size: CGSize, insets: EdgeInsets, window: CGSize?) -> some View {
        let full = window ?? CGSize(width: size.width + insets.leading + insets.trailing,
                                    height: size.height + insets.top + insets.bottom)
        let layout = chrome.map { WorkoutHUDLayout.make(chrome: $0.fitted(size: full, safeInsets: insets, shape: shape)) }
            ?? WorkoutHUDLayout.make(size: full, safeInsets: insets, shape: shape)
        let region = layout.regions(in: size).stage
        return ZStack {
            WorkoutStageView(visual: state.visual,
                             exercise: exercise,
                             overlay: overlay,
                             ghostFitOverlay: overlay,
                             guideMetrics: metrics,
                             thresholds: state.thresholds,
                             holdProgress: { nil },
                             tip: coachingTip,
                             // Measured on the screen, placed on the stage, as WorkoutCoachView does.
                             hudRects: WorkoutHUDLayout.onStage(hudRects, stage: region),
                             tipProtectedRects: { size in
                                 WorkoutTipLayout.protectedRects(
                                     pose: overlay.pose,
                                     envelope: WorkoutTipLayout.envelopeRect(exercise.motionEnvelope,
                                                                            overlay: overlay,
                                                                            metrics: metrics,
                                                                            containerSize: size),
                                     containerSize: size)
                             },
                             picture: picture,
                             pictureAspect: CameraCapturePlan.aspectRatio(of: picture, angle: CameraRotation.ordinaryAngle)) {
                CameraPreviewPattern().ignoresSafeArea()
            }
            .placed(in: region)

            WorkoutCameraScreen(state: state,
                                scheduler: ManualScheduler(clock: ManualClock()),
                                isVoiceOverRunning: isVoiceOverRunning,
                                isSwitchControlRunning: isSwitchControlRunning,
                                layout: layout,
                                questionCardIsOpen: questionCardIsOpen,
                                fanStartsOpen: fanStartsOpen,
                                onIntent: onIntent)
                .environment(\.layoutDirection, direction)
        }
        .coordinateSpace(name: WorkoutCoachView.coordinateSpace)
        .onPreferenceChange(WorkoutHUDRects.self) { hudRects = $0 }
    }
}

@MainActor
private struct CameraPreviewPattern: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)),
                         with: .color(Color(hex: 0x1A1720)))
            var offset = -size.height
            while offset <= size.width {
                var stripe = Path()
                stripe.move(to: CGPoint(x: offset, y: size.height))
                stripe.addLine(to: CGPoint(x: offset + size.height, y: 0))
                context.stroke(stripe,
                               with: .color(Color(hex: 0x24202C)),
                               lineWidth: 10)
                offset += 28.284
            }
        }
    }
}
