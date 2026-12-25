import Foundation
import Observation
import OSLog
import StoryProgress

/// The one owner of the story state: loads it at launch, changes it only through `StoryProgress`, saves it after
/// every event, credits saved workouts, and tells Home when something changed.
@MainActor
@Observable
final class StoryProgressKeeper: StoryWorkoutSink, StoryVoiceProviding {
    private(set) var state: StoryState
    let config: StoryConfig
    @ObservationIgnored let now: () -> Date
    @ObservationIgnored let calendar: Calendar

    @ObservationIgnored private let store: (any StoryStore)?
    @ObservationIgnored private let assessor: any StoryWorkoutAssessing
    @ObservationIgnored private let highlighter: any StoryHighlighting
    /// Saved workouts, for reconciling and highlights. Set once persistence is up.
    @ObservationIgnored var history: (() -> [WorkoutRecord])?
    /// Called after the state changed (Home refreshes).
    @ObservationIgnored var onChange: (() -> Void)?
    /// Called after a workout was credited, so an open story visit can take it.
    @ObservationIgnored var onWorkoutSaved: ((WorkoutRecord, StoryWorkoutRecord, StoryWorkoutResult) -> Void)?
    /// Called when something her voice depends on changed, so scheduled messages can be replanned.
    @ObservationIgnored var onVoiceInputsChanged: (() -> Void)?
    /// Set by the story host while a scene's own workout is on screen.
    @ObservationIgnored var isStoryWorkoutRunning = false
    /// False after a load that failed outright. The story then takes no events and saves nothing, so nothing is shown
    /// as progress only to be lost, and the unread file is never overwritten.
    @ObservationIgnored private(set) var isAvailable = true

    private static let log = Logger(subsystem: "PostureAnalysisApp", category: "Story")

    init(store: (any StoryStore)? = nil, state: StoryState = StoryState(), config: StoryConfig = .placeholderDefault,
         assessor: any StoryWorkoutAssessing = CoachStoryAssessor(),
         highlighter: any StoryHighlighting = WeeklyStoryHighlighting(),
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.store = store
        self.config = config
        self.assessor = assessor
        self.highlighter = highlighter
        self.now = now
        self.calendar = calendar
        var loaded = state
        if let store {
            do {
                if let saved = try store.load().state { loaded = saved }
            } catch {
                isAvailable = false
                Self.log.error("Story state could not be loaded: \(error.localizedDescription, privacy: .public)")
            }
        }
        self.state = loaded
    }

    /// The store file inside an app storage folder; nil uses Application Support.
    static func storeURL(in directory: URL?) -> URL {
        let base = directory
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Story", isDirectory: true).appendingPathComponent("story.json")
    }

    // MARK: Events

    func apply(_ event: StoryEvent) {
        commit(StoryProgress.apply(event, to: state, now: now(), calendar: calendar, config: config))
    }

    /// Credits anything in history the state does not know, then archives an expired week. Call at launch.
    /// Reconciling first keeps a late workout in its own week.
    func launch() {
        let records = history?() ?? []
        let story = records.map { record -> StoryWorkoutRecord in
            let assessment = assessor.assess(StoryWorkoutFacts(record: record))
            return StoryWorkoutRecord(id: record.id.uuidString, startedAt: record.startedAt,
                                      finishedSets: assessment.finishedSets,
                                      poorFinishedSets: assessment.poorFinishedSets)
        }
        commit(StoryProgress.reconcile(workouts: story, state: state, now: now(), calendar: calendar, config: config))
        apply(.tick)
    }

    /// Developer: ends the current week now.
    func resetWeek() {
        apply(.resetWeek)
    }

    /// Developer: starts the story over from `first-run`. Workouts that started before now never count toward it.
    /// The saved visit (the resume point) is part of the state, so it goes too; the committed change refreshes Home
    /// and replans her notification voice.
    func resetStory() {
        apply(.newPlaythrough)
    }

    /// Developer: today counts as the next story day. History is taken in first, so no unseen workout lands on
    /// the new day. Returns where the story now is.
    func advanceDay() -> String {
        launch()
        let hadWeek = state.currentCycle != nil
        let inputs = state.voiceInputs
        apply(.advanceDay)
        // Planned messages depend on when the week ends, even when no stored voice input changed.
        if state.voiceInputs == inputs { onVoiceInputsChanged?() }
        guard let cycle = state.currentCycle else { return hadWeek ? "The week ended." : "No week is running." }
        // With the clock behind, the week cannot expire yet, though today may be past its last day.
        guard cycle.dayKeys.contains(StoryProgress.dayKey(for: now(), calendar: calendar)) else {
            return "The week ends when the clock catches up."
        }
        return "Day \(homeSnapshot(asOf: now()).dayNumber)"
    }

    /// The app came to the front.
    func tick() {
        apply(.tick)
        // Midnight may have passed with no change to the state, and Home still has to move on a day.
        onChange?()
    }

    func workoutSaved(_ facts: StoryWorkoutFacts) {
        let assessment = assessor.assess(facts)
        let record = StoryWorkoutRecord(id: facts.record.id.uuidString, startedAt: facts.record.startedAt,
                                        finishedSets: assessment.finishedSets,
                                        poorFinishedSets: assessment.poorFinishedSets)
        apply(.workoutSaved(record))
        apply(.workoutAssessed(id: record.id, result: assessment.result))
        onWorkoutSaved?(facts.record, record, assessment.result)
    }

    // MARK: Reading

