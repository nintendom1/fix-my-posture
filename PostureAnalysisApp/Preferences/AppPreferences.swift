import Foundation

/// The persisted rest behavior for future workout settings.
enum RestPolicy: Codable, Equatable {
    case exerciseDefault
    case fixed(seconds: Int)

    fileprivate var clamped: Self {
        switch self {
        case .exerciseDefault:
            return .exerciseDefault
        case .fixed(let seconds):
            return .fixed(seconds: min(max(seconds, 30), 120))
        }
    }
}

/// The display unit selected for workout weights.
enum PreferredWeightUnit: String, Codable, Equatable {
    case lb
    case kg
}

/// All UserDefaults keys are declared here so old keys remain stable and future ones stay namespaced.
enum PreferenceKey {
    static let cameraTiltCompensationEnabled = "cameraTiltCompensationEnabled"
    static let showHorizonLine = "showHorizonLine"
    static let showAlignmentTargets = "showAlignmentTargets"
    static let feedbackRefreshRate = "feedbackRefreshRate"

    static let workoutCoachShowMeasurements = "workoutCoach.showMeasurements"
    static let workoutCoachCoachMuted = "workoutCoach.coachMuted"
    static let workoutCoachMicMuted = "workoutCoach.micMuted"
    static let workoutCoachVoiceTipSpoken = "workoutCoach.voiceTipSpoken"
    static func workoutCoachGuideSeen(_ exerciseID: String) -> String { "workoutCoach.guideSeen.\(exerciseID)" }
    static func workoutCoachTarget(_ exerciseID: String) -> String { "workoutCoach.target.\(exerciseID)" }
    static func workoutCoachViewPreference(_ exerciseID: String) -> String { "workoutCoach.view.\(exerciseID)" }

    /// New Phase 4 settings use the settings. namespace.
    static let restPolicy = "settings.restPolicy"
    static let weightUnit = "settings.weightUnit"
    static let tiltWarningsEnabled = "settings.tiltWarningsEnabled"
    static let workoutReminders = "settings.workoutReminders"
    static let characterNotificationIntroDate = "reminders.characterIntroDate"
    static let neutralNotificationIntroDate = "reminders.neutralIntroDate"
    static let extraPersonableEnabled = "settings.extraPersonable"

    /// Extra Personable state that cannot be rebuilt from history uses the persona. namespace.
    static let personaResetDate = "persona.resetDate"
    static let personaIntroCardDismissed = "persona.introCardDismissed"

    /// New workout flow choices use the train. namespace.
    static let startByHolding = "train.startByHolding"
    static let upNextOverride = "train.upNextOverride"
    static let adaptiveInvitationSnoozedUntil = "adaptive.invitation.snoozedUntil"
    static let adaptiveInvitationDismissCount = "adaptive.invitation.dismissCount"

    /// Music and effects use the settings.sound. namespace.
    static let soundMusicEnabled = "settings.sound.musicEnabled"
    static let soundEffectsEnabled = "settings.sound.effectsEnabled"
    static let soundMusicDuringWorkouts = "settings.sound.musicDuringWorkouts"
    static let soundMusicVolume = "settings.sound.musicVolume"
    static let soundEffectsVolume = "settings.sound.effectsVolume"

    /// Developer tools use the dev. namespace.
    static let notificationPreviewDelay = "dev.notificationPreviewDelay"
    static let workoutRecordingEnabled = "dev.workoutRecordingEnabled"
}

/// Developer session recordings are on by default in Debug builds, so a problem noticed after a workout is
/// already captured. Release builds record only after the toggle is turned on.
enum WorkoutRecordingDefault {
    #if DEBUG
    static let isEnabled = true
    #else
    static let isEnabled = false
    #endif
}

/// Defaults and limits for the sound settings (#204): music and effects on, music during workouts on, quiet volumes.
enum SoundPreferenceDefaults {
    static let musicEnabled = true
    static let effectsEnabled = true
    static let musicDuringWorkouts = true
    static let volume = 0.6

    static func clampedVolume(_ volume: Double) -> Double {
        guard volume.isFinite else { return Self.volume }
        return min(max(volume, 0), 1)
    }
}

