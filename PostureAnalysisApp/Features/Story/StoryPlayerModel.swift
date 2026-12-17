import Foundation
import Narrative
import Observation
import StoryProgress

/// How fast a line types out. `instant` shows the whole line at once.
enum StoryTextSpeed: String, CaseIterable, Identifiable {
    case slow, normal, fast, instant

    var id: String { rawValue }

    var title: String {
        switch self {
        case .slow: return "Slow"
        case .normal: return "Normal"
        case .fast: return "Fast"
        case .instant: return "Instant"
        }
    }

    /// Characters revealed per second, or nil to show the line whole.
    var charactersPerSecond: Double? {
        let speeds = StoryPresentation.shared.text.charactersPerSecond
        switch self {
        case .slow: return speeds.slow
        case .normal: return speeds.normal
        case .fast: return speeds.fast
        case .instant: return nil
        }
    }

    var next: StoryTextSpeed {
        let all = Self.allCases
        return all[(all.firstIndex(of: self).map { $0 + 1 } ?? 0) % all.count]
    }
}

/// One box of text. `id` counts lines shown, so the same words twice are still two lines.
struct StoryLine: Equatable, Identifiable {
    let id: Int
    let node: String
    /// `me`, `companion`, or nil for narration.
    let speaker: String?
    /// The name shown above the text. Nil for narration and for anyone `speakerNames` does not name, so the panel
    /// leaves no gap.
    let label: String?
    let text: String

    var isNarration: Bool { speaker == nil }

    /// What VoiceOver reads: the name, then the line.
    var spokenText: String { label.map { "\($0). \(text)" } ?? text }
}

/// Where the backdrop and the sprite are heading, and how long they take to get there.
struct StoryStaging: Equatable {
    var backdrop: NarrativeBackdrop
    var sprite: NarrativeSprite
    var effect: NarrativeStageEffect
    var duration: Double
    /// Counts stage nodes, so the view can tell "the same stage again" from "no change".
    var token: Int

    static let initial = StoryStaging(
        backdrop: NarrativeBackdrop(visible: false, focus: 0, blur: 0, scale: 1),
        sprite: NarrativeSprite(art: .full, visible: false, expression: "normal"),
        effect: .none,
        duration: 0,
        token: 0
    )
}

/// Plays one scene of the narrative runtime. It owns no views and no timers: the view asks it for a typing speed
/// and an auto-advance delay and calls back in. Hosts react through the seam closures.
@MainActor
@Observable
final class StoryPlayerModel {
    enum Phase: Equatable {
        case idle
        case line
        /// A `wait` node: the view calls `waitFinished()` after this many seconds.
        case waiting(seconds: Double)
        /// The scene stopped at its workout node. The host runs the workout, then calls `completeWorkout`.
        case awaitingWorkout
        case finished(skipped: Bool)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var sceneID: String?
    private(set) var line: StoryLine?
    private(set) var revealedCount = 0
    private(set) var staging = StoryStaging.initial
    /// Stage nodes reached by playing that the view has not shown yet, oldest first. `staging` is the last of them.
    private(set) var queuedStages: [StoryStaging] = []
    /// The stage the view showed first, once it has taken it.
    private(set) var openingStaging: StoryStaging?
    /// Counts Skips: the view then drops what it was playing and shows `staging` at once.
    private(set) var stageJumps = 0
    /// Every line shown so far, oldest first.
    private(set) var history: [StoryLine] = []
    /// The mood that should be playing now (a scene's last music node with a mood), or nil before any.
    private(set) var mood: String?
    /// True once the workout step is over. Skip then ends the scene instead of jumping to the workout.
    private(set) var hasPassedWorkout = false

    var isAutoOn = false
    var textSpeed: StoryTextSpeed = .normal
    /// True with VoiceOver or Reduce Motion: lines appear whole instead of typing out.
    var revealsInstantly = false

    @ObservationIgnored var onWorkoutReached: (() -> Void)?
    /// A scene's mood changed. Called once on resume, with the mood that should be playing at that line.
    @ObservationIgnored var onMoodChanged: ((String) -> Void)?
    @ObservationIgnored var onSound: ((String) -> Void)?
    /// The node the scene is at and the random picks so far, to save so a closed app resumes here.
    @ObservationIgnored var onProgress: ((String, [String: Int]) -> Void)?
    @ObservationIgnored var onFinished: ((_ skipped: Bool) -> Void)?

    private var runtime: NarrativeRuntime
    private let script: NarrativeScript
    private let speakerNames: [String: String]
    private var factValues: [FactID: Int]
    private var currentState: NarrativeState?
    private var lineExpression: String?
    private var lineCounter = 0
    /// A result saved before the scene reached its workout (its week ended): the workout step passes it on.
    private var carriedResult: StoryWorkoutResult?

