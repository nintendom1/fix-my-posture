import Foundation

public enum NarrativeIssueCode: String, Codable, Equatable, Sendable {
    case decoding
    case unsupportedVersion
    case invalidIDSyntax
    case duplicateID
    case unknownSpeaker
    case disallowedExpression
    case missingScene
    case missingNode
    case missingBranchTarget
    case undeclaredFlag
    case unknownFact
    case unreachableNode
    case missingPortraitAsset
    case missingExpressionAsset
    case missingAudioAsset
    case blockingCallout
    case invalidDismissal
    case invalidState
    case stepLimitExceeded
    case invalidCheckpoint
    case choicesNotSupported
    case unknownNodeKind
    case unsupportedNode
    case unknownSceneKind
    case duplicateSceneOrder
    case valueOutOfRange
    case gradesNotSorted
    case gradesMissingZero
    case invalidWeight
    case sceneNotInOrder
    /// A `{name}` in text that is not a known fact.
    case unknownPlaceholder
    /// A `random` node with no texts.
    case emptyRandomTexts
    /// More than one `workout` node in a scene.
    case multipleWorkoutNodes
    /// A `workout` node that only one side of a `branch` reaches.
    case workoutInBranch
}

public enum NarrativeIssueSeverity: String, Codable, Equatable, Sendable { case error, warning }

public struct NarrativeIssue: Codable, Equatable, Sendable {
    public let code: NarrativeIssueCode
    public let path: String
    public let message: String
    public let severity: NarrativeIssueSeverity

    public init(code: NarrativeIssueCode, path: String, message: String, severity: NarrativeIssueSeverity = .error) {
        self.code = code
        self.path = path
        self.message = message
        self.severity = severity
    }
}

/// A script token created only after validation finds no errors. Warnings remain available on the result.
public struct NarrativeValidatedScript: Equatable, Sendable {
    public let script: NarrativeScript
    fileprivate init(script: NarrativeScript) { self.script = script }
    /// For the authoring preview only, which plays a draft that still has errors. The runtime reports a missing
    /// target as a failed step.
    init(previewing script: NarrativeScript) { self.script = script }
}

public struct NarrativeValidationResult: Equatable, Sendable {
    public let validatedScript: NarrativeValidatedScript?
    public let issues: [NarrativeIssue]

    public var isValid: Bool { validatedScript != nil }
    public var errors: [NarrativeIssue] { issues.filter { $0.severity == .error } }
}

public struct NarrativeLoadResult: Equatable, Sendable {
    public let validatedScript: NarrativeValidatedScript?
    public let issues: [NarrativeIssue]

    public var isValid: Bool { validatedScript != nil }
}

public enum NarrativeScriptLoader {
    /// Decodes a JSON script, then returns every validation issue. Unknown host facts and missing manifest
    /// assets are warnings so the runtime can safely evaluate or fall back when they are encountered.
    public static func load(
        _ data: Data,
        assetManifest: NarrativeAssetManifest? = nil,
        knownFactIDs: Set<FactID> = NarrativeFacts.standardFactIDs
    ) -> NarrativeLoadResult {
        do {
            let script = try JSONDecoder().decode(NarrativeScript.self, from: data)
            let validation = NarrativeScriptValidator.validate(script, assetManifest: assetManifest, knownFactIDs: knownFactIDs)
            return NarrativeLoadResult(validatedScript: validation.validatedScript, issues: validation.issues)
        } catch {
            return NarrativeLoadResult(
                validatedScript: nil,
                issues: [NarrativeIssue(code: .decoding, path: "$", message: "The script JSON could not be decoded.")]
            )
        }
    }
}

public enum NarrativeScriptValidator {
    private struct Cursor: Hashable { let scene: SceneID; let node: NodeID }

