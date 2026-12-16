import Foundation
import Narrative
import Observation
import StoryProgress

/// How a stand-in workout ends. The bridge's `storyWorkout` action and tests use it, so a run never needs the camera.
/// The player only ever sees "Not today"; the other two do nothing in Release builds.
enum StoryWorkoutChoice: String {
    case complete
    case rough
    case notToday
}

/// The weekly rating screen the visit is showing.
struct StoryRatingRequest: Equatable {
    var rating: StoryWeekRating
    /// Opened again from Progress: it records nothing.
    var isReplay = false
}

/// Runs a story visit: asks `StoryProgress` which scene or rating screen comes next, builds the player for it, saves
/// its place, runs the workout step and moves on. The story state belongs to `StoryProgressKeeper`.
@MainActor
@Observable
final class StoryHost {
    private(set) var model: StoryPlayerModel?
    private(set) var rating: StoryRatingRequest?
    /// True once the last scene of the visit is over: the overlay closes.
    private(set) var isVisitOver = false
    /// Why nothing can play (no story files, or a scene missing), for the overlay to show.
    private(set) var problem: String?
    /// Why the chosen workout could not start, for the chooser to show.
    private(set) var launchProblem: String?

    let content: StoryContent?
    let keeper: StoryProgressKeeper
    /// Starts real workouts. Nil where there is no persistence (and in most tests).
    @ObservationIgnored var launcher: (any StoryWorkoutLaunching)?
    /// Saves a stand-in workout into history, so the bridge's runs look like real ones.
    @ObservationIgnored var saveSyntheticRecord: ((WorkoutRecord) -> Void)?
    /// The planned days a scene's streak and perfect-week lines count.
    @ObservationIgnored var reminderSettings: () -> WorkoutReminderSettings = {
        UserDefaultsPreferences().workoutReminderSettings
    }

    @ObservationIgnored let audio: (any AudioDirecting)?
    @ObservationIgnored private var playedThisVisit: [String] = []
    /// A developer scene or a replay: it changes no story state.
    @ObservationIgnored private var isReadOnly = false
    /// True from the chooser starting a workout until its screen closes. Only that workout finishes the visit.
    @ObservationIgnored private(set) var isRunningWorkout = false {
        didSet { keeper.isStoryWorkoutRunning = isRunningWorkout }
    }

    init(content: StoryContent? = StoryContent.bundled(), keeper: StoryProgressKeeper,
         audio: (any AudioDirecting)? = nil) {
        self.content = content
        self.keeper = keeper
        self.audio = audio
        keeper.onWorkoutSaved = { [weak self] saved, record, result in
            self?.workoutWasSaved(saved, record: record, result: result)
        }
    }

    /// An unsaved story, for previews and tests.
    convenience init(content: StoryContent? = StoryContent.bundled(), state: StoryState = StoryState(),
                     config: StoryConfig = .placeholderDefault, audio: (any AudioDirecting)? = nil,
                     now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.init(content: content,
                  keeper: StoryProgressKeeper(state: state, config: config, now: now, calendar: calendar),
                  audio: audio)
    }

    var state: StoryState { keeper.state }
    var currentSceneID: String? { model?.sceneID }

    // MARK: A visit

    /// Starts a visit: what the plan names, or `scene` when a developer asked for one by name.
    func beginVisit(scene requested: String? = nil) {
        guard reset() else { return }
        if let requested {
            isReadOnly = true
            guard hasScene(requested) else { return }
            startModel(sceneID: requested, resuming: nil)
            return
        }
        keeper.apply(.tick)
        advance()
    }

    /// Plays a scene already seen again, with the saved result and lines. Changes nothing.
    func beginReplay(scene id: String) {
        guard reset() else { return }
        isReadOnly = true
        guard hasScene(id) else { return }
        startModel(sceneID: id, resuming: nil, replayPicks: keeper.state.savedPicks[id] ?? [:])
    }

    /// Shows a past week's rating again. Changes nothing.
    func beginRatingReplay(cycleNumber: Int) {
        guard reset() else { return }
        isReadOnly = true
        guard let week = keeper.rating(cycleNumber: cycleNumber) else {
            problem = "That week has no rating."
            return
        }
        rating = StoryRatingRequest(rating: week, isReplay: true)
    }