    private enum Mode { case live, replay, skip }

    /// - Parameters:
    ///   - speakerNames: speaker id to the label above their lines. Missing means no label.
    ///   - storyWorkouts: workouts saved since the story began, for `{story_workouts}`.
    ///   - seed: decides the first pick of every `random` node; picks are saved, so a resumed visit never re-rolls.
    init(script: NarrativeValidatedScript, speakerNames: [String: String] = [:], storyWorkouts: Int = 1,
         workoutsThisWeek: Int = 0, seed: UInt64 = UInt64.random(in: 0...UInt64.max)) {
        self.script = script.script
        self.speakerNames = speakerNames
        let values: [FactID: Int] = [
            NarrativeFacts.storyWorkoutsID: max(1, storyWorkouts),
            NarrativeFacts.workoutsThisWeekID: workoutsThisWeek
        ]
        factValues = values
        runtime = NarrativeRuntime(
            script: script,
            facts: NarrativeFacts(values: values, knownFactIDs: NarrativeFacts.standardFactIDs),
            randomSeed: seed
        )
    }

    // MARK: Output

    var isFullyRevealed: Bool { line.map { revealedCount >= $0.text.count } ?? true }

    /// The part of the line that has typed out so far.
    var visibleText: String { line.map { String($0.text.prefix(revealedCount)) } ?? "" }

    /// The face the sprite wears: the last line's expression, else the last stage's.
    var faceExpression: String { lineExpression ?? staging.sprite.expression }

    /// How long to wait on the fully shown line before advancing by itself, or nil when auto-advance is off.
    var autoAdvanceDelay: TimeInterval? {
        guard isAutoOn, phase == .line, isFullyRevealed, let line else { return nil }
        return max(2, Double(line.text.count) / 16)
    }

    /// The node the scene is at, for saving and for the developer bridge.
    var currentNode: String? { currentState?.node.rawValue }

    /// What the host knows about the visit, for the Close confirmation: whether it saves anything, whether its
    /// week can end, and whether a workout was saved for it.
    @ObservationIgnored var closeContext: () -> (saves: Bool, weekRunning: Bool, savedWorkout: Bool) = {
        (true, false, false)
    }

    var closeState: StoryCloseNotice.State {
        let context = closeContext()
        guard context.saves else { return .replay }
        if phase == .awaitingWorkout { return .choosingWorkout }
        return hasPassedWorkout ? .afterWorkout(savedWorkout: context.savedWorkout) : .beforeWorkout
    }

    /// What Close keeps and loses right now.
    var closeNotice: String {
        StoryCloseNotice.message(closeState, weekRunning: closeContext().weekRunning)
    }

    /// A short name for the phase, for the developer bridge.
    var phaseName: String {
        switch phase {
        case .idle: return "idle"
        case .line: return "line"
        case .waiting: return "waiting"
        case .awaitingWorkout: return "workout"
        case .finished(let skipped): return skipped ? "skipped" : "finished"
        case .failed: return "failed"
        }
    }

    var isFinished: Bool { if case .finished = phase { return true }; return false }

    /// Whether the scene has a workout node, so Skip has somewhere to jump.
    var sceneHasWorkout: Bool {
        guard let scene = scene else { return false }
        return scene.nodes.contains { if case .workout = $0 { return true }; return false }
    }

    /// Skip shows while a line or a pause is on screen.
    var canSkip: Bool {
        switch phase {
        case .line, .waiting: return true
        default: return false
        }
    }

    /// The scene opens with the gym hidden, on the plain ground, so the transition into it must too.
    var opensWithoutGym: Bool { !(openingStaging ?? queuedStages.first ?? staging).backdrop.visible }

    // MARK: Playing

    /// Plays `sceneID` from its first node.
    func start(scene sceneID: String) {
        reset()
        self.sceneID = sceneID
        guard scene != nil else { phase = .failed("Scene \"\(sceneID)\" is missing."); return }
        drive(runtime.start(scene: SceneID(rawValue: sceneID)))
    }

    /// Continues a saved visit at `node` with the saved random picks. The lines before it are rebuilt silently, so
    /// history, staging and music match what the player left. A saved `result` carries the workout step past, and
    /// `extraFacts` bring back the same extra lines.
    func resume(scene sceneID: String, node: String?, picks: [String: Int], result: StoryWorkoutResult?,
                extraFacts: [String: Int] = [:]) {
        reset()
        setExtraFacts(extraFacts)
        self.sceneID = sceneID
        guard let scene else { phase = .failed("Scene \"\(sceneID)\" is missing."); return }
        let pickMap = Dictionary(picks.map { (NodeID(rawValue: $0.key), $0.value) }, uniquingKeysWith: { _, new in new })
        guard let node, scene.nodes.contains(where: { $0.id.rawValue == node }) else {
            // Nothing saved yet (or a node the scene no longer has): begin again, keeping the saved picks.
            let entry = NarrativeState(scene: scene.id, node: scene.entry, flags: [:], picks: pickMap)
            carriedResult = result
            drive(runtime.resume(entry))
            return
        }
        let entry = NarrativeState(scene: scene.id, node: scene.entry, flags: [:], picks: pickMap)
        replay(from: entry, to: NodeID(rawValue: node), result: result)
    }

