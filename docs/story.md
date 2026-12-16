# Story scenes

The story the player reads lives in `PostureAnalysisApp/Resources/Story/`: `story.json` (scene order, grades, speaker names) and one file per scene in `scenes/`. The format is Narrative format v3 (see `docs/narrative.md`). Every scene is marked `placeholder: true` with the note "Owner draft, 2026-12-15" until the owner signs the text off.

The owner's script is kept outside the repository and is never committed, copied into a tracked folder or quoted in PRs, issues or commits. The scene files carry its words (the app ships them); the words match it exactly, including unusual phrasing. Lines may be split into boxes but never merged, reworded, dropped or reordered.

## Scenes

| Scene | Kind | When it plays | Shape |
| --- | --- | --- | --- |
| `first-run` | intro | First Continue Story | Opening narration over a plain veil, the gym appears, she appears, the workout, then a reaction and her goodbye |
| `wipe-first` | amnesia | First visit after the first memory reset, while Day 7 is locked | She doesn't recognize the player, the phone, the workout, a reaction and she leaves |
| `wipe-again` | amnesia | First visit after the second and every later reset, while Day 7 is locked | The same beat, shorter; no rough/complete reaction |
| `daily` | repeatable | Every other visit | A random greeting, the workout, a random closing |
| `day-7` | progression | After 7 workout days in a week | A single placeholder line |
| `camera-demo` | postWorkout | Never. Developer settings or the bridge only | Every zoom, blur, expression, jolt and a chibi cut, with bracketed text |

`StoryProgress` chooses the scene by id (`StorySceneID`); the file name and `id` must match it. `camera-demo` is in `story.json`'s order (so the library has no "not in order" warning) but the plan never selects it.

Every scene with a workout has exactly one `workout` node. In `first-run` and `wipe-first` a `branch` on `workout_rough` picks the reaction (rough on the `then` side, complete on the `else` side), and the lines after the two sides rejoin so both results play them.

## Staging

The staging is a first pass from the owner's directions; the owner will revise it. Highlights:

- `first-run`: no backdrop for the first two paragraphs (`backdrop.visible: false`), then the blurred gym sharpens with a slow push-in. "Oof" has no sprite on screen. She fades in from blur, a small side-to-side move on "Machine's aren't my style", the push-up is `sprite.y` down to 1 and back (twice), a zoom to her face for the glance up, and she slides out at the end with the last line over the slightly blurred empty gym.
- `wipe-first`: both "Eek!" lines have a `jolt`. A slow push-in on "What's going on?", the backdrop blurs when she reads the phone and refocuses at "In any case…". She is hidden one line after the script's `[hide woman]`, at the player's "Wait huh?", because she is still speaking.
- `wipe-again`: she moves aside on the look-away, slides out after "Gotta go!", and the last line plays over the empty gym.
- `daily`: two `random` nodes (greeting `smile`, closing `smile2`). The pick is saved with the visit.
- Expressions: `angry`, `annoyed`, `delighted`, `laugh`, `normal`, `sad`, `shocked`, `sleepy`, `smile`, `smile2`, `smug`.
- Speakers: `me` for the player's lines, `companion` for hers (her lines keep their quotation marks), no speaker for narration. Labels come from `speakerNames` in `story.json` (`"me": "Me"`, `"companion": null`, so she has no label for now; set a name there to add one).
- `{story_workouts}` in the count line reads "once" or "5 times".

## Extra lines

`daily`, `wipe-first` and `wipe-again` also hold the app's own lines about the workout just done. They are not the owner's words, and every node that adds them is marked `"extra": true` (lines, branches and jumps). `first-run` and `day-7` have none, and no owner node is changed: the extra nodes sit after the workout and any reaction, just before the goodbye. In `wipe-first` the rough path still jumps straight to the goodbye.

At most one plays in a visit, the first row whose condition holds, and none after a rough workout.

| Row (node) | Says | Plays when |
| --- | --- | --- |
| `x1a`, `x1b` | the workout count milestone | `workout_milestone` above 0. The wipe scenes use `x1a` when it equals the workouts since the story began and `x1b` when not; `daily` always uses `x1a` |
| `x2` | a streak milestone (7, 14, 30, 50, each 100) | `streak_milestone` above 0, first workout today |
| `x3` | a new best streak | `best_streak`, first workout today |
| `x4` | a weight record | `pr_weight` |
| `x5` | a rep record | `pr_reps` and not `pr_weight` |
| `x6` | every planned day since Monday | `perfect_week`, first workout today |
| `x7` (`daily` only) | today's workout is done | first workout today |

