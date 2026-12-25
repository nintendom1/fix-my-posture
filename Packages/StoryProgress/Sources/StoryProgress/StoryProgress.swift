import Foundation

/// The scene ids the selection rules use. The scene files must be named to match.
public enum StorySceneID {
    public static let firstRun = "first-run"
    public static let daySeven = "day-7"
    public static let wipeFirst = "wipe-first"
    public static let wipeAgain = "wipe-again"
    public static let daily = "daily"

    /// Scenes that run a workout and end with a closing the player can finish or skip.
    public static let ordinary: Set<String> = [firstRun, wipeFirst, wipeAgain, daily]
    public static let wipes: Set<String> = [wipeFirst, wipeAgain]
}

/// The weekly-cycle scoring rules. Pure: time, calendar, and config are always passed in.
public enum StoryProgress {
    private static let maxDoneDayKeys = 60

    public static func apply(
        _ event: StoryEvent,
        to state: StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) -> StoryState {
        var s = migratedVoice(state, calendar: calendar)
        switch event {
        case .visitStarted(let sceneID):
            startVisit(sceneID, &s, now: now, calendar: calendar, config: config)
        case .visitProgressed(let node, let picks):
            guard var visit = s.activeVisit else { break }
            visit.node = node
            visit.randomPicks.merge(picks) { _, new in new }
            s.activeVisit = visit
        case .visitWorkoutReached:
            workoutReached(&s, now: now, calendar: calendar, config: config)
        case .visitWorkoutFinished(let workoutID, let startedAt, let result):
            finishVisitWorkout(workoutID: workoutID, startedAt: startedAt, result: result, &s, calendar: calendar)
        case .visitExtraFacts(let facts):
            s.activeVisit?.extraFacts = facts
        case .notToday:
            guard var visit = s.activeVisit else { break }
            visit.result = .rough
            visit.workoutID = nil
            visit.workoutDayKey = nil
            s.activeVisit = visit
            s.notTodayDayKey = dayKey(for: now, calendar: calendar)
        case .workoutSaved(let record):
            process([record], &s, now: now, calendar: calendar, config: config)
        case .tick:
            expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        case .workoutAssessed(let id, let result):
            // A workout from a trimmed week was never taken in, so nothing is kept for it.
            if s.ignoredThrough == nil || s.workoutDayKeys[id] != nil { s.workoutResults[id] = result }
        case .sceneCompleted(let id), .sceneSkipped(let id):
            finishScene(id, &s, now: now, calendar: calendar)
        case .ratingShown(let number):
            s.ratedCycleNumbers.insert(number)
        case .highlightsComputed(let number, let highlights):
            if let index = s.archivedCycles.firstIndex(where: { $0.number == number }) {
                s.archivedCycles[index].highlights = Array(highlights.prefix(3))
            }
        case .resetWeek:
            resetWeek(&s, now: now, calendar: calendar, config: config)
        case .advanceDay:
            moveDaysBack(&s, calendar: calendar)
            expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        case .newPlaythrough:
            s = StoryState()
            s.playthroughStartedAt = now
        }
        return finish(s, now: now, config: config)
    }

    /// Re-applies saved workouts. Idempotent: ids already credited change nothing. Call it at launch
    /// before `tick` so workouts from the old week are credited before expiry.
    public static func reconcile(
        workouts: [StoryWorkoutRecord],
        state: StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) -> StoryState {
        var s = migratedVoice(state, calendar: calendar)
        process(workouts, &s, now: now, calendar: calendar, config: config)
        return finish(s, now: now, config: config)
    }

