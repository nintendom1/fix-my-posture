import Foundation

/// One step of a story visit, in play order.
public enum StoryPlanItem: Equatable, Sendable {
    /// Resume the unfinished scene exactly where it was left.
    case resume(StoryVisit)
    /// Play this scene from the start.
    case scene(String)
    /// Show the weekly rating screen for this week, then send `.ratingShown`.
    case rating(cycleNumber: Int)
}

/// What the rating screen shows. The highlights are plain values stored with the archived week.
public struct StoryWeekRating: Equatable, Sendable {
    public var cycleNumber: Int
    public var score: Int
    /// Nil for a week with no finished set (it is never rated).
    public var grade: String?
    public var dayKeys: [String]
    public var creditedDayKeys: [String]
    public var highlights: [StoryHighlight]
}

/// Everything Home shows about the story, from one call.
public struct StoryHomeSnapshot: Equatable, Sendable {
    public var cycleNumber: Int
    /// 1...7. Between weeks it is the last day of the finished week.
    public var dayNumber: Int
    /// One flag per day of the week shown: true when that day has a finished set.
    public var creditedDays: [Bool]
    /// The index (0...6) of today in `creditedDays`; nil between weeks.
    public var todayIndex: Int?
    /// The week ended and the next has not started: show the finished week's dots and "A new week starts when you do."
    public var isBetweenWeeks: Bool
    public var isCompanionPresent: Bool
    public var isTodayDone: Bool
}

extension StoryProgress {
    // MARK: Which scene plays (spec 3.2, 3.6)

    /// What Continue Story plays, in order. Call it when the button is tapped, and again after each item
    /// finishes, passing the scene ids played so far in this visit; the rest follows from the state.
    ///
    /// 1. An unfinished scene resumes.
    /// 2. Intro not done: `first-run`.
    /// 3. Day 7 unlocked and unseen: `day-7`.
    /// 4. Wipe pending and Day 7 not unlocked: `wipe-first` if never seen, otherwise `wipe-again`.
    /// 5. Otherwise `daily`, also for a second visit on one day.
    ///
    /// The weekly rating goes where the table in spec 3.6 says: before the day's scene for a finished week
    /// (after `day-7` when that week reached 7/7 and day 7 was not opened), after `day-7` or after the visit's
    /// closing for a week that just reached 7/7.
    public static func plan(
        state: StoryState,
        now: Date,
        calendar: Calendar,
        config: StoryConfig,
        playedThisVisit: [String] = []
    ) -> [StoryPlanItem] {
        let s = projected(state, now: now, calendar: calendar, config: config)
        if let visit = s.activeVisit { return [.resume(visit)] }

        let played = Set(playedThisVisit)
        let ordinaryPlayed = !played.isDisjoint(with: StorySceneID.ordinary)
        let daySevenDue = s.daySevenUnlocked
            && !s.seenSceneIDs.contains(StorySceneID.daySeven) && !played.contains(StorySceneID.daySeven)

        let archivedDue = s.archivedCycles.last.flatMap { $0.score >= 1 && !s.ratedCycleNumbers.contains($0.number) ? $0 : nil }
        let currentDue = s.currentCycle.flatMap { $0.score >= config.cycleLength && !s.ratedCycleNumbers.contains($0.number) ? $0.number : nil }

        var items: [StoryPlanItem] = []
        var daySevenPlaced = false
        var currentPlaced = false

        if let archived = archivedDue {
            if daySevenDue, archived.score >= config.cycleLength {
                // Reached 7/7 but not opened until the week was over: day-7, then the rating, then the ordinary scene.
                items += [.scene(StorySceneID.daySeven), .rating(cycleNumber: archived.number)]
                daySevenPlaced = true
            } else {
                items.append(.rating(cycleNumber: archived.number))
            }
        }
        if daySevenDue, !daySevenPlaced {
            items.append(.scene(StorySceneID.daySeven))
            if let current = currentDue {
                items.append(.rating(cycleNumber: current))
                currentPlaced = true
            }
            daySevenPlaced = true
        }
        if !ordinaryPlayed {
            items.append(.scene(ordinaryScene(s)))
        }
        // A week that reached 7/7 is rated after day-7's last line, or after the visit's closing when day 7 was seen before.
        if let current = currentDue, !currentPlaced, ordinaryPlayed || played.contains(StorySceneID.daySeven) {
            items.append(.rating(cycleNumber: current))
        }
        return items
    }

