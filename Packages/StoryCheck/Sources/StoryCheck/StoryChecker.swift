import Foundation
import Narrative
import StoryProgress

public struct StoryCheckResult {
    /// Errors first, then by file and line.
    public let problems: [StoryProblem]
    /// Nil when the app could not load the story either.
    let script: NarrativeValidatedScript?

    public var hasErrors: Bool { problems.contains { $0.severity == .error } }
}

/// Every problem the library reports, plus what only shows across scenes, files and facts.
public enum StoryChecker {
    /// Scenes `StoryProgress.plan` can name.
    static let plannedScenes = StorySceneID.ordinary.union([StorySceneID.daySeven])
    /// Played only from Developer settings.
    static let developerScenes: Set<String> = ["camera-demo"]

    public static func check(_ input: StoryInput) -> StoryCheckResult {
        var check = Check(input: input)
        let script = check.run()
        var unique: [StoryProblem] = []
        for problem in check.problems where !unique.contains(problem) { unique.append(problem) }
        unique.sort {
            ($0.severity == .error ? 0 : 1, $0.file, $0.line ?? 0, $0.message)
                < ($1.severity == .error ? 0 : 1, $1.file, $1.line ?? 0, $1.message)
        }
        return StoryCheckResult(problems: unique, script: script)
    }
}

private struct Spot: Hashable {
    let scene: SceneID
    let node: NodeID
}

private struct Source {
    let file: String
    let parsed: ScreenplayParseResult
}

private struct Check {
    let input: StoryInput
    var problems: [StoryProblem] = []
    /// By scene id.
    private var sources: [SceneID: Source] = [:]
    private var library: SceneLibrary!

    init(input: StoryInput) {
        self.input = input
    }

    mutating func report(_ severity: StoryProblem.Severity, _ file: String, _ line: Int?, _ message: String) {
        problems.append(StoryProblem(severity: severity, file: file, line: line, message: message))
    }

    /// A problem on a scene's node, or on its header when `index` is nil.
    private mutating func report(_ severity: StoryProblem.Severity, scene: SceneID, node index: Int?, _ message: String) {
        let source = sources[scene]
        var line = source?.parsed.headerLine
        if let index, let spans = source?.parsed.spans, spans.indices.contains(index) { line = spans[index].line }
        report(severity, source?.file ?? scene.rawValue, line, message)
    }

    private func isHidden(_ scene: SceneID, _ index: Int) -> Bool {
        guard let spans = sources[scene]?.parsed.spans, spans.indices.contains(index) else { return false }
        return spans[index].hidden
    }

    mutating func run() -> NarrativeValidatedScript? {
        let loaded = SceneLibrary.load(sceneDataByName: input.scenes.mapValues { Data($0.utf8) }, storyData: input.story)
        library = loaded.library
        for name in input.scenes.keys.sorted() {
            let parsed = ScreenplayParser.parse(input.scenes[name] ?? "")
            guard !parsed.hasErrors, let scene = parsed.scene else { continue }
            sources[scene.id] = Source(file: name, parsed: parsed)
        }
        for issue in loaded.problems { add(issue) }

        // The app's second pass, with its cast. The cast's faces are the art that ships.
        let characters = [character("companion", faces: input.faces["full"] ?? []), character("me", faces: ["normal"])]
        let script = library.script(id: ScriptID(rawValue: "story-check"), characters: characters)
        let validation = NarrativeScriptValidator.validate(script)
        for issue in validation.issues where [.unknownSpeaker, .disallowedExpression].contains(issue.code) { add(issue) }

        checkIDs()
        checkArtAndMusic()
        checkSelection()
        checkGrades()
        // A scene that did not parse is missing from the library, so walking the rest would only mislead.
        guard !loaded.hasErrors, let validated = validation.validatedScript else { return nil }
        walk(validated)
        return validated
    }

    private func character(_ id: String, faces: Set<String>) -> NarrativeCharacter {
        NarrativeCharacter(
            id: CharacterID(rawValue: id),
            allowedExpressions: faces.union(["normal"]).sorted().map { ExpressionID(rawValue: $0) },
            defaultExpression: ExpressionID(rawValue: "normal")
        )
    }

