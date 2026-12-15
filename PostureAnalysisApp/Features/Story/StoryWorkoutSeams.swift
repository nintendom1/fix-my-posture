import Foundation
import StoryProgress

/// Everything the app knows about one saved workout, for judging it.
struct StoryWorkoutFacts {
    let record: WorkoutRecord
    /// The items the coach saw finish, including work the workout ended on. Empty when only history is available.
    var items: [FinishedWorkoutItem] = []
    /// The plan that ran, so items never reached can be counted. Nil for a Quick Start exercise or for history.
    var plan: WorkoutPlan?
}

/// How a workout went, as the story keeps it (spec 3.3).
struct StoryAssessment: Equatable {
    var result: StoryWorkoutResult
    var finishedSets: Int
    var poorFinishedSets: Int
    var plannedSets: Int
}

/// Judges a saved workout. Phase 2 adapts `StoryWorkoutAssessment` (package 14a) to this.
protocol StoryWorkoutAssessing {
    func assess(_ facts: StoryWorkoutFacts) -> StoryAssessment
}

/// Picks a week's highlights. Phase 2 adapts `WeeklyHighlights` (package 14a) to this.
/// `weekStart` is the first day's midnight and `weekEnd` the midnight after the last day.
protocol StoryHighlighting {
    func highlights(history: [WorkoutRecord], weekStart: Date, weekEnd: Date, calendar: Calendar) -> [StoryHighlight]
}

/// Stands in until package 14a: every saved set with an amount is finished (history keeps only finished sets), no set
/// is judged poor, and a workout is rough when at least half of its entries were skipped.
struct HistoryStoryAssessor: StoryWorkoutAssessing {
    func assess(_ facts: StoryWorkoutFacts) -> StoryAssessment {
        let sets = facts.record.entries.flatMap(\.sets).filter { $0.reps > 0 || ($0.seconds ?? 0) > 0 }.count
        let skipped = facts.record.entries.filter { $0.outcome == .skipped }.count
        let rough = !facts.record.entries.isEmpty && skipped * 2 >= facts.record.entries.count
        return StoryAssessment(result: rough ? .rough : .complete, finishedSets: sets, poorFinishedSets: 0,
                               plannedSets: max(sets, facts.plan?.items.reduce(0) { $0 + $1.sets } ?? sets))
    }
}

/// Stands in until package 14a: no highlights, so the rating hides that section.
struct NoStoryHighlighting: StoryHighlighting {
    func highlights(history: [WorkoutRecord], weekStart: Date, weekEnd: Date, calendar: Calendar) -> [StoryHighlight] {
        []
    }
}

/// Hears about every workout saved to history, from the story or from direct training.
@MainActor
protocol StoryWorkoutSink: AnyObject {
    func workoutSaved(_ facts: StoryWorkoutFacts)
}