    /// The scene a visit with no special case plays.
    private static func ordinaryScene(_ s: StoryState) -> String {
        if !s.introDone { return StorySceneID.firstRun }
        if s.pendingWipe, !s.daySevenUnlocked {
            return s.seenSceneIDs.contains(StorySceneID.wipeFirst) ? StorySceneID.wipeAgain : StorySceneID.wipeFirst
        }
        return StorySceneID.daily
    }

    /// The rating screen's data for a week that is current (reached 7/7) or archived. Nil when the week is unknown.
    public static func weekRating(cycleNumber: Int, state: StoryState, now: Date, calendar: Calendar, config: StoryConfig) -> StoryWeekRating? {
        let s = projected(state, now: now, calendar: calendar, config: config)
        if let archived = s.archivedCycles.first(where: { $0.number == cycleNumber }) {
            return StoryWeekRating(
                cycleNumber: archived.number,
                score: archived.score,
                grade: archived.grade,
                dayKeys: archived.dayKeys,
                creditedDayKeys: archived.creditedDayKeys,
                highlights: archived.highlights
            )
        }
        if let cycle = s.currentCycle, cycle.number == cycleNumber {
            return StoryWeekRating(
                cycleNumber: cycle.number,
                score: cycle.score,
                grade: config.grade(forScore: cycle.score, finishedSets: cycle.finishedSets, poorFinishedSets: cycle.poorFinishedSets),
                dayKeys: cycle.dayKeys,
                creditedDayKeys: cycle.creditedDayKeys,
                highlights: []
            )
        }
        return nil
    }

    /// Saved workouts from `dayKey` that no story visit has used yet, for "Use today's workout". Sorted by id.
    public static func unusedWorkoutIDs(onDayKey dayKey: String, state: StoryState) -> [String] {
        state.creditedWorkoutIDs
            .filter { state.workoutDayKeys[$0] == dayKey && !state.usedWorkoutIDs.contains($0) }
            .sorted()
    }

    // MARK: Home (spec 3A point 3, 3.7)

    /// Her presence on Home. She is away on Day 1 of any week until Day 7 is unlocked, and present from Day 2 by
    /// calendar whether or not the player trained. Between weeks, and before the story begins, Home is empty
    /// until Day 7 is unlocked. Notifications still show her on Day 1; this is only Home.
    public static func isCompanionPresent(state: StoryState, now: Date, calendar: Calendar, config: StoryConfig) -> Bool {
        if state.daySevenUnlocked { return true }
        let s = projected(state, now: now, calendar: calendar, config: config)
        guard s.introDone, let cycle = s.currentCycle else { return false }
        guard let index = cycle.dayKeys.firstIndex(of: dayKey(for: now, calendar: calendar)) else { return false }
        return index >= 1
    }

    /// True once today's story is done: a scene's closing was reached or skipped after a workout that started
    /// today. "Not today" does not earn it, and it clears at midnight by itself.
    public static func isTodayDone(state: StoryState, now: Date, calendar: Calendar) -> Bool {
        state.storyDoneDayKeys.contains(dayKey(for: now, calendar: calendar))
    }

    public static func homeSnapshot(state: StoryState, now: Date, calendar: Calendar, config: StoryConfig) -> StoryHomeSnapshot {
        let s = projected(state, now: now, calendar: calendar, config: config)
        let today = dayKey(for: now, calendar: calendar)
        let present = isCompanionPresent(state: state, now: now, calendar: calendar, config: config)
        let done = isTodayDone(state: state, now: now, calendar: calendar)
        if let cycle = s.currentCycle {
            let index = cycle.dayKeys.firstIndex(of: today)
            return StoryHomeSnapshot(
                cycleNumber: cycle.number,
                dayNumber: min(max((index ?? 0) + 1, 1), config.cycleLength),
                creditedDays: cycle.dayKeys.map { cycle.creditedDayKeys.contains($0) },
                todayIndex: index,
                isBetweenWeeks: false,
                isCompanionPresent: present,
                isTodayDone: done
            )
        }
        if s.introDone, let archived = s.archivedCycles.last {
            return StoryHomeSnapshot(
                cycleNumber: archived.number,
                dayNumber: archived.dayKeys.count,
                creditedDays: archived.dayKeys.map { archived.creditedDayKeys.contains($0) },
                todayIndex: nil,
                isBetweenWeeks: true,
                isCompanionPresent: present,
                isTodayDone: done
            )
        }
        return StoryHomeSnapshot(
            cycleNumber: 1,
            dayNumber: 1,
            creditedDays: Array(repeating: false, count: config.cycleLength),
            todayIndex: nil,
            isBetweenWeeks: false,
            isCompanionPresent: present,
            isTodayDone: done
        )
    }
}