    /// A tap: finishes typing the line, or goes to the next one. False when it did nothing.
    @discardableResult
    func tap() -> Bool {
        guard phase == .line else { return false }
        if isFullyRevealed { advance() } else { revealAll() }
        return true
    }

    func advance() {
        guard phase == .line, let state = currentState else { return }
        drive(runtime.advance(from: state))
    }

    /// The auto-advance timer fired for the line that was showing when it was armed.
    func autoAdvance(lineID: Int) {
        guard line?.id == lineID, autoAdvanceDelay != nil else { return }
        advance()
    }

    func waitFinished() {
        guard case .waiting = phase, let state = currentState else { return }
        drive(runtime.advance(from: state))
    }

    func reveal(upTo count: Int) {
        guard let line else { return }
        revealedCount = min(max(revealedCount, count), line.text.count)
    }

    func revealAll() {
        reveal(upTo: line?.text.count ?? 0)
    }

    /// Before the workout, Skip jumps to the workout step; after it, Skip ends the scene.
    func skip() {
        guard canSkip, let state = currentState else { return }
        guard !hasPassedWorkout, sceneHasWorkout else {
            finish(skipped: true)
            return
        }
        queuedStages = []
        stageJumps += 1
        var result = runtime.advance(from: state)
        for _ in 0..<Self.stepLimit {
            guard let next = result.state else { phase = .failed("The scene lost its place."); return }
            switch result.step {
            case .failed(let issue):
                phase = .failed(issue.message)
                return
            case .end:
                currentState = next
                finish(skipped: true)
                return
            case .workout:
                currentState = next
                line = nil
                if let carried = carriedResult {
                    announceMood()
                    applyWorkoutResult(carried)
                    drive(runtime.advance(from: next))
                    return
                }
                phase = .awaitingWorkout
                announceMood()
                saveProgress()
                onWorkoutReached?()
                return
            default:
                absorb(result.step, mode: .skip)
                currentState = next
                result = runtime.advance(from: next)
            }
        }
        phase = .failed("The scene did not reach its workout.")
    }

    /// The workout step is over: sets `workout_rough` and plays the reaction and the closing. `extraFacts` describe
    /// the workout for the scene's extra lines; without them none of those play.
    func completeWorkout(_ result: StoryWorkoutResult, extraFacts: [String: Int] = [:]) {
        guard phase == .awaitingWorkout, let state = currentState else { return }
        setExtraFacts(extraFacts)
        applyWorkoutResult(result)
        drive(runtime.advance(from: state))
    }

    /// The stage to draw as the view appears: the first queued one, else where the scene already stands.
    func takeOpeningStage() -> StoryStaging {
        let stage = takeNextStage() ?? staging
        if openingStaging == nil { openingStaging = stage }
        return stage
    }

    /// The oldest stage the view has not shown, which it now takes.
    func takeNextStage() -> StoryStaging? {
        queuedStages.isEmpty ? nil : queuedStages.removeFirst()
    }

    // MARK: Private

    private static let stepLimit = 4000

    private var scene: NarrativeScene? {
        guard let sceneID else { return nil }
        return script.scenes.first { $0.id.rawValue == sceneID }
    }

    private func reset() {
        phase = .idle
        sceneID = nil
        line = nil
        revealedCount = 0
        staging = .initial
        queuedStages = []
        openingStaging = nil
        carriedResult = nil
        history = []
        mood = nil
        hasPassedWorkout = false
        currentState = nil
        lineExpression = nil
        lineCounter = 0
        factValues[NarrativeFacts.workoutRoughID] = nil
        for id in NarrativeFacts.extraFactIDs { factValues[id] = nil }
        runtime = runtime.with(facts: facts)
    }

    private func setExtraFacts(_ extraFacts: [String: Int]) {
        for id in NarrativeFacts.extraFactIDs {
            if let value = extraFacts[id.rawValue] { factValues[id] = value }
        }
        runtime = runtime.with(facts: facts)
    }

    private var facts: NarrativeFacts {
        NarrativeFacts(values: factValues, knownFactIDs: NarrativeFacts.standardFactIDs)
    }

