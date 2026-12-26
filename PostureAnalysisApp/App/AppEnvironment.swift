import AdaptiveTraining
import Observation
import StoryProgress
import SwiftData
import SwiftUI

/// Where the app keeps its files and settings, and which clock it reads. `.live` is the shipping behavior.
struct AppEnvironmentConfiguration {
    /// Folder for the SwiftData store, persona traces and workout recordings; nil uses the default locations.
    var storeDirectory: URL?
    /// UserDefaults suite for preferences; nil uses `UserDefaults.standard`.
    var preferencesSuiteName: String?
    var clock: () -> Date
    /// Replaces the UserNotifications scheduler; nil uses the real one. The DEBUG agent sandbox sets a silent one.
    var reminderScheduler: (any WorkoutReminderScheduling)?
    /// Folder for assessment photos; nil uses `Documents/AssessmentImages`.
    var imagesDirectory: URL?
    /// Replaces the developer notification-preview sender; nil uses the real one. The DEBUG agent sandbox sets a silent one.
    var previewScheduler: (any NotificationPreviewScheduling)?
    /// True starts Home already settled, with no opening. The DEBUG bridge's `skipOpening` launch option sets it.
    var skipOpening: Bool

    init(storeDirectory: URL? = nil, preferencesSuiteName: String? = nil, clock: @escaping () -> Date = Date.init,
         reminderScheduler: (any WorkoutReminderScheduling)? = nil, imagesDirectory: URL? = nil,
         previewScheduler: (any NotificationPreviewScheduling)? = nil, skipOpening: Bool = false) {
        self.storeDirectory = storeDirectory
        self.preferencesSuiteName = preferencesSuiteName
        self.clock = clock
        self.reminderScheduler = reminderScheduler
        self.imagesDirectory = imagesDirectory
        self.previewScheduler = previewScheduler
        self.skipOpening = skipOpening
    }

    static var live: AppEnvironmentConfiguration { AppEnvironmentConfiguration() }
}

/// Owns the long-lived app services and constructs them once for the SwiftUI scene.
@MainActor
@Observable
final class AppEnvironment {
    let router: AppRouter
    let preferences: any AppPreferencesStoring
    let modelContainer: ModelContainer?
    let repositories: AppRepositories?
    let exerciseCatalog: any ExerciseCatalogProviding
    let workoutCoachFactory: WorkoutCoachFactory
    let workoutReminderCoordinator: WorkoutReminderCoordinator
    let adaptiveTraining: AdaptiveTrainingEngine?
    /// Prepares Today's Session and records effort evidence; nil when persistence is unavailable.
    let adaptiveCoordinator: AdaptiveTrainingCoordinator?
    let adaptiveInvitation: AdaptiveInvitationModel
    let trainHomeViewModel: TrainHomeViewModel
    let routinesViewModel: RoutinesViewModel
    let libraryViewModel: LibraryViewModel
    let progressViewModel: ProgressViewModel
    let postureHomeViewModel: PostureHomeViewModel
    let persistenceError: String?
    /// Loaded once; nil when the app's scenario data set is missing or invalid.
    let notificationScenarioCatalog: NotificationScenarioCatalog?
    let notificationScenarioError: String?
    /// Plain-text record of what the notification code decided and what iOS accepted, for diagnosing the phone.
    let notificationEventLog = FileNotificationEventLog()
    /// Extra Personable copy and art; nil when the data set is missing or invalid.
    let personaContentCatalog: PersonaContentCatalog?
    let personaContentError: String?
    /// Persona decision traces and engagement. Nil for in-memory environments (previews and tests), which keeps the
    /// persona quiet there.
    let personaTraceStore: (any PersonaTraceStoring)?
    /// Developer workout session recordings. Nil for in-memory environments, so previews and tests never record.
    let workoutRecordings: (any WorkoutRecordingStoring)?
    /// Music and interface sounds for the whole app. It stays silent until the shell starts it.
    let audioDirector: AudioDirector
    /// The Home opening: plays on a cold launch only, until it settles or is skipped.
    let opening: OpeningModel
    /// The cycle and day Home shows, read from the saved story.
    let storyHome: any StoryHomeStateProviding
    /// Owns the saved story state.
    let storyKeeper: StoryProgressKeeper
    /// Plays the Continue Story scenes.
    let story: StoryHost

