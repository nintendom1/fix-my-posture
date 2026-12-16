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
