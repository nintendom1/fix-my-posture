import Foundation

/// Tunable story numbers. Loaded from story.json later; the placeholder values ship until then.
public struct StoryConfig: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1

    public struct Grade: Codable, Equatable, Sendable {
        public var letter: String
        public var minimumScore: Int

        public init(letter: String, minimumScore: Int) {
            self.letter = letter
            self.minimumScore = minimumScore
        }
    }

    public struct FamiliarityWeights: Codable, Equatable, Sendable {
        /// Multiplies the total credited days across every cycle.
        public var creditedDay: Int
        /// Multiplies the score of the most recently archived cycle.
        public var lastScore: Int

        public init(creditedDay: Int = 1, lastScore: Int = 1) {
            self.creditedDay = creditedDay
            self.lastScore = lastScore
        }
    }

    public var schemaVersion: Int
    public var cycleLength: Int
    public var grades: [Grade]
    public var familiarityWeights: FamiliarityWeights
    /// True while the numbers are placeholders rather than tuned story values.
    public var placeholder: Bool

    public init(
        schemaVersion: Int = StoryConfig.currentSchemaVersion,
        cycleLength: Int = 7,
        grades: [Grade],
        familiarityWeights: FamiliarityWeights = FamiliarityWeights(),
        placeholder: Bool
    ) {
        self.schemaVersion = schemaVersion
        self.cycleLength = cycleLength
        self.grades = grades
        self.familiarityWeights = familiarityWeights
        self.placeholder = placeholder
    }

    public static let placeholderDefault = StoryConfig(
        grades: [
            Grade(letter: "S", minimumScore: 7),
            Grade(letter: "A", minimumScore: 5),
            Grade(letter: "B", minimumScore: 3),
            Grade(letter: "C", minimumScore: 0)
        ],
        placeholder: true
    )

    /// The letter with the highest minimum score that `score` still meets. Falls back to the lowest grade
    /// (or an empty string with no grades) when no minimum is met.
    public func grade(forScore score: Int) -> String {
        let met = grades.filter { score >= $0.minimumScore }
        if let best = met.max(by: { $0.minimumScore < $1.minimumScore }) {
            return best.letter
        }
        return grades.min(by: { $0.minimumScore < $1.minimumScore })?.letter ?? ""
    }
}