    /// The clock the app reads the current time from.
    let now: () -> Date
    /// Sends developer notification previews.
    private let previewScheduler: any NotificationPreviewScheduling
    /// The defaults store `@AppStorage` bindings read and write; the shell installs it with `defaultAppStorage`, so
    /// they follow the preferences suite instead of `UserDefaults.standard`.
    let appStorageDefaults: UserDefaults

    init(inMemory: Bool = false, configuration: AppEnvironmentConfiguration = .live,
         storyHome: (any StoryHomeStateProviding)? = nil) {
        router = AppRouter()
        now = configuration.clock
        appStorageDefaults = configuration.preferencesSuiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard
        previewScheduler = configuration.previewScheduler ?? UserNotificationPreviewScheduler()
        opening = OpeningModel(playsOnLaunch: !configuration.skipOpening)
        let storyStore: (any StoryStore)? = inMemory
            ? nil
            : FileStoryStore(url: StoryProgressKeeper.storeURL(in: configuration.storeDirectory),
                             clock: { Date() })
        let storyKeeper = StoryProgressKeeper(store: storyStore, now: configuration.clock)
        self.storyKeeper = storyKeeper
        let storyHome = storyHome ?? StoryProgressHomeStateProvider(keeper: storyKeeper)
        self.storyHome = storyHome
        preferences = inMemory
            ? InMemoryPreferences()
            : UserDefaultsPreferences(suiteName: configuration.preferencesSuiteName)
        exerciseCatalog = LiveExerciseCatalog()
        let musicMap = try? MusicMap.load()
        let director = AudioDirector(
            preferences: preferences,
            session: SystemAmbientAudioSession(),
            backend: AudioEngineBackend(map: musicMap),
            map: musicMap
        )
        audioDirector = director
        story = StoryHost(keeper: storyKeeper, audio: director)
        do {
            notificationScenarioCatalog = try NotificationScenarioCatalog.bundled()
            notificationScenarioError = nil
        } catch {
            notificationScenarioCatalog = nil
            notificationScenarioError = error.localizedDescription
        }
        do {
            personaContentCatalog = try PersonaContentCatalog.bundled()
            personaContentError = nil
        } catch {
            personaContentCatalog = nil
            personaContentError = String(describing: error)
        }
        if inMemory {
            personaTraceStore = nil
        } else if let directory = configuration.storeDirectory {
            personaTraceStore = FilePersonaTraceStore(url: directory.appendingPathComponent("persona-traces.json"))
        } else {
            personaTraceStore = FilePersonaTraceStore()
        }
        let workoutRecordings: (any WorkoutRecordingStoring)?
        if inMemory {
            workoutRecordings = nil
        } else if let directory = configuration.storeDirectory {
            workoutRecordings = FileWorkoutRecordingStore(
                directory: directory.appendingPathComponent("Diagnostics", isDirectory: true)
                    .appendingPathComponent("Workouts", isDirectory: true)
            )
        } else {
            workoutRecordings = FileWorkoutRecordingStore()
        }
        self.workoutRecordings = workoutRecordings
        let isAppActive: () -> Bool = { UIApplication.shared.applicationState == .active }

        do {
            let container = try AppModelContainer.make(inMemory: inMemory, storeDirectory: configuration.storeDirectory)
            let repositories: AppRepositories
            if let imagesDirectory = configuration.imagesDirectory {
                repositories = AppRepositories(context: container.mainContext,
                                               images: ImageStoreAdapter(store: ImageStore(directory: imagesDirectory)))
            } else {
                repositories = AppRepositories(context: container.mainContext)
            }
            let reminderCoordinator = WorkoutReminderCoordinator(
                preferences: preferences,
                routines: repositories.routines,
                workoutHistory: repositories.workoutHistory,
                exerciseCatalog: exerciseCatalog,
                router: router,
                scheduler: configuration.reminderScheduler,
                scenarioCatalog: notificationScenarioCatalog,
                eventLog: notificationEventLog,
                now: configuration.clock,
                assessments: repositories.assessments,
                personaCatalog: personaContentCatalog,
                personaTraces: personaTraceStore,
                isAppActive: isAppActive,
                storyVoice: storyKeeper
            )
            storyKeeper.onVoiceInputsChanged = { [weak reminderCoordinator] in reminderCoordinator?.reconcile() }
            modelContainer = container
            self.repositories = repositories
            let adaptiveEngine = AdaptiveTrainingEngine(
                store: repositories.adaptiveTraining,
                builtExerciseIDs: ExerciseVariantBridge().availability(equipment: []).builtExerciseIDs,
                calendar: .current
            )
            let coordinator = AdaptiveTrainingCoordinator(engine: adaptiveEngine, observer: reminderCoordinator)
            adaptiveTraining = adaptiveEngine
            adaptiveCoordinator = coordinator
            adaptiveInvitation = AdaptiveInvitationModel(
                preferences: preferences,
                provider: coordinator,
                router: router,
                now: configuration.clock
            )
            workoutReminderCoordinator = reminderCoordinator
            workoutCoachFactory = WorkoutCoachFactory(
                preferences: preferences,
                exerciseCatalog: exerciseCatalog,
                routines: repositories.routines,
                recordings: workoutRecordings,
                adaptive: coordinator,
                audioHandover: director,
                now: configuration.clock
            )
            trainHomeViewModel = TrainHomeViewModel(
                routines: repositories.routines,
                workoutHistory: repositories.workoutHistory,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router,
                todaySession: coordinator,
                reminderReconciliation: reminderCoordinator,
                storyHome: storyHome,
                now: configuration.clock
            )
            routinesViewModel = RoutinesViewModel(
                routines: repositories.routines,
                workoutHistory: repositories.workoutHistory,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router,
                reminderReconciliation: reminderCoordinator,
                now: configuration.clock
            )
            libraryViewModel = LibraryViewModel(
                workoutHistory: repositories.workoutHistory,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router
            )
            progressViewModel = ProgressViewModel(
                workoutHistory: repositories.workoutHistory,
                assessments: repositories.assessments,
                router: router,
                now: configuration.clock
            )
            postureHomeViewModel = PostureHomeViewModel(
                assessments: repositories.assessments,
                images: repositories.images,
                router: router,
                preferences: preferences
            )
            persistenceError = nil
        } catch {
            modelContainer = nil
            repositories = nil
            adaptiveTraining = nil
            adaptiveCoordinator = nil
            adaptiveInvitation = AdaptiveInvitationModel(
                preferences: preferences,
                provider: nil,
                router: router,
                now: configuration.clock
            )
            let reminderCoordinator = WorkoutReminderCoordinator(
                preferences: preferences,
                routines: nil,
                workoutHistory: nil,
                exerciseCatalog: exerciseCatalog,
                router: router,
                scheduler: configuration.reminderScheduler,
                scenarioCatalog: notificationScenarioCatalog,
                eventLog: notificationEventLog,
                now: configuration.clock,
                personaCatalog: personaContentCatalog,
                personaTraces: personaTraceStore,
                isAppActive: isAppActive,
                storyVoice: storyKeeper
            )
            storyKeeper.onVoiceInputsChanged = { [weak reminderCoordinator] in reminderCoordinator?.reconcile() }
            workoutReminderCoordinator = reminderCoordinator
            workoutCoachFactory = WorkoutCoachFactory(
                preferences: preferences,
                exerciseCatalog: exerciseCatalog,
                routines: nil,
                recordings: workoutRecordings,
                audioHandover: director,
                now: configuration.clock
            )
            trainHomeViewModel = TrainHomeViewModel(
                routines: nil,
                workoutHistory: nil,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router,
                reminderReconciliation: reminderCoordinator,
                storyHome: storyHome,
                now: configuration.clock
            )
            routinesViewModel = RoutinesViewModel(
                routines: nil,
                workoutHistory: nil,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router,
                reminderReconciliation: reminderCoordinator,
                now: configuration.clock
            )
            libraryViewModel = LibraryViewModel(
                workoutHistory: nil,
                exerciseCatalog: exerciseCatalog,
                preferences: preferences,
                router: router
            )
            progressViewModel = ProgressViewModel(
                workoutHistory: nil,
                assessments: nil,
                router: router,
                now: configuration.clock
            )
            postureHomeViewModel = PostureHomeViewModel(
                assessments: nil,
                images: nil,
                router: router,
                preferences: preferences
            )
            persistenceError = error.localizedDescription
        }

        connectStory()

        // The invitation sheet waits for the opening to settle or be skipped.
        let opening = opening
        adaptiveInvitation.isOpeningActive = { [weak opening] in opening?.isActive ?? false }
        opening.onSettled = { [weak adaptiveInvitation] in adaptiveInvitation?.openingDidSettle() }

        let reminderCoordinator = workoutReminderCoordinator
        // A launch from a notification skips the opening: the user came for something.
        WorkoutReminderNotificationBridge.shared.install { [weak reminderCoordinator, weak opening] target in
            opening?.skipForNotification()
            reminderCoordinator?.handleTap(target)
        }
        WorkoutReminderNotificationBridge.shared.installEngagement { [weak reminderCoordinator] event in
            reminderCoordinator?.recordPersonaEngagement(event)
        }
        let trainHome = trainHomeViewModel
        WorkoutReminderNotificationBridge.shared.installTodaySession { [weak reminderCoordinator, weak trainHome, weak opening] in
            guard let reminderCoordinator, let trainHome else { return }
            opening?.skipForNotification()
            Self.openTodaySessionHero(coordinator: reminderCoordinator, trainHome: trainHome)
        }
    }

