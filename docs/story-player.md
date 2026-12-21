# Story player

## Player

The story player shows a scene from `Packages/Narrative` inside Continue Story. It does not decide what plays next: `StoryProgress.plan` does, and the `Narrative` runtime walks the nodes. The player only draws what the runtime reports.

- **Model** (`Features/Story/StoryPlayerModel.swift`): an `@Observable` wrapper around `NarrativeRuntime`. It owns the current line, the typewriter reveal, the stage (backdrop and sprite), the history, auto-advance, text speed and the skip rules. It reports progress, the music mood and the workout step through closures.
- **View** (`StoryPlayerView.swift`): the backdrop, the sprite, the stage effects, the dialogue panel and the controls. It uses existing tokens (`RePhaseColors`, `rePhasePanel`, `GymBackdrop`, `CompanionSpriteView`).
- **Host** (`StoryHost.swift`): asks `StoryProgress.plan` what to play, saves progress through `StoryProgressKeeper`, runs the workout step and chains the next scene (see `docs/story-mode.md`). `StoryContent.swift` loads and validates the scene files from the bundle (`Story/story.json`, `Story/scenes/*.scene`).
- **Numbers** (`StoryPresentation.swift`): layout, staging and typing speeds come from `Story/presentation.json`, which the story editor's preview reads too. The music crossfade and the reduced fade are shared with other screens and stay in code (`MusicTiming`, `TimelineMath`); `StoryScenesTests` fails when the file differs.

### Controls

Tap the text box or the floor under it to advance (a first tap finishes the typing). The controls sit in one row just above the text box, never over her face: Close, History, Auto (toggles auto-advance), Speed (cycles slow, normal, fast and instant) and Skip. At the workout step only Close and History remain. Auto and speed are remembered. A tap that finishes the typing or moves on plays `dialogueAdvance`; a tap that does nothing and auto-advance are silent.

The Continue Story transition fades in the gym, or, when the scene opens with the gym hidden (the first stage the player will show), the same plain ground the player draws.

Close always asks first. The alert says what is kept (`StoryCloseNotice`), with **Keep reading** as the cancel button, and auto-advance waits while it or History is up.

Story time only counts while the app is active (`ActiveSleep`, `AppActivity` in `DesignSystem/Motion/`). Under Notification Center, Control Center, the app switcher, Siri, a call or a permission prompt, typing, auto-advance, scene waits, stage and rating reveals and their animations hold, then carry on where they were ([rules for new code](presentation.md#while-inactive)). The 0.3 s jolt keyframes are not held.

### Layout

`StoryLayout` (`Features/Story/StoryLayout.swift`) holds where everything stands: backdrop, stage, ground, text, menu, controls and advance pad, from the container size, safe insets and `WindowShape`. `StoryStagingMath` runs inside its stage. The overlay makes one `StoryLayout` and gives it to both the gym frame and the player, so they agree. The shape picks the arrangement. `.phone` is today's. `.short` is the same with the text box held to about 30% of the height. `.wide` puts her on the left, standing at full height with her cut edge at the window's bottom, with the scene spanning the whole window: the text floats in a frosted box over the lower picture to her right (a margin short of the dock strip and right of any gutter), with no porcelain floor, and the five controls stand in a column inside the dock strip below the clock block. At the workout step the box grows upward into a larger chooser (animated frame, text and choices cross-fading; `StoryChoicesStyle.wide`); `.shortWide` (tent) keeps the porcelain ground and its controls column in the strip, and its chooser box grows the same way (`.tent`, about 43% of the height). With a real side strip (the closed Duo) the phone and short arrangements put the controls column in the strip too, and the chooser becomes a solid card over the text box's place while the floor fades (`solidChoices`); the tent's card is likewise one surface. A scene that can't play gets the same solid backing under its problem panel wherever the floor steps aside, since the floor fades at a failed scene too. Home is shape-specific too (`docs/foldable.md`). `.laptop` draws the scene on the upright half, clipped at the fold, with a large "Tap to continue" pad and the controls on the flat half; the chooser takes the pad's place while the last line stays above, with her. The laptop's text box is 110 pt at most (longer lines scroll), which leaves her the rest of the upright half. Nothing readable or tappable comes within 20 pt of the fold, (sideways the dock strip holds the controls column). The pad is hidden from VoiceOver, so the dialogue panel is the one advance target. The player is one view tree: the layout only moves things (`DialoguePanelStyle` varies only the layers around the dialogue, so a scrolled long line keeps its place when the text starts or stops floating), so folding mid-line or at the chooser keeps the line, the typing progress and the chooser's page. The rating card sits on the upright half of a laptop with its continue button below the fold; sideways it is at most 560 pt wide and centred in the area left of the dock strip and right of any gutter (`StoryRatingLayout`). The phone rectangles are in `tools/story-editor/test/fixtures/phone-story-layout.json`, which `StoryLayoutTests` and `layout.test.mjs` both read; `layout.mjs` is still the hand-written JS copy of the math.

- **Text box.** A fixed height (170 pt, scaled with Dynamic Type, at most 40% of the screen), so it does not jump between lines or while typing. A longer line scrolls.
- **Typing.** The whole line is laid out at once and the part not yet typed is drawn clear (`StoryTypedText`), so no word moves to another line as it appears.
- **Floor.** An opaque porcelain panel runs from the text box to the bottom edge. The art ends at the waist, and its cut edge always stays behind the floor.
- **Sprite.** Her eyes sit halfway between the top safe area and the floor (`StoryStagingMath.spriteFrame`). On narrow screens the art may be wider than the screen.
- **Appearing and leaving.** She fades with an 18 pt slide over 0.3 s (fade only with Reduce Motion): at scene start, on show and hide, when she slides out, when the story closes, and on Home. Expression changes do not fade.

### Lines

The companion has no name label and the panel has no empty gap. Other speakers show a label from `speakerNames` in `story.json`. Narration is italic on a side rule so it reads differently from speech. VoiceOver reads each line (the name first when there is one) and the typing is instant when VoiceOver or Reduce Motion is on.

### Stage

Backdrop: visible, focus, blur and scale. Sprite: art (full or chibi), expression, x, y (lowering her out of view), scale and blur. Effects: `flare`, `dissolve`, `zoomToFace` (never zooms less than 1.6x) and `jolt`. Reduce Motion replaces every effect with a quick fade and `jolt` does nothing. Consecutive stage nodes are queued and play one after another, each for its authored duration; Skip and resume go straight to the final state. A visit that resumes with a stored workout result (its week ended) passes the workout step into the closing.

### Faces

Story scenes use only unsure or gentle faces (`normal`, `sad`, `shocked`, `sleepy`, `smile`, `smile2`). `smug`, `laugh`, `delighted`, `angry` and `annoyed` are not used; `StoryScenesTests` checks this.

### Workout step

At a workout node the player stops and calls `onWorkoutReached`. The host shows `StoryWorkoutChooser` and resumes the player with the result, which sets the `workout_rough` fact, plus any extra facts saved with the visit (`docs/story.md`, Extra lines). Skip before the workout jumps to it; Skip after it ends the scene as skipped.

### Music

Scene moods go to `AudioDirector.setStoryMood`. `MusicMap.storyMoods` maps a mood to the file name of a track. `silence` or a null entry fades out over 0.5 s, no mood keeps the track, and a changed mood crossfades over 0.5 s (equal power) with no dwell. Resuming a scene restores the mood.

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
