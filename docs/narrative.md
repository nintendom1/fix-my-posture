Linked into the app by the story player (`Features/Story`). Scenes are bundled in `Resources/Story` as `.scene` screenplay files.

# Narrative package

## Purpose

`Packages/Narrative/` is a Foundation-only package for authored story scenes and future companion callouts. It has no app routes, UI, persistence, bundled assets, or audio playback.

There are no dialogue choices. A node with `"type": "choice"` still decodes, but validation rejects it with `choicesNotSupported`.

## Screenplay files

The story ships as one screenplay file per scene, `Resources/Story/scenes/<id>.scene`, plus `story.json` for the story-wide tables. The statements are listed in [story.md](story.md#screenplay-syntax) and the full format, with `narrative-tool`, in [the editor protocol](../tools/story-editor/PROTOCOL.md).

The parser lives in `Packages/Narrative/Sources/Narrative/Screenplay/`: `ScreenplayParser` turns text into a `NarrativeScene` with line-numbered problems, `ScreenplayStage` reads the stage directions, `ScreenplayCondition` the conditions, `ScreenplayPrinter` writes a scene back out, `ScreenplaySyntax` lists the constructs for the docs and the editor, and `NarrativePreview` walks a scene for the editor's preview. `Sources/narrative-tool` is the command line the editor calls.

## Scene model

A screenplay parses into the scene model below. The runtime and validator work on the model, which also decodes from JSON (tests and script fixtures use that).

Scene metadata:

| Field | Type | Notes |
| --- | --- | --- |
| `id` | string ID | Required. |
| `kind` | string | Required. One of `intro`, `progression`, `amnesia`, `repeatable`, `postWorkout`, `ending`; anything else is `unknownSceneKind`. |
| `order` | int | Required. Must be unique among scenes of the same kind (`duplicateSceneOrder`). |
| `title` | string | Required. |
| `placeholder` | bool | Optional, default `false`. |
| `placeholderNote` | string | Optional. |
| `condition` | condition | Optional. Host-evaluated gate; see Conditions. |
| `entry` | node ID | Required. Must name a node in the scene (`missingNode`). |
| `nodes` | array | Required. |

A node without an explicit `next` continues to the following node in the `nodes` array.

### Node kinds

Every node has `type` and `id`. Node IDs are unique across the whole script.

| `type` | Fields | Notes |
| --- | --- | --- |
| `line` | optional `speaker`, optional `expression`, `text`, optional `audio` | Blocking, tap-to-dismiss presentation. No `speaker` is narration. No `expression` leaves her face as it was. `text` may hold `{fact}` placeholders. |
| `random` | optional `speaker`, optional `expression`, `texts` | One of `texts`, picked once per visit and saved in `NarrativeState.picks`. At least one text (`emptyRandomTexts`). Placeholders work in each text. |
| `workout` | optional `next` | Pauses the scene for the workout. At most one per scene (`multipleWorkoutNodes`), never inside a branch (`workoutInBranch`). |
| `branch` | `condition`, `thenTarget`, `elseTarget` | Targets are node IDs in this scene; both are required (`missingBranchTarget`). |
| `setFlag` | `flag`, `value` (bool) | The flag must be declared (`undeclaredFlag`). |
| `checkpoint` | `checkpointID` | Checkpoint IDs are unique. |
| `jump` | `target: {scene, node}` | Moves to a node in any scene. |
| `end` | none | Ends the scene. |
| `stage` | `backdrop`, `sprite`, optional `effect`, optional `duration`, optional `next` | See ranges below. |
| `music` | optional `mood`, optional `next` | Names a mood (`arrival`, `silence`, `meeting`, `unease`, `warmth`), never a file; the host maps moods to tracks. No `mood` keeps whatever is playing; `silence` fades the music out. `mood` replaces the old `track`, which is no longer read. |
| `sound` | `cue`, optional `next` | |
| `wait` | `seconds`, optional `next` | `seconds` is 0...5. |

Stage fields and ranges (out of range or non-finite is `valueOutOfRange`):

- `backdrop`: `visible` (default `true`; `false` shows a plain veil, for lines before the gym appears), `focus` 0...1 (default 0), `blur` 0...20 (default 0), `scale` greater than 0 (default 1).
- `sprite`: `art` `full` or `chibi` (default `full`), `visible` (default `true`), `expression` (required, opaque string the app owns), optional `outfit`, `x` -1...1 (default 0), `y` 0...1 (default 0), `scale` 0.5...3 (default 1), `blur` 0...20 (default 0). `y` only lowers her (0 in place, 1 out of view); the art ends at the waist, so she is never raised, and a negative or larger-than-1 `y` is `valueOutOfRange`.
- `effect`: `none`, `flare`, `dissolve`, `zoomToFace`, or `jolt` (default `none`). `jolt` is a quick small shake for "Eek!"; the host shows nothing for it with Reduce Motion.
- `duration`: seconds, 0...5 (default 0).

An unknown `type` decodes as unsupported and is reported as `unknownNodeKind`; the runtime never executes it.

### Placeholders

`{name}` in a line's `text` (or a `random` text) is filled from the fact with that name. A name that is not a known fact is an `unknownPlaceholder` error, so the player never sees raw braces. `{story_workouts}` reads "once" for 1 and "N times" otherwise, never below 1 ("I came here {story_workouts}" becomes "I came here once"). A placeholder whose fact has no value is left as written.

### The workout step

A `workout` node pauses the scene. The runtime emits `.workout` and leaves the state on that node. The host runs the workout, builds `NarrativeFacts` that include `workout_rough` (0 or 1), calls `runtime.with(facts:)`, and calls `advance(from:)` to resume. A `branch` on the `workout_rough` fact picks the reaction; lines after the reaction can play for both results. A saved state at the workout node resumes with `resume(_:)`, which emits `.workout` again.

"Inside a branch" means the node is reached from only one side of some `branch` before the two sides join again. A workout before a branch, or after its sides rejoin, is fine. A `jump` into another scene that runs a workout (directly or through further jumps) counts the same: it is an error (`workoutInBranch`) when only one side of a branch reaches it.

### Random picks

`random` picks with `NarrativeRuntime(randomSeed:)`, a stable hash of the seed and the node id (no system randomness). The pick is stored in `NarrativeState.picks`, so a resumed visit, history and replay show the same line. A pick already in the state always wins over the seed.

### Conditions

Conditions appear on scenes and branches: `flagIsSet`, `flagIsUnset`, and `flagEquals` (with `flag`, plus `value` for equals), `fact` (`fact`, `comparison`, integer `value`), and the combinators `all` / `any` (`conditions`) and `not` (`condition`). Absent flags are false. A fact is compared only when the host marks its ID as known and supplies an integer value; otherwise the condition is false. Scripts read fitness facts but cannot write them. The standard known facts are `workouts_this_week`, `story_workouts` (workouts saved since the story began), `workout_rough` (0 or 1, set when the scene's workout ends), and the facts for the extra lines (`NarrativeFacts.extraFactIDs`): `workout_milestone`, `milestone_is_story_count`, `streak_milestone`, `best_streak`, `pr_weight`, `pr_reps`, `perfect_week` and `first_workout_today` (see `docs/story.md`).

### story.json

| Field | Notes |
| --- | --- |
| `order` | Scene IDs in story order. A listed ID with no scene is `missingScene`; a duplicate is `duplicateID`; a loaded scene not listed is a `sceneNotInOrder` warning. |
| `grades` | Letter and `minimumScore`, strictly descending (`gradesNotSorted`). They need not reach 0: a week with no finished set earns no letter, so `gradesMissingZero` is no longer reported. |
| `singlePoorSetGrade` | Optional letter for a week whose only finished set was a poor one (D). |
| `familiarityWeights` | Map of name to weight; each must be finite and not negative (`invalidWeight`). |
| `flags` | Optional list of `{id, scope}` declarations, scope `player` or `loop`. |
| `placeholder` | Optional bool, default `false`. |

## SceneLibrary

`SceneLibrary.load(sceneDataByName:storyData:knownFactIDs:)` reads every scene file (a name ending `.scene` is screenplay text, any other is JSON) and `story.json`, validates all of it, and returns a `SceneLibraryLoadResult`: the `library` plus `problems`, every error and warning found (not just the first). `hasErrors` is true when any problem has error severity.

- A file that cannot be read is a `decoding` problem at `scenes.<name>` (with `:line:column` for a screenplay) or `story`; the other files still load.
- Scenes are ordered by `story.order`; scenes missing from the order follow, sorted by ID. Scene problem paths index into `library.scenes`.
- Story flag declarations get the same checks as a script's flags: identifier syntax (`invalidIDSyntax`) and duplicates across both scopes (`duplicateID`), reported at `story.flags[i].id`.
- Speaker and expression checks are skipped because the library has no character list; the app owns art and expression names.
- `library.script(id:characters:)` bundles the scenes and story flags with host-supplied characters into a `NarrativeScript` for `NarrativeScriptValidator`.
- `releaseProblems` lists the scenes still marked `placeholder` (scene, title, note). It only reports; it never throws or blocks loading.

## Validation

`NarrativeScriptLoader` decodes a full script JSON and returns every problem as a typed issue with a code, path, message, and severity. Malformed JSON yields a `decoding` issue at `$`. A runtime accepts only a `NarrativeValidatedScript`, which exists only when there are no errors.

Error codes: `decoding`, `unsupportedVersion`, `invalidIDSyntax`, `duplicateID`, `unknownSpeaker`, `disallowedExpression`, `missingScene`, `missingNode`, `missingBranchTarget`, `undeclaredFlag`, `choicesNotSupported`, `unknownNodeKind`, `unknownSceneKind`, `duplicateSceneOrder`, `valueOutOfRange`, `gradesNotSorted`, `invalidWeight`, `unknownPlaceholder`, `emptyRandomTexts`, `multipleWorkoutNodes`, `workoutInBranch` (the `gradesMissingZero` code remains in the enum but nothing reports it), plus `blockingCallout` and `invalidDismissal` for callout presentations.

Warnings: `unknownFact`, `unreachableNode`, `sceneNotInOrder`, and, when a manifest is provided, `missingPortraitAsset`, `missingExpressionAsset`, and `missingAudioAsset`. Unknown facts evaluate false. Unreachable nodes and missing assets do not prevent runtime construction; asset fallbacks apply when needed.

Runtime-only codes are `invalidState`, `stepLimitExceeded`, `invalidCheckpoint`, and `unsupportedNode`.

## Runtime semantics

`NarrativeRuntime` is a pure value type. `start(scene:)` and `advance(from:)` take explicit input and return a `NarrativeRuntimeResult` containing the `NarrativeStep`, an optional new state, and an optional checkpoint. Automatic control flow (`branch`, `jump`, `setFlag`, `checkpoint`) is bounded by a configurable step limit.

Emitted steps:

- `line(presentation:fallbacks:)`
- `stage(NarrativeStage)`
- `music(mood:)`
- `sound(cue:)`
- `wait(seconds:)`
- `workout`, which pauses the scene until the host resumes it
- `end`
- `failed(NarrativeIssue)`, which preserves the input state

The host performs each step, then calls `advance(from:)` to move on. `setFlag`, `checkpoint`, `branch`, and `jump` resolve silently and never surface as steps.

Crossing a checkpoint node returns an in-memory `NarrativeCheckpoint` with its ID, scene, node, current flags, and `random` picks (older saved checkpoints decode with no picks). `restore(_:)` checks that the scene and node exist, that the node declares the same checkpoint ID, and that all flags are declared. The restored state points at the checkpoint node; call `advance(from:)` to resume after it.

## Asset fallbacks

When a line's expression asset is unavailable, the runtime returns the character's default semantic expression and its available asset. When an audio asset is unavailable in the supplied manifest, the runtime omits its audio reference. Both decisions are recorded in that step's `fallbacks`.

## Companion presentation contract

`CompanionPresentation` is the value contract for scene lines and future coaching callouts. It carries a character, semantic expression, optional text and audio reference, kind, blocking behavior, and dismissal policy. Callouts must be non-blocking. `CompanionCallout.make(character:expression:cueID:text:)` creates a non-blocking value without app-specific types or playback behavior.

## Memory scopes

`.player` flags are reserved for host-managed player/meta-history, and `.loop` flags represent loop-local companion memory that a host may clear on a weekly reset. The package itself persists neither scope. `NarrativeState.resettingLoopMemory(in:)` is an in-memory helper that preserves player flags and removes loop flags. A future story reset must not touch workout history, adaptive training data, or notifications.

## Story progress rules (`Packages/StoryProgress`)

Also Foundation-only. It decides which scene plays and keeps the weekly score; the screens only call it.

- **Scene order** (`StoryProgress.plan`): an unfinished scene resumes; intro not done is `first-run`; Day 7 unlocked and unseen is `day-7`; a pending wipe with Day 7 not unlocked is `wipe-first` (never seen) or `wipe-again`; otherwise `daily`, also for a second visit on one day. The plan is a list of `StoryPlanItem`s (`resume`, `scene`, `rating`); call it again after each item with the scene ids already played this visit.
- **A day scores** with at least one finished set, from story or direct training. The day key is the local date the workout started and is stored once. Grades: S 7 days, A 4–6, B 2–3, C 1, D when the only finished set all week was poor, none for 0 days (`StoryConfig`).
- **A week** is seven calendar days. It archives when it ends (a 0-day week without a grade), but the next week starts only at the first workout or story visit. A workout that started inside the old week credits it first. One archive per absence, backward-clock safe, credited once per workout.
- **Week one** starts when `first-run` reaches its workout or is skipped to it.
- **Day 7** unlocks when a week's score reaches 7 and is never removed. A wipe pending after it is cleared silently by the next visit.
- **Rating** shows once per week (`ratedCycleNumbers`): after `day-7` for a week that reached 7/7 (after the visit's closing if `day-7` was seen earlier), before the day's scene for a finished week of 1–6 days, `day-7` then rating then the ordinary scene for a 7/7 week not opened in time, never for 0 days. Highlights are stored with the archived week as plain values.
- **"Not today"** plays the closing with the rough reaction and gives no credit; so does a visit left open when its week ends. Replay sends no events.
- **Home**: `isCompanionPresent` (away on Day 1 of any week, between weeks and before the story, until Day 7 is unlocked; present from Day 2 by calendar), `isTodayDone` (a closing reached or skipped after a workout that started today; "Not today" never earns it), and `homeSnapshot`.
- Decoding tolerates missing keys, so no migration is needed.

## Tests and activation

Run the Mac package tests with `swift test --package-path Packages/Narrative`. `PackageBoundaryTests` also verifies Foundation-only source imports and that the app project links both story packages.

The app links both packages through `Features/Story` and the app composition root; the story player (see `docs/story-player.md`) owns asset and audio mapping.
