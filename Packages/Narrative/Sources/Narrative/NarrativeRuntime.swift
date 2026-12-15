import Foundation

public struct NarrativeState: Codable, Equatable, Sendable {
    public let scene: SceneID
    public let node: NodeID
    public let flags: [FlagID: Bool]
    public let isEnded: Bool
    /// The text index each `random` node picked this visit. Saved with the visit so resume, history and replay
    /// show the same line.
    public let picks: [NodeID: Int]

    public init(scene: SceneID, node: NodeID, flags: [FlagID: Bool], isEnded: Bool = false, picks: [NodeID: Int] = [:]) {
        self.scene = scene
        self.node = node
        self.flags = flags
        self.isEnded = isEnded
        self.picks = picks
    }

    private enum CodingKeys: String, CodingKey { case scene, node, flags, isEnded, picks }

    /// Tolerates saves from before `picks` and `isEnded` existed.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        scene = try container.decode(SceneID.self, forKey: .scene)
        node = try container.decode(NodeID.self, forKey: .node)
        flags = try container.decodeIfPresent([FlagID: Bool].self, forKey: .flags) ?? [:]
        isEnded = try container.decodeIfPresent(Bool.self, forKey: .isEnded) ?? false
        picks = try container.decodeIfPresent([NodeID: Int].self, forKey: .picks) ?? [:]
    }

    /// Drops loop-local companion memory while retaining all player/meta-history values.
    /// This helper changes only this in-memory state; it does not touch workout history, adaptive data, or notifications.
    public func resettingLoopMemory(in script: NarrativeScript) -> NarrativeState {
        let playerFlags = Set(script.flags.filter { $0.scope == .player }.map(\.id))
        let retained = flags.filter { playerFlags.contains($0.key) }
        return NarrativeState(scene: scene, node: node, flags: retained, isEnded: isEnded, picks: picks)
    }

    fileprivate func moved(scene: SceneID? = nil, to node: NodeID, flags: [FlagID: Bool]? = nil, picks: [NodeID: Int]? = nil) -> NarrativeState {
        NarrativeState(scene: scene ?? self.scene, node: node, flags: flags ?? self.flags, picks: picks ?? self.picks)
    }
}

public struct NarrativeCheckpoint: Codable, Equatable, Sendable {
    public let id: CheckpointID
    public let scene: SceneID
    public let node: NodeID
    public let flags: [FlagID: Bool]
    /// The `random` picks made so far, so a restored visit never re-rolls them.
    public let picks: [NodeID: Int]

    public init(id: CheckpointID, scene: SceneID, node: NodeID, flags: [FlagID: Bool], picks: [NodeID: Int] = [:]) {
        self.id = id
        self.scene = scene
        self.node = node
        self.flags = flags
        self.picks = picks
    }

    private enum CodingKeys: String, CodingKey { case id, scene, node, flags, picks }

    /// Tolerates checkpoints saved before `picks` existed.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(CheckpointID.self, forKey: .id)
        scene = try c.decode(SceneID.self, forKey: .scene)
        node = try c.decode(NodeID.self, forKey: .node)
        flags = try c.decode([FlagID: Bool].self, forKey: .flags)
        picks = try c.decodeIfPresent([NodeID: Int].self, forKey: .picks) ?? [:]
    }
}

public enum NarrativeFallback: Codable, Equatable, Sendable {
    case expressionAssetMissing(requested: ExpressionID, used: ExpressionID, asset: AssetRef?)
    case audioAssetMissing(dropped: AudioRef)
}

public enum NarrativeStep: Codable, Equatable, Sendable {
    case line(presentation: CompanionPresentation, fallbacks: [NarrativeFallback])
    case stage(NarrativeStage)
    /// A nil mood keeps whatever is playing.
    case music(mood: MoodID?)
    case sound(cue: CueID)
    case wait(seconds: Double)
    /// The scene pauses here. The host runs the workout, then resumes with `advance(from:)` on a runtime
    /// whose facts include `workout_rough`.
    case workout
    case end
    case failed(NarrativeIssue)
}

public struct NarrativeRuntimeResult: Codable, Equatable, Sendable {
    public let step: NarrativeStep
    public let state: NarrativeState?
    /// The most recent in-memory checkpoint crossed while resolving this step.
    public let checkpoint: NarrativeCheckpoint?

    public init(step: NarrativeStep, state: NarrativeState?, checkpoint: NarrativeCheckpoint? = nil) {
        self.step = step
        self.state = state
        self.checkpoint = checkpoint
    }
}

public struct NarrativeRestoreResult: Codable, Equatable, Sendable {
    public let state: NarrativeState?
    public let issues: [NarrativeIssue]
    public var isValid: Bool { state != nil }
}

