import AdaptiveTraining
import SwiftUI
import UIKit

/// What the coach does with a workout's record when it closes or ends. It is the one place that decides, so Close and
/// End Workout can't disagree.
@MainActor
enum WorkoutCoachHistory {
    /// The record of what was done, or nil when no set finished. A presentation that opted out of history
    /// (`savesHistory` false, such as a calibration sample) still gets the record back to show, but nothing is written
    /// to history and reminders aren't told. Otherwise the record is saved and reminders are told, as for any workout.
    @discardableResult
    static func save(session: WorkoutSession, startedAt: Date, endedAt: Date, workoutID: UUID, savesHistory: Bool,
                     history: (any WorkoutHistoryRepository)?, preferences: any AppPreferencesStoring,
                     reminders: (any WorkoutReminderReconciliation)?,
                     story: (any StoryWorkoutSink)? = nil, items: [FinishedWorkoutItem] = [],
                     onCommitted: (@MainActor (WorkoutRecord) -> Void)? = nil) -> WorkoutRecord? {
        guard let record = WorkoutRecord(session: session, startedAt: startedAt, endedAt: endedAt, id: workoutID) else {
            return nil
        }
        guard savesHistory, let history else { return record }
        do {
            try WorkoutHistorySaver.save(record, using: history, preferences: preferences)
            // Reminder work is queued, so it reads the story after the line below has counted this workout.
            reminders?.workoutSaved(record, fromStory: story?.isStoryWorkoutRunning ?? false)
            story?.workoutSaved(StoryWorkoutFacts(record: record, items: items))
            onCommitted?(record)
        } catch {
            // A failed history save is retried only through the existing workout flow.
        }
        return record
    }

    /// Saves through the same commit path as the view and forwards a successful commit to its concrete model.
    @discardableResult
    static func save(session: WorkoutSession, startedAt: Date, endedAt: Date, workoutID: UUID, savesHistory: Bool,
                     history: (any WorkoutHistoryRepository)?, preferences: any AppPreferencesStoring,
                     reminders: (any WorkoutReminderReconciliation)?, story: (any StoryWorkoutSink)? = nil,
                     notifying model: any WorkoutCoachViewModeling) -> WorkoutRecord? {
        save(session: session, startedAt: startedAt, endedAt: endedAt, workoutID: workoutID,
             savesHistory: savesHistory, history: history, preferences: preferences, reminders: reminders,
             story: story, items: (model as? WorkoutCoachModel)?.storyWorkoutItems() ?? [],
             onCommitted: { record in (model as? WorkoutCoachModel)?.historyDidCommit(record) })
    }

    /// Finalizes adaptive evidence before it asks for the record end time, then uses the same successful-save path.
    @discardableResult
    static func save(session: WorkoutSession, startedAt: Date, endedAt: () -> Date, workoutID: UUID,
                     savesHistory: Bool, history: (any WorkoutHistoryRepository)?,
                     preferences: any AppPreferencesStoring, reminders: (any WorkoutReminderReconciliation)?,
                     story: (any StoryWorkoutSink)? = nil,
                     notifying model: any WorkoutCoachViewModeling) -> WorkoutRecord? {
        (model as? WorkoutCoachModel)?.finalizeEvidenceBeforeSave()
        return save(session: session, startedAt: startedAt, endedAt: endedAt(), workoutID: workoutID,
                    savesHistory: savesHistory, history: history, preferences: preferences,
                    reminders: reminders, story: story, notifying: model)
    }
}

/// Workout Coach (Beta): mirrored selfie preview, focus-joint overlay, rep counter, and spoken coaching.
struct WorkoutCoachView: View {
    static let coordinateSpace = "workoutOverlay"

