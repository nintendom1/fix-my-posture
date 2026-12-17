import Foundation

/// `narrative-tool play`: the real runtime, stepped to the end, with each waiting step described as a box.
enum NarrativePreview {
    struct Transition: Encodable {
        let line: Int
        let effect: NarrativeStageEffect
        let duration: Double
        let backdrop: NarrativeBackdrop
        let sprite: NarrativeSprite
    }

    struct Staging: Encodable {
        var backdrop: NarrativeBackdrop
        var sprite: NarrativeSprite
    }

    struct Box: Encodable {
        let line: Int
        let endLine: Int
        let nodeID: NodeID
        let kind: String
        let speaker: CharacterID?
        let expression: ExpressionID?
        let text: String?
        let choices: [String]
        let choice: Int?
        let seconds: Double?
        let stage: Staging
        let transitions: [Transition]
        let mood: MoodID?
        let sounds: [CueID]

        enum CodingKeys: String, CodingKey {
            case line, endLine, nodeID, kind, speaker, expression, text, choices, choice, seconds, stage, transitions, mood, sounds
        }

        /// Absent values are written as null, not left out.
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(line, forKey: .line)
            try c.encode(endLine, forKey: .endLine)
            try c.encode(nodeID, forKey: .nodeID)
            try c.encode(kind, forKey: .kind)
            try c.encode(speaker, forKey: .speaker)
            try c.encode(expression, forKey: .expression)
            try c.encode(text, forKey: .text)
            try c.encode(choices, forKey: .choices)
            try c.encode(choice, forKey: .choice)
            try c.encode(seconds, forKey: .seconds)
            try c.encode(stage, forKey: .stage)
            try c.encode(transitions, forKey: .transitions)
            try c.encode(mood, forKey: .mood)
            try c.encode(sounds, forKey: .sounds)
        }
    }

    struct Output: Encodable {
        let ok: Bool
        let boxes: [Box]
        let forced: [String: Int]
        let target: Int?
        let problems: [ScreenplayProblem]

        enum CodingKeys: String, CodingKey { case ok, boxes, forced, target, problems }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(ok, forKey: .ok)
            try c.encode(boxes, forKey: .boxes)
            try c.encode(forced, forKey: .forced)
            try c.encode(target, forKey: .target)
            try c.encode(problems, forKey: .problems)
        }
    }

    private static let maximumSteps = 2000

    static func play(_ text: String, facts given: [String: Int], picks: [String: Int], line: Int?) -> Output {
        let parsed = ScreenplayParser.parse(text)
        var problems = parsed.problems
        guard let scene = parsed.scene else { return Output(ok: false, boxes: [], forced: [:], target: nil, problems: problems) }
        problems += NarrativeTool.validate(scene, parsed: parsed, story: nil)

        // A fact nobody set is 0, except the story's workout count, which is at least the one being played.
        var values = Dictionary(uniqueKeysWithValues: NarrativeFacts.standardFactIDs.map { ($0, $0 == NarrativeFacts.storyWorkoutsID ? 1 : 0) })
        for (name, value) in given { values[FactID(rawValue: name)] = value }

        var flags: [FlagID: Bool] = [:]
        var forced: [String: Int] = [:]
        var targetNode: NodeID?
        if let line, let index = targetIndex(scene, spans: parsed.spans, line: line) {
            if let conditions = path(in: scene, to: index, values: values),
               let solution = solve(conditions, values: values) {
                for (variable, value) in solution {
                    switch variable {
                    case let .fact(fact):
                        values[fact] = value
                        forced[fact.rawValue] = value
                    case let .flag(flag):
                        flags[flag] = value == 1
                        forced["flag \(flag.rawValue)"] = value
                    }
                }
                targetNode = scene.nodes[index].id
            } else {
                problems.append(ScreenplayProblem(line: line, column: 1, severity: .warning, message: "Nothing leads to this line."))
            }
        }

        var declared = Set(flags.keys)
        for node in scene.nodes {
            if case let .setFlag(_, flag, _) = node { declared.insert(flag) }
        }
        let script = NarrativeScript(
            id: ScriptID(rawValue: "preview"),
            characters: ["companion", "me"].map {
                NarrativeCharacter(id: CharacterID(rawValue: $0), allowedExpressions: [], defaultExpression: ExpressionID(rawValue: "normal"))
            },
            flags: declared.map { NarrativeFlag(id: $0, scope: .player) },
            scenes: [scene]
        )
        // No asset manifest, but a character with no assets would still swap the face for its default.
        let runtime = NarrativeRuntime(
            script: NarrativeValidatedScript(previewing: withFaces(script)),
            facts: NarrativeFacts(values: values, knownFactIDs: Set(values.keys).union(NarrativeFacts.standardFactIDs))
        )

        var chosen: [NodeID: Int] = [:]
        for case let .random(id, _, _, texts) in scene.nodes {
            let pick = picks[id.rawValue] ?? 0
            chosen[id] = texts.indices.contains(pick) ? pick : 0
        }

        var walker = Walker(scene: scene, spans: parsed.spans, facts: NarrativeFacts(values: values), targetNode: targetNode)
        var result = runtime.resume(NarrativeState(scene: scene.id, node: scene.entry, flags: flags, picks: chosen))
        for count in 0...maximumSteps {
            if case let .failed(issue) = result.step {
                problems.append(ScreenplayProblem(line: walker.lastLine, column: 1, severity: .warning, message: "The preview stops here: \(issue.message)"))
                break
            }
            guard let state = result.state else { break }
            walker.take(result.step, state: state)
            if result.step == .end { break }
            if count == maximumSteps {
                problems.append(ScreenplayProblem(line: walker.lastLine, column: 1, severity: .warning, message: "The preview stops here: the scene loops."))
                break
            }
            result = runtime.advance(from: state)
        }
        return Output(ok: !problems.contains { $0.severity == .error }, boxes: walker.boxes, forced: forced, target: walker.target, problems: problems)
    }

    /// Declares every face the scene asks for, so the runtime keeps it.
    private static func withFaces(_ script: NarrativeScript) -> NarrativeScript {
        var faces = Set<ExpressionID>()
        for node in script.scenes.flatMap(\.nodes) {
            switch node {
            case let .line(_, _, expression?, _, _), let .random(_, _, expression?, _): faces.insert(expression)
            default: break
            }
        }
        let assets = faces.map { NarrativeExpressionAsset(expression: $0, asset: AssetRef(rawValue: $0.rawValue)) }
        let characters = script.characters.map {
            NarrativeCharacter(id: $0.id, allowedExpressions: Array(faces), defaultExpression: $0.defaultExpression, expressionAssets: assets)
        }
        return NarrativeScript(id: script.id, characters: characters, flags: script.flags, scenes: script.scenes)
    }

    private struct Walker {
        let scene: NarrativeScene
        let spans: [ScreenplaySpan]
        let facts: NarrativeFacts
        let targetNode: NodeID?
        private(set) var boxes: [Box] = []
        private(set) var target: Int?
        private(set) var lastLine = 1
        private var staging = Staging(backdrop: ScreenplayStage.start.backdrop, sprite: ScreenplayStage.start.sprite)
        private var transitions: [Transition] = []
        private var mood: MoodID?
        private var sounds: [CueID] = []
        private var reached = false

        init(scene: NarrativeScene, spans: [ScreenplaySpan], facts: NarrativeFacts, targetNode: NodeID?) {
            self.scene = scene
            self.spans = spans
            self.facts = facts
            self.targetNode = targetNode
        }

        mutating func take(_ step: NarrativeStep, state: NarrativeState) {
            guard let index = scene.nodes.firstIndex(where: { $0.id == state.node }) else { return }
            let node = scene.nodes[index]
            let span = spans[index]
            lastLine = span.line
            if node.id == targetNode { reached = true }
            switch step {
            case let .stage(stage):
                staging = Staging(backdrop: stage.backdrop, sprite: stage.sprite)
                transitions.append(Transition(line: span.line, effect: stage.effect, duration: stage.duration, backdrop: stage.backdrop, sprite: stage.sprite))
            case let .music(value):
                if let value { mood = value }
            case let .sound(cue):
                sounds.append(cue)
            case let .line(presentation, _):
                // Only her lines and narration change her face.
                if let expression = presentation.expression, presentation.character?.rawValue != "me" {
                    staging.sprite = staging.sprite.wearing(expression.rawValue)
                }
                var choices: [String] = []
                var choice: Int?
                if case let .random(id, _, _, texts) = node {
                    choices = texts.map { facts.fill($0) }
                    choice = state.picks[id]
                }
                add(node.id, span, kind: choice == nil ? "line" : "random", speaker: presentation.character,
                    expression: presentation.expression, text: presentation.text, choices: choices, choice: choice)
            case .workout:
                add(node.id, span, kind: "workout")
            case let .wait(seconds):
                add(node.id, span, kind: "wait", seconds: seconds)
            case .end:
                // Running off the last line is not a step the player waits for.
                if case .end = node, !span.hidden { add(node.id, span, kind: "end") }
            case .failed:
                break
            }
        }

        private mutating func add(
            _ id: NodeID, _ span: ScreenplaySpan, kind: String, speaker: CharacterID? = nil, expression: ExpressionID? = nil,
            text: String? = nil, choices: [String] = [], choice: Int? = nil, seconds: Double? = nil
        ) {
            if reached, target == nil { target = boxes.count }
            boxes.append(Box(
                line: span.line, endLine: span.endLine, nodeID: id, kind: kind, speaker: speaker, expression: expression,
                text: text, choices: choices, choice: choice, seconds: seconds, stage: staging, transitions: transitions,
                mood: mood, sounds: sounds
            ))
            transitions = []
            sounds = []
        }
    }

    // MARK: --line

    /// The first node at or after `line` that the runtime stops at.
    private static func targetIndex(_ scene: NarrativeScene, spans: [ScreenplaySpan], line: Int) -> Int? {
        let stops = scene.nodes.indices.filter {
            if spans[$0].hidden { return false }
            switch scene.nodes[$0] {
            case .line, .random, .workout, .wait, .end, .stage, .music, .sound: return true
            default: return false
            }
        }
        return stops.filter { spans[$0].endLine >= line }.min { spans[$0].line < spans[$1].line }
    }

    struct Requirement {
        let condition: NarrativeCondition
        let holds: Bool
    }

    /// The branch outcomes on a way from the entry to `goal`, overriding as few of the given facts as it can.
    private static func path(in scene: NarrativeScene, to goal: Int, values: [FactID: Int]) -> [Requirement]? {
        let indexByID = Dictionary(scene.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        let facts = NarrativeFacts(values: values)
        guard let entry = indexByID[scene.entry] else { return nil }
        var best = [entry: 0]
        var queue: [(index: Int, cost: Int, requirements: [Requirement])] = [(entry, 0, [])]
        while let position = queue.indices.min(by: { queue[$0].cost < queue[$1].cost }) {
            let item = queue.remove(at: position)
            if item.index == goal {
                if solve(item.requirements, values: values) != nil { return item.requirements }
                continue
            }
            var steps: [(Int, Int, Requirement?)] = []
            func go(_ id: NodeID?, cost: Int = 0, _ requirement: Requirement? = nil) {
                if let id, let index = indexByID[id] { steps.append((index, cost, requirement)) }
            }
            let following = scene.nodes.indices.contains(item.index + 1) ? scene.nodes[item.index + 1].id : nil
            switch scene.nodes[item.index] {
            case let .branch(_, condition, thenTarget, elseTarget):
                let current = condition.holds(facts: facts, flags: [:])
                go(thenTarget, cost: current ? 0 : 1, Requirement(condition: condition, holds: true))
                go(elseTarget, cost: current ? 1 : 0, Requirement(condition: condition, holds: false))
            case let .jump(_, target):
                if let target, target.scene == scene.id { go(target.node) }
            case let .stage(_, _, next), let .music(_, _, next), let .sound(_, _, next), let .wait(_, _, next), let .workout(_, next):
                go(next ?? following)
            case .end, .unsupported:
                break
            default:
                go(following)
            }
            for (index, cost, requirement) in steps {
                let total = item.cost + cost
                // A few routes per node are kept, since the cheapest one may ask for facts that contradict.
                if total <= (best[index] ?? Int.max - 2) + 1, queue.filter({ $0.index == index }).count < 8 {
                    best[index] = min(total, best[index] ?? total)
                    let requirements = item.requirements + (requirement.map { [$0] } ?? [])
                    queue.append((index, total, requirements))
                }
            }
            if best.count > 4000 { break }
        }
        return nil
    }

    enum Variable: Hashable {
        case fact(FactID)
        case flag(FlagID)
    }

    /// The fewest overrides that give every requirement its outcome. Nil when none does.
    private static func solve(_ requirements: [Requirement], values: [FactID: Int]) -> [(Variable, Int)]? {
        var candidates: [Variable: Set<Int>] = [:]
        func collect(_ condition: NarrativeCondition) {
            switch condition {
            case let .flagIsSet(flag), let .flagIsUnset(flag), let .flagEquals(flag, _):
                candidates[.flag(flag), default: []].formUnion([0, 1])
            case let .fact(comparison):
                var options: Set<Int> = [0, 1, comparison.value]
                if comparison.value < Int.max { options.insert(comparison.value + 1) }
                if comparison.value > Int.min { options.insert(comparison.value - 1) }
                candidates[.fact(comparison.fact), default: []].formUnion(options)
            case let .all(items), let .any(items): items.forEach(collect)
            case let .not(item): collect(item)
            }
        }
        requirements.forEach { collect($0.condition) }
        let variables = candidates.keys.sorted { "\($0)" < "\($1)" }

        func satisfied(_ chosen: [Variable: Int]) -> Bool {
            var facts = values
            var flags: [FlagID: Bool] = [:]
            for (variable, value) in chosen {
                switch variable {
                case let .fact(fact): facts[fact] = value
                case let .flag(flag): flags[flag] = value == 1
                }
            }
            let host = NarrativeFacts(values: facts)
            return requirements.allSatisfy { $0.condition.holds(facts: host, flags: flags) == $0.holds }
        }

        func current(_ variable: Variable) -> Int? {
            if case let .fact(fact) = variable { return values[fact] }
            return 0
        }

        var budget = 200_000
        func search(from start: Int, changes: Int, chosen: [Variable: Int]) -> [Variable: Int]? {
            if changes == 0 {
                budget -= 1
                return satisfied(chosen) ? chosen : nil
            }
            var index = start
            while index < variables.count, budget > 0 {
                let variable = variables[index]
                for option in (candidates[variable] ?? []).sorted() where option != current(variable) {
                    var next = chosen
                    next[variable] = option
                    if let found = search(from: index + 1, changes: changes - 1, chosen: next) { return found }
                }
                index += 1
            }
            return nil
        }

        for changes in 0...variables.count where budget > 0 {
            if let found = search(from: 0, changes: changes, chosen: [:]) {
                return variables.compactMap { variable in found[variable].map { (variable, $0) } }
            }
        }
        return nil
    }
}

private extension NarrativeSprite {
    func wearing(_ expression: String) -> NarrativeSprite {
        NarrativeSprite(art: art, visible: visible, expression: expression, outfit: outfit, x: x, y: y, scale: scale, blur: blur)
    }
}
