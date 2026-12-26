# Story scenes

The story the player reads lives in `PostureAnalysisApp/Resources/Story/`: `story.json` (scene order, grades, speaker names) and one screenplay file per scene, `scenes/<id>.scene` (the format is at the end of this page; the model it parses into is in `docs/narrative.md`). Every scene is marked `placeholder: true` with the note "Owner draft, 2026-12-15" until the owner signs the text off.

**The scene files are the only source of the story.** Write them in the [story editor](#editing-the-story) or in any text editor. A script kept elsewhere (`dialogue.txt` in the repository root is ignored by Git) is not checked against them.

## Editing the story

```bash
make story
```

opens the editor at `http://127.0.0.1:4318` (it binds to this Mac only; Node 20+ and Swift are needed). Double-clicking `Story Editor.command` in the repository root does the same. Pick a scene, type, and press Cmd-S.

- The phone on the right renders the line under the cursor: **live** as the cursor moves, or on **Render** / Cmd-Enter, and either **played into** (the staging move, then the typewriter) or as a **still frame** (Settings).
- The switches under the phone set the facts `if` blocks read, such as a rough workout or a streak. When the cursor is inside a branch the switches don't reach, the editor shows it anyway and says what it assumed.
- **Music** lists each mood with its track, and every track, with Play/Stop to hear it at the app's volume. **Use here** writes `[music <mood>]` at the cursor (it replaces a music line, otherwise goes above the current one, or above a whole `random` block; a place the parser would not read as a direction is refused with a message); `keep` and `silence` are there too. For a track no mood plays it asks for a new mood name. Changing a mood's track changes every scene that uses the mood (the editor names them and asks first) and saves `music-map.json` at once. Files with no measured volume can only be listened to.
- As in VS Code, with nothing selected Cmd-C / Ctrl-C copies the whole line and Cmd-X / Ctrl-X cuts it; Cmd-V / Ctrl-V then inserts it as a new line above the cursor's line. A cut line keeps its hidden id when pasted back into the same scene; a copy gets a new one. With a selection, or once something else is on the clipboard, they copy, cut and paste as usual. On a Mac, Ctrl-V asks the browser to read the clipboard (it may ask you first).
- **Syntax** opens every statement with an example to copy or insert.
- Each box keeps a hidden id, so a visit left mid-scene resumes at the right line. The editor adds and keeps them; a line typed in another editor without one gets it on the next save from the story editor.
- **New scene…** creates a file, but no scene plays until the app's plan picks its id: it is badged "not played yet".

If the file changes or is deleted outside the editor, saving does not overwrite it: the editor offers **Reload from disk** (Cmd-Z brings your text back) or **Overwrite**.

Problems are listed under the script and never block a save. The tests below catch a scene left broken.

## Checking the story

```bash
make story-check
```

Run it after editing scenes (Swift is needed; the first run builds, later runs take a few seconds). It prints each problem as `file:line: error|warning: message`, then a table. A story with errors is not simulated. It exits 1 on errors, or when a simulated scene never ends, and 0 with only warnings (`make` then reports `Error 1`). The code is in `Packages/StoryCheck`, which calls the library, selection rules, scoring and runtime the app runs.

**Checks**

- Everything `SceneLibrary` and the app's cast check report (parse errors, ids, jumps, placeholders, values out of range, speakers, faces), and lines with no `#id`.
- A face with no sprite art: the `normal` she starts on, a name no sprite set has, and any face the art shown at that moment (`full` or `chibi`) lacks.
- A mood the app would not play: not in `storyMoods`, not a file name or `null`, naming a file no track in `music-map.json` has, or a missing music file.
- A scene the story plays that does not exist, a scene no day selects (`camera-demo` is exempt), a `when` line (the app ignores it), grades in `story.json` that differ from the ones the app uses.
- Playing each scene a day can start, and `camera-demo`, with up to 20,000 combinations of the facts its `if` blocks read, following its jumps: lines that can never be reached (a scene no jump ever lands in is one no day selects), the faces shown, a path that ends without `[end]`, a scene that loops, and a `first-run`, `daily` or wipe scene that can end without a `[workout]`. A scene with more combinations gets a warning and none of these checks; the other scenes still do. This step needs a story the app can load.

**The table** plays three weeks, from a fixed Monday, for someone who trains daily, someone who opens the app on days 1, 3, 6, 9, 10 and 16, someone who always says "Not today", and someone who resets the story on day 4. Each day shows the scenes played, the answer at the workout, and after a week's last day its grade and days. The same story always prints the same table. Workouts are three good sets, so there are no rough workouts, grade D or extra lines in it.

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

- `first-run`: no backdrop for the first two paragraphs (`[gym hidden]`), then the blurred gym sharpens with a slow push-in. "Oof" has no sprite on screen. She fades in from blur, a small side-to-side move on "Machine's aren't my style", the push-up is `her y 1` and back (twice), a zoom to her face for the glance up, and she slides out at the end with the last line over the slightly blurred empty gym.
- `wipe-first`: both "Eek!" lines have a `jolt`. A slow push-in on "What's going on?", the backdrop blurs when she reads the phone and refocuses at "In any case…". She is hidden at the player's "Wait huh?", after her last line.
- `wipe-again`: she moves aside on the look-away, slides out after "Gotta go!", and the last line plays over the empty gym.
- `daily`: two `random` blocks (greeting `smile`, closing `smile2`). The pick is saved with the visit.
- Expressions: `angry`, `annoyed`, `delighted`, `laugh`, `normal`, `sad`, `shocked`, `sleepy`, `smile`, `smile2`, `smug`. The app's tests refuse `angry`, `annoyed`, `delighted`, `laugh` and `smug` in the scenes a player sees, because she is timid.
- Speakers: `me` for the player's lines, `companion` for hers (her lines keep their quotation marks), no speaker for narration. Labels come from `speakerNames` in `story.json` (`"me": "Me"`, `"companion": null`, so she has no label for now; set a name there to add one).
- `{story_workouts}` in the count line reads "once" or "5 times".

## Extra lines

`daily`, `wipe-first` and `wipe-again` also hold lines about the workout just done: an `if` / `elif` block after the workout and any reaction, just before the goodbye. `first-run` and `day-7` have none.

At most one plays in a visit, the first row whose condition holds, and none after a rough workout.

| Row | Says | Plays when |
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
- To change where a mood starts, move that scene's `[music warmth]` line. `[music keep]` keeps the current track. The mood `silence` fades the music out.
- Keep the table and the scenes in step: `StoryScenesTests` (app) and `ShippedStoryTests` (Narrative package) fail when a scene plays a mood that is not in `storyMoods`, or a mood names a file that is not shipped.

## Developer actions

Settings → Developer diagnostics has three story buttons. The bridge (`action` command) has `resetStory`, and `openScene` plays any scene.

| Button | What it does | What it keeps |
| --- | --- | --- |
| Reset week | Ends the current week now, rates it, and starts the next at Day 1. | The whole story: scenes seen, ratings, her memory. Workouts. |
| Next day | Treats today as the next story day: every stored day key moves back one. | Real workout dates and history. |
| Reset story | Starts the story over: `StoryEvent.newPlaythrough` sets `StoryState()` and stamps `playthroughStartedAt`. Continue Story plays `first-run`; the saved visit (resume point) goes; her notification voice replans and is plain again. | Workouts, routines, posture history, persona, reminder settings and the Adaptive invitation. Workouts that started before the reset stay in history but `StoryProgress` never credits them to the new story, on any later launch either. |

Dialogue history is not stored: `StoryPlayerModel.history` lives only while a scene is on screen.

## Tests

- `swift test --package-path Packages/Narrative`: `ShippedStoryTests` loads the shipped story through `SceneLibrary` with zero problems and checks moods, speakers and scene structure; `ScreenplayTests` checks the parser, the preview walker and that the syntax section below matches the code.
- `swift test --package-path Packages/StoryCheck`: each rule of `make story-check` on small made-up scenes, and that the shipped story passes. `scripts/validate.sh` does not run it (a first build takes about half a minute).
- `node --test tools/story-editor/test/*.test.mjs`: the editor's server, hidden ids, colouring and layout; the preview follows `presentation.json`.
- `swift test --package-path Packages/StoryProgress`: `ShippedSceneIDTests` checks that each scene file is named for a `StorySceneID` (except `camera-demo`).
- App test `StoryScenesTests`: the scene files, the mood table and `presentation.json` are in the bundle, with no top-level `Resources` folder; every scene parses with no problems, plays only listed moods and gives her no confident face; the file's shared numbers match the code.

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
