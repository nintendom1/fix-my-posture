# Story editor: script format and tool protocol

The contract between `Packages/Narrative` (the only parser and runtime), the editor under `tools/story-editor/`, and
the app. Change it here first.

## Screenplay format (`Resources/Story/scenes/<id>.scene`, UTF-8)

One statement per line. Blank lines and `// comments` are ignored. Indentation is two spaces and only matters inside
`if` and `random` blocks.

### Header (first statements)
| Statement | Meaning |
|---|---|
| `scene daily (repeatable) "Daily visit"` | id, kind (`intro`, `progression`, `amnesia`, `repeatable`, `postWorkout`, `ending`), title |
| `order 2` | optional, default 0 |
| `note: Owner draft, 2026-12-15` | optional; marks the scene `placeholder` with this note |
| `when <condition>` | optional scene condition |

The scene's entry is its first node.

### Lines
| Statement | Node |
|---|---|
| `The gym is quiet.` | narration line |
| `(shocked) She turns her head.` | narration that changes her face |
| `Her: "Oof"` / `Her (sad): "Sorry."` | companion line; the text is everything after `: `, quotes included |
| `Me: Wait huh?` | player line (speaker `me`) |
| `random Her (smile):` + indented texts, one per line | `random` node |
| `\Her: not a speaker` | a leading `\` makes the rest narration text |

`{story_workouts}`, `{workout_milestone}`, `{streak_milestone}` fill in when played.

### Directions
| Statement | Node |
|---|---|
| `[workout]`, `[end]` | workout, end |
| `[music meeting]`, `[music keep]`, `[sound cue]` | music (keep = no mood), sound |
| `[wait 1.5s]` | wait |
| `[set flag]`, `[unset flag]`, `[checkpoint name]` | setFlag true/false, checkpoint |
| `[gym … ; her … ; …]` | stage, below |

**Stage.** Up to three groups separated by `;`, at least one:
- `gym` + any of `shown`, `hidden`, `focus N` (0–1), `blur N` (0–20), `zoom N`
- `her` + any of `shown`, `hidden`, an expression name, `x N` (−1…1), `y N` (0…1), `size N` (0.5–3), `blur N`,
  `chibi`, `full`, `outfit NAME`
- an effect group: `dissolve`, `flare`, `jolt`, `zoom-to-face`, and/or a duration `0.6s`

A node holds the **whole** state. Anything a stage does not mention carries over from the stage before it (start:
gym shown focus 0 blur 0 zoom 1; her shown normal x 0 y 0 size 1 blur 0 full). Effect and duration never carry over
(`none`, `0s`). Each branch of an `if` starts from the state before the `if`, and the state after the whole `if` is that
same state: write the full state you want there.

### Branches and jumps
```
if rough:
  Her (sad): "Take it easy."
elif streak_milestone > 0 and first_workout_today:
  Her (smile): "Wow…"
else:
  Her (delighted): "Nice work!"
```
`if`/`elif`/`else` compile to `branch` nodes and hidden `jump`s to the line after the block. `elif` is a `branch` in
the previous branch's else side. Conditions: a fact id alone (`== 1`), `not fact` (`== 0`), `fact > 2`
(`=`, `!=`, `<`, `<=`, `>`, `>=`), `flag name`, `no flag name`, joined by `and` or `or` (mixing needs parentheses),
and `not (…)`. `rough` is short for `workout_rough`.

`== name` labels the next node; `-> name` jumps to it; `-> scene-id name` jumps to another scene.

### Node ids
Every node ends with a tag `#id` (after two or more spaces), e.g. `Me: Wait huh?  #wf-048`. `if`/`elif` lines carry
the branch id; `random` carries it on the `random` line (a `random` text that ends in an id is an error). Ids use `a-z 0-9 . _ -` and contain a hyphen, so text such as
`#1` is never read as one. A node with no tag gets a generated id `auto-<line number>`; the editor gives every node a
real tag before saving, taking the lines from `parse`'s `nodeLines`, and `parse` warns about an untagged node. Hidden jumps are named `<branch id>.end` / `.else`.

## `narrative-tool` (`swift run --package-path Packages/Narrative narrative-tool <command>`)

Reads a scene's text on stdin; writes one JSON object to stdout; exit 0 even when the scene has errors.