    func voiceSnapshot(on date: Date) -> StoryVoiceSnapshot {
        StoryVoice.snapshot(state, on: date, calendar: calendar, config: config)
    }

    func homeSnapshot(asOf date: Date) -> StoryHomeSnapshot {
        StoryProgress.homeSnapshot(state: state, now: date, calendar: calendar, config: config)
    }

    func plan(playedThisVisit: [String]) -> [StoryPlanItem] {
        StoryProgress.plan(state: state, now: now(), calendar: calendar, config: config, playedThisVisit: playedThisVisit)
    }

    /// Today's workouts that no story visit has used, oldest first.
    func unusedWorkoutsToday() -> [WorkoutRecord] {
        let today = StoryProgress.dayKey(for: now(), calendar: calendar)
        let ids = Set(StoryProgress.unusedWorkoutIDs(onDayKey: today, state: state))
        return (history?() ?? []).filter { ids.contains($0.id.uuidString) }.sorted { $0.startedAt < $1.startedAt }
    }

    /// How a saved workout went: the judgement made when it was saved, else from the history record alone.
    func result(for record: WorkoutRecord) -> StoryWorkoutResult {
        state.workoutResults[record.id.uuidString] ?? assessor.assess(StoryWorkoutFacts(record: record)).result
    }

    /// A week's rating, with highlights. A week still in progress has none stored yet, so they are computed now.
    func rating(cycleNumber: Int) -> StoryWeekRating? {
        guard var rating = StoryProgress.weekRating(cycleNumber: cycleNumber, state: state, now: now(),
                                                    calendar: calendar, config: config) else { return nil }
        if rating.highlights.isEmpty, state.currentCycle?.number == cycleNumber {
            rating.highlights = highlights(cycleNumber: cycleNumber, dayKeys: rating.dayKeys)
        }
        return rating
    }

    /// Past weeks that earned a rating, newest first.
    var ratedWeeks: [ArchivedCycle] {
        state.archivedCycles.filter { $0.score >= 1 }.reversed()
    }

    // MARK: Private

    private func commit(_ next: StoryState) {
        guard isAvailable else { return }
        let previous = state
        state = next
        saveHighlights(since: previous)
        if let store {
            do {
                try store.save(state)
            } catch {
                Self.log.error("Story state could not be saved: \(error.localizedDescription, privacy: .public)")
            }
        }
        if state != previous { onChange?() }
        if state.voiceInputs != previous.voiceInputs { onVoiceInputsChanged?() }
    }

    /// Stores highlights with a week when it is archived, and again if a late workout adds sets to it, so a later
    /// edit to history never changes an old rating.
    private func saveHighlights(since previous: StoryState) {
        for cycle in state.archivedCycles where cycle.score >= 1 {
            let before = previous.archivedCycles.first { $0.number == cycle.number }
            guard before?.finishedSets != cycle.finishedSets else { continue }
            let found = highlights(cycleNumber: cycle.number, dayKeys: cycle.dayKeys)
            guard !found.isEmpty else { continue }
            state = StoryProgress.apply(.highlightsComputed(cycleNumber: cycle.number, highlights: found), to: state,
                                        now: now(), calendar: calendar, config: config)
        }
    }

    /// A week's workouts are the ones stored on its days, which "Next day" moves away from their real dates. A week
    /// reset shares its day with the next week, so each one's history is also cut at the moment of the reset.
    private func highlights(cycleNumber: Int, dayKeys: [String]) -> [StoryHighlight] {
        guard let first = dayKeys.first.flatMap(date(forDayKey:)), let last = dayKeys.last.flatMap(date(forDayKey:)),
              let end = calendar.date(byAdding: .day, value: 1, to: last) else { return [] }
        let resetBefore = state.archivedCycles.filter { $0.number < cycleNumber }.compactMap(\.endedEarlyAt).max()
        let endedEarly = state.archivedCycles.first { $0.number == cycleNumber }?.endedEarlyAt
        let startedOver = state.playthroughStartedAt
        let records = (history?() ?? []).compactMap { record -> WorkoutRecord? in
            var dated = onStoredDay(record)
            // From before "Reset story": never this playthrough's highlight, though its sets are still what later ones
            // are compared with, so it is dated just before the week.
            if let startedOver, record.startedAt < startedOver {
                dated.startedAt = min(dated.startedAt, first.addingTimeInterval(-1))
                return dated
            }
            if let resetBefore, dated.startedAt >= first, record.startedAt < resetBefore { return nil }
            if let endedEarly, record.startedAt >= endedEarly { return nil }
            // A trimmed week's workout has no stored day left, and belongs to no kept week.
            if state.workoutDayKeys[record.id.uuidString] == nil, let ignored = state.ignoredThrough,
               record.startedAt >= first, record.startedAt <= ignored { return nil }
            return dated
        }
        return highlighter.highlights(history: records, weekStart: first, weekEnd: end, calendar: calendar)
    }

    /// The record moved to its stored day, at the same time of day. One with no stored day keeps its real date.
    private func onStoredDay(_ record: WorkoutRecord) -> WorkoutRecord {
        guard let key = state.workoutDayKeys[record.id.uuidString],
              key != StoryProgress.dayKey(for: record.startedAt, calendar: calendar),
              let day = date(forDayKey: key) else { return record }
        let time = calendar.dateComponents([.hour, .minute, .second], from: record.startedAt)
        var moved = record
        moved.startedAt = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                        second: time.second ?? 0, of: day) ?? day
        return moved
    }

    func date(forDayKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