/// A pure state machine: every operation takes an immutable state and returns a new one.
public struct NarrativeRuntime: Equatable, Sendable {
    private let validatedScript: NarrativeValidatedScript
    private let facts: NarrativeFacts
    private let assetManifest: NarrativeAssetManifest?
    private let stepLimit: Int
    private let randomSeed: UInt64

    /// `randomSeed` decides the first pick of every `random` node. Pass a fresh value per visit; the picks it
    /// makes are saved in the state, so a resumed visit never re-rolls.
    public init(
        script: NarrativeValidatedScript,
        facts: NarrativeFacts = .empty,
        assetManifest: NarrativeAssetManifest? = nil,
        automaticStepLimit: Int = 128,
        randomSeed: UInt64 = 0
    ) {
        validatedScript = script
        self.facts = facts
        self.assetManifest = assetManifest
        stepLimit = max(1, automaticStepLimit)
        self.randomSeed = randomSeed
    }

    /// The same runtime with new facts, for resuming after the workout once `workout_rough` is known.
    public func with(facts: NarrativeFacts) -> NarrativeRuntime {
        NarrativeRuntime(script: validatedScript, facts: facts, assetManifest: assetManifest, automaticStepLimit: stepLimit, randomSeed: randomSeed)
    }

    public func start(scene sceneID: SceneID) -> NarrativeRuntimeResult {
        guard let scene = validatedScript.script.scenes.first(where: { $0.id == sceneID }) else {
            return NarrativeRuntimeResult(step: .failed(NarrativeIssue(code: .missingScene, path: "scene", message: "Requested scene does not exist.")), state: nil)
        }
        return resolve(from: NarrativeState(scene: scene.id, node: scene.entry, flags: [:]))
    }

    /// Starts at a node of a scene with saved picks and flags (resume, replay).
    public func resume(_ state: NarrativeState) -> NarrativeRuntimeResult {
        guard isUsable(state) else { return failed(.invalidState, state: state, message: "State does not point into this script or contains undeclared flags.") }
        if state.isEnded { return NarrativeRuntimeResult(step: .end, state: state) }
        return resolve(from: state)
    }

    public func advance(from state: NarrativeState) -> NarrativeRuntimeResult {
        guard isUsable(state) else { return failed(.invalidState, state: state, message: "State does not point into this script or contains undeclared flags.") }
        if state.isEnded { return NarrativeRuntimeResult(step: .end, state: state) }
        guard let node = node(scene: state.scene, id: state.node) else {
            return failed(.invalidState, state: state, message: "State node does not exist.")
        }
        switch node {
        case .line, .random, .workout, .stage, .music, .sound, .wait:
            guard let next = successor(of: node, state: state) else {
                return NarrativeRuntimeResult(step: .end, state: ending(state))
            }
            return preservingFailure(resolve(from: state.moved(to: next)), original: state)
        case .end:
            return NarrativeRuntimeResult(step: .end, state: ending(state))
        default:
            return resolve(from: state)
        }
    }

    /// Restores an in-memory checkpoint only if its scene, checkpoint node, id, and flags match this script.
    public func restore(_ checkpoint: NarrativeCheckpoint) -> NarrativeRestoreResult {
        guard validatedScript.script.scenes.contains(where: { $0.id == checkpoint.scene }) else {
            return invalidCheckpoint(path: "checkpoint.scene", message: "Checkpoint scene does not exist.")
        }
        guard let node = node(scene: checkpoint.scene, id: checkpoint.node) else {
            return invalidCheckpoint(path: "checkpoint.node", message: "Checkpoint node does not exist in the scene.")
        }
        guard case let .checkpoint(_, checkpointID) = node else {
            return invalidCheckpoint(path: "checkpoint.node", message: "Checkpoint node is not a checkpoint.")
        }
        guard checkpointID == checkpoint.id else {
            return invalidCheckpoint(path: "checkpoint.id", message: "Checkpoint id does not match its node.")
        }
        let declaredFlags = Set(validatedScript.script.flags.map(\.id))
        guard checkpoint.flags.keys.allSatisfy(declaredFlags.contains) else {
            return invalidCheckpoint(path: "checkpoint.flags", message: "Checkpoint contains an undeclared flag.")
        }
        return NarrativeRestoreResult(state: NarrativeState(scene: checkpoint.scene, node: checkpoint.node, flags: checkpoint.flags, picks: checkpoint.picks), issues: [])
    }