| Command | Flags | Output |
|---|---|---|
| `parse` | `--story <story.json>` | `{"ok", "scene": NarrativeScene JSON or null, "problems": [Problem], "nodeLines": [1-based lines that carry a `#id`]}` |
| `format` | | `{"ok", "text", "problems"}` |
| `play` | `--facts '{"workout_rough":1}'`, `--picks '{"dy-003":2}'`, `--line N` | `{"ok", "boxes": [Box], "forced": {fact: value}, "target": index or null, "problems"}` |
| `syntax` | (no stdin) | `{"constructs": [Construct], "facts": [{"id","explanation","sample"}]}` |

- **Problem**: `{"line": 1-based, "column": 1-based, "severity": "error"|"warning", "message"}`. `parse` also reports the
  validator's issues at the node's line.
- **Box** (one per step that waits for the player, in play order: line, random, workout, wait, end):
  `{"line", "endLine", "nodeID", "kind": "line"|"random"|"workout"|"wait"|"end", "speaker": "companion"|"me"|null,
  "expression": string|null, "text": filled text|null, "choices": [texts], "choice": index|null, "seconds": number|null,
  "stage": {"backdrop": {...}, "sprite": {...}}, "transitions": [{"backdrop", "sprite", "effect", "duration", "line"}],
  "mood": string|null, "sounds": [cue]}`. `stage` is the state while the box shows; `transitions` are the stage nodes
  since the previous box, in order; `mood` is the current mood.
- **`--line N`**: walks so that the box at line N (or the next box after a direction line) is reached, forcing the
  enclosing branches; `forced` lists facts it had to override; `target` is that box's index.
- **Construct**: `{"id", "group": "Lines"|"Directions"|"Staging"|"Branches"|"Header", "name", "pattern",
  "explanation", "example"}`. Every example parses inside a minimal scene.

## `Resources/Story/presentation.json`

The presentation numbers the app and the preview share. The preview reads it (and hard-codes none of them); the app reads it through `StoryPresentation`. `screen` and `soundCues` are for the editor only. `music.crossfadeSeconds` and `stage.reducedFadeSeconds` are shared with other screens, so the app keeps them in code and a test fails when the two differ.

## Editor server (`make story`, 127.0.0.1 only)

Writes need the header `X-Story-Editor: 1`.

| Route | Does |
|---|---|
| `GET /api/scenes` | `[{"id","title","kind","played": bool}]`; `played` is true for the five scenes the app picks (`first-run`, `wipe-first`, `wipe-again`, `daily`, `day-7`) |
| `GET /api/scenes/:id` | `{"text", "version": content hash, "nodeLines"}`; `nodeLines` is `null` when the tool fails |
| `PUT /api/scenes/:id` | `{"text", "version"}` → writes the file (atomic); returns `{"problems", "version"}`; never refuses for scene errors. 409 `{"error", "version"}` when the file's hash is not `version` (`null`: deleted; sending `null` recreates it, 404 unless the id is in `story.json` `order`) |
| `POST /api/scenes` | `{"id","kind","title"}` → new file from a template and appends to `story.json` `order` |
| `POST /api/parse`, `POST /api/play` | body `{"text", "facts", "picks", "line"}` → the tool's output |
| `GET /api/music` | `{"version": content hash of music-map.json, "moods": {mood: file|null}, "usage": {mood: [scene ids]}, "tracks": [{"key","file","gainDb","loops","seconds","url"}], "unused": [{"file","url"}]}` |
| `PUT /api/music` | `{"version","mood","file"}` → gives the mood that track, adding a new mood. Only the `storyMoods` object is rewritten (atomic). `file` must be in `tracks`; `silence` and `keep` are refused. 409 when the hash is not `version`. Returns the `GET` output (`{"saved": true}` if the map was written but cannot be read back) |
| `GET /api/identity` | `{ "app": "story-editor", "root": "<this checkout>" }`, so a second start reopens only its own editor |
| `GET /api/syntax` | the tool's `syntax` output plus `"expressions"`, `"moods"`, `"cues"` from the app's assets |
| `GET /api/assets` | `{"presentation", "speakerNames", "moods": {mood: url|null}, "moodGains": {mood: dB}, "cues": {cue: url|null}, "sprites", "backdrops"}` |
| `GET /art/…`, `GET /music/…` | files under `Resources/Art` and `Resources/Music` |
