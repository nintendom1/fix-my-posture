import Foundation

public struct ScreenplayProblem: Codable, Equatable, Sendable {
    public let line: Int
    public let column: Int
    public let severity: NarrativeIssueSeverity
    public let message: String

    public init(line: Int, column: Int, severity: NarrativeIssueSeverity = .error, message: String) {
        self.line = line
        self.column = column
        self.severity = severity
        self.message = message
    }
}

/// The source lines a node came from. `endLine` is larger than `line` only for `random` nodes.
public struct ScreenplaySpan: Equatable, Sendable {
    public let line: Int
    public let endLine: Int
    /// A jump or end the parser added to close an `if` block.
    public let hidden: Bool
}

public struct ScreenplayParseResult: Equatable, Sendable {
    public let scene: NarrativeScene?
    public let problems: [ScreenplayProblem]
    /// One span per node of `scene`, in node order.
    public let spans: [ScreenplaySpan]
    /// The lines that carry a `#id`, in order. Filled even when the scene has errors; the story editor tags these.
    public let nodeLines: [Int]
    public let headerLine: Int
    public let hasComments: Bool

    public var hasErrors: Bool { problems.contains { $0.severity == .error } }
}

/// The screenplay format of `tools/story-editor/PROTOCOL.md`. Never fails: every problem is collected and
/// parsing carries on. Deterministic: untagged nodes are `auto-<line>`.
public enum ScreenplayParser {
    public static func parse(_ text: String) -> ScreenplayParseResult {
        var compiler = ScreenplayCompiler(text: text)
        return compiler.run()
    }
}

/// How one trimmed, untagged statement reads. Shared with the printer, so it can tell when narration must be escaped.
enum ScreenplayStatement: Equatable {
    case narration(expression: String?, text: String)
    case speech(speaker: String, expression: String?, text: String)
    case random(speaker: String?, expression: String?)
    case direction(String)
    case ifStart(String)
    case elifStart(String)
    case elseStart
    case label(String)
    case jump(String)

