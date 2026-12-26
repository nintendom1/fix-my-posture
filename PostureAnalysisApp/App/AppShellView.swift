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
                    .transition(.blurFade)
                    .zIndex(1)
            }
            if environment.opening.isActive {
                OpeningOverlay(model: environment.opening)
                    .transition(.blurFade)
                    .zIndex(2)
            }
        }
        // Above the whole stack, so the overlays' buttons sound too, not only the tab shell's.
        .environment(\.playCue, PlayCueAction { [weak environment] in environment?.audioDirector.play($0) })
        .modifier(ShellMotionModifier())
        .readsWindowShape()
        .environment(\.openingModel, environment.opening)
        .animation(overlayFade, value: router.isStoryOpen)
        .animation(overlayFade, value: environment.opening.isActive)
    }

    /// Overlays blur in and out over a quarter second; Reduce Motion shortens that to 0.2 s.
    private var overlayFade: Animation {
        .easeOut(duration: reduceMotion ? Motion.reducedDuration : Motion.overlayDuration)
    }

    private var tabShell: some View {
        TabView(selection: selectionBinding) {
            ForEach(AppTab.allCases) { tab in
                tabStack(tab)
                    .modifier(TabChangeModifier(tab: tab, selected: router.selectedTab))
                    .tabItem {
                        Label {
                            Text(tab.title)
                        } icon: {
                            // The tab bar fills every symbol by default; only the selected one should be filled.
                            Image(material: tab.materialIcon)
                                .environment(\.symbolVariants, tab == router.selectedTab ? .fill : .none)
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
        .onChange(of: router.selectedTab) { _, tab in
            environment.adaptiveInvitation.selectedTabDidChange(to: tab)
            guard !reduceMotion, let index = AppTab.allCases.firstIndex(of: tab) else { return }
            // After this update, so the bar already shows the filled symbol.
            Task { @MainActor in TabBarBounce.bounceItem(at: index) }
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

    /// A tab's navigation stack. Settings brings its own, because its pages are not app routes.
    @ViewBuilder
    private func tabStack(_ tab: AppTab) -> some View {
        if tab == .settings {
            SettingsTab(environment: environment)
        } else {
            NavigationStack(path: pathBinding(for: tab)) {
                tabRoot(tab)
                    .navigationDestination(for: AppRoute.self, destination: destination(for:))
            }
        }
    }

    @ViewBuilder
    private func tabRoot(_ tab: AppTab) -> some View {
        ZStack {
            HomeBackground()
            screen(for: tab)
        }
    }

    /// A tab's screen, shared by the tab's root and the route that pushes the same screen.
    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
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
        case .settings:
            // `tabStack` shows it.
            EmptyView()
        }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .train:
            screen(for: .train)
        case .routines:
            screen(for: .routines)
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
            screen(for: .progress)
        case .history:
            HistoryRouteView(viewModel: environment.makeHistoryViewModel())
        case .posture:
            screen(for: .posture)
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
            screen(for: .settings)
        }
    }

    @ViewBuilder
    private func fullScreenDestination(for route: AppRoute) -> some View {
        switch route {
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

    private var selectionBinding: Binding<AppTab> {
        Binding(
            get: { router.selectedTab },
            // Only a tap on the dock sounds. A button that changes the tab has already played its own cue.
            set: { tab in
                if tab != router.selectedTab { environment.audioDirector.play(.tabSwitch) }
                router.select(tab)
            }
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
}

/// The incoming tab's own change (`ShellMotion`). The stock `TabView` animates nothing, and the tab is kept (not
/// rebuilt), so scroll positions and open screens survive. The motion starts only once the screen has been laid out and
/// drawn, so a slow first frame delays it instead of using it up. The tab takes touches at once, a new selection starts
/// again, and at rest the values are exactly opacity 1 and blur 0.
struct TabChangeModifier: ViewModifier {
    let tab: AppTab
    let selected: AppTab
    /// Tests: called when the motion starts.
    var onStart: () -> Void = {}
    @Environment(\.motionPolicy) private var motionPolicy
    @State private var arrival = TabArrival()
    @State private var slide = PageSlide()

    func body(content: Content) -> some View {
        let now = arrival.following(motionPolicy)
        content
            .modifier(TabMotionEffect(progress: now.isShown ? 1 : 0, blur: now.blur))
            // The pages' own ground, under the arriving one. It belongs in the tab: the system's page under each tab is
            // opaque white, and would flash. It is wider than the screen, so the slide uncovers no edge.
            .background { HomeBackground().scaleEffect(x: 1.1) }
            .background { PageSlide.Probe(slide: slide) }
            .onChange(of: selected) { old, new in
                slide.stop()
                if old == tab { arrival.leave() }
                guard new == tab else { return }
                let order = AppTab.allCases
                arrival.arrive(
                    offset: ShellMotion.incomingOffset(
                        from: order.firstIndex(of: old) ?? 0,
                        to: order.firstIndex(of: new) ?? 0,
                        reduced: motionPolicy == .reduced
                    ),
                    blur: ShellMotion.incomingBlur(reduced: motionPolicy == .reduced)
                )
            }
            // The fade and blur follow the setting by themselves; a slide on its way does not.
            .onChange(of: motionPolicy) { if motionPolicy == .reduced { slide.stop() } }
            // Cancelled and run again by a new selection, and run again if the screen comes back.
            .task(id: arrival.generation) {
                guard selected == tab, !arrival.isShown else { return }
                let generation = arrival.generation
                await DrawnFrame.wait()
                guard !Task.isCancelled else { return }
                withAnimation(.linear(duration: ShellMotion.tabChangeDuration)) {
                    arrival.screenWasDrawn(generation)
                }
                slide.start(from: arrival.following(motionPolicy).offset)
                onStart()
            }
    }
}

/// Draws `ShellMotion.values` as SwiftUI moves `progress` from 0 to 1.
private struct TabMotionEffect: ViewModifier, Animatable {
    var progress: Double
    let blur: Double

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let values = ShellMotion.values(at: progress, blur: blur)
        content.blur(radius: values.blur).opacity(values.opacity)
    }
}

/// Slides a tab's page as it is drawn, and nothing else. An `.offset` moves the page itself: beside the Duo's strip its
/// distance to the strip changed, so the system fitted its content anew in every frame and it looked squeezed. An
/// animation of the layer leaves the page where it is, for layout and for touches.
@MainActor
final class PageSlide {
    static let key = "tabSlide"
    private weak var probe: UIView?

    func start(from offset: Double) {
        stop()
        guard offset != 0, let layer = page?.layer else { return }
        let steps = 30
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = (0...steps).map { ShellMotion.slide(at: Double($0) / Double(steps), offset: offset) }
        animation.duration = ShellMotion.tabChangeDuration
        layer.add(animation, forKey: Self.key)
    }

    func stop() { page?.layer.removeAnimation(forKey: Self.key) }

    /// The view of the controller that shows this tab: the page without the tab bar.
    private var page: UIView? {
        var responder: UIResponder? = probe
        while let current = responder, !(current is UIViewController) { responder = current.next }
        return (responder as? UIViewController)?.viewIfLoaded
    }

    /// An empty view in the page, to find it by.
    struct Probe: UIViewRepresentable {
        let slide: PageSlide

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            return view
        }

        func updateUIView(_ view: UIView, context: Context) { slide.probe = view }
    }
}

/// Waits until the screen has been drawn. A display link only fires once the main thread is free, after the layout and
/// its commit; the second frame leaves room for that first drawing to reach the glass.
@MainActor
private final class DrawnFrame: NSObject {
    private var remaining = 2
    private var done: CheckedContinuation<Void, Never>?

    static func wait() async {
        await withCheckedContinuation { continuation in
            let frame = DrawnFrame()
            frame.done = continuation
            // The link keeps `frame` alive until it is invalidated.
            CADisplayLink(target: frame, selector: #selector(tick)).add(to: .main, forMode: .common)
        }
    }

    @objc private func tick(_ link: CADisplayLink) {
        remaining -= 1
        guard remaining == 0 else { return }
        link.invalidate()
        done?.resume()
    }
}

/// Makes the motion policy follow the system's Reduce Motion setting (and the DEBUG bridge's `reduceMotion` option).
private struct ShellMotionModifier: ViewModifier {
    @Environment(\.effectiveReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.environment(\.motionPolicy, MotionPolicy.resolve(reduceMotion: reduceMotion))
    }
}

/// The Settings tab. A view of its own, so its view model is not made before the tab is first shown.
private struct SettingsTab: View {
    let environment: AppEnvironment

    var body: some View { SettingsScreen(viewModel: environment.settingsViewModel) }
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