    /// Gives the story its history and workout launcher, credits anything saved since it last ran, and keeps Home
    /// and Progress in step with it.
    private func connectStory() {
        let storyPreferences = preferences
        story.reminderSettings = { storyPreferences.workoutReminderSettings }
        if let repositories {
            storyKeeper.history = { (try? repositories.workoutHistory.list()) ?? [] }
            story.launcher = StoryWorkoutLauncher(router: router, todaySession: adaptiveCoordinator,
                                                  routines: repositories.routines,
                                                  exerciseCatalog: exerciseCatalog, now: now)
            #if DEBUG
            let preferences = preferences
            story.saveSyntheticRecord = { record in
                try? WorkoutHistorySaver.save(record, using: repositories.workoutHistory, preferences: preferences)
            }
            #endif
            progressViewModel.storyArchive = StoryProgressArchive(keeper: storyKeeper, content: story.content)
            storyKeeper.launch()
        }
        let trainHome = trainHomeViewModel
        let progress = progressViewModel
        storyKeeper.onChange = { [weak trainHome, weak progress] in
            trainHome?.send(.storyChanged)
            progress?.send(.storyChanged)
        }
        trainHome.send(.storyChanged)
    }

    /// Opens the Train root for an adaptive notification tap and re-reads the hero, which may have been drawn on an
    /// earlier day. Reading it issues no prescription. An ignored tap does neither.
    static func openTodaySessionHero(coordinator: WorkoutReminderCoordinator, trainHome: any TrainHomeViewModeling) {
        guard coordinator.handleTodaySessionTap() else { return }
        trainHome.send(.appeared)
    }

