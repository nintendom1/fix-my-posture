import Foundation
import Observation
import StoryProgress

/// The next day on which time alone moves the story to another voice stage.
struct PersonaStageChange: Equatable {
    let date: Date
    let stage: StoryVoiceStage
}

/// Developer page state for Extra Personable: live status, the last sent and suppressed decisions, a trace
/// detail, and a content preview that can send any message in any voice stage without waiting for a detector.
@MainActor
@Observable
final class PersonaDebugViewModel {
    enum SendState: Equatable {
        case idle
        case sending
        case sent
        case failed(String)
    }

    enum PreviewSource: CaseIterable {
        case persona
        case scenario
    }

    static let daysBackRange = 0...60

    private(set) var status: PersonaStatus = .inactive
    private(set) var sent: [PersonaDecisionTrace] = []
    private(set) var suppressed: [PersonaDecisionTrace] = []
    var selectedTrace: PersonaDecisionTrace?

    let contentKeys: [String]
    let loadError: String?
    let scenarios: [NotificationScenarioOption]
    private(set) var selectedContentKey: String?
    private(set) var selectedScenarioID: String?
    /// The real story voice, read on `refresh()`.
    private(set) var voice = StoryVoiceSnapshot.neutral
    /// Nil when only a story scene can change the stage.
    private(set) var nextStageChange: PersonaStageChange?
    /// Preview only; nil follows the real stage.
    private var stageOverride: StoryVoiceStage?
    private(set) var daysBack = 0
    var source = PreviewSource.persona {
        didSet {
            guard source != oldValue else { return }
            resetVariant()
        }
    }
    var tone: PersonaTone {
        didSet {
            guard tone != oldValue else { return }
            resetVariant()
        }
    }
    var familiarity: PersonaFamiliarity {
        didSet {
            guard familiarity != oldValue else { return }
            resetVariant()
        }
    }
    private(set) var variantIndex = 0
    var intro: Bool {
        didSet {
            guard intro != oldValue else { return }
            resetSendState()
        }
    }
    private(set) var sendState: SendState = .idle
    private(set) var authorization: WorkoutReminderAuthorizationStatus = .notDetermined
    private(set) var isSending = false

    private let catalog: PersonaContentCatalog?
    private let provider: (any PersonaDebugProviding)?
    private let scheduler: any NotificationPreviewScheduling
    private let preferences: any AppPreferencesStoring
    private let now: () -> Date
    private let calendar: Calendar

    init(
        catalog: PersonaContentCatalog?,
        loadError: String?,
        provider: (any PersonaDebugProviding)?,
        scheduler: any NotificationPreviewScheduling,
        preferences: any AppPreferencesStoring,
        now: @escaping () -> Date = Date.init,
        calendar: Calendar = .current
    ) {
        self.catalog = catalog
        self.loadError = catalog == nil ? (loadError ?? "Persona content could not be loaded.") : nil
        self.provider = provider
        self.scheduler = scheduler
        self.preferences = preferences
        self.now = now
        self.calendar = calendar
        contentKeys = catalog?.contentKeys ?? []
        selectedContentKey = catalog?.contentKeys.first
        scenarios = provider?.previewScenarios() ?? []
        selectedScenarioID = scenarios.first?.id
        tone = catalog?.contentKeys.first.flatMap { catalog?.entry($0)?.defaultTone } ?? .pleased
        familiarity = .new
        intro = false
        // Status and traces load when the page appears (`refresh()` from the screen's `.task`), not when Settings opens.
    }

    /// The selected key, exposed as a concise label for the preview controls.
    var contentKey: String? { selectedContentKey }

    /// The stage the preview is written for: the picked one, else the real one.
    var previewStage: StoryVoiceStage {
        get { stageOverride ?? voice.stage }
        set {
            guard newValue != previewStage else { return }
            stageOverride = newValue
            resetVariant()
        }
    }

    /// Always at least one so the stepper remains stable while catalog copy is unavailable.
    var variantCount: Int {
        switch source {
        case .persona:
            guard let provider, let selectedContentKey else { return 1 }
            return provider.personaPreviewVariantCount(
                contentKey: selectedContentKey, tone: tone, familiarity: familiarity, stage: previewStage,
                daysBack: daysBack
            )
        case .scenario:
            return scenarios.first { $0.id == selectedScenarioID }?.variantCount(in: previewStage) ?? 1
        }
    }

    /// The message that the Send button will schedule, if this stage has something to say for the selection.
    var preview: NotificationVoicePreview? {
        switch source {
        case .persona:
            guard let selectedContentKey else { return nil }
            return provider?.personaPreview(
                contentKey: selectedContentKey, tone: tone, familiarity: familiarity, stage: previewStage,
                daysBack: daysBack, variant: variantIndex, intro: intro
            )
        case .scenario:
            guard let selectedScenarioID else { return nil }
            return provider?.scenarioPreview(
                id: selectedScenarioID, stage: previewStage, daysBack: daysBack, variant: variantIndex
            )
        }
    }

