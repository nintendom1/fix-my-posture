import Foundation
import StoryProgress

/// A composed persona message and the template choices that produced it (for the decision trace).
struct PersonaComposition: Equatable {
    let content: CharacterNotificationContent
    /// `contentKey#t<titleIndex>b<bodyIndex>` plus `o<index>` for an opener and `c<index>` or `i<index>` for a closer
    /// or intro fragment, such as `achievement.pr.weight#t0b1o2`. `tF` means the fallback title was used.
    let templateID: String
    /// The memory the chosen body needed.
    var tag: NotificationMemoryTag = .none
    /// The intro was asked for but not rendered, so the next message may still introduce.
    var introDropped = false
}

/// Builds persona copy from structured facts: content key, tone, familiarity, token values, and a variant number.
/// No business logic lives in strings and no copy lives in Swift.
enum PersonaCopyComposer {
    private struct RenderedLine {
        let index: Int
        let text: String
        let tag: NotificationMemoryTag
    }

    private struct ToneSelection {
        let tone: PersonaTone
        let titles: [RenderedLine]
        let bodies: [RenderedLine]
        let fallbackTitleIndex: Int?

        var titleCount: Int { titles.isEmpty ? 1 : titles.count }
    }

    private enum TrailingFragment {
        case closer(RenderedLine)
        case intro(RenderedLine)

        var line: RenderedLine {
            switch self {
            case .closer(let line), .intro(let line): line
            }
        }
    }

