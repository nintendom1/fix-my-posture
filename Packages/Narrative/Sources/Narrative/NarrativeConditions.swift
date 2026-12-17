import Foundation

public enum MemoryScope: String, Codable, Equatable, Sendable {
    /// Durable player/meta-history. It is separate from workout and adaptive-training records.
    case player
    /// Future loop-local companion memory; a later weekly reset may clear these flags.
    case loop
}

public enum NarrativeComparisonOperator: String, Codable, Equatable, Sendable {
    case equal
    case notEqual
    case lessThan
    case lessThanOrEqual
    case greaterThan
    case greaterThanOrEqual

    public func evaluate(_ lhs: Int, _ rhs: Int) -> Bool {
        switch self {
        case .equal: lhs == rhs
        case .notEqual: lhs != rhs
        case .lessThan: lhs < rhs
        case .lessThanOrEqual: lhs <= rhs
        case .greaterThan: lhs > rhs
        case .greaterThanOrEqual: lhs >= rhs
        }
    }
}

public struct NarrativeFactComparison: Codable, Equatable, Sendable {
    public let fact: FactID
    public let comparison: NarrativeComparisonOperator
    public let value: Int

    public init(fact: FactID, comparison: NarrativeComparisonOperator, value: Int) {
        self.fact = fact
        self.comparison = comparison
        self.value = value
    }
}

/// Conditions read host-supplied facts. Scripts can inspect fitness facts but cannot write them.
public indirect enum NarrativeCondition: Equatable, Sendable {
    case flagIsSet(FlagID)
    case flagIsUnset(FlagID)
    case flagEquals(FlagID, Bool)
    case fact(NarrativeFactComparison)
    case all([NarrativeCondition])
    case any([NarrativeCondition])
    case not(NarrativeCondition)
}

extension NarrativeCondition {
    /// Missing and unknown facts make a comparison false.
    func holds(facts: NarrativeFacts, flags: [FlagID: Bool]) -> Bool {
        switch self {
        case let .flagIsSet(flag): return flags[flag] == true
        case let .flagIsUnset(flag): return flags[flag] != true
        case let .flagEquals(flag, value): return (flags[flag] ?? false) == value
        case let .fact(comparison):
            guard facts.knownFactIDs.contains(comparison.fact), let value = facts.value(for: comparison.fact) else { return false }
            return comparison.comparison.evaluate(value, comparison.value)
        case let .all(conditions): return conditions.allSatisfy { $0.holds(facts: facts, flags: flags) }
        case let .any(conditions): return conditions.contains { $0.holds(facts: facts, flags: flags) }
        case let .not(nested): return !nested.holds(facts: facts, flags: flags)
        }
    }
}

extension NarrativeCondition: Codable {
    private enum CodingKeys: String, CodingKey { case type, flag, value, comparison, fact, conditions, condition }

    private enum Kind: String, Codable { case flagIsSet, flagIsUnset, flagEquals, fact, all, any, not }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .type) {
        case .flagIsSet:
            self = .flagIsSet(try container.decode(FlagID.self, forKey: .flag))
        case .flagIsUnset:
            self = .flagIsUnset(try container.decode(FlagID.self, forKey: .flag))
        case .flagEquals:
            self = .flagEquals(try container.decode(FlagID.self, forKey: .flag), try container.decode(Bool.self, forKey: .value))
        case .fact:
            self = .fact(NarrativeFactComparison(
                fact: try container.decode(FactID.self, forKey: .fact),
                comparison: try container.decode(NarrativeComparisonOperator.self, forKey: .comparison),
                value: try container.decode(Int.self, forKey: .value)
            ))
        case .all:
            self = .all(try container.decode([NarrativeCondition].self, forKey: .conditions))
        case .any:
            self = .any(try container.decode([NarrativeCondition].self, forKey: .conditions))
        case .not:
            self = .not(try container.decode(NarrativeCondition.self, forKey: .condition))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .flagIsSet(flag):
            try container.encode(Kind.flagIsSet, forKey: .type)
            try container.encode(flag, forKey: .flag)
        case let .flagIsUnset(flag):
            try container.encode(Kind.flagIsUnset, forKey: .type)
            try container.encode(flag, forKey: .flag)
        case let .flagEquals(flag, value):
            try container.encode(Kind.flagEquals, forKey: .type)
            try container.encode(flag, forKey: .flag)
            try container.encode(value, forKey: .value)
        case let .fact(fact):
            try container.encode(Kind.fact, forKey: .type)
            try container.encode(fact.fact, forKey: .fact)
            try container.encode(fact.comparison, forKey: .comparison)
            try container.encode(fact.value, forKey: .value)
        case let .all(conditions):
            try container.encode(Kind.all, forKey: .type)
            try container.encode(conditions, forKey: .conditions)
        case let .any(conditions):
            try container.encode(Kind.any, forKey: .type)
            try container.encode(conditions, forKey: .conditions)
        case let .not(condition):
            try container.encode(Kind.not, forKey: .type)
            try container.encode(condition, forKey: .condition)
        }
    }
}