    /// One for the whole run, like the other tabs', and made when Settings is first shown.
    @ObservationIgnored private(set) lazy var settingsViewModel = makeSettingsViewModel()

    private func makeSettingsViewModel() -> SettingsViewModel {
        let postureHome = postureHomeViewModel
        let viewModel = SettingsViewModel(
            preferences: preferences,
            router: router,
            reminderManager: workoutReminderCoordinator,
            latestAssessmentID: { postureHome.state.assessments.first?.id },
            notificationPreview: makeNotificationPreviewViewModel(),
            personaDebug: makePersonaDebugViewModel(),
            adaptiveDebug: makeAdaptiveDebugViewModel(),
            workoutRecordings: makeWorkoutRecordingsViewModel(),
            soundDidChange: { [weak self] in self?.audioDirector.preferencesChanged() },
            endStoryWeek: { [weak self] in self?.storyKeeper.resetWeek() },
            advanceStoryDay: { [weak self] in self?.storyKeeper.advanceDay() ?? "" },
            restartStory: { [weak self] in self?.storyKeeper.resetStory() },
            makeCalibration: { [weak self] kind, onFinish in
                self?.makeCalibrationViewModel(kind: kind, onFinish: onFinish)
            }
        )
        if let adaptiveCoordinator {
            viewModel.adaptiveTraining = AdaptiveTrainingSettingsViewModel(
                provider: adaptiveCoordinator,
                openCalibration: { [weak viewModel] kind in viewModel?.openCalibration(kind: kind) }
            )
        }
        return viewModel
    }