    /// The category the sent preview will use, shown under the preview.
    var previewCategoryIdentifier: String? {
        // The category doesn't depend on the trace ID.
        preview.map { NotificationPreviewDelivery.make(for: $0.content, traceID: UUID()).categoryIdentifier }
    }

    /// The buttons the sent preview will offer.
    var previewActionTitles: [String] {
        preview.map { NotificationPreviewDelivery.actionTitles(for: $0.content) } ?? []
    }

    /// Reloads status, story voice and trace history from the provider, retaining only the requested recent entries.
    func refresh() {
        status = provider?.personaStatus() ?? .inactive
        voice = provider?.voiceSnapshot(on: now()) ?? .neutral
        nextStageChange = findNextStageChange()
        let traces = provider?.personaTraceState() ?? .empty
        sent = Array(traces.sent.sorted(by: Self.sentNewestFirst).prefix(10))
        suppressed = Array(traces.suppressed.sorted(by: Self.suppressedNewestFirst).prefix(20))
        if let selectedTrace,
           !(sent + suppressed).contains(where: { $0.id == selectedTrace.id }) {
            self.selectedTrace = nil
        }
    }

    /// Returns the other candidates considered in the same planner decision.
    func otherCandidates(for trace: PersonaDecisionTrace) -> [PersonaDecisionTrace] {
        (sent + suppressed)
            .filter { $0.decisionID == trace.decisionID && $0.id != trace.id }
            .sorted(by: Self.candidateNewestFirst)
    }

    func selectTrace(_ trace: PersonaDecisionTrace) {
        selectedTrace = trace
    }

    func selectContentKey(_ key: String) {
        guard contentKeys.contains(key), selectedContentKey != key else { return }
        selectedContentKey = key
        tone = catalog?.entry(key)?.defaultTone ?? .pleased
        resetVariant()
    }

    func selectScenario(_ id: String) {
        guard scenarios.contains(where: { $0.id == id }), selectedScenarioID != id else { return }
        selectedScenarioID = id
        resetVariant()
    }

    /// Changes how old the previewed facts are, within `daysBackRange`.
    func stepDaysBack(by delta: Int) {
        let stepped = min(Self.daysBackRange.upperBound, max(Self.daysBackRange.lowerBound, daysBack + delta))
        guard stepped != daysBack else { return }
        daysBack = stepped
        resetVariant()
    }

    /// Advances or reverses through the current number of variants, wrapping at either end.
    func stepVariant(by delta: Int) {
        let count = variantCount
        variantIndex = ((variantIndex + delta) % count + count) % count
        resetSendState()
    }

    /// Asks for notification permission when needed, then schedules the selected preview at the saved delay.
    func send() async {
        guard let preview, !isSending else { return }
        isSending = true
        sendState = .sending
        defer { isSending = false }

        var currentAuthorization = await scheduler.authorizationStatus()
        if currentAuthorization == .notDetermined {
            currentAuthorization = await scheduler.requestAuthorization()
        }
        authorization = currentAuthorization
        guard currentAuthorization == .authorized else {
            sendState = .failed("Notifications are turned off for \(Branding.installedName).")
            return
        }

        do {
            _ = try await scheduler.schedule(
                preview.content,
                after: TimeInterval(preferences.notificationPreviewDelaySeconds)
            )
            sendState = .sent
        } catch {
            sendState = .failed("The notification could not be scheduled.")
        }
    }

    /// Re-runs reminder reconciliation and then reads the resulting status and traces.
    func runDetectorsNow() async {
        await provider?.runPersonaDetectorsNow()
        refresh()
    }

    /// Resets persona memory through the provider and then reads the cleared state.
    func resetPersona() async {
        await provider?.resetPersona()
        refresh()
    }

    /// Formats a trace time with the injected calendar's time zone.
    func shortTime(for date: Date) -> String {
        let formatter = calendar.isDate(date, inSameDayAs: now()) ? todayFormatter : otherDayFormatter
        return formatter.string(from: date)
    }

    /// Formats the reset date with the injected calendar's time zone.
    func resetDateLabel(_ date: Date) -> String {
        resetFormatter.string(from: date)
    }

    /// The days she remembers, from the window start to the week end.
    var memoryLabel: String {
        guard let start = voice.windowStartDayKey, let end = voice.windowEndDayKey else { return "Nothing" }
        return "\(start) to \(end)"
    }

    var nextStageChangeLabel: String {
        guard let nextStageChange else { return "After a story scene" }
        return "\(dayFormatter.string(from: nextStageChange.date)) · \(Self.stageLabel(nextStageChange.stage))"
    }

