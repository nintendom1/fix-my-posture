Dormant and internal: not linked into the app target; no user sees or hears any of this.

# Narrative package

## Purpose

`Packages/Narrative/` is a Foundation-only package for authored story scenes and future companion callouts. It has no app routes, UI, persistence, bundled assets, or audio playback. The package is not yet linked into the app target; a later package links it through the app composition root. Until then, loading or running a script does not change installed app behavior.

There are no dialogue choices. A node with `"type": "choice"` still decodes, but validation rejects it with `choicesNotSupported`.

## Scene format

One JSON file per scene, plus `story.json` for the story-wide tables.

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
| `line` | `speaker`, `expression`, `text`, optional `audio` | Blocking, tap-to-dismiss presentation. |
| `branch` | `condition`, `thenTarget`, `elseTarget` | Targets are node IDs in this scene; both are required (`missingBranchTarget`). |
| `setFlag` | `flag`, `value` (bool) | The flag must be declared (`undeclaredFlag`). |
| `checkpoint` | `checkpointID` | Checkpoint IDs are unique. |
| `jump` | `target: {scene, node}` | Moves to a node in any scene. |
| `end` | none | Ends the scene. |
| `stage` | `backdrop`, `sprite`, optional `effect`, optional `duration`, optional `next` | See ranges below. |
| `music` | optional `track`, optional `next` | No `track` keeps whatever is playing. |
| `sound` | `cue`, optional `next` | |
| `wait` | `seconds`, optional `next` | `seconds` is 0...5. |

Stage fields and ranges (out of range or non-finite is `valueOutOfRange`):

- `backdrop`: `focus` 0...1 (default 0), `blur` 0...20 (default 0), `scale` greater than 0 (default 1).
- `sprite`: `art` `full` or `chibi` (default `full`), `visible` (default `true`), `expression` (required, opaque string the app owns), optional `outfit`, `x` -1...1 (default 0), `scale` 0.5...3 (default 1), `blur` 0...20 (default 0).
- `effect`: `none`, `flare`, `dissolve`, or `zoomToFace` (default `none`).
- `duration`: seconds, 0...5 (default 0).

An unknown `type` decodes as unsupported and is reported as `unknownNodeKind`; the runtime never executes it.

### Conditions

Conditions appear on scenes and branches: `flagIsSet`, `flagIsUnset`, and `flagEquals` (with `flag`, plus `value` for equals), `fact` (`fact`, `comparison`, integer `value`), and the combinators `all` / `any` (`conditions`) and `not` (`condition`). Absent flags are false. A fact is compared only when the host marks its ID as known and supplies an integer value; otherwise the condition is false. Scripts read fitness facts but cannot write them. The standard known fact is `workouts_this_week`.

### story.json

| Field | Notes |
| --- | --- |
| `order` | Scene IDs in story order. A listed ID with no scene is `missingScene`; a duplicate is `duplicateID`; a loaded scene not listed is a `sceneNotInOrder` warning. |
| `grades` | Letter and `minimumScore`, strictly descending (`gradesNotSorted`), ending with a minimum of 0 (`gradesMissingZero`). |
| `familiarityWeights` | Map of name to weight; each must be finite and not negative (`invalidWeight`). |
| `flags` | Optional list of `{id, scope}` declarations, scope `player` or `loop`. |
| `placeholder` | Optional bool, default `false`. |

## SceneLibrary

`SceneLibrary.load(sceneDataByName:storyData:knownFactIDs:)` decodes every scene file and `story.json`, validates all of it, and returns a `SceneLibraryLoadResult`: the `library` plus `problems`, every error and warning found (not just the first). `hasErrors` is true when any problem has error severity.

