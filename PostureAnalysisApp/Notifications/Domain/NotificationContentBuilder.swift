import Foundation
import StoryProgress

/// Fills `{token}` placeholders in a title or copy line.
enum NotificationTemplate {
    /// The filled text, or nil when it names an unknown token or one with no value.
    static func render(_ template: String, values: NotificationValues) -> String? {
        var result = ""
        var rest = template[...]
        while let open = rest.firstIndex(of: "{") {
            result += rest[..<open]
            guard let close = rest[open...].firstIndex(of: "}") else { return nil }
            let name = String(rest[rest.index(after: open)..<close])
            guard let token = NotificationToken(rawValue: name), let value = values[token] else { return nil }
            result += value
            rest = rest[rest.index(after: close)...]
        }
        result += rest
        return result
    }
}

/// The notification categories the app sets on character notifications.
enum NotificationCategory {
    static let nudge = "fixMyPosture.character.nudge"
    static let acknowledgment = "fixMyPosture.character.acknowledgment"
    static let persona = "fixMyPosture.character.persona"
    /// A persona message about Today's Session. It offers a foreground action that opens the Train hero.
    static let adaptive = "fixMyPosture.character.adaptive"

    /// Persona categories report engagement (taps and dismissals) and follow persona presentation rules.
    static func isPersona(_ categoryIdentifier: String) -> Bool {
        categoryIdentifier == persona || categoryIdentifier == adaptive
    }

    static func identifier(for kind: NotificationScenario.Kind) -> String {
        switch kind {
        case .nudge: nudge
        case .acknowledgment: acknowledgment
        case .persona: persona
        }
    }

    /// iOS hides banners for local notifications while the app is open unless the app opts in. Acknowledgments and
    /// persona observations opt in, so they pop up over the workout summary; nudges appear only after the user leaves.
    static func showsInForeground(_ categoryIdentifier: String) -> Bool {
        categoryIdentifier == acknowledgment || isPersona(categoryIdentifier)
    }
}

/// Custom notification actions.
enum NotificationAction {
    static let openTodaySession = "adaptive.openTodaySession"
    static let openTodaySessionTitle = "Open Today's Session"
}

/// A character notification ready to be handed to the system.
struct CharacterNotificationContent: Equatable {
    let scenarioID: String
    let kind: NotificationScenario.Kind
    let title: String
    let body: String
    /// Nil for a message with no character art (Neutral).
    let artAssetName: String?
    let artLabel: String

    init(
        scenarioID: String, kind: NotificationScenario.Kind, title: String, body: String,
        imageAssetName: String?, artLabel: String
    ) {
        self.scenarioID = scenarioID
        self.kind = kind
        self.title = title
        self.body = body
        self.artAssetName = imageAssetName
        self.artLabel = artLabel
    }

    /// For developer screens that only preview character lines; empty when there is no art.
    var imageAssetName: String { artAssetName ?? "" }

    var categoryIdentifier: String { NotificationCategory.identifier(for: kind) }

    static let noArtLabel = "no art"
}

enum NotificationContentBuilder {
    /// Shown when a title's token has no value, such as a missing suggestion.
    static let fallbackTitle = Branding.installedName

    /// A built notification and the memory its line needed.
    struct Voiced: Equatable {
        let content: CharacterNotificationContent
        let tag: NotificationMemoryTag
    }

    /// Picks the art and copy for a variant in `stage` and fills their tokens. The variant wraps around, so any
    /// integer works. Rows that say nothing in the stage, or cannot be filled, are skipped; the result is nil only
    /// when none can. A nil `stage` is the developer preview: This week's lines.
    static func make(
        scenario: NotificationScenario,
        variant: Int,
        values: NotificationValues,
        stage: StoryVoiceStage? = nil,
        remembered: Bool = true,
        isDailySchedule: Bool = true
    ) -> CharacterNotificationContent? {
        voiced(
            scenario: scenario, variant: variant, values: values, stage: stage, remembered: remembered,
            isDailySchedule: isDailySchedule
        )?.content
    }

    /// `make` that also says which memory tag the chosen line has.
    static func voiced(
        scenario: NotificationScenario,
        variant: Int,
        values: NotificationValues,
        stage: StoryVoiceStage? = nil,
        remembered: Bool = true,
        isDailySchedule: Bool = true
    ) -> Voiced? {
        let lineStage = stage ?? .thisWeek
        let art = NotificationVoiceRules.hasArt(in: lineStage)
            ? scenario.art[wrapped(variant, count: scenario.art.count)] : nil
        let copyStart = wrapped(variant, count: scenario.copy.count)
        for offset in 0..<scenario.copy.count {
            let row = scenario.copy[(copyStart + offset) % scenario.copy.count]
            guard let line = row.text(in: lineStage, remembered: remembered),
                  let body = NotificationTemplate.render(line.text, values: values) else { continue }
            // A reported body keeps a reported title.
            var title = scenario.title.text(in: lineStage, remembered: remembered && line.tag != .reported)?.text
            if !isDailySchedule, let chosen = title {
                title = scenario.partialScheduleTitles?[chosen] ?? chosen
            }
            let content = CharacterNotificationContent(
                scenarioID: scenario.id,
                kind: scenario.kind,
                title: title.flatMap { NotificationTemplate.render($0, values: values) } ?? fallbackTitle,
                body: body,
                imageAssetName: art?.assetName,
                artLabel: art?.label ?? CharacterNotificationContent.noArtLabel
            )
            return Voiced(content: content, tag: line.tag)
        }
        return nil
    }

    private static func wrapped(_ index: Int, count: Int) -> Int {
        ((index % count) + count) % count
    }
}
