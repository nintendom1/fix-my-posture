import AdaptiveTraining
import Foundation

/// What the story's chooser can start.
enum StoryWorkoutOption: Equatable {
    case todaySession
    case routine(UUID)
    case quickStart(ExerciseID)
}

struct StoryWorkoutEntry: Equatable {
    let title: String
    let option: StoryWorkoutOption
}

/// The choices the chooser shows and the way to start one.
@MainActor
protocol StoryWorkoutLaunching: AnyObject {
    /// Nil when there is no Today's Session to run now.
    var todaySessionEntry: StoryWorkoutEntry? { get }
    var routineEntries: [StoryWorkoutEntry] { get }
    var exerciseEntries: [StoryWorkoutEntry] { get }
    /// Presents the workout over the story. Returns why it could not, or nil.
    func launch(_ option: StoryWorkoutOption) -> String?
}

/// Starts the same full-screen workout flows Home does, without closing the story underneath.
@MainActor
final class StoryWorkoutLauncher: StoryWorkoutLaunching {
    private let router: AppRouter
    private let todaySession: (any TodaySessionHeroProviding)?
    private let routines: (any RoutineRepository)?
    private let exerciseCatalog: any ExerciseCatalogProviding
    private let now: () -> Date

    init(router: AppRouter, todaySession: (any TodaySessionHeroProviding)?, routines: (any RoutineRepository)?,
         exerciseCatalog: any ExerciseCatalogProviding, now: @escaping () -> Date) {
        self.router = router
        self.todaySession = todaySession
        self.routines = routines
        self.exerciseCatalog = exerciseCatalog
        self.now = now
    }

    var todaySessionEntry: StoryWorkoutEntry? {
        guard case .ready(let session) = todaySession?.status(asOf: now()) else { return nil }
        return StoryWorkoutEntry(title: "Today's Session: \(CalibrationCopy.areaName(session.family))",
                                 option: .todaySession)
    }

    var routineEntries: [StoryWorkoutEntry] {
        ((try? routines?.list()) ?? [])
            .filter { !$0.plan(in: exerciseCatalog.all).items.isEmpty }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            .map { StoryWorkoutEntry(title: $0.name, option: .routine($0.id)) }
    }

    var exerciseEntries: [StoryWorkoutEntry] {
        exerciseCatalog.all.map { StoryWorkoutEntry(title: $0.presentation.shortName, option: .quickStart($0.id)) }
    }

    func launch(_ option: StoryWorkoutOption) -> String? {
        switch option {
        case .todaySession:
            guard let todaySession, todaySession.start(asOf: now()) != nil else {
                return todaySession?.lastStartProblem ?? "Today's Session couldn't start."
            }
            router.presentOverStory(.todaySession)
        case .routine(let id):
            router.presentOverStory(.workout(exerciseID: nil, routineID: id))
        case .quickStart(let id):
            router.presentOverStory(.workout(exerciseID: id, routineID: nil))
        }
        return nil
    }
}