/// Immutable host facts. Missing and unknown values both evaluate false; `knownFactIDs` lets the
/// validator distinguish an unknown name from a known fact whose value is currently unavailable.
public struct NarrativeFacts: Codable, Equatable, Sendable {
    public let values: [FactID: Int]
    public let knownFactIDs: Set<FactID>

    public init(values: [FactID: Int], knownFactIDs: Set<FactID>? = nil) {
        self.values = values
        self.knownFactIDs = knownFactIDs ?? Set(values.keys)
    }

    public static let empty = NarrativeFacts(values: [:])
    public static let workoutsThisWeekID = FactID(rawValue: "workouts_this_week")
    /// Workouts saved since the story began. Shown as "once" or "5 times" in text.
    public static let storyWorkoutsID = FactID(rawValue: "story_workouts")
    /// 0 or 1, set when the scene's workout ends. A `branch` reads it to pick the reaction.
    public static let workoutRoughID = FactID(rawValue: "workout_rough")

    // What a scene's extra lines read about the workout it just saw. The host works them out when that workout is
    // saved and keeps them with the visit; a workout reused from earlier in the day has none, so no extra line shows.

    /// The all-history workout count when this workout hits a milestone, else 0.
    public static let workoutMilestoneID = FactID(rawValue: "workout_milestone")
    /// 1 when `workout_milestone` is also the number of workouts since the story began.
    public static let milestoneIsStoryCountID = FactID(rawValue: "milestone_is_story_count")
    /// The streak length when this workout takes it to a milestone, else 0.
    public static let streakMilestoneID = FactID(rawValue: "streak_milestone")
    /// 1 when the streak has passed an earlier record worth mentioning.
    public static let bestStreakID = FactID(rawValue: "best_streak")
    /// 1 for a weight record.
    public static let prWeightID = FactID(rawValue: "pr_weight")
    /// 1 for a rep record.
    public static let prRepsID = FactID(rawValue: "pr_reps")
    /// 1 when every planned day from Monday to Sunday is done.
    public static let perfectWeekID = FactID(rawValue: "perfect_week")
    /// 1 when this workout is the first one saved today.
    public static let firstWorkoutTodayID = FactID(rawValue: "first_workout_today")

    public static let extraFactIDs: Set<FactID> = [
        workoutMilestoneID, milestoneIsStoryCountID, streakMilestoneID, bestStreakID, prWeightID, prRepsID,
        perfectWeekID, firstWorkoutTodayID
    ]
    public static let standardFactIDs: Set<FactID> =
        extraFactIDs.union([workoutsThisWeekID, storyWorkoutsID, workoutRoughID])

    public func value(for id: FactID) -> Int? { values[id] }

    /// The text a `{fact}` placeholder shows. `story_workouts` reads "once" for 1 and "N times" otherwise
    /// (never below 1). Any other fact is its integer. Nil for an unknown or valueless fact.
    public func displayText(for id: FactID) -> String? {
        guard knownFactIDs.contains(id), let value = values[id] else { return nil }
        if id == Self.storyWorkoutsID {
            let count = max(1, value)
            return count == 1 ? "once" : "\(count) times"
        }
        return String(value)
    }

    /// Replaces each `{fact}` with its display text. A placeholder with no value is left as written.
    public func fill(_ text: String) -> String {
        var result = ""
        var rest = text[...]
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: "}") else {
                result += rest[open...]
                return result
            }
            let name = String(rest[afterOpen..<close])
            if let shown = displayText(for: FactID(rawValue: name)) {
                result += shown
            } else {
                result += rest[open...close]
            }
            rest = rest[rest.index(after: close)...]
        }
        result += rest
        return result
    }

    /// The `{name}` placeholders in `text`, in order.
    public static func placeholders(in text: String) -> [String] {
        var names: [String] = []
        var rest = text[...]
        while let open = rest.firstIndex(of: "{") {
            let afterOpen = rest.index(after: open)
            guard let close = rest[afterOpen...].firstIndex(of: "}") else { break }
            names.append(String(rest[afterOpen..<close]))
            rest = rest[rest.index(after: close)...]
        }
        return names
    }
}