- A file that cannot be decoded is a `decoding` problem at `scenes.<name>` (or `story`); the other files still load.
- Scenes are ordered by `story.order`; scenes missing from the order follow, sorted by ID. Scene problem paths index into `library.scenes`.
- Story flag declarations get the same checks as a script's flags: identifier syntax (`invalidIDSyntax`) and duplicates across both scopes (`duplicateID`), reported at `story.flags[i].id`.
- Speaker and expression checks are skipped because the library has no character list; the app owns art and expression names.
- `library.script(id:characters:)` bundles the scenes and story flags with host-supplied characters into a `NarrativeScript` for `NarrativeScriptValidator`.
- `releaseProblems` lists the scenes still marked `placeholder` (scene, title, note). It only reports; it never throws or blocks loading.

## Validation

`NarrativeScriptLoader` decodes a full script JSON and returns every problem as a typed issue with a code, path, message, and severity. Malformed JSON yields a `decoding` issue at `$`. A runtime accepts only a `NarrativeValidatedScript`, which exists only when there are no errors.

Error codes: `decoding`, `unsupportedVersion`, `invalidIDSyntax`, `duplicateID`, `unknownSpeaker`, `disallowedExpression`, `missingScene`, `missingNode`, `missingBranchTarget`, `undeclaredFlag`, `choicesNotSupported`, `unknownNodeKind`, `unknownSceneKind`, `duplicateSceneOrder`, `valueOutOfRange`, `gradesNotSorted`, `gradesMissingZero`, `invalidWeight`, plus `blockingCallout` and `invalidDismissal` for callout presentations.

Warnings: `unknownFact`, `unreachableNode`, `sceneNotInOrder`, and, when a manifest is provided, `missingPortraitAsset`, `missingExpressionAsset`, and `missingAudioAsset`. Unknown facts evaluate false. Unreachable nodes and missing assets do not prevent runtime construction; asset fallbacks apply when needed.

Runtime-only codes are `invalidState`, `stepLimitExceeded`, `invalidCheckpoint`, and `unsupportedNode`.

## Runtime semantics

`NarrativeRuntime` is a pure value type. `start(scene:)` and `advance(from:)` take explicit input and return a `NarrativeRuntimeResult` containing the `NarrativeStep`, an optional new state, and an optional checkpoint. Automatic control flow (`branch`, `jump`, `setFlag`, `checkpoint`) is bounded by a configurable step limit.

Emitted steps:

- `line(presentation:fallbacks:)`
- `stage(NarrativeStage)`
- `music(track:)`
- `sound(cue:)`
- `wait(seconds:)`
- `end`
- `failed(NarrativeIssue)`, which preserves the input state

The host performs each step, then calls `advance(from:)` to move on. `setFlag`, `checkpoint`, `branch`, and `jump` resolve silently and never surface as steps.

Crossing a checkpoint node returns an in-memory `NarrativeCheckpoint` with its ID, scene, node, and current flags. `restore(_:)` checks that the scene and node exist, that the node declares the same checkpoint ID, and that all flags are declared. The restored state points at the checkpoint node; call `advance(from:)` to resume after it.

## Asset fallbacks

When a line's expression asset is unavailable, the runtime returns the character's default semantic expression and its available asset. When an audio asset is unavailable in the supplied manifest, the runtime omits its audio reference. Both decisions are recorded in that step's `fallbacks`.

## Companion presentation contract

`CompanionPresentation` is the value contract for scene lines and future coaching callouts. It carries a character, semantic expression, optional text and audio reference, kind, blocking behavior, and dismissal policy. Callouts must be non-blocking. `CompanionCallout.make(character:expression:cueID:text:)` creates a non-blocking value without app-specific types or playback behavior.

## Memory scopes

`.player` flags are reserved for host-managed player/meta-history, and `.loop` flags represent loop-local companion memory that a host may clear on a weekly reset. The package itself persists neither scope. `NarrativeState.resettingLoopMemory(in:)` is an in-memory helper that preserves player flags and removes loop flags. A future story reset must not touch workout history, adaptive training data, or notifications.

## Tests and activation

Run the Mac package tests with `swift test --package-path Packages/Narrative`. `PackageBoundaryTests` also verifies Foundation-only source imports and that the app project does not reference this package.

A later package links the package through the app composition root and chooses asset and audio ownership. Until that work is reviewed and merged, the package stays dormant and the installed app does not use it.
