import Foundation

/// Stage directions as text: parsing one `[...]` onto the carried state, and printing the difference back.
enum ScreenplayStage {
    /// What a scene starts with before any stage direction.
    static let start = NarrativeStage(backdrop: NarrativeBackdrop(), sprite: NarrativeSprite(expression: "normal"))

    struct StageError: Equatable {
        let offset: Int
        let message: String
    }

    static let effects: [(word: String, effect: NarrativeStageEffect)] = [
        ("dissolve", .dissolve), ("flare", .flare), ("jolt", .jolt), ("zoom-to-face", .zoomToFace)
    ]

    static func number(_ word: String) -> Double? {
        guard let value = Double(word), value.isFinite else { return nil }
        return value
    }

    static func seconds(_ word: String) -> Double? {
        word.hasSuffix("s") ? number(String(word.dropLast())) : nil
    }

    static func format(_ value: Double) -> String {
        let text = "\(value)"
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }

    /// The text between the brackets applied to `self`. Nil when it is not a stage direction at all.
    static func apply(_ inner: String, to base: NarrativeStage) -> (NarrativeStage?, [StageError]) {
        var visible = base.backdrop.visible, focus = base.backdrop.focus, blur = base.backdrop.blur, zoom = base.backdrop.scale
        var art = base.sprite.art, shown = base.sprite.visible, expression = base.sprite.expression, outfit = base.sprite.outfit
        var x = base.sprite.x, y = base.sprite.y, size = base.sprite.scale, spriteBlur = base.sprite.blur
        var effect = NarrativeStageEffect.none
        var duration = 0.0
        var errors: [StageError] = []
        var offset = 0
        var recognised = 0

        for group in inner.split(separator: ";", omittingEmptySubsequences: false) {
            let start = offset
            offset += group.count + 1
            let words = group.split(separator: " ").map(String.init)
            guard let first = words.first else {
                errors.append(StageError(offset: start, message: "Empty direction."))
                continue
            }
            var index = 1
            func value(_ name: String) -> Double? {
                guard index < words.count, let value = number(words[index]) else {
                    errors.append(StageError(offset: start, message: "\(name) needs a number."))
                    return nil
                }
                index += 1
                return value
            }
            if first == "gym" {
                recognised += 1
                while index < words.count {
                    let word = words[index]
                    index += 1
                    switch word {
                    case "shown": visible = true
                    case "hidden": visible = false
                    case "focus": focus = value(word) ?? focus
                    case "blur": blur = value(word) ?? blur
                    case "zoom": zoom = value(word) ?? zoom
                    default: errors.append(StageError(offset: start, message: "The gym has no \"\(word)\"."))
                    }
                }
            } else if first == "her" {
                recognised += 1
                while index < words.count {
                    let word = words[index]
                    index += 1
                    switch word {
                    case "shown": shown = true
                    case "hidden": shown = false
                    case "x": x = value(word) ?? x
                    case "y": y = value(word) ?? y
                    case "size": size = value(word) ?? size
                    case "blur": spriteBlur = value(word) ?? spriteBlur
                    case "chibi": art = .chibi
                    case "full": art = .full
                    case "outfit":
                        if index < words.count {
                            outfit = words[index] == "none" ? nil : words[index]
                            index += 1
                        } else {
                            errors.append(StageError(offset: start, message: "outfit needs a name."))
                        }
                    default:
                        if ScreenplayStatement.isName(word) { expression = word }
                        else { errors.append(StageError(offset: start, message: "\"\(word)\" is not an expression name.")) }
                    }
                }
            } else {
                for word in words {
                    if let match = effects.first(where: { $0.word == word }) {
                        effect = match.effect
                        recognised += 1
                    } else if let value = seconds(word) {
                        duration = value
                        recognised += 1
                    } else {
                        errors.append(StageError(offset: start, message: "Unknown direction \"\(word)\"."))
                    }
                }
            }
        }
        guard recognised > 0 else { return (nil, errors) }
        let stage = NarrativeStage(
            backdrop: NarrativeBackdrop(visible: visible, focus: focus, blur: blur, scale: zoom),
            sprite: NarrativeSprite(art: art, visible: shown, expression: expression, outfit: outfit, x: x, y: y, scale: size, blur: spriteBlur),
            effect: effect, duration: duration
        )
        return (stage, errors)
    }

    /// The direction that turns `base` into `stage`, without brackets.
    static func describe(_ stage: NarrativeStage, from base: NarrativeStage) -> String {
        var gym: [String] = []
        let (old, new) = (base.backdrop, stage.backdrop)
        if new.visible != old.visible { gym.append(new.visible ? "shown" : "hidden") }
        if new.focus != old.focus { gym.append("focus \(format(new.focus))") }
        if new.blur != old.blur { gym.append("blur \(format(new.blur))") }
        if new.scale != old.scale { gym.append("zoom \(format(new.scale))") }

        var her: [String] = []
        let (was, now) = (base.sprite, stage.sprite)
        if now.visible != was.visible { her.append(now.visible ? "shown" : "hidden") }
        if now.expression != was.expression { her.append(now.expression) }
        if now.art != was.art { her.append(now.art.rawValue) }
        if now.outfit != was.outfit { her.append("outfit \(now.outfit ?? "none")") }
        if now.x != was.x { her.append("x \(format(now.x))") }
        if now.y != was.y { her.append("y \(format(now.y))") }
        if now.scale != was.scale { her.append("size \(format(now.scale))") }
        if now.blur != was.blur { her.append("blur \(format(now.blur))") }

        var timing: [String] = []
        if let match = effects.first(where: { $0.effect == stage.effect }) { timing.append(match.word) }
        if stage.duration != 0 { timing.append("\(format(stage.duration))s") }

        var groups: [String] = []
        if !gym.isEmpty { groups.append("gym " + gym.joined(separator: " ")) }
        if !her.isEmpty { groups.append("her " + her.joined(separator: " ")) }
        if !timing.isEmpty { groups.append(timing.joined(separator: " ")) }
        if groups.isEmpty { groups.append(now.visible ? "her shown" : "her hidden") }
        return groups.joined(separator: "; ")
    }
}

extension NarrativeStage {
    /// The state the next direction starts from: effect and duration never carry over.
    var carried: NarrativeStage { NarrativeStage(backdrop: backdrop, sprite: sprite) }

    func applying(_ direction: String) -> (NarrativeStage?, [ScreenplayStage.StageError]) {
        ScreenplayStage.apply(direction, to: self)
    }
}
