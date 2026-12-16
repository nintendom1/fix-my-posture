import Foundation

/// How much of the player she remembers, which decides the voice of everything she says outside a scene.
public enum StoryVoiceStage: String, Codable, Sendable, CaseIterable {
    case neutral
    case stranger
    case forgotten
    case thisWeek
}

public struct StoryVoiceSnapshot: Equatable, Sendable {
    public var stage: StoryVoiceStage
    /// First day key she can remember in the current week; nil in neutral and forgotten.
    public var windowStartDayKey: String?
    /// Last day key of the current week; nil when there is none.
    public var windowEndDayKey: String?
    /// The day key on which the player chose "Not today", if it is `date`'s day.
    public var isNotTodayDay: Bool
    /// One plain English sentence for the debug page, such as "Forgotten: week 3 ended 2026-12-14, no scene since".
    public var reason: String

    public init(
        stage: StoryVoiceStage,
        windowStartDayKey: String? = nil,
        windowEndDayKey: String? = nil,
        isNotTodayDay: Bool = false,
        reason: String = ""
    ) {
        self.stage = stage
        self.windowStartDayKey = windowStartDayKey
        self.windowEndDayKey = windowEndDayKey
        self.isNotTodayDay = isNotTodayDay
        self.reason = reason
    }

    /// True when a fact whose first workout started on `dayKey` is inside her memory (a `week` line may state it).
    /// An unknown day is never remembered.
    public func remembers(factStartingOn dayKey: String?) -> Bool {
        guard let dayKey, let start = windowStartDayKey, let end = windowEndDayKey else { return false }
        return dayKey >= start && dayKey <= end
    }
}

public enum StoryVoice {
    /// Pure. Projects the state to `date` (week expiry, no stored change) and applies the rules.
    public static func snapshot(_ state: StoryState, on date: Date, calendar: Calendar, config: StoryConfig) -> StoryVoiceSnapshot {
        let migrated = StoryProgress.migratedVoice(state, calendar: calendar)
        let s = StoryProgress.projected(migrated, now: date, calendar: calendar, config: config)
        let today = StoryProgress.dayKey(for: date, calendar: calendar)
        let cycle = s.currentCycle
        let stage: StoryVoiceStage
        let reason: String
        if s.metAt == nil {
            stage = .neutral
            reason = "Neutral: no story scene has been finished after a workout"
        } else if s.pendingWipe {
            stage = .forgotten
            let ended = s.archivedCycles.last.map {
                "week \($0.number) ended \($0.endedEarlyDayKey ?? $0.dayKeys.last ?? "early")"
            } ?? "a week ended"
            reason = "Forgotten: \(ended), no scene since"
        } else if let cycle, s.seenCycleNumber == cycle.number {
            if s.metCycleNumber == cycle.number {
                stage = .stranger
                reason = "Stranger: she met you in week \(cycle.number)"
            } else {
                stage = .thisWeek
                reason = "This week: she has seen you in week \(cycle.number)"
            }
        } else {
            stage = .forgotten
            reason = cycle.map { "Forgotten: she has not seen you in week \($0.number)" }
                ?? "Forgotten: no week is running"
        }

        // A clock set back cannot say which facts came after she saw the player, so none count as remembered.
        let clockSetBack = s.lastSeenDate.map { today < StoryProgress.dayKey(for: $0, calendar: calendar) } ?? false
        var windowStart: String?
        if let cycle, stage == .stranger || stage == .thisWeek, !clockSetBack {
            windowStart = s.seenDayKey.map { max($0, cycle.startDayKey) }
        }
        return StoryVoiceSnapshot(
            stage: stage,
            windowStartDayKey: windowStart,
            windowEndDayKey: cycle?.dayKeys.last,
            isNotTodayDay: s.notTodayDayKey == today,
            reason: reason
        )
    }
}

/// The stored values a voice stage depends on. When they differ after an event, scheduled messages are stale and
/// need replanning.
public struct StoryVoiceInputs: Equatable, Sendable {
    public var metAt: Date?
    public var metCycleNumber: Int?
    public var seenCycleNumber: Int?
    public var seenDayKey: String?
    public var cycleNumber: Int?
    public var pendingWipe: Bool
    public var daySevenUnlocked: Bool
    public var notTodayDayKey: String?
}

extension StoryState {
    public var voiceInputs: StoryVoiceInputs {
        StoryVoiceInputs(
            metAt: metAt,
            metCycleNumber: metCycleNumber,
            seenCycleNumber: seenCycleNumber,
            seenDayKey: seenDayKey,
            cycleNumber: currentCycle?.number,
            pendingWipe: pendingWipe,
            daySevenUnlocked: daySevenUnlocked,
            notTodayDayKey: notTodayDayKey
        )
    }
}