    /// Leaves the visit, as Close does. A scene left open keeps its place for next time.
    func endVisit() {
        model = nil
        rating = nil
        isVisitOver = false
        isRunningWorkout = false
        problem = nil
        launchProblem = nil
        playedThisVisit = []
    }

    // MARK: Rating

    /// The rating screen is up: the week counts as rated from this moment, whatever happens next.
    func ratingAppeared() {
        guard let rating, !rating.isReplay else { return }
        keeper.apply(.ratingShown(cycleNumber: rating.rating.cycleNumber))
    }

    func continueAfterRating() {
        guard let shown = rating else { return }
        rating = nil
        if shown.isReplay {
            isVisitOver = true
        } else {
            advance()
        }
    }

    // MARK: Workout step

    private var isAtWorkout: Bool { model?.phase == .awaitingWorkout }

    /// What the chooser offers as "Use today's workout": today's saved workouts no story visit has used.
    var unusedWorkouts: [WorkoutRecord] { isReadOnly ? [] : keeper.unusedWorkoutsToday() }

    /// Starts a real workout full screen. A developer scene or a replay just carries on.
    func launch(_ option: StoryWorkoutOption) {
        guard isAtWorkout else { return }
        launchProblem = nil
        guard !isReadOnly else {
            model?.completeWorkout(.complete)
            return
        }
        guard let launcher else { return }
        isRunningWorkout = true
        if let problem = launcher.launch(option) {
            isRunningWorkout = false
            launchProblem = problem
        }
    }

    /// The workout screen closed. The scene carries on if the workout was saved (or its week ended meanwhile).
    func workoutFlowDidClose() {
        isRunningWorkout = false
        refreshVisit()
    }

    /// The state moved on under the chooser: a week that ended gives the visit its rough result.
    func refreshVisit() {
        guard !isRunningWorkout, !isReadOnly, isAtWorkout, let visit = keeper.state.activeVisit,
              let result = visit.result else { return }
        model?.completeWorkout(result, extraFacts: visit.extraFacts)
    }

    func useTodaysWorkout(_ record: WorkoutRecord) {
        guard isAtWorkout, !isReadOnly else { return }
        let result = keeper.result(for: record)
        keeper.apply(.visitWorkoutFinished(workoutID: record.id.uuidString, startedAt: record.startedAt, result: result))
        model?.completeWorkout(result)
    }

    /// "Not today" plays the rough closing with no credit. Complete and Rough (developer only) save a synthetic
    /// workout through the same path a real one takes.
    func chooseWorkout(_ choice: StoryWorkoutChoice) {
        guard let model, isAtWorkout else { return }
        switch choice {
        case .notToday:
            if !isReadOnly { keeper.apply(.notToday) }
            model.completeWorkout(.rough)
        case .complete, .rough:
            #if DEBUG
            let rough = choice == .rough
            guard !isReadOnly else {
                model.completeWorkout(rough ? .rough : .complete)
                return
            }
            isRunningWorkout = true
            let record = Self.syntheticRecord(rough: rough, startedAt: keeper.now())
            saveSyntheticRecord?(record)
            keeper.workoutSaved(StoryWorkoutFacts(record: record))
            workoutFlowDidClose()
            #else
            break
            #endif
        }
    }

    /// Made-up sets only, each on its exercise's target. A rough one finishes one item and skips the other.
    static func syntheticRecord(rough: Bool, startedAt: Date) -> WorkoutRecord {
        func onTarget(_ id: ExerciseID) -> RecordedSet {
            RecordedSet(reps: ExerciseCatalog.definition(for: id)?.targetReps.lowerBound ?? 1)
        }
        let done = WorkoutRecordEntry(exerciseID: .airSquat, name: "Synthetic squat", outcome: .completed,
                                      sets: [onTarget(.airSquat)])
        let other = WorkoutRecordEntry(exerciseID: .pushUp, name: "Synthetic push-up",
                                       outcome: rough ? .skipped : .completed,
                                       sets: rough ? [] : [onTarget(.pushUp)])
        return WorkoutRecord(startedAt: startedAt, endedAt: startedAt.addingTimeInterval(600),
                             planName: "Synthetic workout", entries: [done, other])
    }

