import Foundation

/// The `narrative-tool` commands, here so tests can call them. Each returns one JSON object.
public enum NarrativeTool {
    public static let usage = "usage: narrative-tool parse [--story story.json] | format | play [--facts JSON] [--picks JSON] [--line N] | syntax"

    /// Nil for an unknown command or a flag that cannot be read. `input` supplies stdin and is not read by `syntax`.
    public static func run(_ arguments: [String], input: () -> String, readFile: (String) -> Data?) -> String? {
        guard let command = arguments.first else { return nil }
        var flags: [String: String] = [:]
        var rest = arguments.dropFirst()
        while let flag = rest.popFirst() {
            guard flag.hasPrefix("--"), let value = rest.popFirst() else { return nil }
            flags[String(flag.dropFirst(2))] = value
        }
        switch command {
        case "parse":
            var story: NarrativeStory?
            var storyProblems: [ScreenplayProblem] = []
            if let path = flags["story"] {
                story = readFile(path).flatMap { try? JSONDecoder().decode(NarrativeStory.self, from: $0) }
                if story == nil { storyProblems.append(ScreenplayProblem(line: 1, column: 1, message: "story.json could not be read.")) }
            }
            return encode(parse(input(), story: story, extra: storyProblems))
        case "format":
            return encode(format(input()))
        case "play":
            guard let facts = integers(flags["facts"]), let picks = integers(flags["picks"]) else { return nil }
            var line: Int?
            if let text = flags["line"] {
                guard let value = Int(text) else { return nil }
                line = value
            }
            return encode(NarrativePreview.play(input(), facts: facts, picks: picks, line: line))
        case "syntax":
            return encode(SyntaxOutput(constructs: ScreenplaySyntax.constructs, facts: ScreenplaySyntax.facts))
        default:
            return nil
        }
    }

    private static func integers(_ json: String?) -> [String: Int]? {
        guard let json else { return [:] }
        return try? JSONDecoder().decode([String: Int].self, from: Data(json.utf8))
    }

    private static func encode<Value: Encodable>(_ value: Value) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(value) else { return "{\"ok\":false}" }
        return String(decoding: data, as: UTF8.self)
    }

    // MARK: parse and format

    private struct ParseOutput: Encodable {
        let ok: Bool
        let scene: NarrativeScene?
        let problems: [ScreenplayProblem]
        let nodeLines: [Int]

        enum CodingKeys: String, CodingKey { case ok, scene, problems, nodeLines }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(ok, forKey: .ok)
            try container.encode(scene, forKey: .scene)
            try container.encode(problems, forKey: .problems)
            try container.encode(nodeLines, forKey: .nodeLines)
        }
    }

    private struct FormatOutput: Encodable {
        let ok: Bool
        let text: String
        let problems: [ScreenplayProblem]
    }

    private struct SyntaxOutput: Encodable {
        let constructs: [ScreenplayConstruct]
        let facts: [ScreenplayFact]
    }

    private static func parse(_ text: String, story: NarrativeStory?, extra: [ScreenplayProblem]) -> ParseOutput {
        let parsed = ScreenplayParser.parse(text)
        var problems = extra + parsed.problems
        if let scene = parsed.scene {
            problems += validate(scene, parsed: parsed, story: story)
            problems += untagged(scene, parsed: parsed)
        }
        problems.sort { ($0.line, $0.column) < ($1.line, $1.column) }
        return ParseOutput(ok: !problems.contains { $0.severity == .error }, scene: parsed.scene, problems: problems, nodeLines: parsed.nodeLines)
    }

    /// An untagged node's id is its line number, so it moves when a line is added above it.
    private static func untagged(_ scene: NarrativeScene, parsed: ScreenplayParseResult) -> [ScreenplayProblem] {
        zip(scene.nodes, parsed.spans).compactMap { node, span in
            guard !span.hidden, node.id.rawValue.hasPrefix("auto-") else { return nil }
            return ScreenplayProblem(line: span.line, column: 1, severity: .warning, message: "This line has no id. Saving in the story editor adds one.")
        }
    }

    /// The validator's issues, placed on the node's line. Jumps to another scene of the story are not issues here,
    /// and neither are flags when no story was given to declare them.
    static func validate(_ scene: NarrativeScene, parsed: ScreenplayParseResult, story: NarrativeStory?) -> [ScreenplayProblem] {
        var issues: [NarrativeIssue] = []
        NarrativeScriptValidator.validateScenes(
            [scene], charactersByID: nil, flagIDs: Set((story?.flags ?? []).map(\.id)),
            knownFactIDs: NarrativeFacts.standardFactIDs, assetManifest: nil, issues: &issues
        )
        return issues.compactMap { issue in
            var line = parsed.headerLine
            if let open = issue.path.range(of: ".nodes["), let close = issue.path[open.upperBound...].firstIndex(of: "]"),
               let index = Int(issue.path[open.upperBound..<close]), parsed.spans.indices.contains(index) {
                line = parsed.spans[index].line
                if issue.code == .unreachableNode, parsed.spans[index].hidden { return nil }
                if case let .jump(_, target?) = scene.nodes[index], target.scene != scene.id,
                   issue.code == .missingScene || issue.code == .missingNode,
                   story?.order.contains(target.scene) ?? true { return nil }
            }
            if issue.code == .undeclaredFlag, story == nil { return nil }
            return ScreenplayProblem(line: line, column: 1, severity: issue.severity, message: issue.message)
        }
    }

    private static func format(_ text: String) -> FormatOutput {
        let parsed = ScreenplayParser.parse(text)
        // Text that does not parse is returned as it was, so formatting never loses work.
        guard !parsed.hasErrors, let scene = parsed.scene else {
            return FormatOutput(ok: false, text: text, problems: parsed.problems)
        }
        let printed = ScreenplayPrinter.print(scene)
        var problems = parsed.problems + printed.problems
        if parsed.hasComments { problems.append(ScreenplayProblem(line: 1, column: 1, severity: .warning, message: "Formatting drops // comments.")) }
        return FormatOutput(ok: true, text: printed.text, problems: problems)
    }
}
