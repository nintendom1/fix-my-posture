import SwiftData
import SwiftUI

struct AppShellView: View {
    let environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    private var router: AppRouter { environment.router }

    /// The tab shell with the Continue Story overlay and then the opening above it. The overlays are views in this
    /// stack rather than covers, so Home can dissolve underneath them.
    var body: some View {
        ZStack {
            tabShell
            if router.isStoryOpen, let openedAt = router.storyOpenedAt {
                ContinueStoryOverlay(
                    openedAt: openedAt,
                    host: environment.story,
                    request: router.storyRequest,
                    onClose: { router.closeStory() }
                )
                    .transition(.opacity)
                    .zIndex(1)
            }
            if environment.opening.isActive {
                OpeningOverlay(model: environment.opening)
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .modifier(ShellMotionModifier())
        .environment(\.openingModel, environment.opening)
        .animation(overlayFade, value: router.isStoryOpen)
        .animation(overlayFade, value: environment.opening.isActive)
    }

    /// Overlays fade in and out over a quarter second; Reduce Motion shortens that to 0.2 s.
    private var overlayFade: Animation {
        .easeOut(duration: reduceMotion ? TimelineMath.reducedFadeDuration : 0.25)
    }

    private var tabShell: some View {
        // The porcelain ground sits behind the tab view so nothing flashes while an incoming tab fades in.
        ZStack {
            RePhaseColors.porcelain.ignoresSafeArea()
            tabView
        }
    }

    private var tabView: some View {
        TabView(selection: selectionBinding) {
            ForEach(AppTab.allCases) { tab in
                NavigationStack(path: pathBinding(for: tab)) {
                    tabRoot(tab)
                        .navigationDestination(for: AppRoute.self, destination: destination(for:))
                }
                .modifier(TabChangeModifier(tab: tab, selected: router.selectedTab))
                .tabItem {
                    Label {
                        Text(tab.title)
                    } icon: {
                        Image(material: tab.materialIcon)
                    }
                }
                .tag(tab)
            }
        }
        .tint(Color(hex: TabBarStyle.design.tintHex(for: router.selectedTab)))
        .fullScreenCover(item: fullScreenRouteBinding) { route in
            fullScreenDestination(for: route)
        }
        .sheet(isPresented: adaptiveInvitationBinding, onDismiss: {
            environment.adaptiveInvitation.sheetDidDismiss()
        }) {
            AdaptiveInvitationSheet(
                onAccept: environment.adaptiveInvitation.accept,
                onNotNow: environment.adaptiveInvitation.notNow
            )
        }
        .environment(\.appRouter, environment.router)
        .environment(\.preferences, environment.preferences)
        .environment(\.appRepositories, environment.repositories)
        .environment(\.exerciseCatalog, environment.exerciseCatalog)
        .environment(\.workoutCoachFactory, environment.workoutCoachFactory)
        .environment(\.workoutReminderReconciliation, environment.workoutReminderCoordinator)
        .environment(\.appNow, environment.now)
        .environment(\.storyWorkoutSink, environment.storyKeeper)
        .environment(\.playCue, PlayCueAction { [weak environment] in environment?.audioDirector.play($0) })
        .defaultAppStorage(environment.appStorageDefaults)
        .modelContainer(environment.modelContainer!)
        .task {
            environment.audioDirector.setArea(router.currentMusicArea)
            environment.audioDirector.start()
            environment.workoutReminderCoordinator.reconcile()
            environment.adaptiveInvitation.evaluate(now: environment.now())
        }
        .onChange(of: router.currentMusicArea) { _, area in
            environment.audioDirector.setArea(area)
        }
        .onChange(of: router.selectedTab) { _, _ in
            environment.audioDirector.play(.tabSwitch)
        }
        .onChange(of: router.isStoryOpen) { _, isOpen in
            if isOpen { environment.audioDirector.play(.storyContinue) }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            environment.storyKeeper.tick()
            environment.story.refreshVisit()
            environment.workoutReminderCoordinator.reconcile()
            environment.adaptiveInvitation.evaluate(now: environment.now())
        }
        .onChange(of: router.presentedFullScreenRoute) { _, route in
            environment.adaptiveInvitation.fullScreenRouteDidChange(to: route)
            if route == nil { environment.story.workoutFlowDidClose() }
        }
    }

    @ViewBuilder
    private func tabRoot(_ tab: AppTab) -> some View {
        ZStack {
            // Home and Routines are reskinned; Progress and Posture keep the dark aura until their packages.
            if tab == .train || tab == .routines {
                HomeBackground()
            } else {
                AuraBackground(tab: auraTab(for: tab))
            }
            switch tab {
            case .train:
                TrainHomeScreen(
                    state: environment.trainHomeViewModel.state,
                    send: environment.trainHomeViewModel.send
                )
            case .routines:
                RoutinesScreen(
                    state: environment.routinesViewModel.state,
                    send: environment.routinesViewModel.send
                )
            case .progress:
                ProgressRouteView(viewModel: environment.progressViewModel)
            case .posture:
                PostureHomeScreen(
                    state: environment.postureHomeViewModel.state,
                    send: environment.postureHomeViewModel.send
                )
            }
        }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .train:
            TrainHomeScreen(
                state: environment.trainHomeViewModel.state,
                send: environment.trainHomeViewModel.send
            )
        case .routines:
            RoutinesScreen(
                state: environment.routinesViewModel.state,
                send: environment.routinesViewModel.send
            )
        case .routine(let id):
            RoutineDetailRouteView(viewModel: environment.makeRoutineDetailViewModel(id: id))
        case .routineEditor(let id):
            RoutineEditorRouteView(viewModel: environment.makeRoutineEditorViewModel(id: id))
        case .library:
            LibraryRouteView(viewModel: environment.libraryViewModel)
        case .exercise(let id):
            ExerciseDetailRouteView(viewModel: environment.makeExerciseDetailViewModel(id: id))
        case .workout:
            Text("Workout camera is presented full screen.")
        case .todaySession:
            Text("Today's Session is presented full screen.")
        case .calibration:
            Text("Finding a starting point is presented full screen.")
        case .workoutComplete:
            Text("Workout complete")
        case .progress:
            ProgressRouteView(viewModel: environment.progressViewModel)
        case .history:
            HistoryRouteView(viewModel: environment.makeHistoryViewModel())
        case .posture:
            PostureHomeScreen(
                state: environment.postureHomeViewModel.state,
                send: environment.postureHomeViewModel.send
            )
        case .postureHistory:
            PostureHistoryScreen(
                state: environment.postureHomeViewModel.state,
                send: environment.postureHomeViewModel.send
            )
        case .assessment(let id):
            AssessmentRouteView(id: id)
        case .livePostureCheck:
            RealtimeCorrectionView()
        case .photoAssessment(let view):
            PhotoAssessmentFlowScreen(initialView: view)
        case .capturePosturePhoto(let view):
            PhotoAssessmentFlowScreen(initialView: view, launchSource: .camera)
        case .importPosturePhoto(let view):
            PhotoAssessmentFlowScreen(initialView: view, launchSource: .library)
        case .settings:
            settingsScreen
        }
    }

    @ViewBuilder
    private func fullScreenDestination(for route: AppRoute) -> some View {
        switch route {
        case .settings:
            settingsScreen
        case .workout(let exerciseID, let routineID):
            WorkoutCoachView(model: environment.workoutCoachFactory.makeWorkout(
                exerciseID: exerciseID,
                routineID: routineID
            ))
        case .todaySession:
            // The session was prepared (and its prescription saved) before this route opened.
            if let launch = environment.adaptiveCoordinator?.preparedLaunch {
                WorkoutCoachView(model: environment.workoutCoachFactory.makeTodaySession(launch: launch))
            }
        case .calibration:
            CalibrationRouteView(viewModel: environment.makeCalibrationViewModel(
                kind: .initial,
                onFinish: { router.dismissFullScreen() }
            ))
        case .livePostureCheck:
            RealtimeCorrectionView()
        default:
            EmptyView()
        }
    }

    private var settingsScreen: some View {
        let environment = self.environment
        let viewModel = SettingsViewModel(
            preferences: environment.preferences,
            router: router,
            reminderManager: environment.workoutReminderCoordinator,
            latestAssessmentID: environment.postureHomeViewModel.state.assessments.first?.id,
            notificationPreview: environment.makeNotificationPreviewViewModel(),
            personaDebug: environment.makePersonaDebugViewModel(),
            adaptiveDebug: environment.makeAdaptiveDebugViewModel(),
            workoutRecordings: environment.makeWorkoutRecordingsViewModel(),
            soundDidChange: { [weak environment] in environment?.audioDirector.preferencesChanged() },
            makeCalibration: { [weak environment] kind, onFinish in
                environment?.makeCalibrationViewModel(kind: kind, onFinish: onFinish)
            }
        )
        if let coordinator = environment.adaptiveCoordinator {
            viewModel.adaptiveTraining = AdaptiveTrainingSettingsViewModel(
                provider: coordinator,
                openCalibration: { [weak viewModel] kind in viewModel?.openCalibration(kind: kind) }
            )
        }
        return SettingsScreen(viewModel: viewModel)
    }

    private var selectionBinding: Binding<AppTab> {
        Binding(
            get: { router.selectedTab },
            set: { router.select($0) }
        )
    }

    private func pathBinding(for tab: AppTab) -> Binding<[AppRoute]> {
        Binding(
            get: { router.path(for: tab) },
            set: { router.setPath($0, for: tab) }
        )
    }

    private var fullScreenRouteBinding: Binding<AppRoute?> {
        Binding(
            get: { router.presentedFullScreenRoute },
            set: { route in
                if route == nil { router.dismissFullScreen() }
                else if let route { router.open(route) }
            }
        )
    }

    private var adaptiveInvitationBinding: Binding<Bool> {
        Binding(
            get: { environment.adaptiveInvitation.isPresented },
            set: { isPresented in
                if !isPresented { environment.adaptiveInvitation.notNow() }
            }
        )
    }

    private func auraTab(for tab: AppTab) -> AuraBackground.Tab {
        switch tab {
        case .train: return .train
        case .routines: return .routines
        case .progress: return .progress
        case .posture: return .posture
        }
    }
}

/// The incoming tab's own change: it fades in over `ShellMotion.tabChangeDuration` and slides `tabChangeOffset` points
/// from the side of the chosen tab (fade only with Reduce Motion). The stock `TabView` animates nothing, and the tab is
/// kept (not rebuilt), so scroll positions and open screens survive. The tab takes touches at once, a new selection
/// restarts the keyframes, and at rest the values are exactly opacity 1 and offset 0, so nothing is left behind.
private struct TabChangeModifier: ViewModifier {
    struct Values {
        var opacity = 1.0
        var xOffset = 0.0
    }

