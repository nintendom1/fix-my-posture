import Foundation

public struct ScreenplayPrintResult: Equatable, Sendable {
    public let text: String
    /// Parts of the scene the format cannot hold.
    public let problems: [ScreenplayProblem]
}

/// `NarrativeScene` → screenplay text. `branch` and `jump` shapes that are blocks print as `if`/`elif`/`else`;
/// anything else falls back to `==` and `->`.
public enum ScreenplayPrinter {
    public static func print(_ scene: NarrativeScene) -> ScreenplayPrintResult {
        var writer = ScreenplayWriter(scene: scene)
        return writer.run()
    }
}

private struct ScreenplayWriter {
    private enum Item {
        case node(Int)
        case jumpTo(NodeID)
        case block([Arm], otherwise: [Item]?)
    }

    private struct Arm {
        let branch: Int
        let body: [Item]
    }

    private let scene: NarrativeScene
    private let nodes: [NarrativeNode]
    private let indexByID: [NodeID: Int]
    private var labels = Set<NodeID>()
    private var stage = ScreenplayStage.start
    private var output: [String] = []
    private var problems: [ScreenplayProblem] = []

    init(scene: NarrativeScene) {
        self.scene = scene
        nodes = scene.nodes
        indexByID = Dictionary(scene.nodes.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    mutating func run() -> ScreenplayPrintResult {
        let items = structure(0, nodes.count, continuation: nodes.count, depth: 0)
        collectLabels(items)
        header()
        write(items, indent: "")
        if let first = nodes.first, first.id != scene.entry { problem("The entry is not the first node; the text starts at the first node.") }
        return ScreenplayPrintResult(text: output.joined(separator: "\n") + "\n", problems: problems)
    }

    private mutating func problem(_ message: String) {
        problems.append(ScreenplayProblem(line: max(1, output.count), column: 1, severity: .warning, message: message))
    }

    // MARK: Structure

    private func localTarget(_ index: Int) -> NodeID? {
        guard case let .jump(_, target?) = nodes[index], target.scene == scene.id else { return nil }
        return target.node
    }

    /// Where execution really ends up from a position, following jumps within the scene.
    private func settle(_ index: Int) -> Int {
        var current = index
        var seen = Set<Int>()
        while current < nodes.count, seen.insert(current).inserted, let target = localTarget(current), let next = indexByID[target] {
            current = next
        }
        return current
    }

    private func isEnd(_ index: Int, named id: String) -> Bool {
        if case let .end(nodeID) = nodes[index] { return nodeID.rawValue == id }
        return false
    }

    /// The items for `start..<end`. Running off `end` goes on at `continuation`.
    private func structure(_ start: Int, _ end: Int, continuation: Int, depth: Int) -> [Item] {
        var items: [Item] = []
        var index = start
        while index < end {
            let node = nodes[index]
            if case .branch = node {
                if depth < 32, let (item, next) = block(at: index, end: end, continuation: continuation, depth: depth) {
                    items.append(item)
                    index = next
                } else {
                    items.append(fallback(index))
                    index += 1
                }
                continue
            }
            // The `.else` and `.then` ends a block adds when nothing follows it.
            if case let .end(id) = node, id.rawValue.hasSuffix(".else") || id.rawValue.hasSuffix(".then") {
                index += 1
                continue
            }
            items.append(.node(index))
            index += 1
        }
        return items
    }

    private func block(at index: Int, end: Int, continuation: Int, depth: Int) -> (Item, Int)? {
        guard case let .branch(id, _, thenTarget?, elseTarget?) = nodes[index],
              let then = indexByID[thenTarget], let other = indexByID[elseTarget] else { return nil }
        // An empty body's then target is whatever comes next.
        guard then == index + 1 else { return nil }

        // if + else: the then side closes with a hidden jump right before the else side.
        if other > index + 1, other <= end {
            let close = other - 1
            let hiddenID = "\(id.rawValue).end"
            if let target = localTarget(close), let after = indexByID[target] {
                let isHidden = nodes[close].id.rawValue == hiddenID
                let inside = after >= other && after <= end && (isHidden || (close > index + 1 && after > other))
                let runsOff = !inside && settle(after) == settle(continuation) && (isHidden || close > index + 1)
                if inside || runsOff {
                    let exit = inside ? after : end
                    let exitContinuation = inside && after < end ? settle(after) : continuation
                    let body = structure(index + 1, close, continuation: exitContinuation, depth: depth + 1)
                    let rest = structure(other, exit, continuation: exitContinuation, depth: depth + 1)
                    return (chain(index, body, rest), exit)
                }
            } else if isEnd(close, named: hiddenID) {
                let body = structure(index + 1, close, continuation: nodes.count, depth: depth + 1)
                let rest = structure(other, end, continuation: continuation, depth: depth + 1)
                return (chain(index, body, rest), end)
            }
        }
        // if without else: the else target is the line after the block.
        if other >= index + 1, other <= end {
            let body = structure(index + 1, other, continuation: other < end ? settle(other) : continuation, depth: depth + 1)
            return (.block([Arm(branch: index, body: body)], otherwise: nil), other)
        }
        if settle(other) == settle(continuation) || isEnd(other, named: "\(id.rawValue).else") {
            let body = structure(index + 1, end, continuation: continuation, depth: depth + 1)
            return (.block([Arm(branch: index, body: body)], otherwise: nil), end)
        }
        return nil
    }

    /// An else side that is exactly one block reads as `elif`.
    private func chain(_ index: Int, _ body: [Item], _ rest: [Item]) -> Item {
        let arm = Arm(branch: index, body: body)
        if rest.count == 1, case let .block(arms, otherwise) = rest[0] { return .block([arm] + arms, otherwise: otherwise) }
        return .block([arm], otherwise: rest.isEmpty ? nil : rest)
    }

    private func fallback(_ index: Int) -> Item {
        guard case let .branch(_, _, thenTarget, elseTarget) = nodes[index] else { return .node(index) }
        let body = thenTarget.map { [Item.jumpTo($0)] } ?? []
        return .block([Arm(branch: index, body: body)], otherwise: elseTarget.map { [Item.jumpTo($0)] })
    }

    // MARK: Writing

    private mutating func collectLabels(_ items: [Item]) {
        for item in items {
            switch item {
            case let .node(index):
                if let target = localTarget(index) { labels.insert(target) }
                switch nodes[index] {
                case let .stage(_, _, next?), let .music(_, _, next?), let .sound(_, _, next?), let .wait(_, _, next?), let .workout(_, next?):
                    labels.insert(next)
                default: break
                }
            case let .jumpTo(target): labels.insert(target)
            case let .block(arms, otherwise):
                for arm in arms { collectLabels(arm.body) }
                collectLabels(otherwise ?? [])
            }
        }
    }

    private mutating func header() {
        output.append("scene \(scene.id.rawValue) (\(scene.kind.rawValue)) \"\(scene.title)\"")
        if scene.order != 0 { output.append("order \(scene.order)") }
        if scene.placeholder { output.append("note: \(scene.placeholderNote ?? "")") }
        if let condition = scene.condition { output.append("when \(ScreenplayConditionParser.describe(condition))") }
        output.append("")
    }

    private func tag(_ id: NodeID) -> String { id.rawValue.hasPrefix("auto-") ? "" : "  #\(id.rawValue)" }

    private mutating func line(_ indent: String, _ text: String, _ id: NodeID?) {
        var suffix = ""
        if let id {
            suffix = tag(id)
            if !suffix.isEmpty, !(id.isValid && id.rawValue.contains("-")) {
                problem("Node id \"\(id.rawValue)\" cannot be written as a tag (it needs a hyphen).")
                suffix = ""
            }
        }
        output.append(indent + text + suffix)
    }

    private mutating func write(_ items: [Item], indent: String) {
        for item in items {
            switch item {
            case let .node(index): node(index, indent: indent)
            case let .jumpTo(target): line(indent, "-> \(target.rawValue)", nil)
            case let .block(arms, otherwise):
                let before = stage
                for (position, arm) in arms.enumerated() {
                    guard case let .branch(id, condition, _, _) = nodes[arm.branch] else { continue }
                    if labels.contains(id) { line(indent, "== \(id.rawValue)", nil) }
                    line(indent, "\(position == 0 ? "if" : "elif") \(ScreenplayConditionParser.describe(condition)):", id)
                    stage = before
                    write(arm.body, indent: indent + "  ")
                }
                if let otherwise {
                    line(indent, "else:", nil)
                    stage = before
                    write(otherwise, indent: indent + "  ")
                }
                stage = before
            }
        }
    }

    private func speakerName(_ speaker: CharacterID) -> String? {
        switch speaker.rawValue {
        case "companion": "Her"
        case "me": "Me"
        default: nil
        }
    }

    /// Narration, escaped with `\` when it would otherwise read as something else.
    private mutating func narration(_ expression: ExpressionID?, _ text: String) -> String {
        let prefix = expression.map { "(\($0.rawValue)) " } ?? ""
        let candidate = prefix + text
        let reads = ScreenplayStatement.classify(candidate) == .narration(expression: expression?.rawValue, text: text)
        let looksLikeHeader = ["scene ", "order ", "note:", "when ", "//"].contains { candidate.hasPrefix($0) }
        if reads, !looksLikeHeader { return candidate }
        if expression != nil { problem("Narration with an expression cannot be escaped: \(text)") }
        return "\\" + candidate
    }

    private mutating func checkText(_ text: String) {
        if text.isEmpty || text.contains("\n") || text != text.trimmingCharacters(in: .whitespaces) {
            problem("Text with line breaks, outer spaces or nothing in it cannot be written as it is.")
        }
    }

    private mutating func node(_ index: Int, indent: String) {
        let node = nodes[index]
        let id = node.id
        if labels.contains(id) { line(indent, "== \(id.rawValue)", nil) }
        switch node {
        case let .line(_, speaker, expression, text, audio):
            checkText(text)
            if audio != nil { problem("Line audio has no screenplay form.") }
            if let speaker {
                if speakerName(speaker) == nil { problem("Speaker \"\(speaker.rawValue)\" has no screenplay form.") }
                let face = expression.map { " (\($0.rawValue))" } ?? ""
                line(indent, "\(speakerName(speaker) ?? speaker.rawValue)\(face): \(text)", id)
            } else {
                line(indent, narration(expression, text), id)
            }
        case let .random(_, speaker, expression, texts):
            var head = "random"
            if let speaker { head += " \(speakerName(speaker) ?? speaker.rawValue)" }
            if let expression { head += " (\(expression.rawValue))" }
            line(indent, head + ":", id)
            for text in texts {
                checkText(text)
                line(indent + "  ", text.hasPrefix("\\") || text.hasPrefix("//") ? "\\" + text : text, nil)
            }
        case let .workout(_, next):
            line(indent, "[workout]", id)
            follow(next, indent)
        case .branch:
            break
        case let .setFlag(_, flag, value):
            line(indent, "[\(value ? "set" : "unset") \(flag.rawValue)]", id)
        case let .checkpoint(_, checkpointID):
            line(indent, "[checkpoint \(checkpointID.rawValue)]", id)
        case let .jump(_, target):
            guard let target else { return problem("A jump with no target was left out.") }
            let other = target.scene == scene.id ? "" : "\(target.scene.rawValue) "
            line(indent, "-> \(other)\(target.node.rawValue)", id)
        case .end:
            line(indent, "[end]", id)
        case let .stage(_, value, next):
            line(indent, "[\(ScreenplayStage.describe(value, from: stage))]", id)
            stage = value.carried
            follow(next, indent)
        case let .music(_, mood, next):
            line(indent, "[music \(mood?.rawValue ?? "keep")]", id)
            follow(next, indent)
        case let .sound(_, cue, next):
            line(indent, "[sound \(cue.rawValue)]", id)
            follow(next, indent)
        case let .wait(_, seconds, next):
            line(indent, "[wait \(ScreenplayStage.format(seconds))s]", id)
            follow(next, indent)
        case let .unsupported(_, kind):
            problem("A \"\(kind)\" node was left out.")
        }
    }

    private mutating func follow(_ next: NodeID?, _ indent: String) {
        if let next { line(indent, "-> \(next.rawValue)", nil) }
    }
}
