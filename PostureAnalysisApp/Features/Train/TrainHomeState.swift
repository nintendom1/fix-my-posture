import Foundation

struct TrainHomeRoutinePresentation: Equatable {
    let id: UUID
    let name: String
    let exerciseCount: Int
    let setCount: Int
    let estimatedMinutes: Int?
    let lastDoneLabel: String?
    let chips: [String]
    let canStart: Bool

    var summary: String {
        let exerciseText = exerciseCount == 1 ? "1 exercise" : "\(exerciseCount) exercises"
        let setText = setCount == 1 ? "1 set" : "\(setCount) sets"
        return "\(exerciseText) · \(setText)"
    }

    var summaryWithEstimate: String {
        guard let estimatedMinutes else { return summary }
        return "\(summary) · about \(estimatedMinutes) min"
    }
}

struct TrainExerciseTile: Equatable, Identifiable {
    let id: ExerciseID
    let name: String
    let target: String
    let gradient: ExerciseGradient
    let symbolName: String
}

struct TrainLastWorkoutPresentation: Equatable {
    let dateLabel: String
    let summary: String
}

enum TrainTodayHeroKind: Equatable {
    case ready
    case completed
    case needsCalibration
}

enum TrainTodayHeroAction: Equatable {
    case startTodaySession
    case findStartingPoint
}

struct TrainTodayHeroPresentation: Equatable {
    let kind: TrainTodayHeroKind
    let eyebrow: String
    let title: String
    let subtitle: String
    let action: TrainTodayHeroAction?
    let actionTitle: String?
    var startProblem: String? = nil
}

struct TrainHomeState: Equatable {
    let dateLabel: String
    let heroRoutine: TrainHomeRoutinePresentation?
    let routineChoices: [TrainHomeRoutinePresentation]
    var isRoutinePickerPresented: Bool
    let exercises: [TrainExerciseTile]
    let lastWorkout: TrainLastWorkoutPresentation?
    var showsPersonaIntro = false
    var todayHero: TrainTodayHeroPresentation? = nil
    /// Cycle, day and the seven dots. Stubbed until the story data is linked.
    var story: StoryHomeState = .placeholder

    var showsCreateRoutineEmptyState: Bool { !routineChoices.contains { $0.canStart } }
}

enum TrainHomeIntent: Equatable {
    case appeared
    case startRoutine
    case pickAnother
    case selectRoutine(UUID)
    case dismissRoutinePicker
    case startExercise(ExerciseID)
    case createRoutine
    case openSettings
    case dismissPersonaIntro
    case openPersonaSettings
    case openLibrary
    case openHistory
    case startTodaySession
    case findStartingPoint
    /// Opens the Continue Story overlay. Training itself never needs it.
    case continueStory
    /// The saved story changed, or the day moved on.
    case storyChanged
}

enum TrainHomeDateFormatter {
    static func label(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEEE, MMM d"
        return formatter.string(from: date)
    }

    static func weekday(_ date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
}
