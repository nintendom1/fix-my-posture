import Foundation

/// Tunable story numbers. Loaded from story.json later; the owner's grades ship until then.
public struct StoryConfig: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 2
    /// Finished weeks the story file keeps; older ones are dropped when a week ends.
    public static let keptWeeks = 12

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
    /// Letters by minimum days. They need not reach 0: a week with no finished set earns no letter.
    public var grades: [Grade]
    /// The letter for a week whose only finished set was a poor one.
    public var singlePoorSetGrade: String
    public var familiarityWeights: FamiliarityWeights
    /// True while the numbers are placeholders rather than tuned story values.
    public var placeholder: Bool

    public init(
        schemaVersion: Int = StoryConfig.currentSchemaVersion,
        cycleLength: Int = 7,
        grades: [Grade],
        singlePoorSetGrade: String = "D",
        familiarityWeights: FamiliarityWeights = FamiliarityWeights(),
        placeholder: Bool
    ) {
        self.schemaVersion = schemaVersion
        self.cycleLength = cycleLength
        self.grades = grades
        self.singlePoorSetGrade = singlePoorSetGrade
        self.familiarityWeights = familiarityWeights
        self.placeholder = placeholder
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, cycleLength, grades, singlePoorSetGrade, familiarityWeights, placeholder
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchemaVersion
        cycleLength = try c.decodeIfPresent(Int.self, forKey: .cycleLength) ?? 7
        grades = try c.decodeIfPresent([Grade].self, forKey: .grades) ?? Self.ownerGradeTable
        singlePoorSetGrade = try c.decodeIfPresent(String.self, forKey: .singlePoorSetGrade) ?? "D"
        familiarityWeights = try c.decodeIfPresent(FamiliarityWeights.self, forKey: .familiarityWeights) ?? FamiliarityWeights()
        placeholder = try c.decodeIfPresent(Bool.self, forKey: .placeholder) ?? true
    }

    /// The owner's grades (2026-12-15): S 7 days, A 4–6, B 2–3, C 1.
    public static let ownerGradeTable: [Grade] = [
        Grade(letter: "S", minimumScore: 7),
        Grade(letter: "A", minimumScore: 4),
        Grade(letter: "B", minimumScore: 2),
        Grade(letter: "C", minimumScore: 1)
    ]

    public static let placeholderDefault = StoryConfig(grades: ownerGradeTable, singlePoorSetGrade: "D", placeholder: true)

    /// The week's letter, or nil for a week with no finished set.
    ///
    /// D beats the day table: it is the week whose only finished set was a poor one. Otherwise the letter with
    /// the highest minimum that `score` still meets; none when no minimum is met (0 days).
    public func grade(forScore score: Int, finishedSets: Int = 0, poorFinishedSets: Int = 0) -> String? {
        guard score > 0 else { return nil }
        if finishedSets == 1, poorFinishedSets == 1 { return singlePoorSetGrade }
        return grades.filter { score >= $0.minimumScore }.max(by: { $0.minimumScore < $1.minimumScore })?.letter
    }
}