/// Limits for the developer notification preview's send delay. iOS needs at least one second.
enum NotificationPreviewDelay {
    static let range = 1...20
    static let defaultSeconds = 5

    static func clamped(_ seconds: Int) -> Int {
        min(max(seconds, range.lowerBound), range.upperBound)
    }
}

/// The single typed boundary for the app's UserDefaults preferences.
protocol AppPreferencesStoring: AnyObject {
    var cameraTiltCompensationEnabled: Bool { get set }
    var showHorizonLine: Bool { get set }
    var showAlignmentTargets: Bool { get set }
    var feedbackRefreshRate: Int { get set }

    var workoutCoachShowMeasurements: Bool { get set }
    var workoutCoachCoachMuted: Bool { get set }
    var workoutCoachMicMuted: Bool { get set }
    var workoutCoachVoiceTipSpoken: Bool { get set }
    func guideSeen(for exerciseID: String) -> Bool
    func setGuideSeen(_ seen: Bool, for exerciseID: String)
    func viewPreference(for id: ExerciseID) -> ExerciseViewPreference
    func setViewPreference(_ preference: ExerciseViewPreference, for id: ExerciseID)
    func exerciseTarget(for exerciseID: String) -> ExerciseTarget?
    func setExerciseTarget(_ target: ExerciseTarget?, for exerciseID: String)

    var restPolicy: RestPolicy { get set }
    var weightUnit: PreferredWeightUnit { get set }
    var startByHolding: Bool { get set }
    var upNextOverride: UUID? { get set }
    var adaptiveInvitationSnoozedUntil: Date? { get set }
    var adaptiveInvitationDismissCount: Int { get set }
    var tiltWarningsEnabled: Bool { get set }
    /// Menu and story music. On by default.
    var musicEnabled: Bool { get set }
    /// Interface sound effects. On by default.
    var effectsEnabled: Bool { get set }
    /// Whether music may play in workouts, once workout music ships. On by default.
    var musicDuringWorkouts: Bool { get set }
    /// 0...1, default 0.6.
    var musicVolume: Double { get set }
    /// 0...1, default 0.6.
    var effectsVolume: Double { get set }
    var workoutReminderSettings: WorkoutReminderSettings { get set }
    var characterNotificationIntroDate: Date? { get set }
    /// Delivery time of the plain first-ever reminder. Separate, so Neutral never uses up her introduction.
    var neutralNotificationIntroDate: Date? { get set }
    var notificationPreviewDelaySeconds: Int { get set }
    /// Extra Personable follow-ups. On by default.
    var extraPersonableEnabled: Bool { get set }
    /// Set by Reset Persona. History before it still counts for factual records but not for familiarity.
    var personaResetDate: Date? { get set }
    var personaIntroCardDismissed: Bool { get set }
    /// Records each workout's joints, analyzer output, and events on this iPhone for developer review.
    var workoutRecordingEnabled: Bool { get set }
}

/// UserDefaults-backed preferences. Existing keys and value formats are retained for upgrade compatibility.
final class UserDefaultsPreferences: AppPreferencesStoring {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Reads and writes the named defaults suite; a nil or unavailable suite uses the standard defaults.
    convenience init(suiteName: String?) {
        self.init(defaults: suiteName.flatMap { UserDefaults(suiteName: $0) } ?? .standard)
    }