    let tab: AppTab
    let selected: AppTab
    @Environment(\.motionPolicy) private var motionPolicy
    @State private var token = 0
    @State private var startOffset = 0.0

    func body(content: Content) -> some View {
        let start = startOffset
        content
            .keyframeAnimator(initialValue: Values(), trigger: token) { view, values in
                view.opacity(values.opacity).offset(x: values.xOffset)
            } keyframes: { _ in
                KeyframeTrack(\.opacity) {
                    MoveKeyframe(0)
                    LinearKeyframe(1, duration: ShellMotion.tabChangeDuration)
                }
                KeyframeTrack(\.xOffset) {
                    MoveKeyframe(start)
                    CubicKeyframe(0, duration: ShellMotion.tabChangeDuration)
                }
            }
            .onChange(of: selected) { old, new in
                guard new == tab else { return }
                let order = AppTab.allCases
                startOffset = ShellMotion.incomingOffset(
                    from: order.firstIndex(of: old) ?? 0,
                    to: order.firstIndex(of: new) ?? 0,
                    reduced: motionPolicy == .reduced
                )
                token += 1
            }
    }
}

/// Makes the motion policy follow the system's Reduce Motion setting (and the DEBUG bridge's `reduceMotion` option).
private struct ShellMotionModifier: ViewModifier {
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.environment(\.motionPolicy, MotionPolicy.resolve(reduceMotion: reduceMotion))
    }
}