    func makePersonaDebugViewModel() -> PersonaDebugViewModel {
        PersonaDebugViewModel(
            catalog: personaContentCatalog,
            loadError: personaContentError,
            provider: workoutReminderCoordinator,
            scheduler: previewScheduler,
            preferences: preferences
        )
    }

    func makeAdaptiveDebugViewModel() -> AdaptiveDebugViewModel {
        let router = router
        var openCalibration: (@MainActor () -> Void)?
        if adaptiveCoordinator != nil { openCalibration = { router.open(.calibration) } }
        return AdaptiveDebugViewModel(provider: adaptiveTraining, todayStarter: adaptiveCoordinator,
                                      openTodaySession: { router.open(.todaySession) },
                                      openCalibration: openCalibration)
    }

    /// The requested calibration's screen state, or nil when persistence is unavailable. It saves nothing until the
    /// screen appears; leaving the screen runs `onFinish`.
    func makeCalibrationViewModel(kind: CalibrationKind,
                                  onFinish: @escaping @MainActor () -> Void) -> CalibrationViewModel? {
        guard let adaptiveCoordinator else { return nil }
        return CalibrationViewModel(coordinator: adaptiveCoordinator, kind: kind, onFinish: onFinish)
    }

    func makeWorkoutRecordingsViewModel() -> WorkoutRecordingsViewModel? {
        workoutRecordings.map { WorkoutRecordingsViewModel(store: $0, preferences: preferences) }
    }

    func makeNotificationPreviewViewModel() -> NotificationPreviewViewModel {
        NotificationPreviewViewModel(
            catalog: notificationScenarioCatalog,
            loadError: notificationScenarioError,
            personaCatalog: personaContentCatalog,
            preferences: preferences,
            scheduler: previewScheduler,
            diagnostics: UserNotificationDiagnosticsProvider(eventLog: notificationEventLog),
            diagnosticsReportURL: FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("notification-diagnostics.txt")
        )
    }

    func makeRoutineDetailViewModel(id: UUID) -> RoutineDetailViewModel {
        RoutineDetailViewModel(
            id: id,
            routines: repositories?.routines,
            workoutHistory: repositories?.workoutHistory,
            exerciseCatalog: exerciseCatalog,
            preferences: preferences,
            router: router,
            reminderReconciliation: workoutReminderCoordinator
        )
    }

    func makeRoutineEditorViewModel(id: UUID?) -> RoutineEditorViewModel {
        RoutineEditorViewModel(
            id: id,
            routines: repositories?.routines,
            exerciseCatalog: exerciseCatalog,
            preferences: preferences,
            router: router,
            reminderReconciliation: workoutReminderCoordinator
        )
    }

    func makeExerciseDetailViewModel(id: ExerciseID) -> ExerciseDetailViewModel {
        ExerciseDetailViewModel(
            id: id,
            exerciseCatalog: exerciseCatalog,
            preferences: preferences,
            router: router
        )
    }

    func makeHistoryViewModel() -> HistoryViewModel {
        HistoryViewModel(repository: repositories?.workoutHistory,
                         exerciseCatalog: exerciseCatalog,
                         preferences: preferences)
    }
}

/// Controls the launch invitation independently of SwiftUI so its snooze and route rules can be tested.
@MainActor
@Observable
final class AdaptiveInvitationModel {
    private(set) var isPresented = false

    private let preferences: any AppPreferencesStoring
    private let provider: (any TodaySessionHeroProviding)?
    private let router: AppRouter
    private let now: () -> Date
    private var opensCalibrationAfterDismissal = false
    /// True while the Home opening is playing. The sheet stays down until it settles, then the held evaluation runs.
    var isOpeningActive: () -> Bool = { false }
    private var evaluationHeldForOpening = false

    init(preferences: any AppPreferencesStoring, provider: (any TodaySessionHeroProviding)?, router: AppRouter,
         now: @escaping () -> Date = Date.init) {
        self.preferences = preferences
        self.provider = provider
        self.router = router
        self.now = now
    }