    /// Places a library issue on its file and line, from the issue's path.
    private mutating func add(_ issue: NarrativeIssue) {
        let severity: StoryProblem.Severity = issue.severity == .error ? .error : .warning
        let path = issue.path
        if path.hasPrefix("scenes.") {
            // "scenes.<file>:<line>:<column>"
            let parts = path.dropFirst(7).split(separator: ":")
            report(severity, String(parts.first ?? ""), parts.count > 1 ? Int(parts[1]) : nil, issue.message)
        } else if let index = number(in: path, after: "scenes["), library.scenes.indices.contains(index) {
            let scene = library.scenes[index]
            let node = number(in: path, after: ".nodes[")
            if issue.code == .unreachableNode, let node {
                if isHidden(scene.id, node) { return }
                report(severity, scene: scene.id, node: node, "This can never be reached.")
                return
            }
            report(severity, scene: scene.id, node: node, issue.message)
        } else {
            let key = path.split(whereSeparator: { ".[".contains($0) }).dropFirst().first.map(String.init)
            let lines = String(decoding: input.story, as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false)
            let line = key.flatMap { key in lines.firstIndex { $0.contains("\"\(key)\"") } }
            report(severity, "story.json", line.map { $0 + 1 }, issue.message)
        }
    }

    private func number(in path: String, after prefix: String) -> Int? {
        guard let open = path.range(of: prefix), let close = path[open.upperBound...].firstIndex(of: "]") else { return nil }
        return Int(path[open.upperBound..<close])
    }

    /// An id made from the line number moves when a line is added above it, and a saved visit loses its place.
    private mutating func checkIDs() {
        for scene in library.scenes {
            for (index, node) in scene.nodes.enumerated() where node.id.rawValue.hasPrefix("auto-") && !isHidden(scene.id, index) {
                report(.warning, scene: scene.id, node: index, "This line has no id. Saving in the story editor adds one.")
            }
        }
    }

    private mutating func checkArtAndMusic() {
        let full = input.faces["full"] ?? []
        for scene in library.scenes {
            var sets: Set<String> = ["full"]
            for case let .stage(_, stage, _) in scene.nodes { sets.insert(stage.sprite.art.rawValue) }
            var reported = Set<String>()
            for (index, node) in scene.nodes.enumerated() {
                var face: String?
                var spoken = false
                switch node {
                case let .stage(_, stage, _):
                    face = stage.sprite.expression
                case let .line(_, speaker, expression, _, _) where speaker?.rawValue != "me":
                    face = expression?.rawValue
                    spoken = speaker != nil
                case let .random(_, speaker, expression, _) where speaker?.rawValue != "me":
                    face = expression?.rawValue
                    spoken = speaker != nil
                case let .music(_, mood?, _) where mood.rawValue != "silence":
                    checkMood(mood.rawValue, scene: scene.id, node: index)
                default:
                    break
                }
                guard let face else { continue }
                for set in sets.sorted() where !(input.faces[set] ?? []).contains(face) {
                    // The cast check has already reported a speaker's face that has no full art.
                    if spoken, set == "full", !full.contains(face) { continue }
                    if reported.insert("\(set) \(face)").inserted {
                        report(.error, scene: scene.id, node: index, "No \(set) sprite face \"\(face)\".")
                    }
                }
            }
        }
    }

    private mutating func checkMood(_ mood: String, scene: SceneID, node: Int) {
        guard let entry = input.moods[mood] else {
            report(.error, scene: scene, node: node, "Mood \"\(mood)\" is not in storyMoods (music-map.json).")
            return
        }
        if let file = entry, !input.musicFiles.contains(file) {
            report(.error, scene: scene, node: node, "Mood \"\(mood)\" names a missing music file: \(file)")
        }
    }