    private func applyWorkoutResult(_ result: StoryWorkoutResult) {
        factValues[NarrativeFacts.workoutRoughID] = result == .rough ? 1 : 0
        runtime = runtime.with(facts: facts)
        carriedResult = nil
        hasPassedWorkout = true
    }

    /// Runs the runtime until something needs the player: a line, a pause, the workout or the end.
    private func drive(_ first: NarrativeRuntimeResult) {
        var result = first
        for _ in 0..<Self.stepLimit {
            guard let state = result.state else { phase = .failed("The scene lost its place."); return }
            switch result.step {
            case .failed(let issue):
                phase = .failed(issue.message)
                return
            case .end:
                currentState = state
                finish(skipped: false)
                return
            case .line:
                currentState = state
                absorb(result.step, mode: .live)
                phase = .line
                saveProgress()
                return
            case .workout:
                currentState = state
                line = nil
                if let carried = carriedResult {
                    applyWorkoutResult(carried)
                    result = runtime.advance(from: state)
                    continue
                }
                phase = .awaitingWorkout
                saveProgress()
                onWorkoutReached?()
                return
            case .wait(let seconds):
                currentState = state
                phase = .waiting(seconds: seconds)
                return
            case .stage, .music, .sound:
                currentState = state
                absorb(result.step, mode: .live)
                result = runtime.advance(from: state)
            }
        }
        phase = .failed("The scene ran too long without a line.")
    }

    /// Rebuilds the visit from its first node to `target`, silently, then lands there as if never left.
    private func replay(from entry: NarrativeState, to target: NodeID, result savedResult: StoryWorkoutResult?) {
        var result = runtime.resume(entry)
        for _ in 0..<Self.stepLimit {
            guard let state = result.state else { phase = .failed("The scene lost its place."); return }
            switch result.step {
            case .failed(let issue):
                phase = .failed(issue.message)
                return
            case .end:
                currentState = state
                finish(skipped: false)
                return
            default:
                break
            }
            currentState = state
            absorb(result.step, mode: .replay)
            if state.node == target {
                if !hasPassedWorkout { carriedResult = savedResult }
                land(on: result.step, state: state, savedResult: savedResult)
                return
            }
            if case .workout = result.step {
                // The saved place is past the workout. A visit with no recorded result counts as rough.
                applyWorkoutResult(savedResult ?? .rough)
            }
            result = runtime.advance(from: state)
        }
        phase = .failed("The scene did not reach its saved place.")
    }

    private func land(on step: NarrativeStep, state: NarrativeState, savedResult: StoryWorkoutResult?) {
        announceMood()
        switch step {
        case .line:
            phase = .line
            revealedCount = line?.text.count ?? 0
        case .workout:
            line = nil
            if let savedResult {
                applyWorkoutResult(savedResult)
                drive(runtime.advance(from: state))
            } else {
                phase = .awaitingWorkout
                onWorkoutReached?()
            }
        case .wait(let seconds):
            phase = .waiting(seconds: seconds)
        default:
            drive(runtime.advance(from: state))
        }
    }

    private func absorb(_ step: NarrativeStep, mode: Mode) {
        switch step {
        case .line(let presentation, _):
            let speaker = presentation.character?.rawValue
            if let expression = presentation.expression, speaker != "me" { lineExpression = expression.rawValue }
            guard mode != .skip else { return }
            lineCounter += 1
            let shown = StoryLine(
                id: lineCounter,
                node: currentState?.node.rawValue ?? "",
                speaker: speaker,
                label: speaker.flatMap { speakerNames[$0] },
                text: presentation.text ?? ""
            )
            line = shown
            history.append(shown)
            revealedCount = (revealsInstantly || textSpeed.charactersPerSecond == nil || mode == .replay) ? shown.text.count : 0
        case .stage(let stage):
            lineExpression = nil
            staging = StoryStaging(
                backdrop: stage.backdrop,
                sprite: stage.sprite,
                effect: mode == .live ? stage.effect : .none,
                duration: mode == .live ? stage.duration : 0,
                token: staging.token + 1
            )
            if mode == .live { queuedStages.append(staging) }
        case .music(let moodID):
            guard let moodID else { return }
            mood = moodID.rawValue
            if mode == .live { onMoodChanged?(moodID.rawValue) }
        case .sound(let cue):
            if mode == .live { onSound?(cue.rawValue) }
        default:
            break
        }
    }

    /// After a replay or a skip the last mood plays, once.
    private func announceMood() {
        if let mood { onMoodChanged?(mood) }
    }

    private func saveProgress() {
        guard let state = currentState else { return }
        onProgress?(state.node.rawValue, Dictionary(uniqueKeysWithValues: state.picks.map { ($0.key.rawValue, $0.value) }))
    }

    private func finish(skipped: Bool) {
        line = nil
        phase = .finished(skipped: skipped)
        onFinished?(skipped)
    }
}
