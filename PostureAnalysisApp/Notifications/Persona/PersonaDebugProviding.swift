import Foundation
import StoryProgress

/// A live snapshot of the persona's derived state for the developer debug page.
struct PersonaStatus: Equatable {
    /// The Extra Personable preference.
    let extraPersonableEnabled: Bool
    /// Extra Personable, reminders, and Character style are all on, so the persona can speak.
    let isActive: Bool
    let familiarity: PersonaFamiliarity
    let trajectory: PersonaTrajectory
    let cooling: PersonaCoolingLevel
    /// Standalone persona notifications fired today.
    let standaloneCountToday: Int
    let dailyCap: Int
    /// Pending persona notifications in iOS, per the trace store.
    let pendingCount: Int
    let quietHoursSummary: String
    let isQuietNow: Bool
    let personaResetDate: Date?
    /// Workout Reminders are on. The three facts below name why the persona cannot speak when `isActive` is false.
    var remindersEnabled = true
    var style: WorkoutReminderStyle = .character
    /// The last notification permission the coordinator saw; nil until it has asked iOS once.
    var authorization: WorkoutReminderAuthorizationStatus?

    /// A copy with the two headline facts changed, for tests and previews.
    func with(extraPersonableEnabled: Bool, isActive: Bool) -> PersonaStatus {
        var copy = PersonaStatus(
            extraPersonableEnabled: extraPersonableEnabled, isActive: isActive, familiarity: familiarity,
            trajectory: trajectory, cooling: cooling, standaloneCountToday: standaloneCountToday, dailyCap: dailyCap,
            pendingCount: pendingCount, quietHoursSummary: quietHoursSummary, isQuietNow: isQuietNow,
            personaResetDate: personaResetDate
        )
        copy.remindersEnabled = remindersEnabled
        copy.style = style
        copy.authorization = authorization
        return copy
    }

    /// The exact reason the persona can or cannot speak, for the debug page.
    func availabilityLabel(contentLoadFailed: Bool) -> String {
        if contentLoadFailed { return "Content unavailable" }
        guard extraPersonableEnabled else { return "Inactive" }
        if !remindersEnabled { return "Reminders are off" }
        if style != .character { return "Style is Plain" }
        if authorization == .denied { return "Notifications not allowed in iOS Settings" }
        if authorization == .notDetermined { return "Notification permission not requested yet" }
        return isActive ? "Active" : "Inactive"
    }

    static let inactive = PersonaStatus(
        extraPersonableEnabled: false, isActive: false, familiarity: .new, trajectory: .unknown, cooling: .none,
        standaloneCountToday: 0, dailyCap: PersonaPolicy.standard.dailyStandaloneCap, pendingCount: 0,
        quietHoursSummary: FixedQuietHours().summary, isQuietNow: false, personaResetDate: nil
    )
}

/// A message as it would read in one voice stage.
struct NotificationVoicePreview: Equatable {
    let content: CharacterNotificationContent
    /// The memory the chosen line needed.
    let tag: NotificationMemoryTag
    /// The persona composer's template ID; nil for a scenario.
    var templateID: String? = nil

    var hasArt: Bool { content.artAssetName != nil }
}

/// A reminder or acknowledgment scenario the debug page can preview.
struct NotificationScenarioOption: Equatable {
    let id: String
    let copyCount: Int
    let artCount: Int

    /// Neutral has no art, so only the copy rows vary there.
    func variantCount(in stage: StoryVoiceStage) -> Int {
        max(1, copyCount, NotificationVoiceRules.hasArt(in: stage) ? artCount : 0)
    }
}

/// What the Persona Debug page needs from the app. `WorkoutReminderCoordinator` implements it; tests use a fake.
@MainActor
protocol PersonaDebugProviding: AnyObject {
    func personaStatus() -> PersonaStatus
    func personaTraceState() -> PersonaTraceState
    /// Re-runs reminder reconciliation, which re-evaluates the persona and replaces pending persona requests.
    func runPersonaDetectorsNow() async
    /// Reset Persona: sets the reset date to now, clears traces, engagement, and tones, keeps history and the setting.
    func resetPersona() async

    /// The real story voice on `date`: stage, why, and the days she remembers.
    func voiceSnapshot(on date: Date) -> StoryVoiceSnapshot
    /// A reminder or acknowledgment scenario in `stage`, about facts `daysBack` days old, with sample values.
    /// Changes nothing; nil for an unknown scenario or a stage with nothing to say.
    func scenarioPreview(id: String, stage: StoryVoiceStage, daysBack: Int, variant: Int) -> NotificationVoicePreview?
    /// The same for a persona line. `tone` and `familiarity` are limited to what the stage allows.
    func personaPreview(
        contentKey: String, tone: PersonaTone, familiarity: PersonaFamiliarity, stage: StoryVoiceStage,
        daysBack: Int, variant: Int, intro: Bool
    ) -> NotificationVoicePreview?
    /// How many variants `personaPreview` steps through in `stage`.
    func personaPreviewVariantCount(
        contentKey: String, tone: PersonaTone, familiarity: PersonaFamiliarity, stage: StoryVoiceStage, daysBack: Int
    ) -> Int
    /// The scenarios `scenarioPreview` accepts.
    func previewScenarios() -> [NotificationScenarioOption]
}

extension PersonaDebugProviding {
    func voiceSnapshot(on date: Date) -> StoryVoiceSnapshot { .neutral }
    func scenarioPreview(id: String, stage: StoryVoiceStage, daysBack: Int, variant: Int) -> NotificationVoicePreview? { nil }
    func personaPreview(
        contentKey: String, tone: PersonaTone, familiarity: PersonaFamiliarity, stage: StoryVoiceStage,
        daysBack: Int, variant: Int, intro: Bool
    ) -> NotificationVoicePreview? { nil }
    func personaPreviewVariantCount(
        contentKey: String, tone: PersonaTone, familiarity: PersonaFamiliarity, stage: StoryVoiceStage, daysBack: Int
    ) -> Int { 1 }
    func previewScenarios() -> [NotificationScenarioOption] { [] }
}