    public static func validate(
        _ script: NarrativeScript,
        assetManifest: NarrativeAssetManifest? = nil,
        knownFactIDs: Set<FactID> = NarrativeFacts.standardFactIDs
    ) -> NarrativeValidationResult {
        var issues: [NarrativeIssue] = []
        var characterIDs = Set<CharacterID>()
        var flagIDs = Set<FlagID>()
        var charactersByID: [CharacterID: NarrativeCharacter] = [:]

        if script.version != NarrativeScript.supportedVersion {
            issues.append(NarrativeIssue(code: .unsupportedVersion, path: "version", message: "Version \(script.version) is not supported."))
        }
        checkID(script.id, path: "id", into: &issues)

        for (index, character) in script.characters.enumerated() {
            let path = "characters[\(index)]"
            checkID(character.id, path: "\(path).id", into: &issues)
            if !characterIDs.insert(character.id).inserted {
                issues.append(NarrativeIssue(code: .duplicateID, path: "\(path).id", message: "Character id is duplicated."))
            } else {
                charactersByID[character.id] = character
            }
            var expressions = Set<ExpressionID>()
            for (expressionIndex, expression) in character.allowedExpressions.enumerated() {
                let expressionPath = "\(path).allowedExpressions[\(expressionIndex)]"
                checkID(expression, path: expressionPath, into: &issues)
                if !expressions.insert(expression).inserted {
                    issues.append(NarrativeIssue(code: .duplicateID, path: expressionPath, message: "Allowed expression id is duplicated."))
                }
            }
            checkID(character.defaultExpression, path: "\(path).defaultExpression", into: &issues)
            if !expressions.contains(character.defaultExpression) {
                issues.append(NarrativeIssue(code: .disallowedExpression, path: "\(path).defaultExpression", message: "Default expression is not allowed for this character."))
            }
            if let portrait = character.portrait {
                checkID(portrait, path: "\(path).portrait", into: &issues)
                if let assetManifest, !assetManifest.contains(portrait) {
                    issues.append(NarrativeIssue(code: .missingPortraitAsset, path: "\(path).portrait", message: "Portrait asset is missing from the manifest.", severity: .warning))
                }
            }
            var mappedExpressions = Set<ExpressionID>()
            for (assetIndex, entry) in character.expressionAssets.enumerated() {
                let assetPath = "\(path).expressionAssets[\(assetIndex)]"
                checkID(entry.expression, path: "\(assetPath).expression", into: &issues)
                checkID(entry.asset, path: "\(assetPath).asset", into: &issues)
                if !mappedExpressions.insert(entry.expression).inserted {
                    issues.append(NarrativeIssue(code: .duplicateID, path: "\(assetPath).expression", message: "Expression asset mapping is duplicated."))
                }
                if !expressions.contains(entry.expression) {
                    issues.append(NarrativeIssue(code: .disallowedExpression, path: "\(assetPath).expression", message: "Expression asset is declared for an expression not allowed by this character."))
                }
                if let assetManifest, !assetManifest.contains(entry.asset) {
                    issues.append(NarrativeIssue(code: .missingExpressionAsset, path: "\(assetPath).asset", message: "Expression asset is missing from the manifest.", severity: .warning))
                }
            }
        }

        for (index, flag) in script.flags.enumerated() {
            let path = "flags[\(index)].id"
            checkID(flag.id, path: path, into: &issues)
            if !flagIDs.insert(flag.id).inserted {
                issues.append(NarrativeIssue(code: .duplicateID, path: path, message: "Flag id is duplicated."))
            }
        }

        validateScenes(script.scenes, charactersByID: charactersByID, flagIDs: flagIDs, knownFactIDs: knownFactIDs, assetManifest: assetManifest, issues: &issues)

        let validatedScript: NarrativeValidatedScript? = issues.contains(where: { $0.severity == .error }) ? nil : NarrativeValidatedScript(script: script)
        return NarrativeValidationResult(validatedScript: validatedScript, issues: issues)
    }

