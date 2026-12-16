import Foundation
import Narrative
import Observation
import StoryProgress

/// What the stand-in workout step offers. Package 14 replaces it with the real chooser (Today's Session, a routine,
/// Quick Start or "Not today").
enum StoryWorkoutChoice: String, CaseIterable {
    case complete
    case rough
    case notToday

    /// "Not today" is the only choice in Release builds.
    static var available: [StoryWorkoutChoice] {
        #if DEBUG
        return allCases
        #else
        return [.notToday]
        #endif
    }

    var title: String {
        switch self {
        case .complete: return "Complete"
        case .rough: return "Rough"
        case .notToday: return "Not today"
        }
    }
}

/// Runs a story visit: asks `StoryProgress` which scene plays, builds the player for it, saves its place, hands the
/// workout step to a stand-in, and moves on to the next scene. The story state lives in memory only for now;
/// persisting it is package 14.
@MainActor
@Observable
final class StoryHost {
    private(set) var model: StoryPlayerModel?
    /// The story state, in memory only.
    private(set) var state: StoryState
    /// True once the last scene of the visit is over: the overlay closes.
    private(set) var isVisitOver = false
    /// Why nothing can play (no story files, or a scene missing), for the overlay to show.
    private(set) var problem: String?

    let content: StoryContent?
    let config: StoryConfig

    @ObservationIgnored private let audio: (any AudioDirecting)?
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private var playedThisVisit: [String] = []
    /// A scene opened by name for a developer: it changes no story state.
    @ObservationIgnored private var isDeveloperScene = false

    init(content: StoryContent? = StoryContent.bundled(), state: StoryState = StoryState(),
         config: StoryConfig = .placeholderDefault, audio: (any AudioDirecting)? = nil,
         now: @escaping () -> Date = Date.init, calendar: Calendar = .current) {
        self.content = content
        self.state = state
        self.config = config
        self.audio = audio
        self.now = now
        self.calendar = calendar
    }

    var currentSceneID: String? { model?.sceneID }

    // MARK: A visit

    /// Starts a visit: the scene the plan names, or `scene` when a developer asked for one by name.
    func beginVisit(scene requested: String? = nil) {
        isVisitOver = false
        problem = nil
        playedThisVisit = []
        guard let content else {
            problem = "The story files are not in this build."
            model = nil
            return
        }
        if let requested {
            isDeveloperScene = true
            guard content.hasScene(requested) else {
                problem = "There is no scene named \"\(requested)\"."
                model = nil
                return
            }
            startModel(sceneID: requested, resuming: nil)
            return
        }
        isDeveloperScene = false
        apply(.tick)
        let items = StoryProgress.plan(state: state, now: now(), calendar: calendar, config: config)
        for item in items {
            switch item {
            case .resume(let visit):
                startModel(sceneID: visit.sceneID, resuming: visit)
                return
            case .scene(let id):
                apply(.visitStarted(sceneID: id))
                startModel(sceneID: id, resuming: nil)
                return
            case .rating:
                continue // The rating screen is package 14's.
            }
        }
        isVisitOver = true
    }

    /// The workout stand-in's answer. Complete and Rough save a workout (Rough with a poor set), "Not today" saves
    /// none; either way the scene carries on with the matching reaction.
    func chooseWorkout(_ choice: StoryWorkoutChoice) {
        guard let model, model.phase == .awaitingWorkout else { return }
        switch choice {
        case .notToday:
            if !isDeveloperScene { apply(.notToday) }
            model.completeWorkout(.rough)
        case .complete, .rough:
            let rough = choice == .rough
            let started = now()
            let id = "stand-in-\(UUID().uuidString)"
            if !isDeveloperScene {
                apply(.workoutSaved(StoryWorkoutRecord(id: id, startedAt: started, finishedSets: 2, poorFinishedSets: rough ? 1 : 0)))
                apply(.visitWorkoutFinished(workoutID: id, startedAt: started, result: rough ? .rough : .complete))
            }
            model.completeWorkout(rough ? .rough : .complete)
        }
    }

    /// Leaves the visit, as Close does. A scene left open keeps its place for next time.
    func endVisit() {
        model = nil
        isVisitOver = false
        problem = nil
        playedThisVisit = []
    }

    // MARK: Private

    private func startModel(sceneID: String, resuming visit: StoryVisit?) {
        guard let content else { return }
        let player = StoryPlayerModel(
            script: content.script,
            speakerNames: content.speakerNames,
            storyWorkouts: max(1, state.storyWorkoutCount),
            workoutsThisWeek: state.currentCycle?.score ?? 0
        )
        let developer = isDeveloperScene
        player.onProgress = { [weak self] node, picks in
            guard !developer else { return }
            self?.apply(.visitProgressed(node: node, randomPicks: picks))
        }
        player.onWorkoutReached = { [weak self] in
            guard !developer else { return }
            self?.apply(.visitWorkoutReached)
        }
        player.onMoodChanged = { [weak self] mood in self?.audio?.setStoryMood(mood) }
        player.onFinished = { [weak self] skipped in self?.sceneFinished(sceneID, skipped: skipped) }
        model = player
        if let visit {
            player.resume(scene: sceneID, node: visit.node, picks: visit.randomPicks, result: visit.result)
        } else {
            player.start(scene: sceneID)
        }
        if case .failed(let message) = player.phase { problem = message }
    }

    private func sceneFinished(_ id: String, skipped: Bool) {
        guard !isDeveloperScene else {
            isVisitOver = true
            return
        }
        apply(skipped ? .sceneSkipped(id: id) : .sceneCompleted(id: id))
        playedThisVisit.append(id)
        let items = StoryProgress.plan(state: state, now: now(), calendar: calendar, config: config, playedThisVisit: playedThisVisit)
        for item in items {
            if case .scene(let next) = item {
                apply(.visitStarted(sceneID: next))
                startModel(sceneID: next, resuming: nil)
                return
            }
        }
        isVisitOver = true
    }

    private func apply(_ event: StoryEvent) {
        state = StoryProgress.apply(event, to: state, now: now(), calendar: calendar, config: config)
    }
}