    /// "yyyy-MM-dd" in the calendar's time zone.
    public static func dayKey(for date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04ld-%02ld-%02ld", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// The state with any expired week archived, exactly as `.tick` would leave it, without changing the stored state.
    static func projected(_ state: StoryState, now: Date, calendar: Calendar, config: StoryConfig) -> StoryState {
        var s = state
        expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        return s
    }

    /// A file from before voice stages has no `metAt`: a finished story day shows she already met the player.
    /// Idempotent, since a new closing that records a done day also records `metAt`.
    static func migratedVoice(_ state: StoryState, calendar: Calendar) -> StoryState {
        var s = state
        guard s.metAt == nil, s.introDone, s.seenSceneIDs.contains(StorySceneID.firstRun),
              let first = s.storyDoneDayKeys.min() else { return s }
        s.metAt = startDate(forKey: first, calendar: calendar)
        s.metCycleNumber = s.archivedCycles.first { $0.dayKeys.contains(first) }?.number
            ?? s.currentCycle.flatMap { $0.dayKeys.contains(first) ? $0.number : nil }
        if !s.pendingWipe, let cycle = s.currentCycle,
           let seen = s.storyDoneDayKeys.filter(cycle.dayKeys.contains).min() {
            s.seenCycleNumber = cycle.number
            s.seenDayKey = seen
        }
        return s
    }

    // MARK: Visits

    private static func startVisit(_ id: String, _ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        // A story visit starts the week, even if the player then picks "Not today". `first-run` starts it at its workout.
        // After a clock rollback the new week must not overlap an archived one: start only past its last day.
        let today = dayKey(for: now, calendar: calendar)
        if s.introDone, s.currentCycle == nil, canStartWeek(onDayKey: today, s) {
            startWeek(&s, onDayKey: today, calendar: calendar, config: config)
        }
        // A wipe pending after Day 7 is cleared silently: the story has no wipe scene for it.
        if s.daySevenUnlocked { s.pendingWipe = false }
        if let existing = s.activeVisit, existing.sceneID == id { return }
        s.activeVisit = StoryVisit(sceneID: id, cycleNumber: s.currentCycle?.number)
    }

    /// Reaching the workout step (or skipping to it) in `first-run` starts week one, so that workout is day 1.
    private static func workoutReached(_ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        guard !s.introDone else { return }
        s.introDone = true
        let today = dayKey(for: now, calendar: calendar)
        startWeek(&s, onDayKey: today, calendar: calendar, config: config)
        let stash = s.preIntroWorkouts
        s.preIntroWorkouts = []
        for w in stash where w.dayKey == today {
            credit(id: w.id, startedAt: nil, dayKey: w.dayKey,finishedSets: w.finishedSets, poorFinishedSets: w.poorFinishedSets, &s, config: config)
        }
        if var visit = s.activeVisit {
            visit.cycleNumber = s.currentCycle?.number
            s.activeVisit = visit
        }
    }

    private static func finishVisitWorkout(workoutID: String, startedAt: Date, result: StoryWorkoutResult, _ s: inout StoryState, calendar: Calendar) {
        guard var visit = s.activeVisit else { return }
        visit.workoutID = workoutID
        visit.result = result
        visit.workoutDayKey = storedDayKey(id: workoutID, startedAt: startedAt, &s, calendar: calendar)
        s.usedWorkoutIDs.insert(workoutID)
        s.activeVisit = visit
    }

    /// A scene's closing was reached or skipped. Completing a wipe clears it; "done today" goes to the day the
    /// visit's workout started; "Not today" earns nothing.
    private static func finishScene(_ id: String, _ s: inout StoryState, now: Date, calendar: Calendar) {
        s.seenSceneIDs.insert(id)
        if StorySceneID.wipes.contains(id) { s.pendingWipe = false }
        guard let visit = s.activeVisit, visit.sceneID == id else { return }
        // Keep the visit's random picks with its saved result, so a replay after a reload shows the same lines.
        if !visit.randomPicks.isEmpty { s.savedPicks[id] = visit.randomPicks }
        if StorySceneID.ordinary.contains(id) { recordClosing(visit, &s, now: now, calendar: calendar) }
        if let result = visit.result {
            s.savedResults[id] = result
            if let key = visit.workoutDayKey, StorySceneID.ordinary.contains(id), !s.storyDoneDayKeys.contains(key) {
                s.storyDoneDayKeys.append(key)
                s.storyDoneDayKeys.sort()
                if s.storyDoneDayKeys.count > maxDoneDayKeys {
                    s.storyDoneDayKeys.removeFirst(s.storyDoneDayKeys.count - maxDoneDayKeys)
                }
            }
        }
        s.activeVisit = nil
    }

    /// The closing of an ordinary scene. She meets the player if the visit used a real workout (only a saved story
    /// workout or "Use today's workout" gives a visit a `workoutID`), and has seen them this week if the visit
    /// belongs to it.
    private static func recordClosing(_ visit: StoryVisit, _ s: inout StoryState, now: Date, calendar: Calendar) {
        if s.metAt == nil, visit.workoutID != nil {
            s.metAt = now
            s.metCycleNumber = visit.cycleNumber
        }
        if let number = s.currentCycle?.number, visit.cycleNumber == number, s.seenCycleNumber != number {
            s.seenCycleNumber = number
            s.seenDayKey = visit.workoutDayKey ?? dayKey(for: now, calendar: calendar)
        }
    }

    // MARK: Workouts

    private static func process(
        _ records: [StoryWorkoutRecord],
        _ s: inout StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig
    ) {
        // Workouts from before "Reset story" belong to the old playthrough.
        let ordered = records
            .filter { r in s.playthroughStartedAt.map { r.startedAt >= $0 } ?? true }
            .sorted { ($0.startedAt, $0.id) < ($1.startedAt, $1.id) }
        guard s.introDone else {
            stash(ordered, &s, now: now, calendar: calendar)
            return
        }
        // Oldest first, advancing weeks as of each workout's own start day, as the live path would have.
        for r in ordered {
            if let ignored = s.ignoredThrough, r.startedAt <= ignored { continue }
            let key = storedDayKey(id: r.id, startedAt: r.startedAt, &s, calendar: calendar)
            if r.startedAt <= now {
                expire(&s, asOfDayKey: key, calendar: calendar, config: config)
            }
            // The first workout after a week ends starts the next one. A stray rep (no finished set) does not.
            // A workout already credited, or from before a week reset, never starts one.
            if s.currentCycle == nil, r.startedAt <= now, r.finishedSets > 0, !s.creditedWorkoutIDs.contains(r.id),
               !startedBeforeReset(r.startedAt, s), canStartWeek(onDayKey: key, s) {
                startWeek(&s, onDayKey: key, calendar: calendar, config: config)
            }
            credit(id: r.id, startedAt: r.startedAt, dayKey: key,finishedSets: r.finishedSets, poorFinishedSets: r.poorFinishedSets, &s, config: config)
        }
        expireIfNeeded(&s, now: now, calendar: calendar, config: config)
    }

    /// The day key of a workout id, computed from its START the first time the id is seen and never recomputed.
    private static func storedDayKey(id: String, startedAt: Date, _ s: inout StoryState, calendar: Calendar) -> String {
        if s.workoutStartDates[id] == nil { s.workoutStartDates[id] = startedAt }
        if let known = s.workoutDayKeys[id] { return known }
        let key = dayKey(for: startedAt, calendar: calendar)
        s.workoutDayKeys[id] = key
        return key
    }

    private static func stash(_ ordered: [StoryWorkoutRecord], _ s: inout StoryState, now: Date, calendar: Calendar) {
        for r in ordered where !s.preIntroWorkouts.contains(where: { $0.id == r.id }) {
            let key = storedDayKey(id: r.id, startedAt: r.startedAt, &s, calendar: calendar)
            s.preIntroWorkouts.append(PreIntroWorkout(id: r.id, dayKey: key, finishedSets: r.finishedSets, poorFinishedSets: r.poorFinishedSets))
        }
        let today = dayKey(for: now, calendar: calendar)
        s.preIntroWorkouts.removeAll { $0.dayKey != today }
    }

    /// A workout counts only if its stored day falls inside the current week. An id is credited once.
    /// A day scores with at least one finished set; set counts are kept for every credited workout.
    private static func credit(
        id: String,
        startedAt: Date?,
        dayKey: String,
        finishedSets: Int,
        poorFinishedSets: Int,
        _ s: inout StoryState,
        config: StoryConfig
    ) {
        guard !s.creditedWorkoutIDs.contains(id) else { return }
        // A workout from before a week reset belongs to the week that was running then, never the new one.
        let beforeReset = startedAt.map { startedBeforeReset($0, s) } ?? false
        guard !beforeReset, var cycle = s.currentCycle, cycle.dayKeys.contains(dayKey) else {
            creditArchived(id: id, startedAt: startedAt, dayKey: dayKey,finishedSets: finishedSets, poorFinishedSets: poorFinishedSets, &s, config: config)
            return
        }
        s.creditedWorkoutIDs.insert(id)
        cycle.finishedSets += finishedSets
        cycle.poorFinishedSets += poorFinishedSets
        if finishedSets > 0 {
            s.storyWorkoutCount += 1
            if !cycle.creditedDayKeys.contains(dayKey) {
                cycle.creditedDayKeys.append(dayKey)
                cycle.score = min(cycle.creditedDayKeys.count, config.cycleLength)
                s.totalCreditedDays += 1
            }
        }
        s.currentCycle = cycle
        if cycle.score >= config.cycleLength { s.daySevenUnlocked = true }
    }

    /// A workout saved after its start week was archived (a midnight crossing, a late save) still counts for
    /// that week: its sets, days, grade, and the Day 7 unlock are updated in place. No new archive is made.
    /// A workout that started before every archived week matches none and is ignored.
    private static func creditArchived(
        id: String,
        startedAt: Date?,
        dayKey: String,
        finishedSets: Int,
        poorFinishedSets: Int,
        _ s: inout StoryState,
        config: StoryConfig
    ) {
        // A week ended early does not take workouts that started after it ended.
        guard let index = s.archivedCycles.firstIndex(where: { cycle in
            guard cycle.dayKeys.contains(dayKey) else { return false }
            guard let ended = cycle.endedEarlyAt, let startedAt else { return true }
            return startedAt < ended
        }) else { return }
        var archived = s.archivedCycles[index]
        s.creditedWorkoutIDs.insert(id)
        archived.finishedSets += finishedSets
        archived.poorFinishedSets += poorFinishedSets
        if finishedSets > 0 {
            s.storyWorkoutCount += 1
            if !archived.creditedDayKeys.contains(dayKey) {
                archived.creditedDayKeys.append(dayKey)
                archived.score = min(archived.creditedDayKeys.count, config.cycleLength)
                s.totalCreditedDays += 1
            }
        }
        archived.grade = config.grade(forScore: archived.score, finishedSets: archived.finishedSets, poorFinishedSets: archived.poorFinishedSets)
        s.archivedCycles[index] = archived
        if index == s.archivedCycles.count - 1 { s.lastScore = archived.score }
        if archived.score >= config.cycleLength { s.daySevenUnlocked = true }
    }

    // MARK: Weeks

    /// Archives exactly one week however long the absence. A clock behind `lastSeenDate` never expires anything.
    private static func expireIfNeeded(_ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        if let seen = s.lastSeenDate, now < seen { return }
        expire(&s, asOfDayKey: dayKey(for: now, calendar: calendar), calendar: calendar, config: config)
    }

    /// Archives the current week if `key` is past its last day. The next week does not start yet: it starts at
    /// the first workout or story visit. A week with no finished set is archived without a grade.
    private static func expire(_ s: inout StoryState, asOfDayKey key: String, calendar: Calendar, config: StoryConfig) {
        guard let cycle = s.currentCycle, let lastDay = cycle.dayKeys.last, key > lastDay else { return }
        endWeek(cycle, &s, calendar: calendar, config: config)
    }

    /// Ends the running week today. It is an ordinary week end, plus what lets the next week start the same day.
    private static func resetWeek(_ s: inout StoryState, now: Date, calendar: Calendar, config: StoryConfig) {
        expireIfNeeded(&s, now: now, calendar: calendar, config: config)
        guard let cycle = s.currentCycle else { return }
        let today = dayKey(for: now, calendar: calendar)
        endWeek(cycle, &s, calendar: calendar, config: config)
        let last = s.archivedCycles.count - 1
        s.archivedCycles[last].endedEarlyAt = now
        s.archivedCycles[last].endedEarlyDayKey = today
        // The old week's workouts are spent: day 1 does not offer them as "Use today's workout", or look done.
        s.usedWorkoutIDs.formUnion(s.creditedWorkoutIDs)
        s.storyDoneDayKeys.removeAll { $0 == today }
        s.notTodayDayKey = nil
    }

    private static func startedBeforeReset(_ startedAt: Date, _ s: StoryState) -> Bool {
        s.archivedCycles.contains { cycle in cycle.endedEarlyAt.map { startedAt < $0 } ?? false }
    }

    /// A new week never overlaps an archived one (after a clock rollback), except from the day a reset ended it.
    private static func canStartWeek(onDayKey key: String, _ s: StoryState) -> Bool {
        s.archivedCycles.allSatisfy { cycle in
            if let ended = cycle.endedEarlyDayKey { return key >= ended }
            return key > (cycle.dayKeys.last ?? "")
        }
    }

    private static func endWeek(_ cycle: StoryCycle, _ s: inout StoryState, calendar: Calendar, config: StoryConfig) {
        s.archivedCycles.append(ArchivedCycle(
            number: cycle.number,
            dayKeys: cycle.dayKeys,
            creditedDayKeys: cycle.creditedDayKeys,
            score: cycle.score,
            finishedSets: cycle.finishedSets,
            poorFinishedSets: cycle.poorFinishedSets,
            grade: config.grade(forScore: cycle.score, finishedSets: cycle.finishedSets, poorFinishedSets: cycle.poorFinishedSets)
        ))
        s.lastScore = cycle.score
        s.currentCycle = nil
        s.pendingWipe = true
        // A visit left open when its week ends plays its closing with the rough reaction, so the story can't get stuck.
        if var visit = s.activeVisit, visit.cycleNumber == cycle.number, visit.result == nil {
            visit.result = .rough
            visit.workoutID = nil
            visit.workoutDayKey = nil
            s.activeVisit = visit
        }
        trim(&s, calendar: calendar)
    }

    /// Keeps the newest finished weeks and forgets the workouts of the dropped ones, which `ignoredThrough` then
    /// keeps from coming back. Week numbers stay, so the next one follows on.
    private static func trim(_ s: inout StoryState, calendar: Calendar) {
        let excess = s.archivedCycles.count - StoryConfig.keptWeeks
        guard excess > 0 else { return }
        s.archivedCycles.removeFirst(excess)
        s.ratedCycleNumbers.formIntersection(s.archivedCycles.map(\.number))
        guard let oldest = s.archivedCycles.compactMap(\.dayKeys.first).min() else { return }
        let dropped = s.workoutDayKeys.filter { $0.value < oldest }.map(\.key)
        // After `advanceDay` the stored days run behind the real ones, so the dropped starts count too.
        let beforeOldest = startDate(forKey: oldest, calendar: calendar).addingTimeInterval(-1)
        s.ignoredThrough = ([s.ignoredThrough, beforeOldest].compactMap { $0 }
            + dropped.compactMap { s.workoutStartDates[$0] }).max()
        for id in dropped {
            s.creditedWorkoutIDs.remove(id)
            s.usedWorkoutIDs.remove(id)
            s.workoutDayKeys[id] = nil
            s.workoutResults[id] = nil
            s.workoutStartDates[id] = nil
        }
    }

    /// Every stored day key, one calendar day earlier. `lastSeenDate`, `metAt` and `endedEarlyAt` are moments
    /// compared with real workout times, so they stay.
    private static func moveDaysBack(_ s: inout StoryState, calendar: Calendar) {
        func back(_ key: String) -> String {
            // A week decoded without day keys holds empty ones, which stay empty.
            guard key.count == 10 else { return key }
            let noon = calendar.date(byAdding: .hour, value: 12, to: startDate(forKey: key, calendar: calendar))
            guard let noon, let day = calendar.date(byAdding: .day, value: -1, to: noon) else { return key }
            return dayKey(for: day, calendar: calendar)
        }
        if var cycle = s.currentCycle {
            cycle.startDayKey = back(cycle.startDayKey)
            cycle.dayKeys = cycle.dayKeys.map(back)
            cycle.creditedDayKeys = cycle.creditedDayKeys.map(back)
            s.currentCycle = cycle
        }
        for index in s.archivedCycles.indices {
            s.archivedCycles[index].dayKeys = s.archivedCycles[index].dayKeys.map(back)
            s.archivedCycles[index].creditedDayKeys = s.archivedCycles[index].creditedDayKeys.map(back)
            s.archivedCycles[index].endedEarlyDayKey = s.archivedCycles[index].endedEarlyDayKey.map(back)
        }
        if var visit = s.activeVisit {
            visit.workoutDayKey = visit.workoutDayKey.map(back)
            s.activeVisit = visit
        }
        s.storyDoneDayKeys = s.storyDoneDayKeys.map(back)
        for index in s.preIntroWorkouts.indices { s.preIntroWorkouts[index].dayKey = back(s.preIntroWorkouts[index].dayKey) }
        s.workoutDayKeys = s.workoutDayKeys.mapValues(back)
        s.seenDayKey = s.seenDayKey.map(back)
        s.notTodayDayKey = s.notTodayDayKey.map(back)
    }

    private static func startWeek(_ s: inout StoryState, onDayKey key: String, calendar: Calendar, config: StoryConfig) {
        let number = (s.archivedCycles.map(\.number).max() ?? 0) + 1
        s.currentCycle = makeCycle(number: number, start: startDate(forKey: key, calendar: calendar), calendar: calendar, config: config)
    }

    private static func startDate(forKey key: String, calendar: Calendar) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else {
            return Date(timeIntervalSince1970: 0)
        }
        return d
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
