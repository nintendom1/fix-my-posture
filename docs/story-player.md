# Story player

## Player

The story player shows a scene from `Packages/Narrative` inside Continue Story. It does not decide what plays next: `StoryProgress.plan` does, and the `Narrative` runtime walks the nodes. The player only draws what the runtime reports.

- **Model** (`Features/Story/StoryPlayerModel.swift`): an `@Observable` wrapper around `NarrativeRuntime`. It owns the current line, the typewriter reveal, the stage (backdrop and sprite), the history, auto-advance, text speed and the skip rules. It reports progress, the music mood and the workout step through closures.
- **View** (`StoryPlayerView.swift`): the backdrop, the sprite, the stage effects, the dialogue panel and the controls. It uses existing tokens (`RePhaseColors`, `rePhasePanel`, `GymBackdrop`, `CompanionSpriteView`). Its parts have files of their own: the staging rules (`StoryStagingMath.swift`), the typed and scrolling text (`StoryText.swift`), the placement (`StoryPane.swift`), the workout chooser (`StoryWorkoutChooser.swift`), History (`StoryHistoryView.swift`) and what VoiceOver says (`StoryAccessibility.swift`).
- **Host** (`StoryHost.swift`): asks `StoryProgress.plan` what to play, saves progress through `StoryProgressKeeper`, runs the workout step and chains the next scene (see `docs/story-mode.md`). `StoryContent.swift` loads and validates the scene files from the bundle (`Story/story.json`, `Story/scenes/*.scene`).
- **Numbers** (`StoryPresentation.swift`): layout, staging and typing speeds come from `Story/presentation.json`, which the story editor's preview reads too. The music crossfade and the reduced fade are shared with other screens and stay in code (`MusicTiming`, `TimelineMath`); `StoryScenesTests` fails when the file differs.

### Controls

Tap the text box or the sheet around it to advance (a first tap finishes the typing). The controls are Close, Auto (toggles auto-advance), Speed (cycles slow, normal, fast and instant), History and Skip: a row on the sheet's top edge, a column in the dock strip where the window has one, or a row on a laptop's flat half. At the workout step and on a broken scene only Close and History remain (and a Back in the dock strip, see Layout); the row on the sheet rides up with it, and the column and a laptop's row never move. Auto and speed are remembered. A tap that finishes the typing or moves on plays `dialogueAdvance`; a tap that does nothing and auto-advance are silent.

The Continue Story transition fades in the gym, or, when the scene opens with the gym hidden (the first stage the player will show), the same plain ground the player draws.

Close always asks first. The alert says what is kept (`StoryCloseNotice`), with **Keep reading** as the cancel button, and auto-advance waits while it or History is up.