`StoryExtraFacts` works the facts out when the scene's own workout is saved, with the notifications' rules (`AchievementDetector`, `PlannedDaysStreak`, the perfect-week rule). A streak milestone or new best is said only on a planned day, when the streak grew. `StoryHost` keeps them with the visit, so a resumed scene says the same thing. "Use today's workout" has no facts, so it gets no extra line; a replay shows none either.

## Changing the music

Scenes name a **mood**, never a file.

| Mood | Track | Plays |
| --- | --- | --- |
| `arrival` | Loading 2 | `first-run`, up to "Oof" |
| `silence` | none | "Oof" until she appears; "Eek!" in both wipe scenes |
| `meeting` | low fi | `first-run` from her entrance; `daily`; the start of both wipe scenes |
| `unease` | try to rebuild | After "Eek!" in both wipe scenes; `day-7` |
| `warmth` | hopeful flute eventually | `first-run` closing; `wipe-first` from "In any case…"; `wipe-again` from "nice to see you again!"; both wipe closings |

- To change which track a mood uses, edit `storyMoods` in `PostureAnalysisApp/Resources/Music/music-map.json`. Each entry is the mood id and a shipped music file name (or `null` for silence). One edit changes every scene that uses the mood.
- To change where a mood starts, edit that scene's `music` node (`{"type": "music", "id": "...", "mood": "warmth"}`). A `music` node with no `mood` keeps the current track. The mood `silence` fades the music out.
- Keep the table and the scenes in step: `StoryScenesTests` (app) and `ShippedStoryTests` (Narrative package) fail when a scene plays a mood that is not in `storyMoods`, or a mood names a file that is not shipped.

## Checking the words

The fidelity check compares every scene with the owner's script, word for word:

```bash
python3 scripts/story/check_dialogue.py --source <path to the owner's script>
```

It strips conditions, stage directions, `Me:`, double quotation marks and the placeholder note, maps the count marker to `{story_workouts}`, and compares the words of each scene in play order, once for a rough workout and once for a complete one. Nodes marked `"extra": true` add no words; every way through the extra branches is walked, so no combination of extra lines may drop or add an owner word. Any added, missing or changed word fails with a diff and a non-zero exit. Run it before a PR and before the final install. CI does not run it, because the script is not in the repository. Its tests (`python3 -m unittest scripts/story/test_check_dialogue.py`) use made-up text only.

## Tests

- `swift test --package-path Packages/Narrative`: `ShippedStoryTests` loads the shipped story through `SceneLibrary` with zero problems and checks moods and speakers.
- `swift test --package-path Packages/StoryProgress`: `ShippedSceneIDTests` checks that each scene file is named for a `StorySceneID` (except `camera-demo`).
- App test `StoryScenesTests`: the files and the mood table are in the bundle, with no top-level `Resources` folder.

<!-- syntax:begin -->
## Screenplay syntax

Generated from `ScreenplaySyntax`; do not edit by hand.

### Header

| Write | What it does | Example |
| --- | --- | --- |
| `scene id (kind) "Title"` | First statement. Kind is intro, progression, amnesia, repeatable, postWorkout or ending. | `scene daily (repeatable) "Daily visit"` |
| `order N` | Optional place among scenes of the same kind. 0 when left out. | `order 2` |
| `note: text` | Optional. Marks the scene as a placeholder. | `note: Owner draft, 2026-12-15` |
| `when condition` | Optional. When the scene may play. | `when workouts_this_week >= 3` |
| `// text` | A whole line that is ignored. Formatting drops it. | `// Rework this greeting.` |

### Lines

| Write | What it does | Example |
| --- | --- | --- |
| `text` | A line with no speaker. | `The gym is quiet.` |
| `(expression) text` | Narration that changes her face. | `(shocked) She turns her head.` |
| `Her: "text"` | She speaks. Everything after ": " is the text, quotes included. | `Her: "Oof"` |
| `Her (expression): "text"` | She speaks and changes her face. | `Her (sad): "Sorry."` |
| `Me: text` | The player speaks. | `Me: Wait huh?` |
| `random Her (expression):`<br>`  text`<br>`  text` | One of the indented texts, picked once per visit. The speaker and face are optional. | `random Her (smile):`<br>`  "Hello."`<br>`  "Welcome back."` |
| `\text` | A leading \ makes the rest narration. | `\Her: not a speaker` |
| `{story_workouts} {workout_milestone} {streak_milestone}` | Replaced when the line shows. story_workouts reads "once" or "5 times". | `Me: I've been here {story_workouts}.` |
| `text  #id` | Two spaces, then an id with a hyphen. Saved visits point at it. | `Me: Wait huh?  #wf-048` |

