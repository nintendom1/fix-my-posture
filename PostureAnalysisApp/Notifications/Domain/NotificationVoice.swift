import Foundation
import StoryProgress

// How a message may sound in each story voice stage (docs/notifications.md, "Voice stages").

/// What a line needs her to remember.
enum NotificationMemoryTag: String, Codable, CaseIterable {
    /// Needs no memory.
    case none
    /// States facts she saw this week.
    case week
    /// Says where the fact came from, such as "Your log says".
    case reported
}

/// One row of copy: what it says in each voice stage. In JSON a plain string is the same line in every stage with tag
/// `none`. An object is keyed by stage; a missing stage says nothing there, and each value is a string (tag `none`)
/// or `{"week": …, "reported": …}`. Neutral values are always plain strings: the app remembers nothing.
struct NotificationLine: Equatable, ExpressibleByStringLiteral {
    struct Wording: Equatable {
        var plain: String?
        /// Used only when every fact behind the line is inside her memory.
        var week: String?
        var reported: String?

        var texts: [String] { [plain, week, reported].compactMap { $0 } }
    }

    var wordings: [StoryVoiceStage: Wording]

    init(_ text: String) {
        wordings = Dictionary(uniqueKeysWithValues: StoryVoiceStage.allCases.map { ($0, Wording(plain: text)) })
    }

    init(wordings: [StoryVoiceStage: Wording]) {
        self.wordings = wordings
    }

    init(stringLiteral value: String) {
        self.init(value)
    }

    /// The text for `stage` and the memory it used, or nil when this row says nothing there. `remembered` is true
    /// when every fact behind the line is inside her memory.
    func text(in stage: StoryVoiceStage, remembered: Bool) -> (text: String, tag: NotificationMemoryTag)? {
        guard let wording = wordings[stage] else { return nil }
        if remembered, let week = wording.week { return (week, .week) }
        if let plain = wording.plain { return (plain, .none) }
        return wording.reported.map { ($0, .reported) }
    }

    /// Every distinct wording, in stage order.
    var allTexts: [String] {
        var seen = Set<String>()
        return StoryVoiceStage.allCases.flatMap { wordings[$0]?.texts ?? [] }.filter { seen.insert($0).inserted }
    }

    /// Whether the wordings are usable as written: at least one, never both `plain` and `reported` for a stage, and
    /// nothing that needs memory in Neutral.
    var isWellFormed: Bool {
        !wordings.isEmpty
            && wordings.values.allSatisfy { !$0.texts.isEmpty && ($0.plain == nil || $0.reported == nil) }
            && (wordings[.neutral].map { $0.week == nil && $0.reported == nil } ?? true)
    }
}

extension NotificationLine: Decodable {
    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(from decoder: any Decoder) throws {
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self.init(text)
            return
        }
        let container = try decoder.container(keyedBy: Key.self)
        var wordings: [StoryVoiceStage: Wording] = [:]
        for key in container.allKeys {
            guard let stage = StoryVoiceStage(rawValue: key.stringValue) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "unknown voice stage")
            }
            if let text = try? container.decode(String.self, forKey: key) {
                wordings[stage] = Wording(plain: text)
                continue
            }
            let tags = try container.decode([String: String].self, forKey: key)
            guard Set(tags.keys).isSubset(of: Set(NotificationMemoryTag.allCases.map(\.rawValue))) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "unknown memory tag")
            }
            wordings[stage] = Wording(
                plain: tags[NotificationMemoryTag.none.rawValue],
                week: tags[NotificationMemoryTag.week.rawValue],
                reported: tags[NotificationMemoryTag.reported.rawValue]
            )
        }
        self.init(wordings: wordings)
    }
}

/// What each voice stage allows beyond its wording.
enum NotificationVoiceRules {
    /// She is timid: no smug, competitive, annoyed or disappointed messages in any stage, and pride only for a week
    /// she has seen.
    static func allowedTones(in stage: StoryVoiceStage) -> Set<PersonaTone> {
        var tones: Set<PersonaTone> = [.warm, .pleased, .relieved, .concerned]
        if stage == .thisWeek { tones.insert(.proud) }
        return tones
    }

    static func familiarity(_ familiarity: PersonaFamiliarity, cappedFor stage: StoryVoiceStage) -> PersonaFamiliarity {
        min(familiarity, stage == .thisWeek ? .familiar : .new)
    }

    /// Neutral is the app speaking, so it has no character art.
    static func hasArt(in stage: StoryVoiceStage) -> Bool { stage != .neutral }

    /// Openers, closers and intros are banter for someone she has seen this week.
    static func hasFragments(in stage: StoryVoiceStage) -> Bool { stage == .thisWeek }
}

/// Reads the voice for a delivery date.
typealias NotificationVoiceProvider = (Date) -> StoryVoiceSnapshot

extension StoryVoiceSnapshot {
    /// The voice when there is no story to ask.
    static let neutral = StoryVoiceSnapshot(stage: .neutral)

    /// Whether facts whose first workout started at `date` are inside her memory. An unknown date never is.
    func remembers(factStartedAt date: Date?, calendar: Calendar) -> Bool {
        remembers(factStartingOn: date.map { StoryProgress.dayKey(for: $0, calendar: calendar) })
    }
}
