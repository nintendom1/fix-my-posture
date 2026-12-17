import Foundation
import StoryProgress

/// One authored row: a title, a body, or a fragment, with its wording per voice stage. `tones` and `minFamiliarity`
/// gate when it may be used; nil means any tone or any familiarity.
struct PersonaCopyVariant: Equatable {
    let line: NotificationLine
    let tones: [PersonaTone]?
    let minFamiliarity: PersonaFamiliarity?

    init(line: NotificationLine, tones: [PersonaTone]? = nil, minFamiliarity: PersonaFamiliarity? = nil) {
        self.line = line
        self.tones = tones
        self.minFamiliarity = minFamiliarity
    }

    /// The same text in every stage.
    init(text: String, tones: [PersonaTone]? = nil, minFamiliarity: PersonaFamiliarity? = nil) {
        self.init(line: NotificationLine(text), tones: tones, minFamiliarity: minFamiliarity)
    }

    /// Usable for this tone at this familiarity.
    func isEligible(tone: PersonaTone, familiarity: PersonaFamiliarity) -> Bool {
        (tones?.contains(tone) ?? true) && familiarity >= (minFamiliarity ?? .new)
    }
}

/// Short reusable pieces composed around a body so a small authored set reads naturally.
struct PersonaFragments: Equatable {
    /// Placed before the body, such as "Okay."
    let openers: [PersonaCopyVariant]
    /// Placed after the body, such as "Noted."
    let closers: [PersonaCopyVariant]
    /// Placed after the body instead of a closer on the first persona message after install or reset.
    let intro: [PersonaCopyVariant]

    init(openers: [PersonaCopyVariant] = [], closers: [PersonaCopyVariant] = [], intro: [PersonaCopyVariant] = []) {
        self.openers = openers
        self.closers = closers
        self.intro = intro
    }
}

/// One content key's copy and art, such as `achievement.pr.weight`.
struct PersonaContentEntry: Equatable {
    let key: String
    let family: ObservationFamily
    /// Used when no title or body is eligible for the selected tone.
    let defaultTone: PersonaTone
    /// Token names this entry's copy may use.
    let tokens: [String]
    /// Sample token values for the developer preview.
    let sample: [String: String]
    let title: [PersonaCopyVariant]
    let body: [PersonaCopyVariant]
    /// Per-tone art overrides; tones without one use the catalog's `toneArt`.
    let art: [PersonaTone: NotificationScenario.Art]
}

enum PersonaContentCatalogError: Error, Equatable {
    case missingDataAsset
    case invalid(String)
}

/// Decoded `persona-content.json` (bundled as the `PersonaContent` data asset). The JSON file in
/// Design/NotificationCharacter is the single hand-edited source of truth for persona wording and art.
struct PersonaContentCatalog: Equatable {
    static let dataAssetName = "PersonaContent"
    static let supportedVersion = 1

    /// Default art for each tone.
    let toneArt: [PersonaTone: NotificationScenario.Art]
    let fragments: PersonaFragments
    let entries: [String: PersonaContentEntry]

    init(toneArt: [PersonaTone: NotificationScenario.Art], fragments: PersonaFragments, entries: [String: PersonaContentEntry]) {
        self.toneArt = toneArt
        self.fragments = fragments
        self.entries = entries
    }

    private struct Document: Decodable {
        let version: Int
        let sampleValues: [String: String]
        let tokens: [String: String]
        let reservedTokens: [String]
        let tones: [String]
        let familiarities: [String]
        let toneArt: [String: RawArt]
        let fragments: RawFragments
        let content: [String: RawEntry]
    }

    private struct RawArt: Decodable {
        let expression: String
        let outfit: String
        let crop: String
    }

    private struct RawFragments: Decodable {
        let openers: [RawVariant]
        let closers: [RawVariant]
        let intro: [RawVariant]
    }

    private struct RawVariant: Decodable {
        let text: NotificationLine
        let tones: [String]?
        let minFamiliarity: String?
    }

    private struct RawEntry: Decodable {
        let family: String
        let defaultTone: String
        let tokens: [String]
        let title: [RawVariant]
        let body: [RawVariant]
        let art: [String: RawArt]
    }