    // MARK: Private

    private func reset() -> Bool {
        endVisit()
        isReadOnly = false
        guard keeper.isAvailable else {
            problem = "The story could not be read."
            return false
        }
        guard content != nil else {
            problem = "The story files are not in this build."
            return false
        }
        return true
    }

    private func hasScene(_ id: String) -> Bool {
        guard content?.hasScene(id) == true else {
            problem = "There is no scene named \"\(id)\"."
            return false
        }
        return true
    }

    /// Takes the next item of the plan: a saved scene, a new scene or a rating screen.
    private func advance() {
        for item in keeper.plan(playedThisVisit: playedThisVisit) {
            switch item {
            case .resume(let visit):
                startModel(sceneID: visit.sceneID, resuming: visit)
                return
            case .scene(let id):
                keeper.apply(.visitStarted(sceneID: id))
                startModel(sceneID: id, resuming: nil)
                return
            case .rating(let number):
                guard let week = keeper.rating(cycleNumber: number) else { continue }
                model = nil
                rating = StoryRatingRequest(rating: week)
                return
            }
        }
        isVisitOver = true
    }

    /// The scene's own workout was saved: the visit takes its result, and the facts its extra lines read. A workout
    /// reused with "Use today's workout" gets none, so she adds nothing about it.
    private func workoutWasSaved(_ saved: WorkoutRecord, record: StoryWorkoutRecord, result: StoryWorkoutResult) {
        guard isRunningWorkout, keeper.state.activeVisit != nil else { return }
        keeper.apply(.visitWorkoutFinished(workoutID: record.id, startedAt: record.startedAt, result: result))
        keeper.apply(.visitExtraFacts(StoryExtraFacts.compute(
            record: saved,
            history: keeper.history?() ?? [],
            settings: reminderSettings(),
            storyWorkouts: keeper.state.storyWorkoutCount,
            calendar: keeper.calendar
        )))
    }

    private func startModel(sceneID: String, resuming visit: StoryVisit?, replayPicks: [String: Int]? = nil) {
        guard let content else { return }
        let player = StoryPlayerModel(
            script: content.script,
            speakerNames: content.speakerNames,
            storyWorkouts: max(1, keeper.state.storyWorkoutCount),
            workoutsThisWeek: keeper.state.currentCycle?.score ?? 0
        )
        let readOnly = isReadOnly
        let savedResult = keeper.state.savedResults[sceneID]
        player.onProgress = { [weak self] node, picks in
            guard !readOnly else { return }
            self?.keeper.apply(.visitProgressed(node: node, randomPicks: picks))
        }
        player.onWorkoutReached = { [weak self, weak player] in
            if replayPicks != nil {
                player?.completeWorkout(savedResult ?? .rough)
            } else if !readOnly {
                self?.keeper.apply(.visitWorkoutReached)
            }
        }
        player.closeContext = { [weak self] in
            let visit = self?.keeper.state.activeVisit
            return (saves: !readOnly, weekRunning: visit?.cycleNumber != nil && visit?.result == nil,
                    savedWorkout: visit?.workoutID != nil)
        }
        player.onMoodChanged = { [weak self] mood in self?.audio?.setStoryMood(mood) }
        player.onFinished = { [weak self] skipped in self?.sceneFinished(sceneID, skipped: skipped) }
        model = player
        if let visit {
            player.resume(scene: sceneID, node: visit.node, picks: visit.randomPicks, result: visit.result,
                          extraFacts: visit.extraFacts)
        } else if let replayPicks {
            player.resume(scene: sceneID, node: nil, picks: replayPicks, result: nil)
        } else {
            player.start(scene: sceneID)
        }
        if case .failed(let message) = player.phase { problem = message }
    }

    private func sceneFinished(_ id: String, skipped: Bool) {
        guard !isReadOnly else {
            isVisitOver = true
            return
        }
        keeper.apply(skipped ? .sceneSkipped(id: id) : .sceneCompleted(id: id))
        playedThisVisit.append(id)
        advance()
    }
}