    var cameraTiltCompensationEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.cameraTiltCompensationEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.cameraTiltCompensationEnabled) }
    }

    var showHorizonLine: Bool {
        get { defaults.object(forKey: PreferenceKey.showHorizonLine) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.showHorizonLine) }
    }

    var showAlignmentTargets: Bool {
        get { defaults.object(forKey: PreferenceKey.showAlignmentTargets) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.showAlignmentTargets) }
    }

    var feedbackRefreshRate: Int {
        get { defaults.object(forKey: PreferenceKey.feedbackRefreshRate) as? Int ?? 5 }
        set { defaults.set(newValue, forKey: PreferenceKey.feedbackRefreshRate) }
    }

    var workoutCoachShowMeasurements: Bool {
        get { defaults.bool(forKey: PreferenceKey.workoutCoachShowMeasurements) }
        set { defaults.set(newValue, forKey: PreferenceKey.workoutCoachShowMeasurements) }
    }

    var workoutCoachCoachMuted: Bool {
        get { defaults.bool(forKey: PreferenceKey.workoutCoachCoachMuted) }
        set { defaults.set(newValue, forKey: PreferenceKey.workoutCoachCoachMuted) }
    }

    var workoutCoachMicMuted: Bool {
        get { defaults.bool(forKey: PreferenceKey.workoutCoachMicMuted) }
        set { defaults.set(newValue, forKey: PreferenceKey.workoutCoachMicMuted) }
    }

    var workoutCoachVoiceTipSpoken: Bool {
        get { defaults.bool(forKey: PreferenceKey.workoutCoachVoiceTipSpoken) }
        set { defaults.set(newValue, forKey: PreferenceKey.workoutCoachVoiceTipSpoken) }
    }

    func guideSeen(for exerciseID: String) -> Bool {
        defaults.bool(forKey: PreferenceKey.workoutCoachGuideSeen(exerciseID))
    }

    func setGuideSeen(_ seen: Bool, for exerciseID: String) {
        defaults.set(seen, forKey: PreferenceKey.workoutCoachGuideSeen(exerciseID))
    }

    func viewPreference(for id: ExerciseID) -> ExerciseViewPreference {
        let key = PreferenceKey.workoutCoachViewPreference(id.rawValue)
        guard let rawValue = defaults.string(forKey: key) else { return .auto }
        return ExerciseViewPreference(rawValue: rawValue) ?? .auto
    }

    func setViewPreference(_ preference: ExerciseViewPreference, for id: ExerciseID) {
        let key = PreferenceKey.workoutCoachViewPreference(id.rawValue)
        guard preference != .auto else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(preference.rawValue, forKey: key)
    }

    func exerciseTarget(for exerciseID: String) -> ExerciseTarget? {
        defaults.data(forKey: PreferenceKey.workoutCoachTarget(exerciseID))
            .flatMap { try? JSONDecoder().decode(ExerciseTarget.self, from: $0) }
    }

    func setExerciseTarget(_ target: ExerciseTarget?, for exerciseID: String) {
        let key = PreferenceKey.workoutCoachTarget(exerciseID)
        guard let target, let data = try? JSONEncoder().encode(target) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(data, forKey: key)
    }

    var restPolicy: RestPolicy {
        get {
            guard let data = defaults.data(forKey: PreferenceKey.restPolicy),
                  let value = try? JSONDecoder().decode(RestPolicy.self, from: data) else {
                return .exerciseDefault
            }
            return value.clamped
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue.clamped) else { return }
            defaults.set(data, forKey: PreferenceKey.restPolicy)
        }
    }

    var weightUnit: PreferredWeightUnit {
        get { defaults.string(forKey: PreferenceKey.weightUnit).flatMap(PreferredWeightUnit.init(rawValue:)) ?? .lb }
        set { defaults.set(newValue.rawValue, forKey: PreferenceKey.weightUnit) }
    }

    var startByHolding: Bool {
        get { defaults.object(forKey: PreferenceKey.startByHolding) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.startByHolding) }
    }

    var tiltWarningsEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.tiltWarningsEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.tiltWarningsEnabled) }
    }

    var musicEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.soundMusicEnabled) as? Bool ?? SoundPreferenceDefaults.musicEnabled }
        set { defaults.set(newValue, forKey: PreferenceKey.soundMusicEnabled) }
    }

    var effectsEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.soundEffectsEnabled) as? Bool ?? SoundPreferenceDefaults.effectsEnabled }
        set { defaults.set(newValue, forKey: PreferenceKey.soundEffectsEnabled) }
    }

    var musicDuringWorkouts: Bool {
        get {
            defaults.object(forKey: PreferenceKey.soundMusicDuringWorkouts) as? Bool
                ?? SoundPreferenceDefaults.musicDuringWorkouts
        }
        set { defaults.set(newValue, forKey: PreferenceKey.soundMusicDuringWorkouts) }
    }

    var musicVolume: Double {
        get {
            SoundPreferenceDefaults.clampedVolume(
                defaults.object(forKey: PreferenceKey.soundMusicVolume) as? Double ?? SoundPreferenceDefaults.volume)
        }
        set { defaults.set(SoundPreferenceDefaults.clampedVolume(newValue), forKey: PreferenceKey.soundMusicVolume) }
    }

    var effectsVolume: Double {
        get {
            SoundPreferenceDefaults.clampedVolume(
                defaults.object(forKey: PreferenceKey.soundEffectsVolume) as? Double ?? SoundPreferenceDefaults.volume)
        }
        set { defaults.set(SoundPreferenceDefaults.clampedVolume(newValue), forKey: PreferenceKey.soundEffectsVolume) }
    }

    var workoutReminderSettings: WorkoutReminderSettings {
        get {
            guard let data = defaults.data(forKey: PreferenceKey.workoutReminders),
                  let settings = try? JSONDecoder().decode(WorkoutReminderSettings.self, from: data) else {
                return WorkoutReminderSettings()
            }
            return settings.normalized()
        }
        set {
            guard let data = try? JSONEncoder().encode(newValue.normalized()) else { return }
            defaults.set(data, forKey: PreferenceKey.workoutReminders)
        }
    }

    var characterNotificationIntroDate: Date? {
        get {
            guard let timestamp = defaults.object(forKey: PreferenceKey.characterNotificationIntroDate) as? Double else {
                return nil
            }
            return Date(timeIntervalSince1970: timestamp)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: PreferenceKey.characterNotificationIntroDate)
                return
            }
            defaults.set(newValue.timeIntervalSince1970, forKey: PreferenceKey.characterNotificationIntroDate)
        }
    }

    var neutralNotificationIntroDate: Date? {
        get {
            (defaults.object(forKey: PreferenceKey.neutralNotificationIntroDate) as? Double)
                .map(Date.init(timeIntervalSince1970:))
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: PreferenceKey.neutralNotificationIntroDate)
                return
            }
            defaults.set(newValue.timeIntervalSince1970, forKey: PreferenceKey.neutralNotificationIntroDate)
        }
    }

    var notificationPreviewDelaySeconds: Int {
        get {
            NotificationPreviewDelay.clamped(
                defaults.object(forKey: PreferenceKey.notificationPreviewDelay) as? Int ?? NotificationPreviewDelay.defaultSeconds
            )
        }
        set { defaults.set(NotificationPreviewDelay.clamped(newValue), forKey: PreferenceKey.notificationPreviewDelay) }
    }

    var extraPersonableEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.extraPersonableEnabled) as? Bool ?? true }
        set { defaults.set(newValue, forKey: PreferenceKey.extraPersonableEnabled) }
    }

    var personaResetDate: Date? {
        get {
            guard let timestamp = defaults.object(forKey: PreferenceKey.personaResetDate) as? Double else { return nil }
            return Date(timeIntervalSince1970: timestamp)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: PreferenceKey.personaResetDate)
                return
            }
            defaults.set(newValue.timeIntervalSince1970, forKey: PreferenceKey.personaResetDate)
        }
    }

    var personaIntroCardDismissed: Bool {
        get { defaults.bool(forKey: PreferenceKey.personaIntroCardDismissed) }
        set { defaults.set(newValue, forKey: PreferenceKey.personaIntroCardDismissed) }
    }

    var workoutRecordingEnabled: Bool {
        get { defaults.object(forKey: PreferenceKey.workoutRecordingEnabled) as? Bool ?? WorkoutRecordingDefault.isEnabled }
        set { defaults.set(newValue, forKey: PreferenceKey.workoutRecordingEnabled) }
    }

    var upNextOverride: UUID? {
        get { defaults.string(forKey: PreferenceKey.upNextOverride).flatMap(UUID.init(uuidString:)) }
        set {
            if let newValue {
                defaults.set(newValue.uuidString, forKey: PreferenceKey.upNextOverride)
            } else {
                defaults.removeObject(forKey: PreferenceKey.upNextOverride)
            }
        }
    }

    var adaptiveInvitationSnoozedUntil: Date? {
        get {
            guard let timestamp = defaults.object(forKey: PreferenceKey.adaptiveInvitationSnoozedUntil) as? Double else {
                return nil
            }
            return Date(timeIntervalSince1970: timestamp)
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: PreferenceKey.adaptiveInvitationSnoozedUntil)
                return
            }
            defaults.set(newValue.timeIntervalSince1970, forKey: PreferenceKey.adaptiveInvitationSnoozedUntil)
        }
    }

    var adaptiveInvitationDismissCount: Int {
        get { defaults.object(forKey: PreferenceKey.adaptiveInvitationDismissCount) as? Int ?? 0 }
        set { defaults.set(newValue, forKey: PreferenceKey.adaptiveInvitationDismissCount) }
    }
}

