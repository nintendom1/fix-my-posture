import Foundation
import Narrative

/// The numbers a scene's extra lines read about the workout it has just seen, worked out with the same rules as the
/// notifications that would say the same things.
enum StoryExtraFacts {
    /// - Parameters:
    ///   - record: the story workout that was just saved.
    ///   - history: every saved workout; `record` may or may not be in it yet.
    ///   - storyWorkouts: workouts since the story began, counting this one.
    static func compute(record: WorkoutRecord, history: [WorkoutRecord], settings: WorkoutReminderSettings,
                        storyWorkouts: Int, calendar: Calendar,
                        policy: NotificationPolicy = .standard) -> [String: Int] {
        let records = history.filter { $0.id != record.id } + [record]
        let achievements = achievements(for: record, records: records, settings: settings, calendar: calendar)
        let milestone = achievements.first { $0.key.kind == "milestone" }
            .flatMap { $0.values["count"] }.flatMap(Int.init) ?? 0

        let streak = PlannedDaysStreak.summarize(records: records, settings: settings, asOf: record.endedAt,
                                                 calendar: calendar)
        // A workout on a rest day does not move the streak, so it neither reaches a milestone nor passes a record.
        let streakGrew = streak.todayIsPlanned
        let reachedMilestone = policy.isMajorMilestone(streak.current) || streak.current == policy.weekMilestone
        // Only the day the record is first passed: a run that keeps growing is not news every day.
        let newBest = streak.previousRecord >= policy.personalBestMinimumRecord
            && streak.current == streak.previousRecord + 1

        let firstToday = NotificationScenarioSelector.isFirstWorkoutOfDay(records: records, record: record,
                                                                          calendar: calendar)
        let values: [FactID: Int] = [
            NarrativeFacts.workoutMilestoneID: milestone,
            NarrativeFacts.milestoneIsStoryCountID: milestone > 0 && milestone == storyWorkouts ? 1 : 0,
            NarrativeFacts.streakMilestoneID: streakGrew && reachedMilestone ? streak.current : 0,
            NarrativeFacts.bestStreakID: streakGrew && newBest ? 1 : 0,
            NarrativeFacts.prWeightID: achievements.contains { $0.key.kind == "pr.weight" } ? 1 : 0,
            NarrativeFacts.prRepsID: achievements.contains { $0.key.kind == "pr.reps" } ? 1 : 0,
            NarrativeFacts.perfectWeekID: isPerfectWeek(on: record.endedAt, records: records, settings: settings,
                                                        calendar: calendar, policy: policy) ? 1 : 0,
            NarrativeFacts.firstWorkoutTodayID: firstToday ? 1 : 0
        ]
        return Dictionary(uniqueKeysWithValues: values.map { ($0.key.rawValue, $0.value) })
    }

    /// Workout milestones and records, as the persona's achievement detector finds them for this workout.
    private static func achievements(for record: WorkoutRecord, records: [WorkoutRecord],
                                     settings: WorkoutReminderSettings, calendar: Calendar) -> [PersonaObservation] {
        let context = PersonaContextBuilder.build(
            history: PersonaHistory(records: records), settings: settings, extraPersonableEnabled: false,
            personaResetDate: nil, traceState: .empty, trigger: .workoutSaved(record),
            acknowledgmentWillFire: false, appIsActive: true, now: record.endedAt, calendar: calendar
        )
        return AchievementDetector.observations(context, asOf: record.endedAt, projected: false, policy: .standard)
    }

    /// The perfect-week acknowledgment's rule: today is the last planned day of a Monday to Sunday week with enough
    /// planned days, and every one of them has a workout. `NotificationScenarioSelector` only reports it when no
    /// higher scenario matches, so it is worked out again here.
    private static func isPerfectWeek(on date: Date, records: [WorkoutRecord], settings: WorkoutReminderSettings,
                                      calendar: Calendar, policy: NotificationPolicy) -> Bool {
        var mondayFirst = calendar
        mondayFirst.firstWeekday = 2
        let today = calendar.startOfDay(for: date)
        guard let week = mondayFirst.dateInterval(of: .weekOfYear, for: today),
              let sunday = mondayFirst.date(byAdding: .day, value: -1, to: week.end) else { return false }
        let planned = PlannedDays.list(in: week.start...sunday, settings: settings, calendar: calendar)
        guard planned.count >= policy.perfectWeekMinimumPlannedDays,
              let last = planned.last, calendar.isDate(last, inSameDayAs: today) else { return false }
        return planned.allSatisfy { day in records.contains { calendar.isDate($0.endedAt, inSameDayAs: day) } }
    }
}