    /// Eligible titles and bodies are those whose tones include `tone` (or are untagged) and whose
    /// `minFamiliarity` is at or below `familiarity`. If none are eligible for `tone`, the entry's `defaultTone` is
    /// used. `variant` (any integer, wrapped) walks every title × body pair, then the four fragment patterns (none,
    /// opener, closer, both), then each eligible fragment, dropping fragments that would exceed the length limit.
    /// When `intro` is true an intro fragment replaces the closer. Art is `catalog.art(for:tone:)` with the tone
    /// actually used. Lines whose tokens cannot be filled are skipped; nil when nothing can be composed.
    /// The result's `content.kind` is `.persona` and `content.scenarioID` is the content key.
    ///
    /// `stage` limits wording, tones, familiarity, fragments and art (`NotificationVoiceRules`); `remembered` says
    /// the facts are inside her memory. A nil stage is the developer preview: This week's lines with no limits.
    static func compose(
        catalog: PersonaContentCatalog,
        contentKey: String,
        tone: PersonaTone,
        familiarity: PersonaFamiliarity,
        values: [String: String],
        variant: Int,
        intro: Bool,
        stage: StoryVoiceStage? = nil,
        remembered: Bool = true
    ) -> PersonaComposition? {
        let lineStage = stage ?? .thisWeek
        let familiarity = stage.map { NotificationVoiceRules.familiarity(familiarity, cappedFor: $0) } ?? familiarity
        let voice = Voice(restriction: stage, stage: lineStage, remembered: remembered)
        guard let entry = catalog.entry(contentKey),
              let selection = selectTone(
                entry: entry,
                requestedTone: tone,
                familiarity: familiarity,
                values: values,
                voice: voice
              ) else {
            return nil
        }

        let titleCount = selection.titleCount
        let combinationCount = product(titleCount, selection.bodies.count)
        guard combinationCount > 0 else { return nil }

        let fragments = NotificationVoiceRules.hasFragments(in: lineStage) ? catalog.fragments : PersonaFragments()
        let openers = renderedLines(fragments.openers, tone: selection.tone, familiarity: familiarity, values: values, voice: voice)
        let closers = renderedLines(fragments.closers, tone: selection.tone, familiarity: familiarity, values: values, voice: voice)
        let intros = renderedLines(fragments.intro, tone: selection.tone, familiarity: familiarity, values: values, voice: voice)
        let fragmentChoices = max(1, openers.count, closers.count, intros.count)

        // The variant walks every title × body pair first, then the four fragment patterns, then each fragment choice,
        // so a small authored set reaches every combination before repeating.
        let v = normalizedVariant(variant, period: product(product(combinationCount, 4), fragmentChoices))
        let combination = v % combinationCount
        var titleLine = selection.titles.isEmpty ? nil : selection.titles[combination % titleCount]
        let bodyLine = selection.bodies[combination / titleCount]
        // A reported body keeps a reported title.
        if bodyLine.tag == .reported, remembered {
            let reported = renderedLines(
                entry.title, tone: selection.tone, familiarity: familiarity, values: values,
                voice: Voice(restriction: stage, stage: lineStage, remembered: false)
            )
            titleLine = reported.first { $0.index == titleLine?.index } ?? reported.first
        }
        let title = titleLine?.text ?? NotificationContentBuilder.fallbackTitle
        let titleMarker = titleLine.map { "\($0.index)" } ?? "F"

        let pattern = (v / combinationCount) % 4
        let fragmentChoice = v / product(combinationCount, 4)
        var opener: RenderedLine? = (pattern == 1 || pattern == 3) ? selectedLine(openers, variant: fragmentChoice) : nil
        var trailing: TrailingFragment?
        let selectedIntro = intro ? selectedLine(intros, variant: fragmentChoice) : nil
        if let selectedIntro {
            trailing = .intro(selectedIntro)
        } else if pattern == 2 || pattern == 3 {
            trailing = selectedLine(closers, variant: fragmentChoice).map(TrailingFragment.closer)
        }

        if bodyLength(opener: opener, body: bodyLine.text, trailing: trailing) > maximumBodyLength {
            if case .intro? = trailing {
                opener = nil
                if bodyLength(opener: opener, body: bodyLine.text, trailing: trailing) > maximumBodyLength {
                    trailing = nil
                }
            } else {
                trailing = nil
                if bodyLength(opener: opener, body: bodyLine.text, trailing: trailing) > maximumBodyLength {
                    opener = nil
                }
            }
        }

        let body = joinedBody(opener: opener, body: bodyLine.text, trailing: trailing)
        let art = NotificationVoiceRules.hasArt(in: lineStage)
            ? catalog.art(for: contentKey, tone: selection.tone) : nil
        if art == nil && NotificationVoiceRules.hasArt(in: lineStage) { return nil }

        var templateID = "\(contentKey)#t\(titleMarker)b\(bodyLine.index)"
        if let opener { templateID += "o\(opener.index)" }
        switch trailing {
        case .closer(let line): templateID += "c\(line.index)"
        case .intro(let line): templateID += "i\(line.index)"
        case nil: break
        }

        var renderedIntro = false
        if case .intro? = trailing { renderedIntro = true }

        return PersonaComposition(
            content: CharacterNotificationContent(
                scenarioID: contentKey,
                kind: .persona,
                title: title,
                body: body,
                imageAssetName: art?.assetName,
                artLabel: art?.label ?? CharacterNotificationContent.noArtLabel
            ),
            templateID: templateID,
            tag: bodyLine.tag,
            introDropped: intro && !renderedIntro
        )
    }

    /// How many distinct title × body combinations are eligible, for the developer preview's variant stepper.
    static func variantCount(
        catalog: PersonaContentCatalog,
        contentKey: String,
        tone: PersonaTone,
        familiarity: PersonaFamiliarity,
        stage: StoryVoiceStage? = nil,
        remembered: Bool = true
    ) -> Int {
        let familiarity = stage.map { NotificationVoiceRules.familiarity(familiarity, cappedFor: $0) } ?? familiarity
        guard let entry = catalog.entry(contentKey),
              let selection = selectTone(
                entry: entry,
                requestedTone: tone,
                familiarity: familiarity,
                values: entry.sample,
                voice: Voice(restriction: stage, stage: stage ?? .thisWeek, remembered: remembered)
              ) else {
            return 0
        }
        return product(selection.titleCount, selection.bodies.count)
    }