    private mutating func checkSelection() {
        for id in StoryChecker.plannedScenes.sorted() where library.scene(SceneID(rawValue: id)) == nil {
            // A file that is there but did not load already has its own error.
            guard input.scenes["\(id).scene"] == nil else { continue }
            report(.error, "\(id).scene", nil, "The story plays \"\(id)\", and no scene has that id.")
        }
        var selected = Set(StoryChecker.plannedScenes.map { SceneID(rawValue: $0) })
        var pending = Array(selected)
        while let id = pending.popLast() {
            for case let .jump(_, target?) in library.scene(id)?.nodes ?? [] where selected.insert(target.scene).inserted {
                pending.append(target.scene)
            }
        }
        for scene in library.scenes {
            if !selected.contains(scene.id), !StoryChecker.developerScenes.contains(scene.id.rawValue) {
                report(.warning, scene: scene.id, node: nil, "No day ever selects this scene.")
            }
            if scene.condition != nil {
                report(.warning, scene: scene.id, node: nil, "The app ignores `when`: it picks scenes by id.")
            }
        }
    }

    private mutating func checkGrades() {
        let app = StoryConfig.placeholderDefault
        let written = library.story.grades.map { "\($0.letter) \(Int($0.minimumScore))" }
        let used = app.grades.map { "\($0.letter) \($0.minimumScore)" }
        if !written.isEmpty, written != used || library.story.singlePoorSetGrade != app.singlePoorSetGrade {
            report(.warning, "story.json", nil, "The app does not read these grades; it uses \(used.joined(separator: ", ")).")
        }
    }

    // MARK: Every way through

    /// Plays each scene with every combination of the facts its conditions read, through the real runtime.
    private mutating func walk(_ script: NarrativeValidatedScript) {
        var visited = Set<Spot>()
        var complete = true
        for scene in library.scenes {
            guard let combinations = combinations(from: scene.id) else {
                report(.warning, scene: scene.id, node: nil, "Too many conditions to try them all; unreachable lines are not checked.")
                complete = false
                continue
            }
            for facts in combinations {
                play(scene.id, facts: facts, script: script, visited: &visited)
            }
        }
        guard complete else { return }
        let reported = Set(problems.filter { $0.message == "This can never be reached." }.map { "\($0.file):\($0.line ?? 0)" })
        for scene in library.scenes {
            for (index, node) in scene.nodes.enumerated() where !isHidden(scene.id, index) {
                switch node {
                case .line, .random, .stage, .music, .sound, .wait, .workout, .end: break
                default: continue
                }
                guard !visited.contains(Spot(scene: scene.id, node: node.id)),
                      let source = sources[scene.id], source.parsed.spans.indices.contains(index),
                      !reported.contains("\(source.file):\(source.parsed.spans[index].line)") else { continue }
                report(.warning, scene: scene.id, node: index, "This can never be reached.")
            }
        }
    }

    private struct Facts {
        let before: [FactID: Int]
        let after: [FactID: Int]
    }

