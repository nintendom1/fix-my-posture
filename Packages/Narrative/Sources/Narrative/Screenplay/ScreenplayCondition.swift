import Foundation

/// The condition language: `rough`, `not fact`, `fact > 2`, `flag name`, `no flag name`, `and`, `or`, `not (…)`.
struct ScreenplayConditionParser {
    struct Failure: Error, Equatable {
        let offset: Int
        let message: String
    }

    static let roughAlias = "rough"
    static let comparisons: [(symbol: String, comparison: NarrativeComparisonOperator)] = [
        ("=", .equal), ("!=", .notEqual), ("<", .lessThan), ("<=", .lessThanOrEqual), (">", .greaterThan), (">=", .greaterThanOrEqual)
    ]
    private static let reserved: Set<String> = ["and", "or", "not", "no", "flag"]
    private static let maximumDepth = 32

    private var tokens: [(text: String, offset: Int)] = []
    private var index = 0
    private let length: Int

    init(_ source: String) {
        let characters = Array(source)
        length = characters.count
        var position = 0
        while position < characters.count {
            let character = characters[position]
            if character.isWhitespace { position += 1; continue }
            let start = position
            if character == "(" || character == ")" {
                position += 1
            } else if "=!<>".contains(character) {
                while position < characters.count, "=!<>".contains(characters[position]) { position += 1 }
            } else {
                while position < characters.count, !characters[position].isWhitespace, !"()=!<>".contains(characters[position]) { position += 1 }
            }
            tokens.append((String(characters[start..<position]), start))
        }
    }

    mutating func parse() -> Result<NarrativeCondition, Failure> {
        do {
            let condition = try expression(depth: 0)
            if index < tokens.count { throw fail("Expected `and` or `or`.") }
            return .success(condition)
        } catch let failure as Failure {
            return .failure(failure)
        } catch {
            return .failure(Failure(offset: 0, message: "This condition cannot be read."))
        }
    }

    private var peek: String? { index < tokens.count ? tokens[index].text : nil }

    private func fail(_ message: String) -> Failure {
        Failure(offset: index < tokens.count ? tokens[index].offset : length, message: message)
    }

    private mutating func expression(depth: Int) throws -> NarrativeCondition {
        var items = [try term(depth: depth)]
        var joiner: String?
        while let word = peek, word == "and" || word == "or" {
            if let joiner, joiner != word { throw fail("Mixing `and` with `or` needs parentheses.") }
            joiner = word
            index += 1
            items.append(try term(depth: depth))
        }
        guard let joiner else { return items[0] }
        return joiner == "and" ? .all(items) : .any(items)
    }

    private mutating func term(depth: Int) throws -> NarrativeCondition {
        guard depth < Self.maximumDepth else { throw fail("This condition is nested too deeply.") }
        guard let word = peek else { throw fail("Expected a condition.") }
        if word == "(" {
            index += 1
            let inner = try expression(depth: depth + 1)
            guard peek == ")" else { throw fail("Expected `)`.") }
            index += 1
            return inner
        }
        if word == "not" {
            index += 1
            if peek == "(" { return .not(try term(depth: depth + 1)) }
            if peek == "flag" || peek == "no" || peek == "not" { return .not(try term(depth: depth + 1)) }
            return .fact(NarrativeFactComparison(fact: try fact(), comparison: .equal, value: 0))
        }
        if word == "no" {
            index += 1
            guard peek == "flag" else { throw fail("Expected `flag` after `no`.") }
            index += 1
            return .flagIsUnset(FlagID(rawValue: try name("a flag name")))
        }
        if word == "flag" {
            index += 1
            return .flagIsSet(FlagID(rawValue: try name("a flag name")))
        }
        let id = try fact()
        if let symbol = peek, let match = Self.comparisons.first(where: { $0.symbol == symbol }) {
            index += 1
            guard let text = peek, let value = Int(text) else { throw fail("Expected a whole number.") }
            index += 1
            return .fact(NarrativeFactComparison(fact: id, comparison: match.comparison, value: value))
        }
        return .fact(NarrativeFactComparison(fact: id, comparison: .equal, value: 1))
    }

    private mutating func fact() throws -> FactID {
        let word = try name("a fact name")
        return word == Self.roughAlias ? NarrativeFacts.workoutRoughID : FactID(rawValue: word)
    }

    private mutating func name(_ what: String) throws -> String {
        guard let word = peek, FactID.isValid(word), !Self.reserved.contains(word) else { throw fail("Expected \(what).") }
        index += 1
        return word
    }

    // MARK: Printing

    static func describe(_ condition: NarrativeCondition, nested: Bool = false) -> String {
        switch condition {
        case let .flagIsSet(flag): return "flag \(flag.rawValue)"
        case let .flagIsUnset(flag): return "no flag \(flag.rawValue)"
        case let .flagEquals(flag, value): return (value ? "flag " : "no flag ") + flag.rawValue
        case let .fact(comparison):
            let isRough = comparison.fact == NarrativeFacts.workoutRoughID
            let name = isRough ? roughAlias : comparison.fact.rawValue
            if comparison.comparison == .equal, comparison.value == 1 { return name }
            if comparison.comparison == .equal, comparison.value == 0 { return "not \(name)" }
            let symbol = comparisons.first { $0.comparison == comparison.comparison }?.symbol ?? "="
            return "\(name) \(symbol) \(comparison.value)"
        case let .all(items), let .any(items):
            if items.count == 1 { return describe(items[0], nested: nested) }
            let joiner: String
            if case .all = condition { joiner = " and " } else { joiner = " or " }
            let text = items.map { describe($0, nested: true) }.joined(separator: joiner)
            return nested ? "(\(text))" : text
        case let .not(inner):
            switch inner {
            case .all(let items), .any(let items):
                if items.count > 1 { return "not \(describe(inner, nested: true))" }
                return "not (\(describe(inner)))"
            default:
                return "not (\(describe(inner)))"
            }
        }
    }
}
