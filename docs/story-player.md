# Story player

## Player

The story player shows a scene from `Packages/Narrative` inside Continue Story. It does not decide what plays next: `StoryProgress.plan` does, and the `Narrative` runtime walks the nodes. The player only draws what the runtime reports.

- **Model** (`Features/Story/StoryPlayerModel.swift`): an `@Observable` wrapper around `NarrativeRuntime`. It owns the current line, the typewriter reveal, the stage (backdrop and sprite), the history, auto-advance, text speed and the skip rules. It reports progress, the music mood and the workout step through closures.
- **View** (`StoryPlayerView.swift`): the backdrop, the sprite, the stage effects, the dialogue panel and the controls. It uses existing tokens (`RePhaseColors`, `rePhasePanel`, `GymBackdrop`, `CompanionSpriteView`).
- **Host** (`StoryHost.swift`): asks `StoryProgress.plan` what to play, saves progress through `StoryProgressKeeper`, runs the workout step and chains the next scene (see `docs/story-mode.md`). `StoryContent.swift` loads and validates the scene files from the bundle (`Story/story.json`, `Story/scenes/*.json`).

### Controls

Tap the panel to advance (a first tap finishes the typing). Auto toggles auto-advance, Speed cycles slow, normal, fast and instant, History lists the lines so far, Skip and Close sit above the panel. Auto and speed are remembered.

### Lines

The companion has no name label and the panel has no empty gap. Other speakers show a label from `speakerNames` in `story.json`. Narration is italic on a side rule so it reads differently from speech. VoiceOver reads each line (the name first when there is one) and the typing is instant when VoiceOver or Reduce Motion is on.

### Stage

Backdrop: visible, focus, blur and scale. Sprite: art (full or chibi), expression, x, y (lowering her out of view), scale and blur. Effects: `flare`, `dissolve`, `zoomToFace` (never zooms less than 1.6x) and `jolt`. Reduce Motion replaces every effect with a quick fade and `jolt` does nothing. Consecutive stage nodes are queued and play one after another, each for its authored duration; Skip and resume go straight to the final state. A visit that resumes with a stored workout result (its week ended) passes the workout step into the closing.

### Workout step

At a workout node the player stops and calls `onWorkoutReached`. The host shows `StoryWorkoutChooser` and resumes the player with the result, which sets the `workout_rough` fact. Skip before the workout jumps to it; Skip after it ends the scene as skipped.

### Music

Scene moods go to `AudioDirector.setStoryMood`. `MusicMap.storyMoods` maps a mood to the file name of a track. `silence` or a null entry fades out over 0.8 s, no mood keeps the track, and a changed mood crossfades over 0.8 s with no dwell. Resuming a scene restores the mood.

## Rating and workout result

### Workout result

`Story/StoryWorkoutAssessment.swift` is a pure function: **rough** when at least half of the planned sets were poor or incomplete, else **complete**.

- **Incomplete:** skipped, never reached, or under target after the player's correction on the effort card.
- **Poor:** at least half of the set's judged reps raised a form cue. Holds, self-reported sets and sets whose tracking was lost are never poor. A form the analyzer reports only after its set has ended isn't counted.
- **Never against the player:** bonus sets, extra rounds, an optional offer left undone, and easier versions. A finished easier version also stands in for what it replaced.
- A workout with nothing done is rough.

`Story/StorySetTally.swift` watches `WorkoutCoachModel` for the poor sets and corrections the session doesn't keep. `WorkoutCoachModel.storyWorkoutItems()` returns every occurrence for `assess`; read it after `finalizeEvidenceBeforeSave`. The result goes only to the story file, never to workout history, adaptive training or golden traces.

### Weekly highlights

`Story/WeeklyHighlights.swift` picks up to three from workout history, one per exercise, from workouts that started in `weekStart ..< weekEnd` (whole days). A **record** beats every set from before the week: heavier, more reps at a weight used before, or a longer hold. Records come first, ranked by percentage gained, then **best sets** ranked by closeness to the all-time best. A first-ever exercise is a best set. `PersonalRecordRules` holds the comparisons shared with the achievement notifications.

### Rating screen

`Features/Story/StoryRatingView.swift`, over the blurred gym without the companion: seven dots fill in turn (`score.point` for each trained day), "5 of 7 days", the letter (`grade.reveal`), then the highlights, if any. A tap finishes the animation and a second calls `onContinue`. With Reduce Motion or VoiceOver everything is there at once, and VoiceOver reads one summary. Pass `audio:` for the cues.

### Developer bridge (sandbox only)

`action openScene <sceneId>`, `storyAdvance`, `storySkip`, `storyWorkout complete|rough|notToday` (more in `docs/story-mode.md`). `state` has a `story` object (scene, node, phase) while a scene is open. A named scene changes no saved story state.