    /// The values the app can give the facts read here: before the workout only the two counts, after it the result
    /// and the extra lines' facts, or the result alone ("Use today's workout"). Nil when there are too many.
    private func combinations(from start: SceneID) -> [Facts]? {
        var constants: [FactID: Set<Int>] = [:]
        func collect(_ condition: NarrativeCondition) {
            switch condition {
            case let .fact(comparison): constants[comparison.fact, default: []].insert(comparison.value)
            case let .all(items), let .any(items): items.forEach(collect)
            case let .not(item): collect(item)
            case .flagIsSet, .flagIsUnset, .flagEquals: break
            }
        }
        var seen: Set<SceneID> = [start]
        var pending = [start]
        while let id = pending.popLast() {
            for node in library.scene(id)?.nodes ?? [] {
                if case let .branch(_, condition, _, _) = node { collect(condition) }
                if case let .jump(_, target?) = node, seen.insert(target.scene).inserted { pending.append(target.scene) }
            }
        }

        let counts = [NarrativeFacts.storyWorkoutsID, NarrativeFacts.workoutsThisWeekID]
        let yesNo: Set<FactID> = [
            NarrativeFacts.workoutRoughID, NarrativeFacts.milestoneIsStoryCountID, NarrativeFacts.bestStreakID,
            NarrativeFacts.prWeightID, NarrativeFacts.prRepsID, NarrativeFacts.perfectWeekID,
            NarrativeFacts.firstWorkoutTodayID
        ]
        func values(_ fact: FactID) -> [Int] {
            let range: ClosedRange<Int>
            if fact == NarrativeFacts.storyWorkoutsID { range = 1...Int.max - 1 }
            else if fact == NarrativeFacts.workoutsThisWeekID { range = 0...StoryConfig.placeholderDefault.cycleLength }
            else if yesNo.contains(fact) { range = 0...1 }
            else { range = 0...Int.max - 1 }
            var found: Set<Int> = [range.lowerBound, range.lowerBound + 1]
            for constant in constants[fact] ?? [] where constant > Int.min && constant < Int.max {
                found.formUnion([constant - 1, constant, constant + 1])
            }
            return found.filter(range.contains).sorted()
        }
        var limit = 20_000
        func product(_ facts: [FactID]) -> [[FactID: Int]]? {
            var result: [[FactID: Int]] = [[:]]
            for fact in facts {
                let options = values(fact)
                guard result.count * options.count <= limit else { return nil }
                result = result.flatMap { partial in options.map { partial.merging([fact: $0]) { _, new in new } } }
            }
            return result
        }

        let readCounts = counts.filter { constants[$0] != nil }
        let extras = constants.keys.filter { NarrativeFacts.extraFactIDs.contains($0) }.sorted { $0.rawValue < $1.rawValue }
        guard let befores = product(readCounts), let rough = product([NarrativeFacts.workoutRoughID]),
              let extraValues = product(extras) else { return nil }
        limit /= max(1, befores.count * rough.count)
        guard extraValues.count <= limit else { return nil }
        return befores.flatMap { before in
            rough.flatMap { result in
                ([[:]] + extraValues).map { extra in
                    Facts(before: before, after: before.merging(result) { _, new in new }.merging(extra) { _, new in new })
                }
            }
        }
    }

    private struct Place: Hashable {
        let spot: Spot
        let flags: [FlagID: Bool]
    }

    private mutating func play(_ start: SceneID, facts: Facts, script: NarrativeValidatedScript,
                               visited: inout Set<Spot>) {
        func host(_ values: [FactID: Int]) -> NarrativeFacts {
            NarrativeFacts(values: values, knownFactIDs: NarrativeFacts.standardFactIDs)
        }
        var runtime = NarrativeRuntime(script: script, facts: host(facts.before))
        var result = runtime.start(scene: start)
        var seen = Set<Place>()
        var workedOut = false
        var last: Spot?
        func index(_ target: Spot) -> Int? {
            library.scene(target.scene)?.nodes.firstIndex { $0.id == target.node }
        }
        while true {
            if case let .failed(issue) = result.step {
                report(.error, scene: last?.scene ?? start, node: last.flatMap(index), "The scene breaks after this: \(issue.message)")
                return
            }
            guard let state = result.state else { return }
            let target = Spot(scene: state.scene, node: state.node)
            let position = index(target)
            visited.insert(target)
            last = target
            switch result.step {
            case .end:
                var explicit = false
                if let position, case .end? = library.scene(state.scene)?.nodes[position] {
                    explicit = !isHidden(state.scene, position)
                }
                if !explicit { report(.warning, scene: state.scene, node: position, "The scene can end here without [end].") }
                if !workedOut, StorySceneID.ordinary.contains(start.rawValue) {
                    report(.error, scene: start, node: nil, "The scene can end without a [workout].")
                }
                return
            case .workout:
                workedOut = true
                runtime = runtime.with(facts: host(facts.after))
            default:
                break
            }
            guard seen.insert(Place(spot: target, flags: state.flags)).inserted else {
                report(.error, scene: state.scene, node: position, "The scene loops here and never ends.")
                return
            }
            result = runtime.advance(from: state)
        }
    }
}