    /// Validates scenes on their own. With `charactersByID == nil` speaker and line-expression checks are skipped
    /// (the scene library has no character list; the app owns art and expression names).
    static func validateScenes(
        _ scenes: [NarrativeScene],
        charactersByID: [CharacterID: NarrativeCharacter]?,
        flagIDs: Set<FlagID>,
        knownFactIDs: Set<FactID>,
        assetManifest: NarrativeAssetManifest?,
        issues: inout [NarrativeIssue]
    ) {
        var sceneIDs = Set<SceneID>()
        var globalNodeIDs = Set<NodeID>()
        var checkpointIDs = Set<CheckpointID>()
        var scenesByID: [SceneID: NarrativeScene] = [:]
        var nodesByScene: [SceneID: [NodeID: NarrativeNode]] = [:]
        var ordersByKind: [NarrativeSceneKind: Set<Int>] = [:]
        let workoutScenes = scenesWithWorkout(scenes)

        for (sceneIndex, scene) in scenes.enumerated() {
            let scenePath = "scenes[\(sceneIndex)]"
            checkID(scene.id, path: "\(scenePath).id", into: &issues)
            if !sceneIDs.insert(scene.id).inserted {
                issues.append(NarrativeIssue(code: .duplicateID, path: "\(scenePath).id", message: "Scene id is duplicated."))
            } else {
                scenesByID[scene.id] = scene
            }
            if !scene.kind.isKnown {
                issues.append(NarrativeIssue(code: .unknownSceneKind, path: "\(scenePath).kind", message: "Scene kind \"\(scene.kind.rawValue)\" is not recognised."))
            }
            if !ordersByKind[scene.kind, default: []].insert(scene.order).inserted {
                issues.append(NarrativeIssue(code: .duplicateSceneOrder, path: "\(scenePath).order", message: "Another \(scene.kind.rawValue) scene already uses order \(scene.order)."))
            }
            if let condition = scene.condition {
                validate(condition, path: "\(scenePath).condition", declaredFlags: flagIDs, knownFacts: knownFactIDs, issues: &issues)
            }
            checkID(scene.entry, path: "\(scenePath).entry", into: &issues)
            var sceneNodes = [NodeID: NarrativeNode]()
            for (nodeIndex, node) in scene.nodes.enumerated() {
                let nodePath = "\(scenePath).nodes[\(nodeIndex)]"
                checkID(node.id, path: "\(nodePath).id", into: &issues)
                if !globalNodeIDs.insert(node.id).inserted {
                    issues.append(NarrativeIssue(code: .duplicateID, path: "\(nodePath).id", message: "Node id is duplicated in this script."))
                }
                if sceneNodes[node.id] == nil { sceneNodes[node.id] = node }
                switch node {
                case let .random(_, speaker, expression, texts):
                    validateSpeech(speaker: speaker, expression: expression, path: nodePath, charactersByID: charactersByID, into: &issues)
                    if texts.isEmpty {
                        issues.append(NarrativeIssue(code: .emptyRandomTexts, path: "\(nodePath).texts", message: "A random node needs at least one text to pick from."))
                    }
                    for (textIndex, text) in texts.enumerated() {
                        validatePlaceholders(in: text, path: "\(nodePath).texts[\(textIndex)]", knownFacts: knownFactIDs, into: &issues)
                    }
                case let .workout(_, next):
                    if let next { checkID(next, path: "\(nodePath).next", into: &issues) }
                case let .line(_, speaker, expression, text, audio):
                    validateSpeech(speaker: speaker, expression: expression, path: nodePath, charactersByID: charactersByID, into: &issues)
                    validatePlaceholders(in: text, path: "\(nodePath).text", knownFacts: knownFactIDs, into: &issues)
                    if let audio {
                        checkID(audio, path: "\(nodePath).audio", into: &issues)
                        if let assetManifest, !assetManifest.contains(audio) {
                            issues.append(NarrativeIssue(code: .missingAudioAsset, path: "\(nodePath).audio", message: "Audio asset is missing from the manifest.", severity: .warning))
                        }
                    }
                case let .branch(_, condition, thenTarget, elseTarget):
                    validate(condition, path: "\(nodePath).condition", declaredFlags: flagIDs, knownFacts: knownFactIDs, issues: &issues)
                    if let thenTarget { checkID(thenTarget, path: "\(nodePath).thenTarget", into: &issues) }
                    else { issues.append(NarrativeIssue(code: .missingBranchTarget, path: "\(nodePath).thenTarget", message: "Branch has no then target.")) }
                    if let elseTarget { checkID(elseTarget, path: "\(nodePath).elseTarget", into: &issues) }
                    else { issues.append(NarrativeIssue(code: .missingBranchTarget, path: "\(nodePath).elseTarget", message: "Branch has no else target.")) }
                case let .setFlag(_, flag, _):
                    checkID(flag, path: "\(nodePath).flag", into: &issues)
                    if !flagIDs.contains(flag) {
                        issues.append(NarrativeIssue(code: .undeclaredFlag, path: "\(nodePath).flag", message: "Flag is not declared."))
                    }
                case let .checkpoint(_, checkpointID):
                    checkID(checkpointID, path: "\(nodePath).checkpointID", into: &issues)
                    if !checkpointIDs.insert(checkpointID).inserted {
                        issues.append(NarrativeIssue(code: .duplicateID, path: "\(nodePath).checkpointID", message: "Checkpoint id is duplicated."))
                    }
                case let .jump(_, target):
                    if let target {
                        checkID(target.scene, path: "\(nodePath).target.scene", into: &issues)
                        checkID(target.node, path: "\(nodePath).target.node", into: &issues)
                    }
                case .end:
                    break
                case let .stage(_, stage, next):
                    checkRange(stage.backdrop.focus, 0...1, path: "\(nodePath).backdrop.focus", into: &issues)
                    checkRange(stage.backdrop.blur, 0...20, path: "\(nodePath).backdrop.blur", into: &issues)
                    checkRange(stage.backdrop.scale, Double.leastNonzeroMagnitude...Double.greatestFiniteMagnitude, path: "\(nodePath).backdrop.scale", into: &issues)
                    checkRange(stage.sprite.x, -1...1, path: "\(nodePath).sprite.x", into: &issues)
                    if !(stage.sprite.y.isFinite && (0...1).contains(stage.sprite.y)) {
                        issues.append(NarrativeIssue(code: .valueOutOfRange, path: "\(nodePath).sprite.y", message: "Sprite y must be 0 to 1. It only lowers her (1 is out of view); the art ends at the waist, so she is never raised."))
                    }
                    checkRange(stage.sprite.scale, 0.5...3, path: "\(nodePath).sprite.scale", into: &issues)
                    checkRange(stage.sprite.blur, 0...20, path: "\(nodePath).sprite.blur", into: &issues)
                    checkRange(stage.duration, 0...5, path: "\(nodePath).duration", into: &issues)
                    if let next { checkID(next, path: "\(nodePath).next", into: &issues) }
                case let .music(_, mood, next):
                    if let mood { checkID(mood, path: "\(nodePath).mood", into: &issues) }
                    if let next { checkID(next, path: "\(nodePath).next", into: &issues) }
                case let .sound(_, cue, next):
                    checkID(cue, path: "\(nodePath).cue", into: &issues)
                    if let next { checkID(next, path: "\(nodePath).next", into: &issues) }
                case let .wait(_, seconds, next):
                    checkRange(seconds, 0...5, path: "\(nodePath).seconds", into: &issues)
                    if let next { checkID(next, path: "\(nodePath).next", into: &issues) }
                case let .unsupported(_, kind):
                    if kind == "choice" {
                        issues.append(NarrativeIssue(code: .choicesNotSupported, path: "\(nodePath).type", message: "Dialogue choices are not supported; remove the choice node."))
                    } else {
                        issues.append(NarrativeIssue(code: .unknownNodeKind, path: "\(nodePath).type", message: "Node kind \"\(kind)\" is not supported."))
                    }
                }
            }
            nodesByScene[scene.id] = sceneNodes
            validateWorkoutNodes(scene, scenePath: scenePath, workoutScenes: workoutScenes, into: &issues)
            if sceneNodes[scene.entry] == nil {
                issues.append(NarrativeIssue(code: .missingNode, path: "\(scenePath).entry", message: "Scene entry node does not exist."))
            }
        }

        validateTargets(scenes, scenesByID: scenesByID, nodesByScene: nodesByScene, issues: &issues)
        validateReachability(scenes, nodesByScene: nodesByScene, issues: &issues)
    }

