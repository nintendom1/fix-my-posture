# Story mode

Continue Story plays the scene `StoryProgress.plan` names, runs a workout inside it and keeps a weekly score. The rules are in `docs/narrative.md`; the player is in `docs/story-player.md`.

## Flow

1. **Continue Story** opens the overlay. `StoryHost` ticks the state and takes the first item of the plan: a saved scene, a new scene or a weekly rating.
2. The scene plays to its workout step, where the chooser offers **Today's Session** (when ready), **A routine**, **Quick Start**, **Use today's workout** (when a saved workout from today is unused), **Not today** and **Never mind**. The routine and Quick Start lists have a **Back** button pinned above them.
3. A chosen workout opens full screen over the story. Closing its results returns to the scene's closing lines. Closing a workout that saved nothing returns to the chooser; a saved workout with no finished set plays the rough closing. Its results offer no View History, which would close the story.
4. After the scene, the plan is asked again: `day-7` or a rating may follow.

`Not today` plays the rough closing and gives no credit. `Never mind` leaves for Home with no penalty and no closing: the visit stays open, and Continue Story returns to the chooser. A developer scene (`openScene`) and a replay change nothing.

The story's Close button always asks first and says what is kept (see `docs/story-player.md`).

## Saved state

`StoryProgressKeeper` is the only owner of `StoryState`. It saves after every event to `Application Support/Story/story.json` (the previous copy is `story.json.previous`; an unreadable file is moved aside). If loading fails outright, the story is unavailable for that run: Continue Story says it could not be read, and nothing is credited or saved. The DEBUG sandbox uses `Story/story.json` inside its own store folder. Nothing is in SwiftData.

At launch it credits any saved workout the state does not know, then archives an expired week. It ticks again whenever the app becomes active. Every workout saved to history, story or direct, is judged and credited through `StoryWorkoutSink`. Calibration samples and workouts with no finished set give nothing.

A live workout is judged by `StoryWorkoutAssessment` from the coach's items (targets, corrections, poor sets). A record the story only reads back from history (launch reconcile, a synthetic workout) has no plan targets or form: a set counts when it reached the exercise's catalog target, none is poor, and it is rough when no set counts or at least half of its entries were skipped.

The rating screen is `StoryRatingView`. Revealing the grade starts the Random House Joint fanfare, then the story's mood comes back. Its highlights come from `WeeklyHighlights` over the week's history.

## Reset week (developer)

Settings → Developer diagnostics → **Reset week** asks first, then sends `.resetWeek`. It is a normal week end done early:

- The week is archived with its grade and highlights. Its rating shows on the next Continue Story; a week with no finished day gets none.
- A memory wipe is due unless Day 7 is unlocked, and an unfinished visit closes as at a rollover.
- Home is between weeks. The next workout or story visit starts day 1, even on the same day.
- Workouts already saved stay with the old week: they are not credited again, not offered as "Use today's workout", and today's checkmark clears. The archived week records when it ended (`endedEarlyAt`), so only workouts started before that belong to it.
- Without a running week (before the story, or already between weeks) it does nothing.

## Resume points

| Closed during | What Continue Story shows next |
|---|---|
| A line before the workout | The same line, staging, music and random picks |
| The chooser (Close or Never mind) | The chooser |
| A workout, before it saved | The chooser; nothing was saved |
| The results, after it saved | The closing lines with the saved result |
| The closing | The same line |
| The weekly rating | It counts as shown; the visit's scene plays |

## Home and Progress

Home reads `StoryProgress.homeSnapshot`: cycle, day, seven dots, whether she is present, the checkmark on Continue Story once today's story is done, and "A new week starts when you do." between weeks.

Progress lists past weeks with their grades and the scenes already seen. A row replays it.

## Testing with the bridge

All need the sandbox. Freeze the clock with `setNow` (it also ticks the story).

| Command | Does |
|---|---|
| `story` | Prints the saved state: day, dots, presence, weeks, visit |
| `action continueStory`, `storyAdvance`, `storySkip` | Plays the story |
| `action storyWorkout complete\|rough\|notToday` | Answers the chooser; the first two save a synthetic workout |
| `action seedWorkout complete\|rough` | Saves a synthetic direct-training workout |
| `action storyRatingContinue` | Leaves the rating screen |

Only synthetic records are made; no camera is used.
