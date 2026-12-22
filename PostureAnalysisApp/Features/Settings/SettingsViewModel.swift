import AdaptiveTraining
import Foundation
import Observation
import UIKit

enum SettingsDestination: Hashable {
    case voiceCommandsHelp
    case restPolicy
    case weightUnit
    case workoutReminders
    case cameraAndFraming
    case postureDisplay
    case privacy
    case about
    case acknowledgements
    case developerDiagnostics
    case notificationPreview
    case personaDebug
    case adaptiveDebug
    case workoutRecordings
    case adaptiveTraining
    case calibration
}

enum SettingsHomeSection: Hashable {
    case adaptiveTraining
}

@MainActor
@Observable
final class SettingsViewModel {
    /// Kept by the router, so choosing the selected tab again can return Settings to its root.
    var path: [SettingsDestination] {
        get { router.settingsPath }
        set { router.settingsPath = newValue }
    }

    var spokenCoachingEnabled: Bool {
        didSet { preferences.workoutCoachCoachMuted = !spokenCoachingEnabled }
    }

    var voiceCommandsEnabled: Bool {
        didSet { preferences.workoutCoachMicMuted = !voiceCommandsEnabled }
    }

    var restPolicy: RestPolicy {
        didSet { preferences.restPolicy = restPolicy }
    }

    var weightUnit: PreferredWeightUnit {
        didSet { preferences.weightUnit = weightUnit }
    }

    var startByHoldingEnabled: Bool {
        didSet { preferences.startByHolding = startByHoldingEnabled }
    }

    var showsJointAngles: Bool {
        didSet { preferences.workoutCoachShowMeasurements = showsJointAngles }
    }

    var cameraTiltCompensationEnabled: Bool {
        didSet { preferences.cameraTiltCompensationEnabled = cameraTiltCompensationEnabled }
    }

    var showHorizonLine: Bool {
        didSet { preferences.showHorizonLine = showHorizonLine }
    }

    var showAlignmentTargets: Bool {
        didSet { preferences.showAlignmentTargets = showAlignmentTargets }
    }

    var feedbackRefreshRate: Int {
        didSet { preferences.feedbackRefreshRate = feedbackRefreshRate }
    }

    var tiltWarningsEnabled: Bool {
        didSet { preferences.tiltWarningsEnabled = tiltWarningsEnabled }
    }

    var musicEnabled: Bool {
        didSet { preferences.musicEnabled = musicEnabled; soundDidChange?() }
    }

    var effectsEnabled: Bool {
        didSet { preferences.effectsEnabled = effectsEnabled; soundDidChange?() }
    }

    var musicDuringWorkouts: Bool {
        didSet { preferences.musicDuringWorkouts = musicDuringWorkouts; soundDidChange?() }
    }

    var musicVolume: Double {
        didSet { preferences.musicVolume = musicVolume; soundDidChange?() }
    }

    var effectsVolume: Double {
        didSet { preferences.effectsVolume = effectsVolume; soundDidChange?() }
    }

    var workoutReminderSettings: WorkoutReminderSettings {
        didSet {
            preferences.workoutReminderSettings = workoutReminderSettings.normalized()
            if !oldValue.enabled && workoutReminderSettings.enabled, let reminderManager {
                Task {
                    await reminderManager.enable()
                    await refreshReminderAuthorization()
                }
            } else {
                reminderManager?.reconcile()
            }
        }
    }

    var extraPersonableEnabled: Bool {
        didSet {
            preferences.extraPersonableEnabled = extraPersonableEnabled
            reminderManager?.reconcile()
        }
    }

    private(set) var reminderAuthorization: WorkoutReminderAuthorizationStatus = .notDetermined
    private(set) var isPersonaResetConfirmationPresented = false
    private(set) var isWeekResetConfirmationPresented = false
    private(set) var isNextDayConfirmationPresented = false
    private(set) var isStoryResetConfirmationPresented = false
    /// Where the story is after the last "Next day".
    private(set) var storyDayNote: String?