    func evaluate(now date: Date) {
        if isOpeningActive() {
            evaluationHeldForOpening = true
            isPresented = false
            return
        }
        evaluationHeldForOpening = false
        let status = provider?.status(asOf: date) ?? .nothingOffered
        isPresented = AdaptiveInvitationPolicy.shouldShow(
            status: status,
            snoozedUntil: preferences.adaptiveInvitationSnoozedUntil,
            dismissCount: preferences.adaptiveInvitationDismissCount,
            // Settings counts as full screen: the invitation never covers it.
            isPresentingFullScreen: router.presentedFullScreenRoute != nil || router.selectedTab == .settings,
            now: date
        )
        if !isPresented { opensCalibrationAfterDismissal = false }
    }

    /// The opening settled or was skipped: run the evaluation that was held back.
    func openingDidSettle() {
        guard evaluationHeldForOpening else { return }
        evaluate(now: now())
    }

    /// Hides an open invitation when a full-screen flow starts without scheduling another evaluation when it closes.
    func fullScreenRouteDidChange(to route: AppRoute?) {
        guard route != nil else { return }
        hide()
    }

    /// Hides an open invitation when Settings is chosen, in the same way.
    func selectedTabDidChange(to tab: AppTab) {
        guard tab == .settings else { return }
        hide()
    }

    private func hide() {
        isPresented = false
        opensCalibrationAfterDismissal = false
    }

    /// Closes the invitation. The shell opens calibration from the sheet's on-dismiss callback.
    func accept() {
        guard isPresented else { return }
        isPresented = false
        opensCalibrationAfterDismissal = true
    }

    /// A button tap or interactive dismissal snoozes the invitation for seven days.
    func notNow() {
        guard isPresented else { return }
        let currentDate = now()
        preferences.adaptiveInvitationSnoozedUntil = currentDate.addingTimeInterval(
            TimeInterval(AdaptiveInvitationPolicy.snoozeDays * 24 * 60 * 60)
        )
        if preferences.adaptiveInvitationDismissCount < Int.max {
            preferences.adaptiveInvitationDismissCount += 1
        }
        isPresented = false
        opensCalibrationAfterDismissal = false
    }

    func sheetDidDismiss() {
        guard opensCalibrationAfterDismissal else { return }
        opensCalibrationAfterDismissal = false
        router.open(.calibration)
    }
}

private struct AppRouterEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppRouter? = nil
}

private struct ExerciseCatalogEnvironmentKey: EnvironmentKey {
    static let defaultValue: any ExerciseCatalogProviding = LiveExerciseCatalog()
}

private struct StoryWorkoutSinkEnvironmentKey: EnvironmentKey {
    static let defaultValue: (any StoryWorkoutSink)? = nil
}

private struct AppNowEnvironmentKey: EnvironmentKey {
    static let defaultValue: () -> Date = { Date() }
}

private struct WorkoutCoachFactoryEnvironmentKey: EnvironmentKey {
    static let defaultValue: WorkoutCoachFactory? = nil
}

private struct WorkoutReminderReconciliationEnvironmentKey: EnvironmentKey {
    static let defaultValue: (any WorkoutReminderReconciliation)? = nil
}

extension EnvironmentValues {
    var appRouter: AppRouter? {
        get { self[AppRouterEnvironmentKey.self] }
        set { self[AppRouterEnvironmentKey.self] = newValue }
    }

    var exerciseCatalog: any ExerciseCatalogProviding {
        get { self[ExerciseCatalogEnvironmentKey.self] }
        set { self[ExerciseCatalogEnvironmentKey.self] = newValue }
    }

    /// Hears about every workout saved to history.
    var storyWorkoutSink: (any StoryWorkoutSink)? {
        get { self[StoryWorkoutSinkEnvironmentKey.self] }
        set { self[StoryWorkoutSinkEnvironmentKey.self] = newValue }
    }

    /// The app's clock, which the bridge's sandbox can freeze. Business dates and saved timestamps read it.
    var appNow: () -> Date {
        get { self[AppNowEnvironmentKey.self] }
        set { self[AppNowEnvironmentKey.self] = newValue }
    }

    var workoutCoachFactory: WorkoutCoachFactory? {
        get { self[WorkoutCoachFactoryEnvironmentKey.self] }
        set { self[WorkoutCoachFactoryEnvironmentKey.self] = newValue }
    }

    var workoutReminderReconciliation: (any WorkoutReminderReconciliation)? {
        get { self[WorkoutReminderReconciliationEnvironmentKey.self] }
        set { self[WorkoutReminderReconciliationEnvironmentKey.self] = newValue }
    }
}
