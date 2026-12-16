import Foundation

public struct ScreenplayConstruct: Codable, Equatable, Sendable {
    public let id: String
    /// `Header`, `Lines`, `Directions`, `Staging` or `Branches`.
    public let group: String
    public let name: String
    public let pattern: String
    public let explanation: String
    public let example: String
}

public struct ScreenplayFact: Codable, Equatable, Sendable {
    public let id: String
    public let explanation: String
    public let sample: String
}

/// The one table of what can be written: the `syntax` command's output and the section of `docs/story.md`.
public enum ScreenplaySyntax {
    private static func construct(_ id: String, _ group: String, _ name: String, _ pattern: String, _ explanation: String, _ example: String) -> ScreenplayConstruct {
        ScreenplayConstruct(id: id, group: group, name: name, pattern: pattern, explanation: explanation, example: example)
    }

    public static let constructs: [ScreenplayConstruct] = [
        construct("scene", "Header", "Scene", "scene id (kind) \"Title\"", "First statement. Kind is intro, progression, amnesia, repeatable, postWorkout or ending.", "scene daily (repeatable) \"Daily visit\""),
        construct("order", "Header", "Order", "order N", "Optional place among scenes of the same kind. 0 when left out.", "order 2"),
        construct("note", "Header", "Draft note", "note: text", "Optional. Marks the scene as a placeholder.", "note: Owner draft, 2026-12-15"),
        construct("when", "Header", "Scene condition", "when condition", "Optional. When the scene may play.", "when workouts_this_week >= 3"),
        construct("comment", "Header", "Comment", "// text", "A whole line that is ignored. Formatting drops it.", "// Rework this greeting."),

        construct("narration", "Lines", "Narration", "text", "A line with no speaker.", "The gym is quiet."),
        construct("narration-face", "Lines", "Narration with a face", "(expression) text", "Narration that changes her face.", "(shocked) She turns her head."),
        construct("her", "Lines", "Her line", "Her: \"text\"", "She speaks. Everything after \": \" is the text, quotes included.", "Her: \"Oof\""),
        construct("her-face", "Lines", "Her line with a face", "Her (expression): \"text\"", "She speaks and changes her face.", "Her (sad): \"Sorry.\""),
        construct("me", "Lines", "Your line", "Me: text", "The player speaks.", "Me: Wait huh?"),
        construct("random", "Lines", "Random line", "random Her (expression):\n  text\n  text", "One of the indented texts, picked once per visit. The speaker and face are optional.", "random Her (smile):\n  \"Hello.\"\n  \"Welcome back.\""),
        construct("escape", "Lines", "Literal narration", "\\text", "A leading \\ makes the rest narration.", "\\Her: not a speaker"),
        construct("placeholders", "Lines", "Filled-in numbers", "{story_workouts} {workout_milestone} {streak_milestone}", "Replaced when the line shows. story_workouts reads \"once\" or \"5 times\".", "Me: I've been here {story_workouts}."),
        construct("tag", "Lines", "Node id", "text  #id", "Two spaces, then an id with a hyphen. Saved visits point at it.", "Me: Wait huh?  #wf-048"),

        construct("workout", "Directions", "Workout", "[workout]", "The scene pauses while you work out. One per scene, never inside a branch.", "[workout]"),
        construct("end", "Directions", "End", "[end]", "The scene ends here.", "[end]"),
        construct("music", "Directions", "Music", "[music mood]", "Crossfades to a mood. The mood silence fades the music out.", "[music meeting]"),
        construct("music-keep", "Directions", "Keep the music", "[music keep]", "Names no mood; whatever is playing carries on.", "[music keep]"),
        construct("sound", "Directions", "Sound", "[sound cue]", "Plays a sound once.", "[sound door]"),
        construct("wait", "Directions", "Wait", "[wait 1.5s]", "Pauses, up to 5 seconds.", "[wait 1.5s]"),
        construct("set", "Directions", "Set a flag", "[set flag]", "Remembers a flag declared in story.json.", "[set met_her]"),
        construct("unset", "Directions", "Clear a flag", "[unset flag]", "Clears a flag.", "[unset met_her]"),
        construct("checkpoint", "Directions", "Checkpoint", "[checkpoint name]", "A named point the scene can be restored to.", "[checkpoint after_workout]"),

        construct("gym", "Staging", "Backdrop", "[gym shown|hidden focus N blur N zoom N]", "focus 0 to 1, blur 0 to 20. Anything not named stays as it was.", "[gym shown focus 1 blur 0 zoom 1.12]"),
        construct("her-stage", "Staging", "Her on screen", "[her shown|hidden expression x N y N size N blur N chibi|full outfit NAME]", "x -1 to 1, y 0 to 1 (1 is out of view), size 0.5 to 3, blur 0 to 20. outfit none removes an outfit.", "[her shown smile x 0.3 y 0 size 1.6 blur 0 full outfit none]"),
        construct("effect", "Staging", "Transition", "[gym …; her …; effect time]", "dissolve, flare, jolt or zoom-to-face, and a time up to 5s. They never carry over.", "[gym zoom 1.25; her size 1.6; zoom-to-face 1s]"),

        construct("if", "Branches", "Condition", "if condition:\n  lines", "Indented lines play only when the condition holds. Stage changes inside stay inside.", "if rough:\n  Her (sad): \"Take it easy.\""),
        construct("elif", "Branches", "Otherwise if", "elif condition:\n  lines", "Tried when the conditions above did not hold.", "if rough:\n  Take it easy.\nelif streak_milestone > 0 and first_workout_today:\n  Wow."),
        construct("else", "Branches", "Otherwise", "else:\n  lines", "Plays when no condition above held.", "if rough:\n  Take it easy.\nelse:\n  Nice work!"),
        construct("fact", "Branches", "Fact test", "fact, not fact, fact > 2", "A fact alone means it is 1; not fact means 0. Also =, !=, <, <=, >=. rough is short for workout_rough.", "if not rough and workout_milestone >= 10:\n  Nice."),
        construct("flag", "Branches", "Flag test", "flag name, no flag name", "Reads a flag.", "if flag met_her or no flag met_her:\n  Hi."),
        construct("join", "Branches", "Combining", "a and b, a or b, not (…)", "Mixing and with or needs parentheses.", "if (pr_weight or pr_reps) and not (rough):\n  Strong."),
        construct("label", "Branches", "Label", "== name", "Names the next statement.", "== bye\nBye."),
        construct("jump", "Branches", "Jump", "-> name", "Goes to a label.", "-> bye\n== bye\nBye."),
        construct("jump-scene", "Branches", "Jump to a scene", "-> scene-id node-id", "Goes to a node id in another scene.", "-> daily dy-006")
    ]