    static func classify(_ text: String) -> ScreenplayStatement {
        if text.hasPrefix("\\") { return .narration(expression: nil, text: String(text.dropFirst())) }
        if text.hasPrefix("[") { return .direction(text) }
        if text == "else:" || text == "else" { return .elseStart }
        if text.hasPrefix("if "), text.hasSuffix(":") { return .ifStart(String(text.dropFirst(3).dropLast())) }
        if text.hasPrefix("elif "), text.hasSuffix(":") { return .elifStart(String(text.dropFirst(5).dropLast())) }
        if text.hasPrefix("== ") { return .label(String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)) }
        if text.hasPrefix("-> ") { return .jump(String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)) }
        if let random = randomHeader(text) { return random }
        if let speech = speech(text) { return speech }
        if text.hasPrefix("("), let close = text.firstIndex(of: ")") {
            let expression = String(text[text.index(after: text.startIndex)..<close])
            let rest = text[text.index(after: close)...]
            if isName(expression), rest.hasPrefix(" ") {
                let body = rest.trimmingCharacters(in: .whitespaces)
                if !body.isEmpty { return .narration(expression: expression, text: body) }
            }
        }
        return .narration(expression: nil, text: text)
    }

    static func isName(_ value: String) -> Bool { ExpressionID.isValid(value) }

    private static let speakers = [("Her", "companion"), ("Me", "me")]

    private static func randomHeader(_ text: String) -> ScreenplayStatement? {
        guard text.hasPrefix("random"), text.hasSuffix(":") else { return nil }
        var middle = text.dropFirst(6).dropLast()
        if !middle.isEmpty, middle.first != " " { return nil }
        middle = Substring(middle.trimmingCharacters(in: .whitespaces))
        var speaker: String?
        for (word, id) in speakers where middle == word || middle.hasPrefix(word + " ") {
            speaker = id
            middle = Substring(middle.dropFirst(word.count).trimmingCharacters(in: .whitespaces))
        }
        if middle.isEmpty { return .random(speaker: speaker, expression: nil) }
        guard middle.hasPrefix("("), middle.hasSuffix(")") else { return nil }
        let expression = String(middle.dropFirst().dropLast())
        return isName(expression) ? .random(speaker: speaker, expression: expression) : nil
    }

    private static func speech(_ text: String) -> ScreenplayStatement? {
        for (word, id) in speakers where text.hasPrefix(word) {
            var rest = text.dropFirst(word.count)
            var expression: String?
            if rest.hasPrefix(" ("), let close = rest.firstIndex(of: ")") {
                let name = String(rest[rest.index(rest.startIndex, offsetBy: 2)..<close])
                guard isName(name) else { continue }
                expression = name
                rest = rest[rest.index(after: close)...]
            }
            guard rest.hasPrefix(":") else { continue }
            let afterColon = rest.dropFirst()
            guard afterColon.isEmpty || afterColon.hasPrefix(" ") else { continue }
            return .speech(speaker: id, expression: expression, text: afterColon.trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    /// Splits the trailing `  #id` tag off a line. The tag needs two spaces (or a tab) before it and a hyphen in it.
    static func splitTag(_ text: String) -> (body: String, tag: String?) {
        guard let hash = text.lastIndex(of: "#") else { return (text, nil) }
        let tag = String(text[text.index(after: hash)...])
        let before = text[..<hash]
        guard NodeID.isValid(tag), tag.contains("-"), before.hasSuffix("  ") || before.hasSuffix("\t") else { return (text, nil) }
        return (before.trimmingCharacters(in: .whitespaces), tag)
    }
}

private struct ScreenplayCompiler {
    private struct SourceLine {
        let number: Int
        let indent: Int
        let text: String
    }

    /// A branch or jump whose target is only known once everything is emitted.
    private enum Fixup {
        /// The branch at `index` goes to the node at position `target` when its condition is false.
        case elseTarget(index: Int, target: Int)
        /// The branch at `index` goes to the node at position `target` when its condition is true.
        case thenTarget(index: Int, target: Int)
        /// The hidden jump at `index` goes to the node at position `target`.
        case closing(index: Int, target: Int)
    }

    private struct PendingJump {
        let index: Int
        let scene: String?
        let name: String
        let line: Int
        let column: Int
    }

    private static let maximumDepth = 32

    private var lines: [SourceLine] = []
    private var position = 0
    private var problems: [ScreenplayProblem] = []
    private var nodes: [NarrativeNode] = []
    private var spans: [ScreenplaySpan] = []
    private var nodeLines: [Int] = []
    private var fixups: [Fixup] = []
    private var jumps: [PendingJump] = []
    private var labels: [String: Int] = [:]
    private var labelLines: [String: (line: Int, column: Int)] = [:]
    private var stage = ScreenplayStage.start
    private var hasComments = false

    private var sceneID: String?
    private var kind = "progression"
    private var title = ""
    private var order = 0
    private var note: String?
    private var condition: NarrativeCondition?
    private var headerLine = 1

    init(text: String) {
        let raw = text.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false)
        for (index, line) in raw.enumerated() {
            var indent = 0
            for character in line {
                if character == " " { indent += 1 } else if character == "\t" { indent += 2 } else { break }
            }
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if trimmed.hasPrefix("//") { hasComments = true; continue }
            lines.append(SourceLine(number: index + 1, indent: indent, text: trimmed))
        }
    }

    mutating func run() -> ScreenplayParseResult {
        header()
        block(indent: -1, depth: 0)
        resolve()
        if sceneID == nil { report(headerLine, 1, "The first statement must be: scene <id> (<kind>) \"<title>\".") }
        var scene: NarrativeScene?
        if let sceneID {
            if let entry = nodes.first?.id {
                scene = NarrativeScene(
                    id: SceneID(rawValue: sceneID), kind: NarrativeSceneKind(rawValue: kind), order: order, title: title,
                    placeholder: note != nil, placeholderNote: note, condition: condition, entry: entry, nodes: nodes
                )
            } else {
                report(headerLine, 1, "The scene has no lines.")
            }
        }
        let sorted = problems.sorted { ($0.line, $0.column) < ($1.line, $1.column) }
        return ScreenplayParseResult(scene: scene, problems: sorted, spans: scene == nil ? [] : spans, nodeLines: nodeLines, headerLine: headerLine, hasComments: hasComments)
    }

    private mutating func report(_ line: Int, _ column: Int, _ message: String, _ severity: NarrativeIssueSeverity = .error) {
        problems.append(ScreenplayProblem(line: line, column: column, severity: severity, message: message))
    }

    // MARK: Header

    private mutating func header() {
        while position < lines.count {
            let line = lines[position]
            let text = line.text
            if text.hasPrefix("scene ") {
                if sceneID != nil { report(line.number, line.indent + 1, "A file holds one scene.") }
                else { sceneStatement(line) }
            } else if text.hasPrefix("order ") {
                if let value = Int(text.dropFirst(6).trimmingCharacters(in: .whitespaces)) { order = value }
                else { report(line.number, line.indent + 7, "order needs a whole number.") }
            } else if text.hasPrefix("note:") {
                note = text.dropFirst(5).trimmingCharacters(in: .whitespaces)
            } else if text.hasPrefix("when ") {
                var parser = ScreenplayConditionParser(String(text.dropFirst(5)))
                switch parser.parse() {
                case let .success(value): condition = value
                case let .failure(error): report(line.number, line.indent + 6 + error.offset, error.message)
                }
            } else {
                return
            }
            position += 1
        }
    }

    private mutating func sceneStatement(_ line: SourceLine) {
        headerLine = line.number
        let rest = String(line.text.dropFirst(6)).trimmingCharacters(in: .whitespaces)
        let id = String(rest.prefix { $0 != " " && $0 != "(" })
        sceneID = id
        if !SceneID.isValid(id) { report(line.number, line.indent + 7, "A scene id uses a-z, 0-9, '.', '_' and '-'.") }
        if let open = rest.firstIndex(of: "("), let close = rest[open...].firstIndex(of: ")") {
            kind = String(rest[rest.index(after: open)..<close]).trimmingCharacters(in: .whitespaces)
        } else {
            report(line.number, line.indent + 1, "Write the kind in parentheses, such as (repeatable).")
        }
        if let first = rest.firstIndex(of: "\""), let last = rest.lastIndex(of: "\""), first < last {
            title = String(rest[rest.index(after: first)..<last])
        } else {
            report(line.number, line.indent + 1, "Write the title in quotes.")
        }
    }

    // MARK: Body

    private mutating func block(indent: Int, depth: Int) {
        while position < lines.count, lines[position].indent > indent {
            statement(depth: depth)
        }
    }

    private mutating func statement(depth: Int) {
        let line = lines[position]
        position += 1
        let (body, tag) = ScreenplayStatement.splitTag(line.text)
        let column = line.indent + 1
        let id = NodeID(rawValue: tag ?? "auto-\(line.number)")
        let statement = ScreenplayStatement.classify(body)
        switch statement {
        case .label, .elseStart: break
        default: nodeLines.append(line.number)
        }
        switch statement {
        case let .narration(expression, text):
            if text.isEmpty { report(line.number, column, "The line has no text.") }
            emit(.line(id: id, speaker: nil, expression: expression.map { ExpressionID(rawValue: $0) }, text: text, audio: nil), line.number)
        case let .speech(speaker, expression, text):
            if text.isEmpty { report(line.number, column, "The line has no text.") }
            emit(.line(id: id, speaker: CharacterID(rawValue: speaker), expression: expression.map { ExpressionID(rawValue: $0) }, text: text, audio: nil), line.number)
        case let .random(speaker, expression):
            random(line, id: id, speaker: speaker, expression: expression)
        case let .direction(text):
            direction(text, id: id, line: line)
        case let .ifStart(source):
            ifBlock(source, line: line, id: id, depth: depth)
        case .elifStart, .elseStart:
            report(line.number, column, "This has no `if` above it at the same indentation.")
            block(indent: line.indent, depth: depth)
        case let .label(name):
            if name.isEmpty || name.contains(" ") { report(line.number, column, "A label is one word.") }
            else if labels[name] != nil { report(line.number, column, "Label \"\(name)\" is used twice.") }
            else {
                labels[name] = nodes.count
                labelLines[name] = (line.number, column)
            }
        case let .jump(target):
            let words = target.split(separator: " ").map(String.init)
            if words.count == 1 || words.count == 2 {
                jumps.append(PendingJump(index: nodes.count, scene: words.count == 2 ? words[0] : nil, name: words[words.count - 1], line: line.number, column: column))
                emit(.jump(id: id, target: nil), line.number)
            } else {
                report(line.number, column, "Write -> name, or -> scene-id name.")
            }
        }
    }

    private mutating func emit(_ node: NarrativeNode, _ line: Int, endLine: Int? = nil, hidden: Bool = false) {
        nodes.append(node)
        spans.append(ScreenplaySpan(line: line, endLine: endLine ?? line, hidden: hidden))
    }

    private mutating func random(_ line: SourceLine, id: NodeID, speaker: String?, expression: String?) {
        var texts: [String] = []
        var last = line.number
        while position < lines.count, lines[position].indent > line.indent {
            let text = lines[position].text
            if ScreenplayStatement.splitTag(text).tag != nil {
                report(lines[position].number, lines[position].indent + 1, "A `random` text cannot end in an id. Put the id on the `random` line.")
            }
            texts.append(text.hasPrefix("\\") ? String(text.dropFirst()) : text)
            last = lines[position].number
            position += 1
        }
        if texts.isEmpty { report(line.number, line.indent + 1, "`random` needs indented texts under it.") }
        emit(.random(id: id, speaker: speaker.map { CharacterID(rawValue: $0) }, expression: expression.map { ExpressionID(rawValue: $0) }, texts: texts), line.number, endLine: last)
    }

    private mutating func direction(_ text: String, id: NodeID, line: SourceLine) {
        let column = line.indent + 1
        guard text.hasSuffix("]") else {
            report(line.number, column, "A direction ends with ]. Start the line with \\ to write it as narration.")
            return
        }
        let inner = text.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
        let words = inner.split(separator: " ").map(String.init)
        let argument = words.count == 2 ? words[1] : nil
        switch words.first {
        case "workout" where words.count == 1: emit(.workout(id: id, next: nil), line.number)
        case "end" where words.count == 1: emit(.end(id: id), line.number)
        case "music" where argument != nil:
            let mood = argument == "keep" ? nil : argument.map { MoodID(rawValue: $0) }
            emit(.music(id: id, mood: mood, next: nil), line.number)
        case "sound" where argument != nil:
            emit(.sound(id: id, cue: CueID(rawValue: argument ?? ""), next: nil), line.number)
        case "wait" where argument != nil:
            guard let seconds = ScreenplayStage.seconds(argument ?? "") else {
                report(line.number, column, "Write the time like [wait 1.5s].")
                return
            }
            emit(.wait(id: id, seconds: seconds, next: nil), line.number)
        case "set" where argument != nil, "unset" where argument != nil:
            emit(.setFlag(id: id, flag: FlagID(rawValue: argument ?? ""), value: words.first == "set"), line.number)
        case "checkpoint" where argument != nil:
            emit(.checkpoint(id: id, checkpointID: CheckpointID(rawValue: argument ?? "")), line.number)
        case "workout", "end", "music", "sound", "wait", "set", "unset", "checkpoint":
            report(line.number, column, "[\(words[0])] has the wrong number of words.")
        default:
            let (next, errors) = stage.applying(String(inner))
            for error in errors { report(line.number, column + 1 + error.offset, error.message) }
            if let next {
                stage = next.carried
                emit(.stage(id: id, stage: next, next: nil), line.number)
            }
        }
    }

    private mutating func ifBlock(_ source: String, line: SourceLine, id: NodeID, depth: Int) {
        guard depth < Self.maximumDepth else {
            report(line.number, line.indent + 1, "`if` blocks are nested too deeply.")
            while position < lines.count, lines[position].indent > line.indent { position += 1 }
            return
        }
        let before = stage
        var closings: [Int] = []
        var branchLine = line
        var branchID = id
        var condition = self.condition(source, line: line, keywordLength: 3)
        while true {
            let branch = nodes.count
            emit(.branch(id: branchID, condition: condition, thenTarget: nil, elseTarget: nil), branchLine.number)
            fixups.append(.thenTarget(index: branch, target: branch + 1))
            stage = before
            block(indent: line.indent, depth: depth + 1)
            if nodes.count == branch + 1 { report(branchLine.number, branchLine.indent + 1, "This block is empty.", .warning) }

            guard position < lines.count, lines[position].indent == line.indent else {
                fixups.append(.elseTarget(index: branch, target: nodes.count))
                break
            }
            let next = lines[position]
            let (body, tag) = ScreenplayStatement.splitTag(next.text)
            let statement = ScreenplayStatement.classify(body)
            var elifSource: String?
            if case let .elifStart(source) = statement { elifSource = source } else if statement != .elseStart {
                fixups.append(.elseTarget(index: branch, target: nodes.count))
                break
            }
            position += 1
            if elifSource != nil { nodeLines.append(next.number) }
            let hasElseBody = position < lines.count && lines[position].indent > line.indent
            if elifSource == nil, !hasElseBody {
                report(next.number, next.indent + 1, "This block is empty.", .warning)
                fixups.append(.elseTarget(index: branch, target: nodes.count))
                break
            }
            closings.append(nodes.count)
            emit(.jump(id: NodeID(rawValue: "\(branchID.rawValue).end"), target: nil), branchLine.number, hidden: true)
            fixups.append(.elseTarget(index: branch, target: nodes.count))
            if let elifSource {
                branchLine = next
                branchID = NodeID(rawValue: tag ?? "auto-\(next.number)")
                condition = self.condition(elifSource, line: next, keywordLength: 5)
                continue
            }
            stage = before
            block(indent: line.indent, depth: depth + 1)
            break
        }
        for index in closings { fixups.append(.closing(index: index, target: nodes.count)) }
        stage = before
    }

    private mutating func condition(_ source: String, line: SourceLine, keywordLength: Int) -> NarrativeCondition {
        var parser = ScreenplayConditionParser(source)
        switch parser.parse() {
        case let .success(value): return value
        case let .failure(error):
            report(line.number, line.indent + keywordLength + 1 + error.offset, error.message)
            return .any([])
        }
    }

    // MARK: Targets

    private mutating func resolve() {
        for (name, index) in labels where index >= nodes.count {
            let place = labelLines[name] ?? (headerLine, 1)
            report(place.line, place.column, "Label \"\(name)\" has nothing after it.")
        }

        // A block at the end of the scene has no line after it: its hidden jumps become ends.
        let count = nodes.count
        var appended: [Int: NodeID] = [:]
        for case let .closing(index, target) in fixups where target >= count {
            guard case let .jump(id, _) = nodes[index] else { continue }
            nodes[index] = .end(id: id)
        }
        for case let .elseTarget(index, target) in fixups where target >= count {
            let id = NodeID(rawValue: "\(nodes[index].id.rawValue).else")
            appended[index] = id
            emit(.end(id: id), spans[index].line, hidden: true)
        }
        for case let .thenTarget(index, target) in fixups where target >= nodes.count {
            let id = NodeID(rawValue: "\(nodes[index].id.rawValue).then")
            emit(.end(id: id), spans[index].line, hidden: true)
        }

        let scene = SceneID(rawValue: sceneID ?? "scene")
        for fixup in fixups {
            switch fixup {
            case let .thenTarget(index, target):
                guard case let .branch(id, condition, _, elseTarget) = nodes[index], nodes.indices.contains(target) else { continue }
                nodes[index] = .branch(id: id, condition: condition, thenTarget: nodes[target].id, elseTarget: elseTarget)
            case let .elseTarget(index, target):
                guard case let .branch(id, condition, thenTarget, _) = nodes[index] else { continue }
                let targetID = appended[index] ?? (nodes.indices.contains(target) ? nodes[target].id : nil)
                nodes[index] = .branch(id: id, condition: condition, thenTarget: thenTarget, elseTarget: targetID)
            case let .closing(index, target):
                guard case let .jump(id, _) = nodes[index], nodes.indices.contains(target) else { continue }
                nodes[index] = .jump(id: id, target: NarrativeTarget(scene: scene, node: nodes[target].id))
            }
        }

        let nodeIDs = Set(nodes.map(\.id.rawValue))
        for jump in jumps {
            let elsewhere = jump.scene.map { $0 != scene.rawValue } ?? false
            var target = NodeID(rawValue: jump.name)
            if !elsewhere {
                if let index = labels[jump.name], index < count {
                    target = nodes[index].id
                } else if !nodeIDs.contains(jump.name) {
                    report(jump.line, jump.column, "Nothing is labelled \"\(jump.name)\". Add == \(jump.name).")
                }
            }
            nodes[jump.index] = .jump(id: nodes[jump.index].id, target: NarrativeTarget(scene: jump.scene.map { SceneID(rawValue: $0) } ?? scene, node: target))
        }
    }
}