    private func resolve(from original: NarrativeState) -> NarrativeRuntimeResult {
        var state = original
        var steps = 0
        var crossedCheckpoint: NarrativeCheckpoint?

        while true {
            guard let node = node(scene: state.scene, id: state.node) else {
                return failed(.invalidState, state: original, message: "Execution reached a node that does not exist.")
            }
            switch node {
            case let .line(_, speakerID, expressionID, text, audio):
                guard let presentation = present(speaker: speakerID, expression: expressionID, text: facts.fill(text), audio: audio) else {
                    return failed(.unknownSpeaker, state: original, message: "Line speaker is not declared.")
                }
                return NarrativeRuntimeResult(step: .line(presentation: presentation.0, fallbacks: presentation.1), state: state, checkpoint: crossedCheckpoint)
            case let .random(id, speakerID, expressionID, texts):
                guard !texts.isEmpty else {
                    return failed(.emptyRandomTexts, state: original, message: "Random node has no texts.")
                }
                var picks = state.picks
                let index: Int
                if let saved = picks[id], texts.indices.contains(saved) {
                    index = saved
                } else {
                    index = pick(count: texts.count, node: id)
                    picks[id] = index
                }
                guard let presentation = present(speaker: speakerID, expression: expressionID, text: facts.fill(texts[index]), audio: nil) else {
                    return failed(.unknownSpeaker, state: original, message: "Line speaker is not declared.")
                }
                state = NarrativeState(scene: state.scene, node: state.node, flags: state.flags, picks: picks)
                return NarrativeRuntimeResult(step: .line(presentation: presentation.0, fallbacks: presentation.1), state: state, checkpoint: crossedCheckpoint)
            case .workout:
                return NarrativeRuntimeResult(step: .workout, state: state, checkpoint: crossedCheckpoint)
            case let .stage(_, stage, _):
                return NarrativeRuntimeResult(step: .stage(stage), state: state, checkpoint: crossedCheckpoint)
            case let .music(_, mood, _):
                return NarrativeRuntimeResult(step: .music(mood: mood), state: state, checkpoint: crossedCheckpoint)
            case let .sound(_, cue, _):
                return NarrativeRuntimeResult(step: .sound(cue: cue), state: state, checkpoint: crossedCheckpoint)
            case let .wait(_, seconds, _):
                return NarrativeRuntimeResult(step: .wait(seconds: seconds), state: state, checkpoint: crossedCheckpoint)
            case .unsupported:
                return failed(.unsupportedNode, state: original, message: "Execution reached a node kind that is not supported.")
            case .end:
                return NarrativeRuntimeResult(step: .end, state: ending(state), checkpoint: crossedCheckpoint)
            case let .setFlag(_, flag, value):
                steps += 1
                guard steps <= stepLimit else { return stepLimitFailure(original) }
                var flags = state.flags
                flags[flag] = value
                guard let next = successor(of: node, state: state) else {
                    state = NarrativeState(scene: state.scene, node: state.node, flags: flags, isEnded: true, picks: state.picks)
                    return NarrativeRuntimeResult(step: .end, state: state, checkpoint: crossedCheckpoint)
                }
                state = state.moved(to: next, flags: flags)
            case let .checkpoint(_, checkpointID):
                steps += 1
                guard steps <= stepLimit else { return stepLimitFailure(original) }
                crossedCheckpoint = NarrativeCheckpoint(id: checkpointID, scene: state.scene, node: state.node, flags: state.flags, picks: state.picks)
                guard let next = successor(of: node, state: state) else {
                    state = ending(state)
                    return NarrativeRuntimeResult(step: .end, state: state, checkpoint: crossedCheckpoint)
                }
                state = state.moved(to: next)
            case let .branch(_, condition, thenTarget, elseTarget):
                steps += 1
                guard steps <= stepLimit else { return stepLimitFailure(original) }
                guard let target = (evaluate(condition, flags: state.flags) ? thenTarget : elseTarget) else {
                    return failed(.missingBranchTarget, state: original, message: "Branch target is missing.")
                }
                state = state.moved(to: target)
            case let .jump(_, target):
                steps += 1
                guard steps <= stepLimit else { return stepLimitFailure(original) }
                guard let target else { return failed(.missingNode, state: original, message: "Jump target is missing.") }
                state = state.moved(scene: target.scene, to: target.node)
            }
        }
    }