    /// Asked each time: Settings lasts as long as the app, and assessments come and go meanwhile.
    private let latestAssessment: @MainActor () -> UUID?
    var latestAssessmentID: UUID? { latestAssessment() }
    /// The developer notification preview, when it could be built.
    let notificationPreview: NotificationPreviewViewModel?
    /// The developer persona diagnostics page, when its dependencies are available.
    let personaDebug: PersonaDebugViewModel?
    /// The read-only adaptive training snapshot page.
    let adaptiveDebug: AdaptiveDebugViewModel?
    /// The developer workout recordings page; nil where recordings aren't stored, such as previews.
    let workoutRecordings: WorkoutRecordingsViewModel?
    var adaptiveTraining: AdaptiveTrainingSettingsViewModel?
    private(set) var calibration: CalibrationViewModel?

    var homeSections: [SettingsHomeSection] {
        adaptiveTraining == nil ? [] : [.adaptiveTraining]
    }

    /// Ends the story's current week; nil where there is no story, and the button is then hidden.
    private let endStoryWeek: (@MainActor () -> Void)?
    var canResetWeek: Bool { endStoryWeek != nil }
    /// Moves the story on a day and says where it is; nil where there is no story.
    private let advanceStoryDay: (@MainActor () -> String)?
    var canAdvanceDay: Bool { advanceStoryDay != nil }
    /// Starts the story over; nil where there is no story, and the button is then hidden.
    private let restartStory: (@MainActor () -> Void)?
    var canResetStory: Bool { restartStory != nil }

    private let preferences: any AppPreferencesStoring
    private let router: AppRouter
    private let reminderManager: (any WorkoutReminderManaging)?
    private let makeCalibration: ((CalibrationKind, @escaping @MainActor () -> Void) -> CalibrationViewModel?)?
    /// Tells the audio director a sound setting changed, so it applies at once.
    private let soundDidChange: (@MainActor () -> Void)?

    init(
        preferences: any AppPreferencesStoring,
        router: AppRouter,
        reminderManager: (any WorkoutReminderManaging)? = nil,
        latestAssessmentID: @escaping @MainActor () -> UUID? = { nil },
        notificationPreview: NotificationPreviewViewModel? = nil,
        personaDebug: PersonaDebugViewModel? = nil,
        adaptiveDebug: AdaptiveDebugViewModel? = nil,
        workoutRecordings: WorkoutRecordingsViewModel? = nil,
        adaptiveTraining: AdaptiveTrainingSettingsViewModel? = nil,
        soundDidChange: (@MainActor () -> Void)? = nil,
        endStoryWeek: (@MainActor () -> Void)? = nil,
        advanceStoryDay: (@MainActor () -> String)? = nil,
        restartStory: (@MainActor () -> Void)? = nil,
        makeCalibration: ((CalibrationKind, @escaping @MainActor () -> Void) -> CalibrationViewModel?)? = nil
    ) {
        self.preferences = preferences
        self.router = router
        self.reminderManager = reminderManager
        latestAssessment = latestAssessmentID
        self.notificationPreview = notificationPreview
        self.personaDebug = personaDebug
        self.adaptiveDebug = adaptiveDebug
        self.workoutRecordings = workoutRecordings
        self.adaptiveTraining = adaptiveTraining
        self.makeCalibration = makeCalibration
        self.soundDidChange = soundDidChange
        self.endStoryWeek = endStoryWeek
        self.advanceStoryDay = advanceStoryDay
        self.restartStory = restartStory
        musicEnabled = preferences.musicEnabled
        effectsEnabled = preferences.effectsEnabled
        musicDuringWorkouts = preferences.musicDuringWorkouts
        musicVolume = preferences.musicVolume
        effectsVolume = preferences.effectsVolume
        spokenCoachingEnabled = !preferences.workoutCoachCoachMuted
        voiceCommandsEnabled = !preferences.workoutCoachMicMuted
        restPolicy = preferences.restPolicy
        weightUnit = preferences.weightUnit
        startByHoldingEnabled = preferences.startByHolding
        showsJointAngles = preferences.workoutCoachShowMeasurements
        cameraTiltCompensationEnabled = preferences.cameraTiltCompensationEnabled
        showHorizonLine = preferences.showHorizonLine
        showAlignmentTargets = preferences.showAlignmentTargets
        feedbackRefreshRate = preferences.feedbackRefreshRate
        tiltWarningsEnabled = preferences.tiltWarningsEnabled
        workoutReminderSettings = preferences.workoutReminderSettings
        extraPersonableEnabled = preferences.extraPersonableEnabled
    }

