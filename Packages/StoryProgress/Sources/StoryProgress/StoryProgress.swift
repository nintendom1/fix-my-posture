import Foundation

/// The weekly-cycle scoring rules. Pure: time, calendar, and config are always passed in.
public enum StoryProgress {
    /// Completing or skipping this id clears `pendingAmnesia`. It is never added to `completedSceneIDs`
    /// because amnesia can be owed again after a later expiry.
    public static let amnesiaSceneID = "amnesia"

    private struct Workout {
        var id: String
        var endedAt: Date
    }

    public static func apply(
        _ event: StoryEvent,
        to state: StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) -> StoryState {
        var s = state
        switch event {
        case .introFinished, .introSkipped:
            startIntro(&s, now: now, calendar: calendar, config: config)
        case .workoutSaved(let id, let endedAt):
            process([Workout(id: id, endedAt: endedAt)], &s, now: now, calendar: calendar, config: config)
        case .tick:
            expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        case .sceneCompleted(let id), .sceneSkipped(let id):
            complete(id, &s)
        case .newPlaythrough:
            s = StoryState()
        }
        return finish(s, now: now, config: config)
    }

    /// Re-applies saved workouts. Idempotent: ids already credited change nothing. Call it at launch
    /// before `tick` so workouts from the old cycle are credited before expiry.
    public static func reconcile(
        workouts: [(id: String, endedAt: Date)],
        state: StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) -> StoryState {
        var s = state
        process(workouts.map { Workout(id: $0.id, endedAt: $0.endedAt) }, &s, now: now, calendar: calendar, config: config)
        return finish(s, now: now, config: config)
    }

    /// "yyyy-MM-dd" in the calendar's time zone.
    public static func dayKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    // MARK: Steps

    private static func startIntro(_ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        guard !s.introDone else { return }
        s.introDone = true
        s.currentCycle = makeCycle(number: 1, start: now, calendar: calendar, config: config)
        let today = dayKey(for: now, calendar: calendar)
        let stash = s.preIntroWorkouts
        s.preIntroWorkouts = []
        for w in stash where w.dayKey == today {
            credit(id: w.id, dayKey: w.dayKey, &s, config: config)
        }
    }

    private static func process(
        _ workouts: [Workout],
        _ s: inout StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) {
        let ordered = workouts.sorted { ($0.endedAt, $0.id) < ($1.endedAt, $1.id) }
        guard s.introDone else {
            stash(ordered, &s, now: now, calendar: calendar)
            return
        }
        creditAll(ordered, &s, calendar: calendar, config: config)
        expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        creditAll(ordered, &s, calendar: calendar, config: config)
    }

    private static func stash(_ ordered: [Workout], _ s: inout StoryState, now: Date, calendar: Calendar) {
        for w in ordered where !s.preIntroWorkouts.contains(where: { $0.id == w.id }) {
            s.preIntroWorkouts.append(PreIntroWorkout(id: w.id, dayKey: dayKey(for: w.endedAt, calendar: calendar)))
        }
        let today = dayKey(for: now, calendar: calendar)
        s.preIntroWorkouts.removeAll { $0.dayKey != today }
    }

    private static func creditAll(_ ordered: [Workout], _ s: inout StoryState, calendar: Calendar, config: StoryConfig) {
        for w in ordered {
            credit(id: w.id, dayKey: dayKey(for: w.endedAt, calendar: calendar), &s, config: config)
        }
    }

    /// A workout counts only if its stored day falls inside the current cycle. An id is credited once.
    private static func credit(id: String, dayKey: String, _ s: inout StoryState, config: StoryConfig) {
        guard var cycle = s.currentCycle,
              !s.creditedWorkoutIDs.contains(id),
              cycle.dayKeys.contains(dayKey) else { return }
        s.creditedWorkoutIDs.insert(id)
        guard !cycle.creditedDayKeys.contains(dayKey) else { return }
        cycle.creditedDayKeys.append(dayKey)
        cycle.score = min(cycle.creditedDayKeys.count, config.cycleLength)
        s.currentCycle = cycle
        s.totalCreditedDays += 1
        s.queuedScenes.append(QueuedScene(
            id: "progression.\(s.totalCreditedDays)",
            kind: .progression,
            cycleNumber: cycle.number,
            dayCount: cycle.creditedDayKeys.count,
            score: cycle.score
        ))
    }

    /// Archives exactly one cycle however long the absence. A clock behind `lastSeenDate` never expires anything.
    private static func expireIfNeeded(_ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        guard let cycle = s.currentCycle, let lastDay = cycle.dayKeys.last else { return }
        if let seen = s.lastSeenDate, now < seen { return }
        guard dayKey(for: now, calendar: calendar) > lastDay else { return }
        s.archivedCycles.append(ArchivedCycle(
            number: cycle.number,
            dayKeys: cycle.dayKeys,
            creditedDayKeys: cycle.creditedDayKeys,
            score: cycle.score,
            grade: config.grade(forScore: cycle.score)
        ))
        s.lastScore = cycle.score
        s.currentCycle = makeCycle(number: cycle.number + 1, start: now, calendar: calendar, config: config)
        s.pendingAmnesia = true
    }

    private static func complete(_ id: String, _ s: inout StoryState) {
        if id == amnesiaSceneID {
            s.pendingAmnesia = false
            return
        }
        guard !s.completedSceneIDs.contains(id) else { return }
        s.completedSceneIDs.insert(id)
        s.queuedScenes.removeAll { $0.id == id }
    }

    private static func makeCycle(number: Int, start: Date, calendar: Calendar, config: StoryConfig) -> StoryCycle {
        let first = calendar.startOfDay(for: start)
        let keys = (0..<max(config.cycleLength, 1)).map { offset -> String in
            let day = calendar.date(byAdding: .day, value: offset, to: first) ?? first
            return dayKey(for: day, calendar: calendar)
        }
        return StoryCycle(number: number, startDayKey: keys[0], dayKeys: keys)
    }

    private static func finish(_ state: StoryState, now: Date, config: StoryConfig) -> StoryState {
        var s = state
        if let seen = s.lastSeenDate {
            if now > seen { s.lastSeenDate = now }
        } else {
            s.lastSeenDate = now
        }
        let w = config.familiarityWeights
        s.storyFamiliarity = s.totalCreditedDays * w.creditedDay + s.lastScore * w.lastScore
        return s
    }
}