private struct ProgressRouteView: View {
    @State private var viewModel: ProgressViewModel

    init(viewModel: ProgressViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ProgressScreen(viewModel: viewModel)
    }
}

/// Holds the calibration's view model for as long as the route is up. The route builds a new one on every refresh, so
/// only the first is kept, and nothing starts until the screen appears.
private struct CalibrationRouteView: View {
    @State private var viewModel: CalibrationViewModel?

    init(viewModel: CalibrationViewModel?) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        if let viewModel {
            CalibrationScreen(viewModel: viewModel)
        } else {
            CalibrationUnavailableView()
        }
    }
}

private struct HistoryRouteView: View {
    @State private var viewModel: HistoryViewModel

    init(viewModel: HistoryViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        HistoryScreen(viewModel: viewModel)
    }
}

private struct LibraryRouteView: View {
    @State private var viewModel: LibraryViewModel

    init(viewModel: LibraryViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        LibraryScreen(state: viewModel.state, send: viewModel.send)
    }
}

private struct ExerciseDetailRouteView: View {
    @State private var viewModel: ExerciseDetailViewModel

    init(viewModel: ExerciseDetailViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        ExerciseDetailScreen(state: viewModel.state, send: viewModel.send)
    }
}

private struct RoutineEditorRouteView: View {
    @State private var viewModel: RoutineEditorViewModel

    init(viewModel: RoutineEditorViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        RoutineEditorScreen(state: viewModel.state, send: viewModel.send)
    }
}