### Directions

| Write | What it does | Example |
| --- | --- | --- |
| `[workout]` | The scene pauses while you work out. One per scene, never inside a branch. | `[workout]` |
| `[end]` | The scene ends here. | `[end]` |
| `[music mood]` | Crossfades to a mood. The mood silence fades the music out. | `[music meeting]` |
| `[music keep]` | Names no mood; whatever is playing carries on. | `[music keep]` |
| `[sound cue]` | Plays a sound once. | `[sound door]` |
| `[wait 1.5s]` | Pauses, up to 5 seconds. | `[wait 1.5s]` |
| `[set flag]` | Remembers a flag declared in story.json. | `[set met_her]` |
| `[unset flag]` | Clears a flag. | `[unset met_her]` |
| `[checkpoint name]` | A named point the scene can be restored to. | `[checkpoint after_workout]` |

### Staging

| Write | What it does | Example |
| --- | --- | --- |
| `[gym shown\|hidden focus N blur N zoom N]` | focus 0 to 1, blur 0 to 20. Anything not named stays as it was. | `[gym shown focus 1 blur 0 zoom 1.12]` |
| `[her shown\|hidden expression x N y N size N blur N chibi\|full outfit NAME]` | x -1 to 1, y 0 to 1 (1 is out of view), size 0.5 to 3, blur 0 to 20. outfit none removes an outfit. | `[her shown smile x 0.3 y 0 size 1.6 blur 0 full outfit none]` |
| `[gym …; her …; effect time]` | dissolve, flare, jolt or zoom-to-face, and a time up to 5s. They never carry over. | `[gym zoom 1.25; her size 1.6; zoom-to-face 1s]` |

### Branches

| Write | What it does | Example |
| --- | --- | --- |
| `if condition:`<br>`  lines` | Indented lines play only when the condition holds. Stage changes inside stay inside. | `if rough:`<br>`  Her (sad): "Take it easy."` |
| `elif condition:`<br>`  lines` | Tried when the conditions above did not hold. | `if rough:`<br>`  Take it easy.`<br>`elif streak_milestone > 0 and first_workout_today:`<br>`  Wow.` |
| `else:`<br>`  lines` | Plays when no condition above held. | `if rough:`<br>`  Take it easy.`<br>`else:`<br>`  Nice work!` |
| `fact, not fact, fact > 2` | A fact alone means it is 1; not fact means 0. Also =, !=, <, <=, >=. rough is short for workout_rough. | `if not rough and workout_milestone >= 10:`<br>`  Nice.` |
| `flag name, no flag name` | Reads a flag. | `if flag met_her or no flag met_her:`<br>`  Hi.` |
| `a and b, a or b, not (…)` | Mixing and with or needs parentheses. | `if (pr_weight or pr_reps) and not (rough):`<br>`  Strong.` |
| `== name` | Names the next statement. | `== bye`<br>`Bye.` |
| `-> name` | Goes to a label. | `-> bye`<br>`== bye`<br>`Bye.` |
| `-> scene-id node-id` | Goes to a node id in another scene. | `-> daily dy-006` |

### Facts

| Fact | Meaning |
| --- | --- |
| `workout_rough` | 1 after a rough workout. rough is short for it. |
| `story_workouts` | Workouts since the story began. |
| `workouts_this_week` | Workouts this week. |
| `workout_milestone` | The workout count when it hits a milestone, else 0. |
| `milestone_is_story_count` | 1 when that milestone is also the story's workout count. |
| `streak_milestone` | The streak length when it reaches a milestone, else 0. |
| `best_streak` | 1 when the streak beats an earlier record. |
| `pr_weight` | 1 for a weight record. |
| `pr_reps` | 1 for a rep record. |
| `perfect_week` | 1 when every planned day since Monday is done. |
| `first_workout_today` | 1 when this is today's first workout. |
<!-- syntax:end -->
