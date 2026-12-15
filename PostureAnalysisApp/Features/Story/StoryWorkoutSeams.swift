import Foundation
import StoryProgress

/// Everything the app knows about one saved workout, for judging it.
struct StoryWorkoutFacts {
    let record: WorkoutRecord
    /// Every occurrence the coach's workout ran (`WorkoutCoachModel.storyWorkoutItems()`). Empty when only the history
    /// record is available.
    var items: [FinishedWorkoutItem] = []
}

protocol StoryWorkoutAssessing {
    func assess(_ facts: StoryWorkoutFacts) -> StoryWorkoutAssessment
}

/// Picks a week's highlights. `weekStart` is the first day's midnight and `weekEnd` the midnight after the last day.
protocol StoryHighlighting {
    func highlights(history: [WorkoutRecord], weekStart: Date, weekEnd: Date, calendar: Calendar) -> [StoryHighlight]
}

/// Judges a live workout from its items. A record read back from history (launch reconcile, a synthetic workout) has
/// none, and keeps only finished sets with no targets or form: each set with an amount counts, none is poor, and the
/// workout is rough when at least half of its entries were skipped.
struct CoachStoryAssessor: StoryWorkoutAssessing {
    func assess(_ facts: StoryWorkoutFacts) -> StoryWorkoutAssessment {
        guard facts.items.isEmpty else { return StoryWorkoutAssessment.assess(items: facts.items) }
        let entries = facts.record.entries
        let sets = entries.flatMap(\.sets).filter { $0.reps > 0 || ($0.seconds ?? 0) > 0 }.count
        let skipped = entries.filter { $0.outcome == .skipped }.count
        let rough = entries.isEmpty || skipped * 2 >= entries.count
        return StoryWorkoutAssessment(result: rough ? .rough : .complete, finishedSets: sets, poorFinishedSets: 0,
                                      plannedSets: sets)
    }
}

struct WeeklyStoryHighlighting: StoryHighlighting {
    func highlights(history: [WorkoutRecord], weekStart: Date, weekEnd: Date, calendar: Calendar) -> [StoryHighlight] {
        WeeklyHighlights.compute(history: history, weekStart: weekStart, weekEnd: weekEnd, calendar: calendar)
    }
}

/// Hears about every workout saved to history, from the story or from direct training.
@MainActor
protocol StoryWorkoutSink: AnyObject {
    func workoutSaved(_ facts: StoryWorkoutFacts)
}