    /// Reads again what a workout or the posture camera can change while Settings is out of sight.
    func refreshPreferences() {
        func update<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<SettingsViewModel, Value>, to value: Value) {
            if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
        }
        update(\.spokenCoachingEnabled, to: !preferences.workoutCoachCoachMuted)
        update(\.voiceCommandsEnabled, to: !preferences.workoutCoachMicMuted)
        update(\.cameraTiltCompensationEnabled, to: preferences.cameraTiltCompensationEnabled)
        update(\.showHorizonLine, to: preferences.showHorizonLine)
        update(\.showAlignmentTargets, to: preferences.showAlignmentTargets)
        update(\.feedbackRefreshRate, to: preferences.feedbackRefreshRate)
        storyDayNote = nil
    }

    var workoutRemindersEnabled: Bool {
        get { workoutReminderSettings.enabled }
        set { updateReminderSettings { $0.enabled = newValue } }
    }

    var workoutRemindersValue: String {
        guard workoutRemindersEnabled else { return "Off" }
        if reminderAuthorization == .denied { return "Notifications off" }
        return workoutReminderSettings.summary
    }

    var restPolicyLabel: String {
        switch restPolicy {
        case .exerciseDefault:
            return "Exercise default"
        case .fixed(let seconds):
            return "\(seconds) s"
        }
    }

    var weightUnitLabel: String { weightUnit.rawValue }

    func navigate(to destination: SettingsDestination) {
        path.append(destination)
    }

    func openCalibration(kind: CalibrationKind) {
        guard !path.contains(.calibration) else { return }
        guard let makeCalibration else {
            adaptiveTraining?.showCalibrationUnavailableNotice()
            return
        }
        guard let model = makeCalibration(kind, { [weak self] in self?.finishCalibration() }) else {
            adaptiveTraining?.showCalibrationUnavailableNotice()
            return
        }
        calibration = model
        path.append(.calibration)
    }

    private func finishCalibration() {
        while path.last == .calibration { path.removeLast() }
        calibration = nil
        adaptiveTraining?.refresh()
    }

    func popToPreviousPage() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func openLatestAssessment() {
        guard let latestAssessmentID else { return }
        router.open(.assessment(id: latestAssessmentID))
    }

    func updateReminderSettings(_ update: (inout WorkoutReminderSettings) -> Void) {
        var settings = workoutReminderSettings
        update(&settings)
        workoutReminderSettings = settings
    }

    func selectReminderRecurrence(_ recurrence: WorkoutReminderRecurrence) {
        updateReminderSettings { settings in
            // Switching into Every Other Day starts the cadence today, not on a date saved earlier.
            if recurrence == .everyOtherDay && settings.recurrence != .everyOtherDay {
                settings.everyOtherDayStartDate = Calendar.current.startOfDay(for: Date())
            }
            settings.recurrence = recurrence
        }
    }

    func requestPersonaReset() {
        isPersonaResetConfirmationPresented = true
    }

    func confirmPersonaReset() async {
        isPersonaResetConfirmationPresented = false
        await reminderManager?.resetPersona()
    }

    func cancelPersonaReset() {
        isPersonaResetConfirmationPresented = false
    }

    func requestWeekReset() {
        isWeekResetConfirmationPresented = true
    }

    func confirmWeekReset() {
        isWeekResetConfirmationPresented = false
        storyDayNote = nil
        endStoryWeek?()
    }

    func cancelWeekReset() {
        isWeekResetConfirmationPresented = false
    }

    func requestNextDay() {
        isNextDayConfirmationPresented = true
    }

    func confirmNextDay() {
        isNextDayConfirmationPresented = false
        storyDayNote = advanceStoryDay?()
    }

    func cancelNextDay() {
        isNextDayConfirmationPresented = false
    }

    static let storyResetMessage = "The story starts over from the beginning: Continue Story plays the first scene "
        + "again. Your workouts and history stay, but workouts before now no longer count toward the story. Her "
        + "notifications use the plain voice again until you finish a story scene after a workout. "
        + "This cannot be undone."

    func requestStoryReset() {
        isStoryResetConfirmationPresented = true
    }

    func confirmStoryReset() {
        isStoryResetConfirmationPresented = false
        storyDayNote = nil
        restartStory?()
    }

    func cancelStoryReset() {
        isStoryResetConfirmationPresented = false
    }

    func refreshReminderAuthorization() async {
        guard let reminderManager else { return }
        reminderAuthorization = await reminderManager.authorizationStatus()
    }

    func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