    /// Speaker and expression are both optional (no speaker is narration). A named speaker must be declared when
    /// the script has a character list, and an expression is checked against that speaker's allowed set.
    private static func validateSpeech(
        speaker: CharacterID?,
        expression: ExpressionID?,
        path: String,
        charactersByID: [CharacterID: NarrativeCharacter]?,
        into issues: inout [NarrativeIssue]
    ) {
        if let speaker { checkID(speaker, path: "\(path).speaker", into: &issues) }
        if let expression { checkID(expression, path: "\(path).expression", into: &issues) }
        guard let charactersByID, let speaker else { return }
        if let character = charactersByID[speaker] {
            if let expression, !character.allowedExpressions.contains(expression) {
                issues.append(NarrativeIssue(code: .disallowedExpression, path: "\(path).expression", message: "Expression is not allowed for this speaker."))
            }
        } else {
            issues.append(NarrativeIssue(code: .unknownSpeaker, path: "\(path).speaker", message: "Speaker is not declared."))
        }
    }

    /// Every `{name}` in text must be a fact the host knows. An unknown name is an error, because the player
    /// would otherwise see the raw braces.
    private static func validatePlaceholders(in text: String, path: String, knownFacts: Set<FactID>, into issues: inout [NarrativeIssue]) {
        for name in NarrativeFacts.placeholders(in: text) where !knownFacts.contains(FactID(rawValue: name)) {
            issues.append(NarrativeIssue(code: .unknownPlaceholder, path: path, message: "Placeholder {\(name)} is not a fact the host knows."))
        }
    }