Story time only counts while the app is active (`ActiveSleep`, `AppActivity` in `DesignSystem/Motion/`). Under Notification Center, Control Center, the app switcher, Siri, a call or a permission prompt, typing, auto-advance, scene waits, stage and rating reveals and their animations hold, then carry on where they were ([rules for new code](presentation.md#while-inactive)). The 0.3 s jolt keyframes are not held.

### Layout

`StoryLayout` (`Features/Story/StoryLayout.swift`) holds where everything stands, from the container size, safe insets and `WindowChrome`. `StoryPane` (`StoryPane.swift`) places the sheet, text, chooser and buttons at exactly those rectangles, so what is drawn is what the tests check. The overlay makes one `StoryLayout` and gives it to both the gym frame and the player, so they agree.

There is one arrangement on every device. The window's shape only picks the sheet's **region**; on an ordinary iPhone it is the whole screen. The layout is a pure value with literal-number tests in `DuoScreenLayoutTests` and `TentModeTests`. A dock strip is picture from top to bottom and holds only the clock and the buttons, so the sheet can never meet them at any text size.

| Posture | Sheet's region | Her | Buttons |
|---|---|---|---|
| Ordinary iPhone, upright (`.tall`), left split | The whole width | Centred | Row on the sheet's top edge |
| Closed, right split, both tents | The window less the strip | Centred in the region | Column in the strip |
| Flat and book (identical) | From 18 pt right of the fold to the strip | Large on the left, standing to the window's bottom | Column in the strip |
| Laptop | Text on the upright half, chooser on the flat half, from under the buttons down to the bottom margin | Centred on the upright half | Row on the flat half, 20 pt below the fold, in the same place for the text and the chooser |

- **Button column.** `WindowChrome.dockColumn(count: 5)`: 44 pt targets, 12 pt gaps (down to 8 where the strip is short), clear of the clock and every lens. The closed Duo's clock block is 174 pt tall, a tent's is at the bottom of a right strip and the top of a left one.
- **Short windows** (closed, tent, splits). The reading sheet takes about 30% of the height, and never less than a 118 pt text box.
- **Her size, flat and book.** `StoryStagingMath.spriteFrame` takes an eye-line share (0.38, default 0.5), a height share (1.1) and a head margin (5% of the height), so she is 668 pt of 669 with her eyes at about 48%.
- **Laptop.** Everything tapped is on the flat half, because a tap on the upright half rocks the phone. It is the same porcelain, with a large "Tap to continue" pad under the buttons while reading. Every page of the chooser hangs from the buttons, so a short one leaves its spare room below. The last line stays up beside the chooser; a scene that fails before its first line shows no sheet on the upright half.
- **Folding.** The sheet, the text and the chooser keep one view identity, so folding keeps the scroll position and the chooser's page.

- **Sheet.** Opaque porcelain with 22 pt top corners, docked to the bottom edge of its region and edge to edge in it. The text box stands inside with the usual margins. The art ends at the waist, and the sheet always hides the cut edge.
- **Chooser and broken scene.** The same sheet grown upward (0.35 s), with the same x, width and bottom edge: never shorter than the text box's, at most 55% of the region's height, and never above what the system puts at the top. Longer content scrolls. A laptop's sheet does not grow: the chooser hangs from the buttons on the flat half and may fill it to the bottom margin. Flat and half open like a book she stands beside the sheet, so it covers nothing (`StoryLayout.choicesFillRegion`): it is as tall as its content, up to 8 pt under the camera or to the top safe area, whichever is lower. With Reduce Motion the sheet is at its new height at once and only the contents cross-fade. The last line stays in the tree behind the chooser, unseen, so its scroll position survives.
- **Her clip.** Beside a dock strip her art is clipped to the sheet's sides below its top edge. The clip stands on a `compositingGroup`: put straight on the moving art, the system leaves it behind when a turn moves her.
- **Her chin.** Where the grown sheet would cover her chin, she rises with it: by what it covers and 8 pt, as far as her hair stays below the clock, a lens or the safe area over her, and never more than the sheet itself (`StoryLayout.spriteRise`). The rule reads her as drawn, with the scene's own zoom. At her usual size only the closed and split Duo need it.
- **Close-ups over the chooser.** Where a scene draws her so large that rising cannot clear her chin by 8 pt, as the first run does (`size 1.6`), she is eased down with the sheet to the largest size at which both her chin and her hair clear, never below her usual size (`StoryLayout.spriteZoom`). The gym keeps the scene's zoom. The size is chosen for the tallest page seen so far, however short the visit, so going between pages does not make her pump, and it is held after the chooser closes until the scene's next stage.
- **Beside the sheet.** Next to a dock strip nothing of her is drawn below the sheet's top edge, where a close-up would show the edge her art is cut at (`BesideSheetClip`).
- **Cut text.** A line or failure message longer than its box ends between half and two thirds of the way down a line, so it reads as scrolling. It may use the padding under it. Where only one whole line fits, that line stays whole and the end fades while there is more below (`PeekingText`, `LineCut.end`). Text never ends in an empty row: it ends at the line above, which fades.
- **Chooser content.** The title always shows ("Workout", or Back and the page's name). Choices are 56 pt, "Not today" and "Never mind" 44 pt. Choices stand three across only where the box holds three of 160 pt (scaled with the text size) and their gaps: a rule about width, never about posture. A list page shows at most three and a half rows, except where the chooser covers nothing, and whatever does not fit is cut between a quarter and three quarters of the way through a row (`CappedHeight.cut`), so it reads as scrolling. At the accessibility text sizes the title and the ways out scroll with the choices.
- **Two Backs.** On Routines and Quick Start there is a Back beside the title everywhere, and a round one in the dock strip where there is a strip, right under Close, where Auto stands while reading (`StoryLayout.stripBack`). It never moves with the page or the sheet. Both call `StoryChooserPages.back`, which does nothing, silently, on the first page: a Back that is fading out still takes a second quick tap. VoiceOver finds only the one beside the title, right before the page's name.

- **Text box.** A fixed height (170 pt, scaled with Dynamic Type, at most 40% of the screen), so it does not jump between lines or while typing. A longer line scrolls.
- **Typing.** The whole line is laid out at once and the part not yet typed is drawn clear (`StoryTypedText`), so no word moves to another line as it appears.
- **Sprite.** Her eyes sit halfway between the top safe area and the sheet (`StoryStagingMath.spriteFrame`). On narrow screens the art may be wider than the screen.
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