    /// Builds a line presentation, or nil when the speaker is declared nowhere in the script.
    private func present(speaker speakerID: CharacterID?, expression expressionID: ExpressionID?, text: String, audio: AudioRef?) -> (CompanionPresentation, [NarrativeFallback])? {
        var fallbacks: [NarrativeFallback] = []
        var selectedExpression = expressionID
        var selectedAsset: AssetRef?
        if let speakerID {
            guard let character = validatedScript.script.characters.first(where: { $0.id == speakerID }) else { return nil }
            if let expressionID {
                selectedAsset = character.asset(for: expressionID)
                if !isAvailable(selectedAsset) {
                    selectedExpression = character.defaultExpression
                    selectedAsset = character.asset(for: character.defaultExpression)
                    if !isAvailable(selectedAsset) { selectedAsset = nil }
                    fallbacks.append(.expressionAssetMissing(requested: expressionID, used: character.defaultExpression, asset: character.asset(for: expressionID)))
                }
            }
        }
        var selectedAudio = audio
        if let audio, let assetManifest, !assetManifest.contains(audio) {
            selectedAudio = nil
            fallbacks.append(.audioAssetMissing(dropped: audio))
        }
        let presentation = CompanionPresentation(
            character: speakerID,
            expression: selectedExpression,
            expressionAsset: selectedAsset,
            text: text,
            audio: selectedAudio,
            kind: .sceneLine,
            blocking: true,
            dismissal: .tap
        )
        return (presentation, fallbacks)
    }

    /// A stable pick: the seed mixed with the node id (FNV-1a, then SplitMix64). No system randomness.
    private func pick(count: Int, node: NodeID) -> Int {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in node.rawValue.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        var z = (hash ^ randomSeed) &+ 0x9e3779b97f4a7c15
        z = (z ^ (z >> 30)) &* 0xbf58476d1ce4e5b9
        z = (z ^ (z >> 27)) &* 0x94d049bb133111eb
        z ^= z >> 31
        return Int(z % UInt64(count))
    }

    private func evaluate(_ condition: NarrativeCondition, flags: [FlagID: Bool]) -> Bool {
        switch condition {
        case let .flagIsSet(flag): return flags[flag] == true
        case let .flagIsUnset(flag): return flags[flag] != true
        case let .flagEquals(flag, value): return (flags[flag] ?? false) == value
        case let .fact(comparison):
            guard facts.knownFactIDs.contains(comparison.fact), let value = facts.value(for: comparison.fact) else { return false }
            return comparison.comparison.evaluate(value, comparison.value)
        case let .all(conditions): return conditions.allSatisfy { evaluate($0, flags: flags) }
        case let .any(conditions): return conditions.contains { evaluate($0, flags: flags) }
        case let .not(nested): return !evaluate(nested, flags: flags)
        }
    }

    private func isAvailable(_ asset: AssetRef?) -> Bool {
        guard let asset else { return false }
        return assetManifest?.contains(asset) ?? true
    }

    /// An explicit `next` wins; otherwise execution falls through to the following node in the scene's array.
    private func successor(of node: NarrativeNode, state: NarrativeState) -> NodeID? {
        switch node {
        case let .stage(_, _, next), let .music(_, _, next), let .sound(_, _, next), let .wait(_, _, next), let .workout(_, next):
            if let next { return next }
        default:
            break
        }
        guard let scene = validatedScript.script.scenes.first(where: { $0.id == state.scene }),
              let index = scene.nodes.firstIndex(where: { $0.id == state.node }) else { return nil }
        return scene.nodes.dropFirst(index + 1).first?.id
    }

    private func node(scene sceneID: SceneID, id nodeID: NodeID) -> NarrativeNode? {
        validatedScript.script.scenes.first(where: { $0.id == sceneID })?.nodes.first(where: { $0.id == nodeID })
    }

    private func isUsable(_ state: NarrativeState) -> Bool {
        let declaredFlags = Set(validatedScript.script.flags.map(\.id))
        return node(scene: state.scene, id: state.node) != nil && state.flags.keys.allSatisfy(declaredFlags.contains)
    }

    private func ending(_ state: NarrativeState) -> NarrativeState {
        NarrativeState(scene: state.scene, node: state.node, flags: state.flags, isEnded: true, picks: state.picks)
    }

    private func failed(_ code: NarrativeIssueCode, state: NarrativeState, message: String) -> NarrativeRuntimeResult {
        NarrativeRuntimeResult(step: .failed(NarrativeIssue(code: code, path: "runtime", message: message)), state: state)
    }

    private func preservingFailure(_ result: NarrativeRuntimeResult, original: NarrativeState) -> NarrativeRuntimeResult {
        guard case .failed = result.step else { return result }
        return NarrativeRuntimeResult(step: result.step, state: original)
    }

    private func invalidCheckpoint(path: String, message: String) -> NarrativeRestoreResult {
        NarrativeRestoreResult(
            state: nil,
            issues: [NarrativeIssue(code: .invalidCheckpoint, path: path, message: message)]
        )
    }

    private func stepLimitFailure(_ original: NarrativeState) -> NarrativeRuntimeResult {
        failed(.stepLimitExceeded, state: original, message: "Automatic control flow exceeded the configured step limit.")
    }
}