    /// "Scheduled" for a sent trace that iOS has not delivered yet, otherwise the delivery mode.
    func sentRowLabel(_ trace: PersonaDecisionTrace) -> String {
        let delivery = Self.deliveryDescription(trace.delivery)
        return trace.isPending(asOf: now()) ? "Scheduled · \(delivery)" : delivery
    }

    @ObservationIgnored private lazy var todayFormatter = makeFormatter("h:mm a")
    @ObservationIgnored private lazy var otherDayFormatter = makeFormatter("MMM d, h:mm a")
    @ObservationIgnored private lazy var resetFormatter = makeFormatter("MMM d, yyyy h:mm a")
    @ObservationIgnored private lazy var dayFormatter = makeFormatter("MMM d, yyyy")

    private func makeFormatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = format
        return formatter
    }

    static func deliveryDescription(_ delivery: PersonaDelivery) -> String {
        switch delivery {
        case .active: "Active"
        case .passive: "Passive"
        case .foldedReplace, .foldedAppend: "Folded"
        case .inAppOnly: "In app"
        case .none: "None"
        }
    }

    static func stageLabel(_ stage: StoryVoiceStage) -> String {
        switch stage {
        case .neutral: "Neutral"
        case .stranger: "Stranger"
        case .forgotten: "Forgotten"
        case .thisWeek: "This week"
        }
    }

    /// Why a trace was skipped, preferring the story voice's reason; nil for a sent trace.
    static func skipDescription(_ trace: PersonaDecisionTrace) -> String? {
        trace.storySkip?.description ?? trace.suppressionReason.map(suppressionDescription)
    }

    static func suppressionDescription(_ reason: PersonaSuppressionReason) -> String {
        switch reason {
        case .disabled: "Extra Personable, reminders, or Character style is off"
        case .recentlySent: "Already sent recently"
        case .similarDowngrade: "Similar messages were too frequent"
        case .cooling: "Quieted during cooling"
        case .dailyCapReached: "Daily limit reached"
        case .quietHours: "Quiet hours"
        case .lowSalience: "Low salience"
        case .noContent: "No matching copy"
        case .lowerPriorityThanSelected: "Another observation was selected"
        }
    }

    /// Looks ahead two weeks: a week ending is the only change that needs no scene, and it comes within seven days.
    private func findNextStageChange() -> PersonaStageChange? {
        guard let provider else { return nil }
        let today = now()
        for days in 1...14 {
            guard let date = calendar.date(byAdding: .day, value: days, to: today) else { continue }
            let stage = provider.voiceSnapshot(on: date).stage
            if stage != voice.stage { return PersonaStageChange(date: date, stage: stage) }
        }
        return nil
    }

    private func resetVariant() {
        variantIndex = 0
        resetSendState()
    }

    private func resetSendState() {
        guard !isSending else { return }
        sendState = .idle
    }

    private static func sentNewestFirst(_ lhs: PersonaDecisionTrace, _ rhs: PersonaDecisionTrace) -> Bool {
        let leftDate = lhs.fireDate ?? lhs.decidedAt
        let rightDate = rhs.fireDate ?? rhs.decidedAt
        if leftDate != rightDate { return leftDate > rightDate }
        if lhs.decidedAt != rhs.decidedAt { return lhs.decidedAt > rhs.decidedAt }
        return lhs.id.uuidString > rhs.id.uuidString
    }

    private static func suppressedNewestFirst(_ lhs: PersonaDecisionTrace, _ rhs: PersonaDecisionTrace) -> Bool {
        if lhs.decidedAt != rhs.decidedAt { return lhs.decidedAt > rhs.decidedAt }
        return lhs.id.uuidString > rhs.id.uuidString
    }

    private static func candidateNewestFirst(_ lhs: PersonaDecisionTrace, _ rhs: PersonaDecisionTrace) -> Bool {
        if lhs.decidedAt != rhs.decidedAt { return lhs.decidedAt > rhs.decidedAt }
        return lhs.id.uuidString > rhs.id.uuidString
    }
}

/// Categorical meter lengths for the Persona Debug detail sheet.
enum PersonaDebugMeters {
    static func familiarityDots(_ familiarity: PersonaFamiliarity) -> Int {
        familiarity.rank + 1
    }

    static func trajectoryDots(_ trajectory: PersonaTrajectory) -> Int {
        switch trajectory {
        case .declining: 1
        case .unknown: 0
        case .stable: 2
        case .improving: 3
        }
    }

    static func evidenceDots(strength: Int) -> Int {
        min(4, max(0, strength - 1))
    }

    static func repetitionRiskDots(recentSimilarCount: Int) -> Int {
        min(4, max(0, recentSimilarCount))
    }

    static func coolingDots(_ cooling: PersonaCoolingLevel) -> Int {
        switch cooling {
        case .none: 0
        case .mild: 2
        case .strong: 4
        }
    }
}