    /// Decodes and checks the JSON: supported version, every tone has art, at least one title and body per entry,
    /// known tones and familiarities, entry keys unique and matching their `family` prefix. Throws `.invalid`.
    init(data: Data) throws {
        let document: Document
        do {
            document = try JSONDecoder().decode(Document.self, from: data)
        } catch {
            throw PersonaContentCatalogError.invalid(error.localizedDescription)
        }
        guard document.version == Self.supportedVersion else {
            throw PersonaContentCatalogError.invalid("unsupported version \(document.version)")
        }

        for tone in document.tones {
            _ = try Self.tone(tone, context: "tones")
        }
        for familiarity in document.familiarities {
            _ = try Self.familiarity(familiarity, context: "familiarities")
        }

        var decodedToneArt: [PersonaTone: NotificationScenario.Art] = [:]
        for (rawTone, rawArt) in document.toneArt {
            let tone = try Self.tone(rawTone, context: "toneArt")
            decodedToneArt[tone] = try Self.art(rawArt, context: "toneArt[\(rawTone)]")
        }
        for tone in PersonaTone.allCases where decodedToneArt[tone] == nil {
            throw PersonaContentCatalogError.invalid("missing tone art for \(tone.rawValue)")
        }

        let decodedFragments = PersonaFragments(
            openers: try document.fragments.openers.map { try Self.variant($0, context: "fragments.openers") },
            closers: try document.fragments.closers.map { try Self.variant($0, context: "fragments.closers") },
            intro: try document.fragments.intro.map { try Self.variant($0, context: "fragments.intro") }
        )

        var decodedEntries: [String: PersonaContentEntry] = [:]
        for key in document.content.keys.sorted() {
            guard let rawEntry = document.content[key] else { continue }
            guard let family = ObservationFamily(rawValue: rawEntry.family) else {
                throw PersonaContentCatalogError.invalid("unknown family '\(rawEntry.family)' for \(key)")
            }
            let keyFamily = key.split(separator: ".", omittingEmptySubsequences: false).first.map(String.init) ?? ""
            guard family.rawValue == keyFamily else {
                throw PersonaContentCatalogError.invalid("family mismatch for \(key): expected \(keyFamily), got \(family.rawValue)")
            }
            let defaultTone = try Self.tone(rawEntry.defaultTone, context: "content[\(key)].defaultTone")
            guard !rawEntry.title.isEmpty else {
                throw PersonaContentCatalogError.invalid("entry \(key) has no title")
            }
            guard !rawEntry.body.isEmpty else {
                throw PersonaContentCatalogError.invalid("entry \(key) has no body")
            }

            var decodedArt: [PersonaTone: NotificationScenario.Art] = [:]
            for (rawTone, rawArt) in rawEntry.art {
                let tone = try Self.tone(rawTone, context: "content[\(key)].art")
                decodedArt[tone] = try Self.art(rawArt, context: "content[\(key)].art[\(rawTone)]")
            }
            let tokenNames = Set(rawEntry.tokens)
            let sample = document.sampleValues.filter { tokenNames.contains($0.key) }
            decodedEntries[key] = PersonaContentEntry(
                key: key,
                family: family,
                defaultTone: defaultTone,
                tokens: rawEntry.tokens,
                sample: sample,
                title: try rawEntry.title.map { try Self.variant($0, context: "content[\(key)].title") },
                body: try rawEntry.body.map { try Self.variant($0, context: "content[\(key)].body") },
                art: decodedArt
            )
            if let entry = decodedEntries[key] { try Self.checkVoices(entry) }
        }

        toneArt = decodedToneArt
        fragments = decodedFragments
        entries = decodedEntries
    }

    private static func tone(_ rawValue: String, context: String) throws -> PersonaTone {
        guard let value = PersonaTone(rawValue: rawValue) else {
            throw PersonaContentCatalogError.invalid("unknown tone '\(rawValue)' in \(context)")
        }
        return value
    }

    private static func familiarity(_ rawValue: String, context: String) throws -> PersonaFamiliarity {
        guard let value = PersonaFamiliarity(rawValue: rawValue) else {
            throw PersonaContentCatalogError.invalid("unknown familiarity '\(rawValue)' in \(context)")
        }
        return value
    }

    private static func art(_ rawArt: RawArt, context: String) throws -> NotificationScenario.Art {
        guard let crop = NotificationScenario.Crop(rawValue: rawArt.crop) else {
            throw PersonaContentCatalogError.invalid("unknown crop '\(rawArt.crop)' in \(context)")
        }
        return NotificationScenario.Art(expression: rawArt.expression, outfit: rawArt.outfit, crop: crop)
    }

    private static func variant(_ rawVariant: RawVariant, context: String) throws -> PersonaCopyVariant {
        let tones = try rawVariant.tones?.map { try Self.tone($0, context: context) }
        let familiarity = try rawVariant.minFamiliarity.map { try Self.familiarity($0, context: context) }
        guard rawVariant.text.isWellFormed else {
            throw PersonaContentCatalogError.invalid("malformed line in \(context)")
        }
        return PersonaCopyVariant(line: rawVariant.text, tones: tones, minFamiliarity: familiarity)
    }

    /// Banter that says nothing until she has met the player.
    static let silentInNeutral: Set<String> = [
        "pattern.weekday", "pattern.weekday.established", "pattern.weekday.upcoming", "pattern.routineRepeat",
        "pattern.timeOfDay", "lapse.skippedExercise", "lapse.skippedExercise.escalated", "lapse.neglectedRoutine",
        "lapse.decliningWeeks", "lapse.comeback"
    ]

    /// Every stage needs a title and a body in one tone it allows, for a new user and facts older than her memory.
    private static func checkVoices(_ entry: PersonaContentEntry) throws {
        for stage in StoryVoiceStage.allCases {
            if stage == .neutral && silentInNeutral.contains(entry.key) { continue }
            let speaks = NotificationVoiceRules.allowedTones(in: stage).contains { tone in
                [entry.title, entry.body].allSatisfy { rows in
                    rows.contains {
                        $0.isEligible(tone: tone, familiarity: .new)
                            && $0.line.text(in: stage, remembered: false) != nil
                    }
                }
            }
            guard speaks else {
                throw PersonaContentCatalogError.invalid("entry \(entry.key) has nothing to say in \(stage.rawValue)")
            }
        }
    }

    /// True for a known entry with no body at all in `stage`. Such observations are dropped before ranking.
    func isSilent(_ contentKey: String, in stage: StoryVoiceStage) -> Bool {
        guard let entry = entries[contentKey] else { return false }
        return !entry.body.contains { $0.line.wordings[stage] != nil }
    }

    var contentKeys: [String] { entries.keys.sorted() }

    func entry(_ key: String) -> PersonaContentEntry? { entries[key] }

    /// The entry's art override for `tone`, else the tone's default art.
    func art(for contentKey: String, tone: PersonaTone) -> NotificationScenario.Art? {
        entries[contentKey]?.art[tone] ?? toneArt[tone]
    }
}