/// Isolated in-memory preferences for tests, previews, and deterministic model construction.
final class InMemoryPreferences: AppPreferencesStoring {
    var cameraTiltCompensationEnabled = true
    var showHorizonLine = true
    var showAlignmentTargets = true
    var feedbackRefreshRate = 5

    var workoutCoachShowMeasurements = false
    var workoutCoachCoachMuted = false
    var workoutCoachMicMuted = false
    var workoutCoachVoiceTipSpoken = false
    private var seenGuides = Set<String>()
    private var exerciseTargets: [String: ExerciseTarget] = [:]
    private var viewPreferences: [ExerciseID: ExerciseViewPreference] = [:]

    private var storedRestPolicy: RestPolicy = .exerciseDefault
    var restPolicy: RestPolicy {
        get { storedRestPolicy }
        set { storedRestPolicy = newValue.clamped }
    }

    var weightUnit: PreferredWeightUnit = .lb
    var startByHolding = true
    var upNextOverride: UUID?
    var adaptiveInvitationSnoozedUntil: Date?
    var adaptiveInvitationDismissCount = 0
    var tiltWarningsEnabled = true
    var musicEnabled = SoundPreferenceDefaults.musicEnabled
    var effectsEnabled = SoundPreferenceDefaults.effectsEnabled
    var musicDuringWorkouts = SoundPreferenceDefaults.musicDuringWorkouts
    private var storedMusicVolume = SoundPreferenceDefaults.volume
    var musicVolume: Double {
        get { storedMusicVolume }
        set { storedMusicVolume = SoundPreferenceDefaults.clampedVolume(newValue) }
    }
    private var storedEffectsVolume = SoundPreferenceDefaults.volume
    var effectsVolume: Double {
        get { storedEffectsVolume }
        set { storedEffectsVolume = SoundPreferenceDefaults.clampedVolume(newValue) }
    }
    var workoutReminderSettings = WorkoutReminderSettings()
    var characterNotificationIntroDate: Date?
    var neutralNotificationIntroDate: Date?
    var extraPersonableEnabled = true
    var personaResetDate: Date?
    var personaIntroCardDismissed = false
    /// Off, so tests and previews never record unless they ask to.
    var workoutRecordingEnabled = false

    private var storedNotificationPreviewDelay = NotificationPreviewDelay.defaultSeconds
    var notificationPreviewDelaySeconds: Int {
        get { storedNotificationPreviewDelay }
        set { storedNotificationPreviewDelay = NotificationPreviewDelay.clamped(newValue) }
    }

    func guideSeen(for exerciseID: String) -> Bool {
        seenGuides.contains(exerciseID)
    }

    func setGuideSeen(_ seen: Bool, for exerciseID: String) {
        if seen {
            seenGuides.insert(exerciseID)
        } else {
            seenGuides.remove(exerciseID)
        }
    }

    func viewPreference(for id: ExerciseID) -> ExerciseViewPreference {
        viewPreferences[id] ?? .auto
    }

    func setViewPreference(_ preference: ExerciseViewPreference, for id: ExerciseID) {
        if preference == .auto {
            viewPreferences.removeValue(forKey: id)
        } else {
            viewPreferences[id] = preference
        }
    }

    func exerciseTarget(for exerciseID: String) -> ExerciseTarget? {
        exerciseTargets[exerciseID]
    }

    func setExerciseTarget(_ target: ExerciseTarget?, for exerciseID: String) {
        exerciseTargets[exerciseID] = target
    }
}
