import Foundation

/// Every accessibility label Home gives its controls, in one place, so the views and the parity test use the same words.
/// The reskin keeps every label the Train screen had; Continue Story and the week record are new.
enum HomeAccessibility {
    static let allExercises = "All Exercises"
    static let continueStory = "Continue Story"
    static let startRoutine = "Start Routine"
    static let pickAnother = "Pick another"
    static let createRoutine = "Create Routine"
    static let personaDismiss = "Got it"
    static let personaSettings = "Settings"
    static let closeStory = "Close"
    static let skipOpening = "Opening animation"

    static func continueStory(isTodayDone: Bool) -> String {
        isTodayDone ? "\(continueStory), done for today" : continueStory
    }

    static func startNamedRoutine(_ name: String) -> String { "Start \(name)" }
    static func orStartNamedRoutine(_ name: String) -> String { "Or start \(name)" }
    static func exerciseTile(name: String, target: String) -> String { "\(name), \(target)" }

    static func cycleRecord(_ story: StoryHomeState) -> String {
        "Week record. \(story.summary). \(story.filledDays) of \(StoryHomeState.dayCount) days complete."
            + (story.isBetweenWeeks ? " \(StoryHomeState.betweenWeeksMessage)" : "")
    }

    /// The label of every control the Train screen had for a state, as it stood before the Home reskin, but for Settings,
    /// which is a tab now. The parity test checks that Home still offers each of them.
    static func legacyControlLabels(for state: TrainHomeState) -> [String] {
        var labels: [String] = []
        if state.showsPersonaIntro { labels += [personaDismiss, personaSettings] }
        let routine = state.heroRoutine
        if let hero = state.todayHero {
            if let title = hero.actionTitle, hero.action != nil {
                labels.append(title)
            } else if hero.kind == .completed, let routine {
                labels.append(startNamedRoutine(routine.name))
            }
            if hero.kind != .completed, let routine { labels.append(orStartNamedRoutine(routine.name)) }
        } else if routine != nil {
            labels += [startRoutine, pickAnother]
        } else if state.showsCreateRoutineEmptyState {
            labels.append(createRoutine)
        }
        labels.append(allExercises)
        labels += state.exercises.map { exerciseTile(name: $0.name, target: $0.target) }
        if let last = state.lastWorkout { labels.append("\(last.dateLabel), \(last.summary)") }
        return labels
    }

    /// The labels Home gives the same controls now.
    static func controlLabels(for state: TrainHomeState) -> [String] {
        var labels: [String] = []
        if state.showsPersonaIntro { labels += [personaDismiss, personaSettings] }
        labels.append(continueStory(isTodayDone: state.story.isTodayDone))
        let routine = state.heroRoutine
        if let hero = state.todayHero {
            if let title = hero.actionTitle, hero.action != nil {
                labels.append(title)
            } else if hero.kind == .completed, let routine {
                labels.append(startNamedRoutine(routine.name))
            }
            if hero.kind != .completed, let routine { labels.append(orStartNamedRoutine(routine.name)) }
        } else if routine != nil {
            labels += [startRoutine, pickAnother]
        } else if state.showsCreateRoutineEmptyState {
            labels.append(createRoutine)
        }
        labels.append(allExercises)
        labels += state.exercises.map { exerciseTile(name: $0.name, target: $0.target) }
        if let last = state.lastWorkout { labels.append("\(last.dateLabel), \(last.summary)") }
        return labels
    }
}