    /// Nodes a scene can step to from `node`, within the scene.
    private static func successors(of node: NarrativeNode, at index: Int, in scene: NarrativeScene) -> [NodeID] {
        let fallthroughNext = scene.nodes.dropFirst(index + 1).first?.id
        switch node {
        case let .stage(_, _, next), let .music(_, _, next), let .sound(_, _, next), let .wait(_, _, next), let .workout(_, next):
            return (next ?? fallthroughNext).map { [$0] } ?? []
        case .line, .random, .setFlag, .checkpoint:
            return fallthroughNext.map { [$0] } ?? []
        case let .branch(_, _, thenTarget, elseTarget):
            return [thenTarget, elseTarget].compactMap { $0 }
        case let .jump(_, target):
            if let target, target.scene == scene.id { return [target.node] }
            return []
        case .end, .unsupported:
            return []
        }
    }

    /// A scene has at most one workout node, and it never sits inside a branch: reachable from only one side
    /// of some `branch` (the part before the two sides join again).
    private static func validateWorkoutNodes(_ scene: NarrativeScene, scenePath: String, workoutScenes: Set<SceneID>, into issues: inout [NarrativeIssue]) {
        let workoutIndexes = scene.nodes.indices.filter { if case .workout = scene.nodes[$0] { true } else { false } }
        for index in workoutIndexes.dropFirst() {
            issues.append(NarrativeIssue(code: .multipleWorkoutNodes, path: "\(scenePath).nodes[\(index)]", message: "A scene can have only one workout node."))
        }
        let indexByID = Dictionary(scene.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        func reach(from start: NodeID?) -> Set<NodeID> {
            var seen = Set<NodeID>()
            var pending = start.map { [$0] } ?? []
            while let id = pending.popLast() {
                guard seen.insert(id).inserted, let index = indexByID[id] else { continue }
                pending.append(contentsOf: successors(of: scene.nodes[index], at: index, in: scene))
            }
            return seen
        }
        var inside = Set<NodeID>()
        for node in scene.nodes {
            guard case let .branch(_, _, thenTarget, elseTarget) = node else { continue }
            let thenSide = reach(from: thenTarget)
            let elseSide = reach(from: elseTarget)
            inside.formUnion(thenSide.symmetricDifference(elseSide))
        }
        for index in workoutIndexes where inside.contains(scene.nodes[index].id) {
            issues.append(NarrativeIssue(code: .workoutInBranch, path: "\(scenePath).nodes[\(index)]", message: "The workout node must not sit inside a branch; put it before the branch, or after the branch's sides rejoin."))
        }
        // A jump into another scene's workout path, on only one side of a branch, makes the workout optional too.
        for (index, node) in scene.nodes.enumerated() {
            guard case let .jump(_, target) = node, let target, target.scene != scene.id,
                  workoutScenes.contains(target.scene), inside.contains(node.id) else { continue }
            issues.append(NarrativeIssue(code: .workoutInBranch, path: "\(scenePath).nodes[\(index)]", message: "This jump leads to a scene with a workout from only one side of a branch; the workout must not be optional."))
        }
    }

    /// Scenes that run a workout: they hold a workout node or jump (in any chain) into a scene that does.
    private static func scenesWithWorkout(_ scenes: [NarrativeScene]) -> Set<SceneID> {
        var result = Set<SceneID>()
        for scene in scenes where scene.nodes.contains(where: { if case .workout = $0 { true } else { false } }) {
            result.insert(scene.id)
        }
        var changed = true
        while changed {
            changed = false
            for scene in scenes where !result.contains(scene.id) {
                for case let .jump(_, target?) in scene.nodes where result.contains(target.scene) {
                    result.insert(scene.id)
                    changed = true
                    break
                }
            }
        }
        return result
    }

    /// Validates the shared presentation contract used by scene lines and future callouts.
    public static func validate(presentation: CompanionPresentation, path: String = "presentation") -> [NarrativeIssue] {
        var issues: [NarrativeIssue] = []
        if let character = presentation.character { checkID(character, path: "\(path).character", into: &issues) }
        if let expression = presentation.expression { checkID(expression, path: "\(path).expression", into: &issues) }
        if let asset = presentation.expressionAsset { checkID(asset, path: "\(path).expressionAsset", into: &issues) }
        if let audio = presentation.audio { checkID(audio, path: "\(path).audio", into: &issues) }
        if let cueID = presentation.cueID { checkID(cueID, path: "\(path).cueID", into: &issues) }
        if presentation.kind == .callout && presentation.blocking {
            issues.append(NarrativeIssue(code: .blockingCallout, path: "\(path).blocking", message: "Callouts must be non-blocking."))
        }
        if case let .auto(seconds) = presentation.dismissal, !seconds.isFinite || seconds <= 0 {
            issues.append(NarrativeIssue(code: .invalidDismissal, path: "\(path).dismissal.seconds", message: "Automatic dismissal must use a finite duration greater than zero."))
        }
        return issues
    }

    private static func validate(
        _ condition: NarrativeCondition,
        path: String,
        declaredFlags: Set<FlagID>,
        knownFacts: Set<FactID>,
        issues: inout [NarrativeIssue]
    ) {
        switch condition {
        case let .flagIsSet(flag), let .flagIsUnset(flag), let .flagEquals(flag, _):
            checkID(flag, path: "\(path).flag", into: &issues)
            if !declaredFlags.contains(flag) {
                issues.append(NarrativeIssue(code: .undeclaredFlag, path: "\(path).flag", message: "Flag is not declared."))
            }
        case let .fact(comparison):
            checkID(comparison.fact, path: "\(path).fact", into: &issues)
            if !knownFacts.contains(comparison.fact) {
                issues.append(NarrativeIssue(code: .unknownFact, path: "\(path).fact", message: "Fact is not known to the host.", severity: .warning))
            }
        case let .all(conditions), let .any(conditions):
            for (index, nested) in conditions.enumerated() {
                validate(nested, path: "\(path).conditions[\(index)]", declaredFlags: declaredFlags, knownFacts: knownFacts, issues: &issues)
            }
        case let .not(nested):
            validate(nested, path: "\(path).condition", declaredFlags: declaredFlags, knownFacts: knownFacts, issues: &issues)
        }
    }

    private static func validateTargets(
        _ scenes: [NarrativeScene],
        scenesByID: [SceneID: NarrativeScene],
        nodesByScene: [SceneID: [NodeID: NarrativeNode]],
        issues: inout [NarrativeIssue]
    ) {
        for (sceneIndex, scene) in scenes.enumerated() {
            let scenePath = "scenes[\(sceneIndex)]"
            for (nodeIndex, node) in scene.nodes.enumerated() {
                let path = "\(scenePath).nodes[\(nodeIndex)]"
                func checkNext(_ next: NodeID?) {
                    if let next, nodesByScene[scene.id]?[next] == nil {
                        issues.append(NarrativeIssue(code: .missingNode, path: "\(path).next", message: "Next node does not exist in this scene."))
                    }
                }
                switch node {
                case let .stage(_, _, next), let .music(_, _, next), let .sound(_, _, next), let .wait(_, _, next), let .workout(_, next):
                    checkNext(next)
                case let .branch(_, _, thenTarget, elseTarget):
                    if let thenTarget, nodesByScene[scene.id]?[thenTarget] == nil {
                        issues.append(NarrativeIssue(code: .missingBranchTarget, path: "\(path).thenTarget", message: "Branch then target does not exist in this scene."))
                    }
                    if let elseTarget, nodesByScene[scene.id]?[elseTarget] == nil {
                        issues.append(NarrativeIssue(code: .missingBranchTarget, path: "\(path).elseTarget", message: "Branch else target does not exist in this scene."))
                    }
                case let .jump(_, target):
                    guard let target else {
                        issues.append(NarrativeIssue(code: .missingNode, path: "\(path).target", message: "Jump has no target."))
                        continue
                    }
                    guard scenesByID[target.scene] != nil else {
                        issues.append(NarrativeIssue(code: .missingScene, path: "\(path).target.scene", message: "Jump target scene does not exist."))
                        continue
                    }
                    if nodesByScene[target.scene]?[target.node] == nil {
                        issues.append(NarrativeIssue(code: .missingNode, path: "\(path).target.node", message: "Jump target node does not exist in the target scene."))
                    }
                default:
                    break
                }
            }
        }
    }

    private static func validateReachability(_ scenes: [NarrativeScene], nodesByScene: [SceneID: [NodeID: NarrativeNode]], issues: inout [NarrativeIssue]) {
        var reachable = Set<Cursor>()
        var pending = scenes.map { Cursor(scene: $0.id, node: $0.entry) }
        let scenesByID = Dictionary(scenes.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        while let cursor = pending.popLast() {
            guard reachable.insert(cursor).inserted,
                  let scene = scenesByID[cursor.scene],
                  let node = nodesByScene[cursor.scene]?[cursor.node],
                  let index = scene.nodes.firstIndex(where: { $0.id == cursor.node }) else { continue }
            func add(_ sceneID: SceneID, _ nodeID: NodeID?) {
                if let nodeID { pending.append(Cursor(scene: sceneID, node: nodeID)) }
            }
            func addSuccessor(explicit next: NodeID? = nil) {
                add(cursor.scene, next ?? scene.nodes.dropFirst(index + 1).first?.id)
            }
            switch node {
            case .line, .random, .setFlag, .checkpoint:
                addSuccessor()
            case let .stage(_, _, next), let .music(_, _, next), let .sound(_, _, next), let .wait(_, _, next), let .workout(_, next):
                addSuccessor(explicit: next)
            case let .branch(_, _, thenTarget, elseTarget):
                add(cursor.scene, thenTarget)
                add(cursor.scene, elseTarget)
            case let .jump(_, target):
                if let target { add(target.scene, target.node) }
            case .end, .unsupported:
                break
            }
        }
        for (sceneIndex, scene) in scenes.enumerated() {
            for (nodeIndex, node) in scene.nodes.enumerated() where !reachable.contains(Cursor(scene: scene.id, node: node.id)) {
                issues.append(NarrativeIssue(code: .unreachableNode, path: "scenes[\(sceneIndex)].nodes[\(nodeIndex)]", message: "Node cannot be reached from any scene entry.", severity: .warning))
            }
        }
    }

    static func checkRange(_ value: Double, _ range: ClosedRange<Double>, path: String, into issues: inout [NarrativeIssue]) {
        guard value.isFinite, range.contains(value) else {
            issues.append(NarrativeIssue(code: .valueOutOfRange, path: path, message: "Value must be finite and within \(range.lowerBound) to \(range.upperBound)."))
            return
        }
    }

    static func checkID<ID: NarrativeIdentifier>(_ id: ID, path: String, into issues: inout [NarrativeIssue]) {
        guard !id.isValid else { return }
        issues.append(NarrativeIssue(code: .invalidIDSyntax, path: path, message: "Identifier must be non-empty and use lowercase letters, digits, periods, underscores, or hyphens."))
    }
}