    /// False for a calibration sample: it is a tiny trial of a rung, not a workout, so closing or ending it writes
    /// nothing to history and tells no reminder. Evidence is recorded either way.
    let savesHistory: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.effectiveReduceMotion) private var reduceMotion
    @Environment(\.appRepositories) private var appRepositories
    @Environment(\.appRouter) private var appRouter
    @Environment(\.preferences) private var preferences
    @Environment(\.workoutReminderReconciliation) private var workoutReminderReconciliation
    @Environment(\.appNow) private var appNow
    @Environment(\.storyWorkoutSink) private var storyWorkoutSink
    @Environment(\.windowShape) private var windowShape
    @Environment(\.windowChrome) private var windowChrome
    /// What an ordinary iPhone's workout draws in. On a foldable this turns dark with the status bar request below.
    @Environment(\.colorScheme) private var inheritedScheme
    @Environment(\.isHalfFolded) private var isHalfFolded
    @State private var model: any WorkoutCoachViewModeling
    /// Open the Voice Commands help once the guide finishes dismissing.
    @State private var showVoiceCommandsAfterGuide = false
    /// Top and bottom HUD frames, which tips keep clear of.
    @State private var hudRects: [CGRect] = []
    @State private var skipCardIsOpen = false
    @State private var startedAt = Date()
    /// `startedAt` is re-read from the app's clock once, when the screen first appears.
    @State private var startStamped = false
    @State private var historySaved = false
    @State private var planCompletionRecord: WorkoutRecord?
    @State private var finishedRecord: WorkoutRecord?

    init(model: any WorkoutCoachViewModeling, savesHistory: Bool = true) {
        _model = State(initialValue: model)
        self.savesHistory = savesHistory
    }

    static func activity(for phase: ScenePhase) -> WorkoutAppActivity {
        switch phase {
        case .background: return .background
        case .inactive: return .inactive
        default: return .active
        }
    }

    /// The two ways to the light full-screen "Workout complete" page. A single exercise's small card is neither.
    enum FinishPage: Equatable { case endedByHand, planFinished }

    /// Decides both where the page is drawn and that the clock turns dark over it.
    static func finishPage(_ model: any WorkoutCoachViewModeling) -> FinishPage? {
        if model.session.phase == .ended { return model.session.endedAfterCompletion ? nil : .endedByHand }
        let planFinished = model.showsCompletionCard && model.session.plan != nil && model.session.isFollowingPlan
        return planFinished ? .planFinished : nil
    }

    /// The scheme that colours a foldable's clock and battery; nil leaves an ordinary iPhone as it is.
    static func statusBarScheme(shape: WindowShape, model: any WorkoutCoachViewModeling) -> ColorScheme? {
        guard shape != .phone else { return nil }
        let lightPage = model.isGuidePresented || model.isHelpPresented || finishPage(model) != nil
        return lightPage ? .light : .dark
    }

    var body: some View {
        content
            // A foldable's clock and battery are light over the camera and dark over a light page. The content is
            // pinned light below, and the request ends with the workout.
            .preferredColorScheme(Self.statusBarScheme(shape: windowShape, model: model))
    }

    private var content: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch model.cameraStatus {
            case .notAuthorized:
                unauthorizedView
            case .failed(let message):
                failureView(message: message)
            default:
                workoutContent
            }

            // A manually ended workout shows its saved record; finishing a plan shows the same
            // completion screen before the workout is ended.
            if Self.finishPage(model) == .endedByHand {
                WorkoutCompleteScreen(
                    viewModel: WorkoutCompleteViewModel(record: displayCompletionRecord(), router: appRouter),
                    onDone: close
                )
            }
        }
        .onChange(of: isHalfFolded, initial: true) { _, folded in model.isHalfFolded = folded }
        .onChange(of: windowShape, initial: true) { _, shape in model.windowShape = shape }
        .onAppear {
            if !startStamped {
                startStamped = true
                startedAt = appNow()
            }
            // Hands-free use depends on the screen staying awake.
            UIApplication.shared.isIdleTimerDisabled = true
            // A first-time guide opens before capture, so no permission prompt covers it.
            presentGuideIfUnseen()
            model.onAppear(isApplicationActive: scenePhase != .background)
            if scenePhase == .inactive { model.setApplicationActivity(.inactive) }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            model.onDisappear()
        }
        .onChange(of: scenePhase) { _, phase in
            model.setApplicationActivity(Self.activity(for: phase))
        }
        .onChange(of: model.session.exerciseID) { _, _ in
            presentGuideIfUnseen()
        }
        .onChange(of: model.session.phase) { _, phase in
            if phase == .exerciseComplete, model.session.plan != nil, model.session.isFollowingPlan {
                planCompletionRecord = completionRecord()
            }
            guard phase == .ended else { return }
            saveHistory()
            if model.session.endedAfterCompletion { close() }
        }
        .sheet(isPresented: Binding(get: { model.isGuidePresented },
                                    set: { routeIntent($0 ? .showGuide : .hideGuide) }),
               onDismiss: guideDismissed) {
            if let exercise = model.session.exercise {
                ExerciseGuideView(
                    exercise: exercise,
                    hasStarted: model.hasOpened,
                    isSpeaking: model.isCoachSpeaking,
                    onReadAloud: { routeIntent(.readGuideAloud) },
                    onStopReading: { routeIntent(.stopSpeaking) },
                    onShowVoiceCommands: {
                        showVoiceCommandsAfterGuide = true
                        routeIntent(.hideGuide)
                    },
                    onDone: { routeIntent(.hideGuide) },
                    sheetCornerRadius: 32,
                    sheetShowsGrabber: false
                )
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: Binding(get: { model.isHelpPresented },
                                    set: { routeIntent($0 ? .showVoiceHelp : .hideVoiceHelp) })) {
            VoiceCommandsHelpView(
                sections: VoiceCommandHelp.sections(exercises: model.exercises, includesMarkers: model.isRecording),
                suggestions: VoiceCommandHelp.entries(for: model.session.suggestedCommands, exercises: model.exercises),
                micStatus: model.micStatus,
                isMicMuted: model.isMicMuted,
                isCoachMuted: model.isCoachMuted,
                onSetMicMuted: { routeIntent(.setMicrophoneMuted($0)) },
                onSetCoachMuted: { routeIntent(.setCoachMuted($0)) },
                progressLine: model.hud.presentation.progressLine,
                onRetry: { routeIntent(.retryVoice) },
                onOpenSettings: { routeIntent(.openSettings) },
                onDone: { routeIntent(.hideVoiceHelp) }
            )
            .presentationDetents([.large])
            .fullWidthSheet(background: RePhaseColors.porcelain, cornerRadius: 32, showsGrabber: false)
        }
        .environment(\.colorScheme, windowShape == .phone ? inheritedScheme : .light)
        // The app's cue player is silent during a workout, so taps here sound through the workout's own audio. It
        // reads the model when a button is tapped, and stays quiet while the coach is speaking.
        .environment(\.playCue, PlayCueAction { [model, preferences] cue in
            WorkoutTapCuePlayer.shared.play(cue, isCoachSpeaking: model.isCoachSpeaking, preferences: preferences)
        })
    }

    private var workoutContent: some View {
        GeometryReader { geo in
            let layout = hudLayout(for: geo)
            let stage = layout.regions(in: geo.size).stage
            ZStack {
                AppliedCameraPicture(session: model.captureSession) { picture, aspect in
                    WorkoutStageView(visual: model.hud.visual,
                                     exercise: model.session.exercise,
                                     overlay: model.overlay,
                                     ghostFitOverlay: model.ghostFitOverlay,
                                     guideMetrics: model.guideMetrics,
                                     thresholds: model.hud.thresholds,
                                     holdProgress: { model.startHoldProgress() },
                                     tip: model.activeTip,
                                     // Measured on the screen; tips are placed on the stage, which may start elsewhere.
                                     hudRects: WorkoutHUDLayout.onStage(hudRects, stage: stage),
                                     tipProtectedRects: { tipProtectedRects(in: $0) },
                                     picture: picture,
                                     pictureAspect: aspect,
                                     ghostClear: layout.ghostClear(in: geo.size)) {
                        if let captureSession = model.captureSession {
                            RealtimeCameraPreview(session: captureSession, isMirrored: true)
                                .allowsHitTesting(false)
                        }
                    }
                }
                .placed(in: stage)

                WorkoutCameraScreen(state: model.hud,
                                    endNotice: WorkoutEndNotice.message(for: model.session, savesHistory: savesHistory,
                                                                        hasOpenQuestion: model.effortCard != nil),
                                    layout: layout,
                                    questionCardIsOpen: model.effortCard != nil || model.bonusOffer != nil,
                                    openOverlays: overlaysOverTheCamera,
                                    onIntent: sendHUDIntent)
                    // A split's and a book's card opens beside the buttons, so an open skip card stands above it.
                    .zIndex(skipCardIsOpen && layout.placesElements ? 1 : 0)

                // Over the camera but clear of the bottom controls, so the next set can start while it is open.
                // The three question cards fade on opacity: blurring them over the live preview costs more than it shows.
                if let card = model.effortCard {
                    EffortCardView(state: card, showsVoiceHint: model.micStatus.isUsable,
                                   onAdjust: { model.adjustEffortAmount(by: $0) },
                                   onRate: { model.rateEffort($0) },
                                   onSkip: { model.skipEffort() },
                                   layout: layout)
                        .transition(.opacity)
                }

                // The same place as the effort card, for after an Easy rating.
                if let offer = model.bonusOffer {
                    BonusOfferView(state: offer, showsVoiceHint: model.micStatus.isUsable,
                                   onAccept: { model.acceptBonus() },
                                   onDecline: { model.declineBonus() },
                                   layout: layout)
                        .transition(.opacity)
                }

                // During a set, above the bottom controls. It never covers them and never stops the set.
                if let offer = model.tooHardOffer {
                    TooHardOfferView(state: offer,
                                     onStopHere: { model.stopHere() },
                                     onEasierVersion: { model.takeEasierVersion() },
                                     onDismiss: { model.dismissTooHardOffer() },
                                     layout: layout)
                        .transition(.opacity)
                }

                if model.showsCompletionCard {
                    if Self.finishPage(model) == .planFinished {
                        WorkoutCompleteScreen(
                            viewModel: WorkoutCompleteViewModel(record: planCompletionRecord ?? completionRecord(),
                                                               router: appRouter),
                            onDone: endAndSave
                        )
                        .transition(.blurFade)
                    } else {
                        ExerciseCompleteCard(session: model.session,
                                             onAnotherRound: { routeIntent(.anotherRound) },
                                             onChooseExercise: { routeIntent(.changeExercise) },
                                             onEndWorkout: { routeIntent(.endWorkout) })
                            .modifier(WorkoutOverlayRoom(layout: layout))
                            .transition(.blurFade)
                    }
                }

                if model.hud.visual.showsExerciseChooser {
                    ExerciseChooserOverlay(session: model.session, voiceActive: model.session.voiceControlActive,
                                           onSelect: { routeIntent(.chooseExercise($0)) },
                                           onCancel: { routeIntent(.cancelExerciseChange) })
                        .modifier(WorkoutOverlayRoom(layout: layout))
                }
            }
            .coordinateSpace(name: Self.coordinateSpace)
            .onPreferenceChange(WorkoutHUDRects.self) { hudRects = $0 }
            .onPreferenceChange(WorkoutSkipCardIsOpen.self) { skipCardIsOpen = $0 }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: model.showsCompletionCard)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.effortCard?.id)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.bonusOffer?.id)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.tooHardOffer?.id)
        }
    }

    /// The cards, sheets and screens drawn over the camera screen, each with its own name.
    private var overlaysOverTheCamera: Set<String> {
        var open: Set<String> = []
        if let card = model.effortCard { open.insert("effort-\(card.id)") }
        if let offer = model.bonusOffer { open.insert("bonus-\(offer.id)") }
        if model.isGuidePresented { open.insert("guide") }
        if model.isHelpPresented { open.insert("help") }
        if model.showsCompletionCard { open.insert("complete") }
        return open
    }

    /// The window's safe area is outside `geo`, so the whole window is its size plus that.
    private func hudLayout(for geo: GeometryProxy) -> WorkoutHUDLayout {
        let insets = geo.safeAreaInsets
        let window = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                            height: geo.size.height + insets.top + insets.bottom)
        return WorkoutHUDLayout.make(chrome: windowChrome.fitted(size: window, safeInsets: insets))
    }

    /// The body and the exercise's motion envelope, computed only while a tip is up.
    private func tipProtectedRects(in size: CGSize) -> [CGRect] {
        guard model.activeTip != nil, let overlay = model.overlay else { return [] }
        let envelope = model.session.exercise.flatMap {
            WorkoutTipLayout.envelopeRect($0.motionEnvelope, overlay: overlay, metrics: model.guideMetrics, containerSize: size)
        }
        return WorkoutTipLayout.protectedRects(pose: overlay.pose, envelope: envelope, containerSize: size)
    }

    /// Done on the completion screen also dismisses the cover, so the record is saved now rather than on the phase
    /// change: the story must have it before it hears that the workout screen closed.
    private func endAndSave() {
        routeIntent(.endWorkout)
        if model.session.phase == .ended { saveHistory() }
    }

    private func close() {
        // Closing without ending still keeps any finished sets.
        saveHistory()
        routeIntent(.closeWorkout)
        dismiss()
    }

    private func routeIntent(_ intent: WorkoutIntent) {
        switch intent {
        case .closeWorkout:
            model.send(intent)
        case .openSettings:
            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        default:
            model.send(intent)
        }
    }

    private func sendHUDIntent(_ intent: WorkoutIntent) {
        if intent == .closeWorkout {
            close()
        } else {
            routeIntent(intent)
        }
    }

    /// Saves what was done once per workout; nothing is saved when no set was finished, or when this presentation
    /// opted out of history. Both Close and End Workout come through here.
    private func saveHistory() {
        guard !historySaved else { return }
        historySaved = true
        finishedRecord = WorkoutCoachHistory.save(
            session: model.session, startedAt: startedAt, endedAt: appNow, workoutID: model.workoutID,
            savesHistory: savesHistory, history: appRepositories?.workoutHistory, preferences: preferences,
            reminders: workoutReminderReconciliation, story: storyWorkoutSink, notifying: model)
    }

    private func displayCompletionRecord() -> WorkoutRecord {
        finishedRecord ?? planCompletionRecord ?? completionRecord()
    }

    private func completionRecord() -> WorkoutRecord {
        let endedAt = appNow()
        return WorkoutRecord(session: model.session, startedAt: startedAt, endedAt: endedAt, id: model.workoutID)
            ?? WorkoutRecord(id: model.workoutID, startedAt: startedAt, endedAt: endedAt,
                             planName: model.session.plan?.name, entries: [])
    }

    // MARK: - Guide

    private func presentGuide() {
        guard model.session.exercise != nil else { return }
        routeIntent(.showGuide)
    }

    private func presentGuideIfUnseen() {
        guard !model.isGuidePresented, let id = model.session.exerciseID,
              !WorkoutGuidePreferences.hasSeen(id, preferences: preferences) else { return }
        presentGuide()
    }

    private func guideDismissed() {
        if let id = model.session.exerciseID { WorkoutGuidePreferences.markSeen(id, preferences: preferences) }
        routeIntent(.hideGuide)
        if showVoiceCommandsAfterGuide {
            showVoiceCommandsAfterGuide = false
            routeIntent(.showVoiceHelp)
        }
    }

    // MARK: - Unauthorized & Failure

    private var unauthorizedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "camera.fill.badge.ellipsis")
                .font(.system(size: 60))
                .foregroundColor(CameraGlass.muted)
            Text("Camera Access Required")
                .font(.title2)
                .bold()
                .foregroundColor(CameraGlass.ink)
            Text("Enable camera access in Settings so the coach can count your reps. Frames are analyzed on this iPhone and never recorded.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundColor(CameraGlass.muted)
                .padding(.horizontal)

            HStack(spacing: 16) {
                TapButton("Open Settings") { routeIntent(.openSettings) }
                .buttonStyle(.borderedProminent)

                TapButton("Close", cue: .menuBack, action: close)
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
            TapButton("Close", cue: .menuBack, action: close)
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .lightMenuScreen()
    }
}

/// Remembers which exercise guides were shown, so returning users go straight to setup.
enum WorkoutGuidePreferences {
    static func hasSeen(_ id: ExerciseID, preferences: any AppPreferencesStoring) -> Bool {
        preferences.guideSeen(for: id.rawValue)
    }

    static func markSeen(_ id: ExerciseID, preferences: any AppPreferencesStoring) {
        preferences.setGuideSeen(true, for: id.rawValue)
    }
}