    public static let facts: [ScreenplayFact] = [
        fact("workout_rough", "1 after a rough workout. rough is short for it.", "if rough:"),
        fact("story_workouts", "Workouts since the story began.", "if story_workouts > 5:"),
        fact("workouts_this_week", "Workouts this week.", "if workouts_this_week >= 3:"),
        fact("workout_milestone", "The workout count when it hits a milestone, else 0.", "if workout_milestone > 0:"),
        fact("milestone_is_story_count", "1 when that milestone is also the story's workout count.", "if milestone_is_story_count:"),
        fact("streak_milestone", "The streak length when it reaches a milestone, else 0.", "if streak_milestone > 0:"),
        fact("best_streak", "1 when the streak beats an earlier record.", "if best_streak:"),
        fact("pr_weight", "1 for a weight record.", "if pr_weight:"),
        fact("pr_reps", "1 for a rep record.", "if pr_reps:"),
        fact("perfect_week", "1 when every planned day since Monday is done.", "if perfect_week:"),
        fact("first_workout_today", "1 when this is today's first workout.", "if first_workout_today:")
    ]

    private static func fact(_ id: String, _ explanation: String, _ sample: String) -> ScreenplayFact {
        ScreenplayFact(id: id, explanation: explanation, sample: sample)
    }

    public static let markdownStart = "<!-- syntax:begin -->"
    public static let markdownEnd = "<!-- syntax:end -->"

    /// The `docs/story.md` section, markers included.
    public static func markdown() -> String {
        var lines = [markdownStart, "## Screenplay syntax", "", "Generated from `ScreenplaySyntax`; do not edit by hand."]
        for group in ["Header", "Lines", "Directions", "Staging", "Branches"] {
            lines += ["", "### \(group)", "", "| Write | What it does | Example |", "| --- | --- | --- |"]
            lines += constructs.filter { $0.group == group }.map { "| \(cell($0.pattern)) | \(escape($0.explanation)) | \(cell($0.example)) |" }
        }
        lines += ["", "### Facts", "", "| Fact | Meaning |", "| --- | --- |"]
        lines += facts.map { "| `\($0.id)` | \(escape($0.explanation)) |" }
        lines.append(markdownEnd)
        return lines.joined(separator: "\n")
    }

    private static func escape(_ text: String) -> String { text.replacingOccurrences(of: "|", with: "\\|") }

    private static func cell(_ text: String) -> String {
        text.split(separator: "\n").map { "`\(escape(String($0)))`" }.joined(separator: "<br>")
    }
}