    /// Longest composed body allowed, matching the scenario copy limit.
    static let maximumBodyLength = 110

    /// The stage whose wording is read, and, unless this is a developer preview, the limits it sets.
    private struct Voice {
        let restriction: StoryVoiceStage?
        let stage: StoryVoiceStage
        let remembered: Bool

        func allows(_ tone: PersonaTone) -> Bool {
            restriction.map { NotificationVoiceRules.allowedTones(in: $0).contains(tone) } ?? true
        }
    }

    private static func selectTone(
        entry: PersonaContentEntry,
        requestedTone: PersonaTone,
        familiarity: PersonaFamiliarity,
        values: [String: String],
        voice: Voice
    ) -> ToneSelection? {
        // Annoyed and disappointed need established familiarity (VOICE.md); below it, use the default tone. A stage
        // may rule out the default tone too, so it then tries the gentle ones.
        var candidates: [PersonaTone] = []
        if !requestedTone.isNegative || familiarity >= .established { candidates.append(requestedTone) }
        candidates.append(entry.defaultTone)
        if voice.restriction != nil { candidates += [.pleased, .warm, .relieved, .concerned, .proud] }
        for tone in candidates where voice.allows(tone) {
            if let found = selection(entry: entry, tone: tone, familiarity: familiarity, values: values, voice: voice) {
                return found
            }
        }
        return nil
    }

    private static func selection(
        entry: PersonaContentEntry,
        tone: PersonaTone,
        familiarity: PersonaFamiliarity,
        values: [String: String],
        voice: Voice
    ) -> ToneSelection? {
        let titles = renderedLines(entry.title, tone: tone, familiarity: familiarity, values: values, voice: voice)
        let bodies = renderedLines(entry.body, tone: tone, familiarity: familiarity, values: values, voice: voice)
        guard !bodies.isEmpty else { return nil }
        let fallbackTitleIndex = titles.isEmpty
            ? entry.title.firstIndex {
                $0.isEligible(tone: tone, familiarity: familiarity)
                    && $0.line.text(in: voice.stage, remembered: voice.remembered) != nil
            }
            : nil
        guard !titles.isEmpty || fallbackTitleIndex != nil else { return nil }
        return ToneSelection(tone: tone, titles: titles, bodies: bodies, fallbackTitleIndex: fallbackTitleIndex)
    }

    private static func renderedLines(
        _ variants: [PersonaCopyVariant],
        tone: PersonaTone,
        familiarity: PersonaFamiliarity,
        values: [String: String],
        voice: Voice
    ) -> [RenderedLine] {
        variants.enumerated().compactMap { index, variant in
            guard variant.isEligible(tone: tone, familiarity: familiarity),
                  let line = variant.line.text(in: voice.stage, remembered: voice.remembered),
                  let text = PersonaTemplate.render(line.text, values: values) else {
                return nil
            }
            return RenderedLine(index: index, text: text, tag: line.tag)
        }
    }

    private static func selectedLine(_ lines: [RenderedLine], variant: Int) -> RenderedLine? {
        guard !lines.isEmpty else { return nil }
        return lines[variant % lines.count]
    }

    private static func normalizedVariant(_ variant: Int, period: Int) -> Int {
        let remainder = variant % period
        return remainder < 0 ? remainder + period : remainder
    }

    private static func product(_ lhs: Int, _ rhs: Int) -> Int {
        let (value, overflow) = lhs.multipliedReportingOverflow(by: rhs)
        return overflow ? Int.max : value
    }

    private static func bodyLength(opener: RenderedLine?, body: String, trailing: TrailingFragment?) -> Int {
        joinedBody(opener: opener, body: body, trailing: trailing).count
    }

    private static func joinedBody(opener: RenderedLine?, body: String, trailing: TrailingFragment?) -> String {
        [opener?.text, body, trailing?.line.text]
            .compactMap { $0 }
            .joined(separator: " ")
    }
}
