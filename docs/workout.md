# Workout Coach (Beta)

Start **Workout Coach (Beta)** from Train, an exercise detail page, or a routine. It guides setup, counts reps from the camera, gives geometric form tips, and supports touch and voice controls. See the [exercise catalog](../PostureAnalysisApp/Workout/Exercises/ExerciseCatalog.swift) for the current exercises and doses.

Setup speech names the exercise and its active plan dose before giving placement and starting-position instructions. A quick-start uses the exercise's default dose.

Rep counts, framing checks, and form tips are geometric heuristics from a 2D camera. They are not medical, injury, or performance assessments.

## Privacy

Pose estimation and speech run on device: Apple Vision estimates the pose, `AVSpeechSynthesizer` speaks, and Speech recognition uses `requiresOnDeviceRecognition`. Camera images and microphone audio are processed in memory and never recorded, saved, or transmitted. Developer recordings can save 2D joint positions, analyzer output, and coach events, but not images or audio. The workout has no networking or analytics. Recordings stay on the phone unless shared, copied, or pulled with `make diagnostics`; see [Workout Session Recordings](diagnostics.md) for settings and retention.

## Architecture

- `Workout/Exercises` owns the catalog, stable exercise IDs, setup and guidance data, presentation metadata, and analyzer factories. All 14 current catalog entries track reps with the camera.
- `Workout/Analysis` and `Workout/Session` own geometry, framing, the pure `WorkoutSession` reducer, and `WorkoutFramePipeline`. `WorkoutCoachModel` orchestrates the reducer and effects through injectable camera, permission, speech, audio, voice, clock, and scheduling protocols. `AppEnvironment` composes `WorkoutCoachFactory` with on-device services.
- `Workout/Camera` owns capture and delivery. The picture turns by `CameraRotation`, so it is upright on a foldable iPhone in every posture and unchanged on other iPhones; a new angle pauses the set like a camera interruption (see [Foldable iPhones](foldable.md)). The tilt warning gets no pitch while the phone is half folded. `WorkoutCameraController` uses one serial queue, a 10 Hz gate, synchronous pose inference, and the 0.3 confidence floor. Its lock-protected `PendingFrameQueue` holds up to 15 frames (about 1.5 s) in capture order; one main-actor hop delivers the batch, status changes are never dropped, and only the oldest frames are dropped when the queue exceeds capacity. `deliveryDelay` lets the coach dispatch a frame at `now − delay`, its capture time. A start hold uses only the latest `.poseObserved` frame. Generation checks and `p: false` recording marks prevent frames captured before Start, Resume, or analyzer replacement from being analyzed later. Apple Vision code stays in `AppleVisionPoseEstimator`.
- `Workout/Presentation`, `Workout/Coaching`, and `Features/WorkoutCamera` derive HUD state, place tips, and render the camera experience. `Workout/Diagnostics` records developer sessions; see [Workout Session Recordings](diagnostics.md).
- The camera screen's placement is a pure `WorkoutHUDLayout`, resolved by `make(chrome:)` from the window's [chrome](foldable.md#window-chrome): its shape, safe area and hardware. It never reads the device. `WorkoutStageView` draws the preview, ghost, thresholds, skeleton, hold ring and tips for both the app and the design fixture, sizing every layer from its container.
- Classic is every ordinary iPhone. Nothing moves, and cards keep the 196 pt `bottomControlsClearance`.
- **Laptop** (`split`, 669×951, fold 455.5 to 495.5). The stage is the whole upper half, from the window's top edge behind the clock to the fold's top edge, full width, with the purple frame and edge glow around it only. Only the coaching cue pill, tips and the rep flash stay on it; the cue starts below the clock block (y 90 in the window). The flat half, from 20 pt below the fold to the bottom safe area, has three rows: the exercise name (still a button when a camera view can be chosen) with the Listening, Heard and REC chips; the large rep count with "Too hard?" beside it and Pause (110 pt) on the right, with the progress bar below and the set line under that; and one row of five 44 pt [buttons](#workout-buttons) spread over the width: Close, sound, mic, guide and skip. Only the top of the stage is darkened, behind the clock.
- **Black half text.** Laptop and book draw their text on black, so the count, state label, set and next lines use near-white (`WorkoutHUDLayout.lightText`, secondary 75%, 4.5:1 or better) and the empty progress track is `lightTrack`; other layouts keep `CameraGlass.ink`. The count fills its room (150 pt digits in laptop, 130 pt in book) and shrinks to fit, never truncates, so "15/15" and a "0:58" rest timer stay clear of "Too hard?", Pause and the title row. In book the set line and the next line stack when they don't fit on one row. A book's cards and overlay room reach the fold's 20 pt margin, or stop short of the buttons column where there is no strip.
- **Tall.** The stage starts at the window's top edge, behind the clock, like laptop; the top bar stays put and the top scrim keeps the clock readable. The glow frames the same stage.
- **Status bar.** Where the window shape isn't `.phone`, `WorkoutCoachView` asks for a dark colour scheme (`preferredColorScheme(.dark)`) so the clock and battery turn light over the camera, and pins its content light with the environment. While the guide, voice help or a "Workout complete" page (ended by hand, or a finished routine or Today's Session) is up, which covers the clock, it asks for light instead, so the clock turns dark. The preference ends with the workout. Not checkable in the simulator or snapshots; check on the Duo.
- **Book** (`book`, 951×669, fold x 455.5 to 495.5). The stage is x 495.5 to 951, the full window height, with only the cue, tips and rep flash on it; the cue starts below the clock block and the camera cutout (y 132). The left half ends 20 pt before the fold: name and chips at the top, the large count with "Too hard?" beside it in the middle, Pause (110 pt) in the lower left with the progress bar to its right. All five [buttons](#workout-buttons) stand in the right strip below the clock block, in the same places as when flat, so folding moves none of them, and the cue ends where that strip begins. Without a strip they stand in one column by the fold side (44 pt each).
- **Slim bar** (`short`, `tall`, flat `wide` and tent windows). One row at the bottom: rep count and target, a thin progress bar and Pause (56 pt), 80 pt tall with its padding and 104 pt while the set and next-exercise lines show, which is only while resting. Joint angles, when on, sit above it as a small row. Cards and "Too hard?" keep clear of the bar's tallest height plus 6 pt (110 pt), not the classic 196 pt. "Too hard?" floats at the trailing side, at about hip height, with its centre at 55% of the height; in a window with no dock strip it also clears the auto-hiding edge toolbar. Ordinary iPhones (`phone`) keep the classic rep card.
- **Dock.** Where a window has a side strip (the closed screen, flat, book, the right split and tent mode), the five [buttons](#workout-buttons) stand in it as one column of 44 pt buttons with 10 pt gaps, against the clock block (`WindowChrome.dockColumn`): 10 pt below it where it is at the top, 10 pt above it where it is at the bottom, as in a tent with the strip on the right. No button is nearer than 20 pt to a window edge, or comes into the bottom safe area. The column starts 184 pt down when closed, 134 pt flat, in a book and in the right split, 92 pt in a left-strip tent and 114 pt in a right-strip one. The five and their gaps need 260 pt of clear strip, 20 pt or more from the window's edges. A strip too short for them (no measured phone) is left empty, and they float as on a window without one. Cards start below the clock block, and in a half-open split end short of the division. The strip is a side of the hardware, so its buttons keep their places in a right-to-left language.
- **Tent** (`shortWide`, 678×466, measured on the simulated Duo). The phone stands in a V with the outer screen sideways, and no fold is reported. It uses the flat arrangement: the camera fills everything beside the strip (594×466, to the window's bottom edge), the slim bar and "Too hard?" float over it, and the buttons stand in the strip. It is read from 2-3 m, so the slim bar draws the count, hold time and rest time at 72 pt (40 pt elsewhere) without growing, with a two-arm exercise's side counts beside them. The title's box is 226×56, leaving at least 10 pt around its text. The stage is landscape, so it takes the 4:3 picture: covering it keeps the whole height and trims about 2% from each side, where the 3:4 picture would keep only about 59% of the height. With the strip on the left (turned the other way) the column moves with it, and Pause and "Too hard?" move to the left. The title sits 12 pt down, since no clock block stands across the content. The effort and bonus cards take their wide form (a split's) to fit between the top and the bar. The finish page uses the book branch (buttons left, results right, results scroll; flipped with the strip on the left). The tilt warning waits for 30° and clears under 25° ("Fold the phone a little more"); see [foldable.md](foldable.md).
- **Question cards and the toolbar.** While an effort, bonus or Too hard card is open, the side toolbar (classic and dock: guide and skip) is not drawn, so the card is never over its buttons. `EdgeToolbarVisibilityController.setSuspended` holds its state, so it comes back as it was, with a fresh three seconds if it was showing. Voice commands keep working. A split's row and a book's column stay, since their cards open beside them; the skip button's open [card](#workout-buttons) stands above such a card.
- **Long names.** The title shrinks to fit its 202 pt text width (down to 70%) instead of truncating.
- The effort, bonus and Too hard cards, the exercise chooser and the complete card open in the control half in laptop and book, never over the camera: in the flat half above the count row, or in the left half (beside the buttons column where a book has no strip). Pause stays reachable.
- Layout values place the parts (`WorkoutHUDLayout.Slots`); the screen keeps its state (`toolbarVisibility`, open dialogs) above the placement, so folding mid-set keeps the session. `placed(in:)` never changes the size its parent measures, so a stage that reaches past the safe area does not stretch the screen.
- The exercise chooser and the exercise complete card stay in the control half too (`WorkoutOverlayRoom`): the flat half of a laptop, or the left half of a book. They scroll if they do not fit, as they do in a tent, which is shorter than the complete card. On every other window they fill the screen as before. Folding with one open keeps it open and the session intact.
- Folding mid-set keeps the set going. The preview, the model, the timers and what the screen remembers stay. A fold between a layout with a place for everything (laptop, book, split) and one that flows builds the buttons and cards anew, so VoiceOver may move off a button, and an open skip card or Camera view choice closes.
- `Voice` owns speech and voice control. [Audio architecture](audio.md) documents synthesizer behavior and shared audio-session ownership. Workout-specific command phrases and parsing rules are in [Voice control](#voice-control).

## Workout settings

The Settings screen stores rest policy, preferred weight unit, start-by-holding and Joint angles in `AppPreferencesStoring`. `WorkoutCoachFactory` snapshots them when a workout starts, so changes apply to the next workout. The reducer receives those values through `WorkoutSettings` and remains independent of `UserDefaults`.

- **Rest between sets.** Exercise default uses each exercise's duration (90 seconds for shoulder press; 60 seconds for the others). A fixed choice from 30 to 120 seconds applies to every exercise. Per-side exercises still switch sides without resting, then rest after both sides. The HUD countdown and progress bar use the selected duration. The existing **Skip rest** action still starts the next set immediately.
- **Weight units.** New History weight entries and spoken mass phrases without a unit use the preferred unit. A spoken unit such as pounds or kilograms takes precedence. Saved weights retain their recorded units and are displayed as recorded; changing this setting never converts existing records.
- **Start by holding position.** Automatic start is enabled only when the global setting and the exercise both allow it. With it off, the start position never starts a set; the user can tap play or say "start". The ready status names those choices, and exercises such as air squats that already opt out keep their existing behavior.
- **Camera & framing.** Camera tilt compensation, the horizon line, alignment targets, and feedback refresh rate use the same preferences in Settings and the live-check gear menu.

## Self-reported and timed exercises

The coach supports self-reported sets (`ExerciseTracking.selfReported`) and timed holds (`ExerciseDoseUnit.seconds`) for future exercises, but none of the 14 catalog entries uses either path; tests use fixture definitions.

- **Self-reported sets.** These exercises do not use a camera analyzer, wait for framing, show the ghost or the live skeleton, or count reps. Start by tapping Start or saying “start”. When the set is done, tap **Done**, say “done”, or say “next set”. While the voice-command list is open, “done” only closes it. The coach records the configured target, including a target adjusted in the exercise target editor or a Saved Set. Adjusting the count for a single set comes with the confirmation card in the Today's Session flow.
- **Timed holds.** Set targets use seconds in the same `targetReps` and `autoCompleteReps` fields used for rep targets. Tap Start or say “start” to begin the timer. The coach announces five seconds remaining when the hold is long enough for a countdown, then announces completion. Pause and resume preserve the remaining time; restart resets the timer. Done or **Next set** ends the hold early and records the seconds held. Only the timer or Done ends a hold, even for a camera-tracked one: rep events never complete it.
History stores timed sets with `reps: 0` and the held duration in `seconds`; summaries show seconds separately, so holds do not increase rep totals. Older records without `seconds` still decode as rep-based sets.

## Guidance

`ExerciseGuide` is the shared movement description: it supplies guide steps, Read Aloud text, start instructions, threshold descriptions, and motion keyframes. `FigureShape` adds body changes such as torso pitch, stride, hip lift, and shoulder lift. The guide and ghost use the same resolved samples.

`WorkoutGhostGeometryTests` requires a solved top hip angle of at least 175° for the supine bridge ghost across tested proportions, foot distances, and facing directions.

- **Guide.** The first-use sheet appears before camera permission is requested and is remembered per exercise (`workoutCoach.guideSeen.<id>`). Its figure loops through start, working, and return poses; **Start Workout** or swiping down continues to setup. **Read Aloud** speaks the steps. Reduce Motion shows start and top poses side by side. The camera toolbar reopens the guide; capture stops while it is open, and an active set remains paused after returning.
- **Ghost.** The translucent figure shows through setup, Ready, and rest; a Saved Set previews its next exercise during rest. It loops at the ideal framing position before tracking begins (in a tent, between the title and the bottom bar where at least 160 pt is left there, and otherwise in the whole picture; a fitted figure follows the user wherever they are), fits the user after 0.6 s of steady tracking, and returns after 1 s without needed tracking. Each glide takes 0.4 s. Reduce Motion shows still start and top poses without gliding. `WorkoutGhostGeometry` builds it and `GhostCalibration` fits it. Every Ready-valid pose must calibrate; size from Ready-guaranteed joints or a fallback, and let optional joints refine but never suppress it ([exercise guidance invariant](../AGENTS.md#workout-exercise-guidance)).
- **Side-body figures.** Ready needs one side's shoulder, hip, knee, and ankle for body sizing. A two-bone solver places knees from hip, ankle, thigh, and shin lengths; stride adds the rear leg. Tracked elbows and wrists refine arm lengths, with a leg-scaled guide arm as fallback. Near limbs use the guide's left labels and a split-stance rear leg uses right labels, even when Vision tracks the user's right side.
- **Sit-to-stand figure.** It starts seated and draws a seat line below the start-pose hips. The ghost sizes from shoulder-to-hip length and estimates knees along the visible hip-to-ankle line. Ready requires both shoulders, hips, and ankles; knees are optional. Other exercises draw no seat.
- **Bridge figure.** The supine figure places the head, shoulder, and planted ankles on a floor line; `hipLift` raises the hip and the two-bone solver places the knee. Ready requires shoulder, hip, knee, and ankle on one side. The ghost anchors at the shoulder and ankle, solves the top from torso, thigh, and shin lengths, and uses the nearest reachable knee configuration if the lengths cannot close. It interpolates from the exact Down pose; the near-side labels use the guide's left joints. Only this figure rotates its head along the nose-to-neck direction.
- **Shrug figure.** `shoulderLift` raises both shoulders and the neck by the lift × upper-arm length while the nose and hips stay fixed; the arms hang from the raised shoulders. The ghost maps relaxed shoulders to the user and lifts shoulders and arms in the user's upper-arm lengths. Ready and calibration still require only both shoulders and guide metrics; other exercises have no lift.
- **Figure bounds.** `ExerciseDemoFigureView.bounds(for:cameraView:)` includes the canvas, resolved keyframes, interpolated samples, head, and dumbbells. The guide and ideal ghost aspect-fit the bounds so wide or long poses stay visible.
- **Auto-start and hold ring.** When enabled for the exercise and preference, holding its start position for 1 s starts the set; after rest, only once the timer ends. Start by voice or touch always works. During timed start, the **Hold** ring fills over 1 s beside the body at chest height, outside the widest visible joint on the roomier side. Releasing hides it; the set starts on the frame it fills.
- **Threshold lines.** The analyzer's Start/Top checkpoints are shown on short segments. The upcoming checkpoint is bright and dashed, the other dim; reached segments turn solid (cyan Start, green Top). Lines follow each analyzer's locked reference, so see the exercise rule for when they can move.
- **Phone tilt.** While capture runs, `CoreMotionTiltMonitor` checks forward/back lean at 10 Hz. More than 15° for 1 s shows and speaks a warning (at most every 30 s); it clears below 10°. It is advisory and never blocks a set.
- **Joint angles.** A switch in Settings under Workout, off by default and read when a workout opens (the key is still `workoutCoach.showMeasurements`, so a choice made with the old ruler button is kept). During a workout it shows each arm's live height ratio, elbow angle, and zone (↓ bottom, ↑ top, ◌ between), the weight and the last rep's form readings. The last-rep line shows `↓` Top-to-Start lowering time, `Δt` Top-line timing gap, `Δh` largest height gap on the way up, `ext` lower peak elbow angle, and `torso` sideways drift from set start.

Analysis uses unmirrored pixel geometry. Only the overlay is mirrored for the selfie preview, then smoothed. Preview and overlay share aspect-fit bounds through `CoordinateConverter`.

## Saved Sets

A **Saved Set** is an ordered sequence of exercises, each occurrence with its own sets and reps, for example "Upper Body: Floor Press 2 × 10, Row 2 × 10 each arm, Shoulder Press 2 × 8–10". In the app, "set" still means a group of reps within an exercise.

- **Storage.** `SavedExerciseSet` and `SavedExerciseSetItem` are pure Codable types. Each item has its own UUID, so the same exercise can appear more than once. Items store the exercise by stable `ExerciseID`, not its name. `SavedExerciseSetEntity` (SwiftData, in the app's model container) stores the items as JSON, which keeps their order, so Saved Sets survive restarts. If an exercise is no longer available, the set shows "Needs attention" and runs the rest; nothing is removed silently.
- **List.** Saved Sets show their exercise count and an actions menu. **Create Routine** opens the editor.
- **Editor** (`Features/RoutineEditor/RoutineEditorScreen`): name; add, remove, and drag to reorder exercises; steppers for each occurrence's sets and rep range; Save, Duplicate ("<name> Copy" with fresh ids), and Delete with confirmation. These overrides apply only in that Saved Set, for that workout.
- **Duration estimate.** `RoutineEstimator` counts 60 s setup once; each item's midpoint reps at 4 s each, doubled for per-side exercises; 10 s per set to switch sides; and rest between sets. Each next exercise adds the finished exercise's rest plus 15 s to get framed. Fixed rest is clamped to 30–120 s. Unknown exercises are skipped.
- **Running one.** The session follows a `WorkoutPlan`, where each occurrence overrides the exercise's sets and reps (`ExerciseDefinition.withTarget`).
  - The HUD shows "Exercise 3 of 5".
  - Finishing an occurrence's last set records it as completed and starts the normal rest with the next exercise already selected: "Shoulder press complete. Up next: hammer curl, 2 sets of 10. Rest up." The HUD shows "Up next: Hammer Curl · 2 sets × 10 reps".
  - When rest ends, the coach repeats the next exercise's name and active dose with its placement and starting-position setup. Counting waits for "start", Start, or holding its start position. The first time an exercise appears, its guide opens.
  - An exercise that appears again later counts its own sets. When the next occurrence is the same exercise from the same camera view, such as a shallow floor then its full-range sample in Today's Session, it keeps its framing and can count at once.
  - A bonus set (`WorkoutPlanItem.isBonus`) is inserted right after its item while the workout runs, with one set of one rep or five seconds, and is set up like any occurrence, with no rest. The HUD reads "Bonus" for it instead of an exercise number, the saved entry is named "Bonus: <name>", and a bonus nobody did anything in leaves no entry. **Another Round** drops it. See [Bonus reps](adaptive-training.md#bonus-reps).
  - In Today's Session, an accepted easier swap inserts after the main item without rest; any prescribed harder sample remains after the swap. **Another Round** removes inserted easier-swap items along with bonuses, restoring the prescription for the new round.
- **Skipping.** Tap the skip button and choose **Skip to next exercise**, or say "next exercise", "skip exercise", or "skip this exercise" (destructive, so it must be said on its own) to move to the next occurrence. Any sets finished there are kept, and the occurrence is recorded as skipped rather than completed.
- **Changing exercise.** **Switch exercise**, on the skip button's card, opens the existing chooser, which warns that choosing another exercise leaves the Saved Set and skips the rest of it. Naming an exercise directly mid-set asks you to use "next exercise" or "change exercise" instead.
- **Completion.** After the last occurrence, the completion card lists each occurrence: its sets and reps, "Skipped" (with any sets done first), or "Not reached". **Another Round** runs the whole Saved Set again, and the end-of-workout summary lists the same.

### Starter routines

Starter routines are read-only built-ins with fixed routine and item UUIDs. The list shows them under **Starter routines** after the user's routines and **Create Routine** tile. Open one to start it. **Duplicate to Edit** opens a fresh draft named "<name> Copy"; saving creates a user routine, and cancelling stores nothing. A starter routine cannot be edited or deleted directly.

The Up Next override wins first. Never-run starter routines are candidates only when the user has no routines of their own. Starter routines that have been run rotate with the user's routines. If no candidate remains, Up Next falls back to the never-run starter routines in catalog order. With no user routines, never-run routines come first in creation order, then routines rotate by least recent completion.

Each starter routine has one set per exercise, one to three exercises, and an estimate under seven minutes including a 60 s cooldown allowance. `BuiltInRoutinesTests` enforces this cap. The current starter routines:

- **Upper Body**: Push-Up 1 × 8 → Dumbbell Row 1 × 8 each arm → Shoulder Press 1 × 8.
- **Chest & Arms**: Push-Up 1 × 10 → Hammer Curl 1 × 10 → Triceps Extension 1 × 10.
- **Lower Body**: Air Squat 1 × 10 → Stiff-Legged Dumbbell Deadlift 1 × 8 → Dumbbell Rear Lunge 1 × 5 each leg.
- **Shoulders & Arms**: Shoulder Press 1 × 8 → Lateral Raise 1 × 8 → Hammer Curl 1 × 10. The estimate is 344 seconds.
- **Back & Posture**: Dumbbell Row 1 × 10 each arm → Dumbbell Shrug 1 × 15. It has two exercises on purpose. The estimate is 285 seconds.
- **Legs & Glutes**: Air Squat 1 × 10 → Stiff-Legged Dumbbell Deadlift 1 × 8 → Glute Bridge 1 × 10. The estimate is 322 seconds.

## Workout history

Ending a workout saves it automatically: End Workout on the completion card, End and then Done, or closing the camera screen after finishing a set. A workout with no finished set saves nothing.

- **Storage.** `WorkoutRecord` (pure Codable, built from the session by `WorkoutRecord(session:startedAt:endedAt:)`) is stored by `WorkoutRecordEntity` (SwiftData, entries as JSON). Workouts run from a Saved Set also store that set's UUID as `planID`; individual exercise workouts leave it nil.
  - The record has the start and end time and, for a Saved Set, its name.
  - Each entry is one exercise (or one Saved Set occurrence, marked completed or skipped) with its sets: reps, the L/R side for per-side exercises, and the weight.
  - The exercise's name is copied, so history still reads well if the exercise changes.
- **Weights by voice.** Mid-set, say "my weights are 17.5 pounds", "add weight seventeen point five pounds", "weight 8 kilograms", or for bands "using the red band" (red, yellow, green, blue, black, purple, orange, gray, light, medium, or heavy).
  - The coach confirms out loud ("17.5 pounds."), the Heard chip shows "Weight 17.5 lb", and the HUD shows the weight beside the set count.
  - The weight applies to the current set and carries to the next ones until changed. Bodyweight exercises reply that they don't use weights.
  - `WeightPhraseParser` reads digits ("17.5") and number words ("seventeen point five", "twenty two and a half"). A mass needs a unit and "weight", "weights", or "using" before the number, with only number words between, so other numbers never set a weight.
  - Speech recognition often writes "weight" as "wait", so "wait", "weigh", and their forms count as weight words too ("wait 17.5 pounds" sets a weight). While a number follows "wait" with no unit yet, nothing runs. "Wait" on its own pauses only after 1 s of quiet (`VoiceCommandParser.weightSoundAlikeSettleTime`), in case a weight is coming. Pausing longer than that between "weight" and the number still pauses the set. A spoken weight waits for the transcript to settle, so "17" doesn't fire before "point five".
- **Weights** (`WorkoutWeight`) are per dumbbell and per set: a value in the unit given (shown as lb or kg), or a band's name for band exercises (`ExerciseDefinition.equipment`). Bodyweight exercises (squats, push-ups) take no weight.
  - During a workout, the weight in use is recorded with each finished set and carries to the next sets of that exercise until changed. The HUD shows it beside the set count.
- **History screen.** Open Workout History from Progress or the recent-workout card on Train. Workouts appear newest first; swipe to delete.
  - Each workout shows its sets. Tap a set's weight (or **Add weight**) to enter or change it per dumbbell in lb or kg, or name the band.
  - **Also for the later sets** copies it to the rest of that exercise. **Remove Weight** clears it.

## Workout buttons

Every Duo posture and every ordinary iPhone shows the same five (`WorkoutHUDLayout.Control`): **Close** (End workout), **Sound** (the coach's voice), **Mic**, **Guide** and skip (**Next set and more**). Classic has the first three in the top bar and Guide and skip in the side toolbar; a laptop has all five in one row; where a window has a side strip they are one column in it.

A tap on the skip button (the fifth) opens the ways on as rows of one card beside it. Only those that apply now are there, the first one nearest the button:

| Choice | Shown |
| --- | --- |
| Next set | While a set is in progress, and while resting |
| Skip to next exercise | While following a Saved Set |
| Switch exercise | When there is more than one exercise |
| Restart set | While a set is in progress |

The button is off only when none applies. The card (`WorkoutSkipCard`) has one outline with thin dividers between its rows, icon and words to the left, and a small pointer on its edge at the skip button's centre. It opens toward the picture: left of the side toolbar or a right strip, right of a left strip, and in a laptop above the row with the pointer on its bottom edge. The card's edge stops at a strip's edge, so only the pointer reaches in. The pointer follows the button when the card has to slide away from it and keeps off the rounded corners; in a tent Pause holds the card just above the button's middle, so the pointer leans down at it. A laptop's Pause stands over the skip button, so there the card ends short of Pause and the pointer sits at its right end, leaning toward the button.

Every row is at least 44 pt high and tappable across the card, which is no wider than its words. The card keeps 20 pt from the window's edges and clear of the hardware, the fold, the title and Pause; it may lie over "Too hard?" and the cue. At large text sizes the labels wrap, the icon moves above its words where a word would otherwise break, and the rows scroll where they are taller than their room (`WorkoutHUDLayout.skipCardPlacement`). The card grows out of the button's side in one piece; with Reduce Motion it fades.

While it is open the other workout buttons (Close, sound, mic and Guide) stand back at 35% and VoiceOver cannot reach them. It closes on a second tap of the button, a tap anywhere else (which does nothing more, a faded button included), a choice, a fold or turn, a card, chooser, sheet or finish screen opening over the camera, nothing being left to offer, and by itself after 6 s of active time. The set keeps counting while it is open, the rows follow the set, and one that no longer applies does nothing. The side toolbar does not auto-hide while it is open.

VoiceOver reads the button as "Next set and more", expanded or collapsed. Opening moves focus to the first choice, the escape gesture closes it, focus returns to the button, and it does not close by itself. Nor does it under Switch Control.

Voice commands are unchanged: "restart set", "change exercise" and "next exercise" still work. Joint angles are a switch in Settings.

## Workout complete at the fold

`WorkoutCompleteLayout` (a pure value, like `StoryRatingLayout`) places the results and the actions. Half open like a laptop, the results (check mark, title, stats, exercise list) fill the upper half below the top inset and end 20 pt above the fold; they scroll only when the list is long, and the check mark shrinks first (120 pt down to 48). Below the fold, 20 pt past it, Done (bigger) and View in history are two full-width buttons, with Close in the top-right corner. Half open like a book, the results sit right of the fold and clear of the dock strip, and the buttons and Close (top-left, the buttons below the camera cutout) fill the left half. Without View in history, Done fills the space. A tent takes the book page with no fold: the buttons take the left 38% and the results the rest, flipped with the strip on the left. Every other shape keeps the one page, where Close moves down if it would sit on the clock. The scroll view is the same view in every shape, so folding keeps its position and never dismisses the screen. On an ordinary iPhone a long exercise name shrinks to fit one line and takes a second only when that is not enough, and as many as it needs in a foldable's columns or at accessibility text sizes.

## Session state machine

Phases: `choosingExercise`, `framing`, `ready`, `exercising`, `paused(user | background | interruption | inactive)`, `resting`, `changingExercise(previous)`, `exerciseComplete`, and `ended`.

- **Entry.** Train quick-start tiles, Library exercise details, and routine details start the camera with the selected exercise or plan. Exercise detail lets the user adjust sets and reps; the values are remembered on this phone (`ExerciseTargetStore`, with Reset to Default; the built-in definition never changes). `choosingExercise` remains for a session started without an exercise.
- **Completion.** When a standalone exercise's last set finishes, a card fades in over the camera (instantly with Reduce Motion). It shows "<Exercise> complete", this round's reps per set and in total, and anything else done in the workout. Its buttons are **Another Round**, **Choose Exercise** (shown when there are other exercises), and **End Workout**. The coach says the same choices: "Say another round, change exercise, or end workout", or "Tap Another Round, Choose Exercise, or End Workout" without voice. A completed Saved Set shows the full workout summary screen.
- **Changing exercise.** Saying "change exercise" or choosing **Switch exercise** from the skip button's card enters `changingExercise` and shows an exercise chooser over the camera, with each exercise's sets and how many are done. Pick one by voice or tap, or cancel to return to where you were. Picking another one mid-set asks "Discard this set's N reps?" when the set has reps.

Tracking reliability is a separate input. While exercising and unreliable, counting is suspended without changing phase. Framing guidance is spoken once per loss, and counting resumes automatically.

| Command | Behavior |
|---|---|
| Start | From framing or ready, begins the set; counting still waits for reliable tracking. From paused, resumes. From resting, starts the next set. Holding the start position for 1 s does the same while ready, and after rest once the timer ends. |
| Pause | Pauses only while exercising. Elsewhere it changes nothing and gives a short spoken hint. |
| Resume | Acts only from paused. Harmless while exercising. |
| Restart set | Resets the current set's reps and starts a fresh analyzer. Nothing else changes. |
| Next set | While exercising or paused, completes the set and rests. From resting, starts the next set. After the last set, the exercise is complete. |
| Change exercise | The chooser selects another exercise. It discards an in-progress set (finished sets are kept per exercise; returning picks up at the next set) and clears the analyzer, smoothing, threshold lines, readings, and feedback, including any tip and the coaching history. The first time an exercise is chosen, its guide opens. |
| Another round | After the last set, does the same exercise again from set 1. Earlier rounds stay in the summary. Elsewhere it changes nothing and gives a short hint. |
| End | Asks for confirmation when tapped mid-workout, with **Keep Going** first. The message (`WorkoutEndNotice`) says what is saved: finished sets, plus the reps or held seconds of the set under way. It also names what is not: a self-reported set not marked done, an unanswered "How was that?" question, and unfinished plan exercises. A calibration sample saves nothing. Then stops the camera, restores other audio, and shows a summary with Done and View History actions. From a standalone exercise's completion card, End Workout returns to Train because the card already showed the results. |

Backgrounding the app or locking the phone pauses an active set with the matching reason and stops the camera and microphone. On return the set stays paused, and the coach says "Paused. Say resume when ready." (or "Tap Resume" without voice control). Camera and audio-session interruptions pause the same way.

When the app is only inactive (Notification Center, Control Center, the app switcher, Siri, a full-screen call, a permission prompt), an active set pauses and **resumes by itself** on return, with no countdown. Meanwhile no reps count, a timed hold and the rest timer stand still (a rest keeps all its remaining time), a start position doesn't begin a set, the coach stops speaking, and voice commands other than markers are ignored. The camera may keep running. A user pause stays a user pause. If the app then goes to the background or an interruption arrives, that reason replaces the inactive one and the set waits for "resume"; time in the background counts toward a rest as before. The introduction waits until the app is active.

Stale events are dropped. Every analyzer instance carries an epoch, and the session ignores reps from replaced analyzers. Camera events carry a generation, so results from an old capture start are discarded.

## Camera views

Only an exercise with multiple camera definitions can follow stance or be locked. Dumbbell Shoulder Press, Hammer Curl, Air Squat, and Sit-to-Stand have both front and side-on definitions, and Push-Up has floor and side-on definitions. The table lists all 14 camera-tracked exercises. For standing exercises, **Front** means facing the phone and **Side-on** means profile to it. **Floor** and **Lying side-on** are dedicated camera placements.

**Auto** reads the body's stance from pixel geometry, ignoring landmarks below 0.3 confidence. With both shoulders and a hip visible, it compares shoulder width with torso length: a ratio of 0.5 or more is facing, 0.3 or less is side-on, and the range between is unclear. Without a usable hip, it compares shoulder width with the longest visible upper arm: 0.75 or more is facing and 0.4 or less is side-on. With one shoulder, it accepts side-on only when a hip or elbow is also visible and the shoulder is inside 10% margins on all image edges. A new stance must hold for 1.0 s before Auto changes views.

An unclear or opposite stance lasting 0.2 s marks a turn. Framing doesn't wait for that: from the first unclear or opposite reading until the turn clears or reaches its cap, a frame that meets any of the exercise's views' required joints keeps tracking reliable, so counting continues while neither view sees the whole body. A view change keeps framing's reliability and its 0.3 s grace, so a joint still hidden as the new view takes over doesn't stop counting. In Auto, turning delays setup guidance and the in-set “I can't see you” prompt for at most 3.0 s; the turn state clears after the prior stance or an absent-body reading holds for 0.3 s. The cap counts from the first unclear or opposite reading, 3.2 s in all, even when those readings come and go. A new turning episode, with a fresh budget, starts only after 0.3 s of steady settled readings, so a ratio flickering at a threshold can't keep framing alive. Within an unspent episode, fresh evidence can still confirm a turn, and 0.3 s without a body clears turning. An absent body is a tracking loss, not a turn: walking out of view still brings back normal framing guidance, and the in-set prompt follows its 0.5 s grace period. A shoulder-width-to-torso ratio between 0.3 and 0.5 stays unclear, so a three-quarter stance does not flap between front and side-on.

The per-exercise preference is **Auto**, **Front**, or **Side-on**. Set it with “side view” / “side-on view” / “side on”, “front view” / “front on”, or “auto view” / “automatic view”; tap the workout title; or choose Camera setup on the Exercise Detail screen. The choice is saved on this phone and loaded again after relaunch.

An automatic change says “Side-on view.” or “Front view.” during framing or Ready. Automatic changes are silent while exercising and resting. A voice selection has a lock or Auto confirmation outside an active or paused set. The HUD title tag shows “Side-on” when Auto has selected the alternate view, and “Front, locked” or “Side-on, locked” for a lock. Auto in the usual front view has no tag. An exercise with a floor view says “Floor” in place of “Front” in these lines and tags.

Changing views starts a fresh analyzer for the new geometry, warmed from the frames that confirmed the turn. A rep started right after the switch counts. A shoulder press past the top carries across a turn the same way as a curl: from the front, the arms that reached the top carry, and the press counts there once both arms are back at the Start; side-on, it carries from the front only if both arms had reached the top. An air squat that reached the Squat line carries too, and counts once the new view sees you stand. A sit-to-stand that reached Stand from a low enough seat carries, and counts once the new view sees you sit. A push-up changes views mid-set only by voice or tap; one that had reached Down carries, and counts once the new view confirms Up. A curl that reached the top before a turn counts when it's lowered in the new view: the old view hands its uncredited attempt to the new analyzer, which credits it once, on a live frame, after confirming the start with its own thresholds. If the curl was lowered while the new stance held, it counts on the first frame after the switch. From the front, every arm past the top carries, including one hidden by the turn, unless counting stopped after it was last seen. Side-on counts the near arm for both sides, so a far arm's carried curl counts there only when it completes a pair (the near arm already credited in that pair); otherwise the near arm's next curl completes it. Side-on, the tracked arm's curl carries to each front arm the new view has already seen. A curl that hadn't reached the top may still be lost, and so may an arm the new view never saw before counting stopped. One arm's lone credit at a turn is still dropped when the arms are evened. Form tips wait until the turn ends. The current phase and counted reps stay. For exercises that are not counted per side, the reducer equalizes the left and right totals to the displayed count. Per-side exercise totals stay separate. A camera view keeps the same exercise identity, so adaptive training, routines, and workout history still refer to the same exercise.

| Exercise | Supported camera view(s) | Missing view and reason |
|---|---|---|
| Dumbbell Shoulder Press | Front and Side-on | — |
| Lateral Raise | Front | Side-on is not supported because the arm moves toward the camera from that stance. |
| Hammer Curl | Front and Side-on | — |
| Band Triceps Extension | Side-on | The hands hide behind the head from the front. |
| Air Squat | Front and Side-on | — |
| Sit-to-Stand | Front and Side-on | — |
| Dumbbell Row | Side-on | From the front, the row moves toward the camera. |
| Stiff-Legged Dumbbell Deadlift | Side-on | From the front, the movement goes toward the camera. |
| Dumbbell Rear Lunge | Side-on | From the front, the step and return go toward the camera. |
| Glute Bridge | Lying side-on, with the phone upright at floor level | The movement is lying side-on; a standing front or side-on view does not apply. |
| Dumbbell Shrug | Front | The front view keeps both shoulder and arm chains visible to compare the lift. |
| Push-Up | Floor (the phone in front, facing the head) and Side-on (the phone upright on the floor beside you) | — |
| Wall Push-Up | Side-on | The wall blocks a front view. |
| Incline Push-Up | Side-on | The support surface blocks a front view. |

**Push-Up chooses its view during setup only** (`ExerciseDefinition.choosesViewAtSetup`), because nobody turns around in a plank. The floor view takes the place of a front view. Auto follows the stance during framing and Ready: facing picks the floor view and side-on picks the side view. While the stance reads as the other view but hasn't held for 1.0 s, the start position doesn't count as held, so a set can't start just before the view changes; the hold begins again once the stance settles. Once a set starts, the stance is not read again until the coach is back in setup, including during rest. If rest ends in setup and you stand up facing the phone, Auto may switch to the floor view and switch back when you're in a side-on plank again. Nothing is treated as a turn: framing keeps to the active view's joints and setup guidance is not delayed. A spoken or tapped choice still applies at any time. The HUD and spoken lines call the floor view **Floor**; the view menus and the “front view” command still say front.

## Framing

`FramingEvaluator` uses each exercise's required joints. For shoulder press and hammer curls from the front those are both shoulders, elbows, and wrists at confidence ≥ 0.4; side-on, one arm's shoulder, elbow, and wrist are enough. Hips aren't required, so users can stand closer for steadier tracking; when visible, they still help center the left/right guidance.

- Tracking becomes reliable after the required joints stay visible for 0.6 s. It becomes unreliable after they are missing for 0.3 s.
- Guidance, in order: step into view; step back until both arms and shoulders are visible; leave room above the hands; step back to leave room for the full arm span; move a little left or right.
- Headroom for the press: the top shoulder's y minus 1.05 × the longer measured arm length (upper arm + forearm, in pixels) must stay at least 2% of the image height inside the frame.
- Side room uses the measured arm length at each shoulder. The shoulder must be at least the configured arm-length multiple plus 2% of the image width from the nearest edge. Lateral raises use 1.1 arm lengths to fit the raised wrist and dumbbell; other exercises skip this check.
- Left/right guidance is worded relative to the user. It is derived from unmirrored x, where the front camera's x grows toward the user's left, with a ±17% center tolerance.
- Guidance is spoken after it holds for 1 s. The same line repeats at most every 20 s.

## Joints past the frame edge

Apple Vision stops reporting a hand or foot once it leaves the image. During a set, the coach can estimate a wrist from its elbow, an elbow from its shoulder, an ankle from its knee, or a knee from its hip. Only the exercise's focus joints can be estimated. The parent must still be observed at confidence 0.4 or higher, and estimates never build on other estimates. Thresholds live in `OffscreenJointConfiguration`.

An estimate needs all four conditions: the joint is missing; its last seen point was within 8% of an image edge; its last movement wasn't away from that edge by more than 1% of the image dimension; and no more than 1.5 s has passed since it was last seen. Joints resting on the floor skip the movement check. A hand hidden behind the head in the middle of the image is never estimated.

By default, the joint follows its limb using the last observed parent-to-joint vector. If that point falls short of the 8% edge band, the vector turns by the smallest angle that reaches it, up to 35°, without changing its length. A planted joint stays at its last observed point while its parent remains within 1.25 times the longest observed bone.

Estimates feed framing reliability and counting during a set, so a hand that leaves the top at lockout keeps the rep alive and the coach doesn't say it can't see you. Walking out of frame still pauses counting as before, because the elbows and knees leave too. Estimates never affect framing before the set, Ready, the ghost, the live skeleton, or posture analysis. A rep that uses an estimate still counts but raises no form cue.

## Shared rep tracking

Analyzer rules use unmirrored geometry. A checkpoint is confirmed only after that rule's required consecutive samples; readings between its thresholds keep the last confirmed checkpoint. A rep starts at its listed start position, reaches the counted end, and returns to start. Each rule gives its thresholds, sample count, and minimum duration. Unless a rule says otherwise, a frame gap over 0.28 s rejects the active attempt; a pause or tracking loss also resets counting. Floor push-ups have a separate bottom-shoulder dropout bridge.

`WorkoutSession.repCount` is the smaller of the left and right totals. One-side-at-a-time exercises run left then right without rest, and rest after both; whole-body and paired movements credit both totals so one rep advances the displayed count. Hammer curls track each arm independently and display the smaller total. Wall and incline push-ups share `PlantedPushUpAnalyzer`: a gap over 0.28 s clears the cycle, locked ruler, recent arm-length samples, form state, and threshold lines before reacquisition.

## Shoulder press rep rule

The press can be filmed from the front or [side-on](#side-on). From the front, it uses pixel geometry and an independent hysteresis tracker per arm. The front thresholds live in `ShoulderPressConfiguration` and are prototype heuristics to tune on device.

- Signals: `h` = wrist height above the shoulder in that arm's own length (upper arm + forearm), and the 2D elbow angle.
- The ruler is the moving arm itself, so the rule is the same at any distance and for any body proportions, and it never needs the hips. Each arm's ruler is its longest measured length over the last second, which resists momentary foreshortening when an arm points toward the camera.
- Start when `h ≤ 0.6`, elbow ≤ 115°, and the forearm points up (wrist above elbow). Top when `h ≥ 0.8` and elbow ≥ 140°. For a straight arm `h` is the sine of its elevation, so the top needs a straight arm at least about 53° above horizontal and side raises don't count. Each checkpoint needs 2 consecutive 10 Hz samples.
- Locked reference: while an arm sits at the start, its smoothed shoulder height and ruler are refreshed. Once the arm leaves the start, they're locked until it returns, so shoulders lifting during the press don't move the target. Stepping closer or farther between reps re-measures at the next start. A lock held longer than 6 s is dropped, and so are locks after a tracking gap.
- History: the first prototype measured `h` in torso lengths (shoulder midpoint to hip midpoint), with thresholds of 0.25 and 0.55. The standard start never registered as the bottom, and the torso ruler depended on hip detection and drifted with the shoulders. It was retuned and then replaced by the arm ruler.
- The guide's own demonstration reads `h` 0.38 / 82° at the start and 0.96 / 164° at the top. `ShoulderPressAnalyzerTests` checks this rule end to end (see [Automated validation](#automated-validation)).
- A rep counts when both arms reach the top within one cycle and both return to the bottom, and the cycle took at least 0.8 s.
- Movement done out of view never counts.
- The set announces "You're in the target range" at 8 and completes automatically at 10. Other reps are not spoken.

### Side-on

Side-on tracks the arm nearer the phone, chosen by `NearArmSelector` as for [hammer curls](#hammer-curl-rep-rule), and credits each rep to both side totals. Thresholds live in `ShoulderPressSideConfiguration`.

- Signal `s` is the wrist's height above the shoulder divided by the longest of the last 10 forearm measurements. The forearm stays upright through a press, so it keeps its full length in the picture.
- Start when `s ≤ 1.25`, elbow ≤ 115°, and the forearm points up. Top when `s ≥ 1.7` and elbow ≥ 140°. An arm is about 2.13 forearms long, so these are the front view's 0.6 and 0.8 arm lengths. Each checkpoint needs 2 consecutive samples.
- Shoulder height is smoothed, and with the ruler it's locked while the arm is away from the Start. A lock held longer than 6 s is dropped, as from the front; the attempt carries on, so a slow press still counts.
- A Start-to-Start cycle under 0.8 s is rejected as too fast. A gap over 0.28 s or a near-arm switch drops the active attempt and rebuilds the ruler, lines, facing, and form baseline.
- Which way you face comes from the nose or, without it, from an elbow at least 0.3 forearm lengths in front of the shoulder at the Start. The first clear reading holds until a gap or arm switch. The lean isn't judged before it.
- A press carried from the front counts side-on only if both arms had reached the Top.
- The guide's demonstration reads `s` about 0.2 at the start and 2.1 at the top. `ShoulderPressSideAnalyzerTests` count it at ½× and 2× speed with each arm segment ±15%.

## Lateral raise rep rule

Lateral raises are filmed from the front. Each arm has its own hysteresis tracker, but one rep counts for both arms only when both reach the Top within one cycle and both return to Start. Thresholds live in `LateralRaiseConfiguration` and are prototype values to tune on device.

- Signals: `h` = wrist height above the shoulder in that arm's own length (upper arm + forearm), and `o` = sideways wrist distance from the shoulder in the same ruler. The ruler is the longest measured arm length over the last second.
- Start when `h ≤ −0.75`. Top when `h ≥ −0.2` and `o ≥ 0.75`. The outward-distance condition rejects a front raise whose wrist projects close to the shoulder. Each checkpoint needs 2 consecutive 10 Hz samples.
- Setup requires room for the upcoming raised span: each shoulder stays at least 1.1 measured arm lengths plus 2% of image width from the nearest edge. This leaves room for the wrist and dumbbell before Ready.
- Each arm locks its smoothed shoulder height and ruler at Start. The line can refresh at the initial Start or at a deeper hanging rest (`h ≤ −0.9`); a near-threshold return does not move it. A lock held longer than 6 s is dropped, and a tracking gap clears trackers, references, and rulers.
- Each rep takes at least 0.8 s.
- A confirmed return to Start ends the form attempt on that same sample. The extra settling samples are used only to establish the initial form baseline.
- The guide demonstration reads `h` and `o` about −0.996 / 0.087 at the hanging start and −0.065 / 0.995 at the raised top. It counts exactly one rep per loop at ½× and 2× scale, with both arm segments ±15%, and when either move duration changes by ±15%.
- "Raise to shoulder height" follows an attempt that rises at least 0.25 but misses Top. "Raise both arms evenly" follows a Top timing gap over 0.3 s or a height difference over 0.25 on the way up. "Keep your shoulders down" is continuous while both wrists have `h ≥ −0.4` and the nose-to-shoulder gap shrinks by more than 0.12 shoulder widths. "Keep your arms long" follows a top elbow angle under 140°. "Keep your torso centered" follows sideways shoulder-midpoint drift over 0.12 arm lengths from the start and requires visible hips.
- Reminders: "Lead with your elbows.", "Lower slowly.", and "Brace your core." The motion envelope allows about 1.1 arm lengths outward, 0.3 above, and 1.0 below.
- The set completes automatically at 10. There is no target-range announcement.

## Hammer curl rep rule

Hammer curls are filmed from the front. Each arm counts independently, so curls can alternate or move together. The HUD shows `L n · R n`; its count is the smaller side total. Thresholds live in `HammerCurlConfiguration`.

- Signal: `r` = the wrist's height above its elbow, in that arm's upper-arm length. From the front, the upper arm hangs nearly vertical, so it's a steady ruler at any distance, while the forearm swings toward the camera and looks shorter. The ruler is the longest upper arm over the last second.
- Start when `r ≤ −0.6` (hanging straight). Top when `r ≥ 0.25` (wrist well above the elbow). Each checkpoint needs 2 consecutive 10 Hz samples.
- Locked reference: while an arm hangs at the start, its smoothed elbow height and ruler are refreshed; once it curls, they're locked until it hangs straight again (dropped after 6 s, or after a tracking gap).
- Each arm needs at least 0.8 s per rep. Curling up again without hanging straight does not count and raises "Straighten at the bottom."
- Validation: the guide's own demonstration reads about −0.88 hanging and 0.83 at the top. It counts exactly one rep per arm per loop at ½× and 2× scale, with upper arm or forearm ±15%. The weakest case, a forearm 15% shorter, still reads −0.75 and 0.71. `HammerCurlAnalyzerTests` also cover alternating arms, a half curl, and curling again from midway.
- The set completes automatically at 10. There's no target-range announcement, since the target is exactly 10.
- The demonstration's forearm moves in the sagittal plane (`ArmMotion.forearmPlane = .sagittal`): toward the camera, so in the guide and the ghost it rises straight up in front of the elbow, as it does on camera.

### Side-on

Side-on tracks the arm nearer the phone. `NearArmSelector` considers complete shoulder–elbow–wrist chains at confidence ≥ 0.4 and chooses the most confident one. When both arms are complete, it stays with the current arm unless the other is at least 0.2 more confident. Each finished rep is credited to both side totals, so the displayed count advances even though one arm is tracked.

- Signal `r` is the wrist's height above the elbow divided by the longest recent forearm length. Start requires `r ≤ −0.8` and an elbow angle ≥ 140°. Top requires `r ≥ 0.45`. Each checkpoint needs 2 consecutive samples.
- The analyzer smooths elbow height and uses the longest of the last 10 forearm measurements as its live ruler. Once the arm is confirmed at the bottom, elbow height and ruler are locked through the curl and refreshed when it returns to the bottom. A lock expires after 6 s away from the start.
- A bottom-to-bottom cycle under 0.8 s is rejected as too fast. A gap over 0.28 s or a near-arm switch drops the active attempt and rebuilds the ruler and threshold lines for reacquisition. A reference kept away from Start for over 6 s expires and rejects the active attempt. An attempt that rises at least 0.5 but returns without a confirmed Top does not count and gets “Curl all the way up.”
- Form baselines use 5 settled bottom samples. Elbow drift is the change in sideways elbow-to-shoulder distance, in upper-arm lengths; a deviation over 0.35 gives “Keep your elbows by your sides.” Body sway is the shoulder-to-hip vector's change from baseline, also in upper-arm lengths; a deviation over 0.35 gives “Keep your body still.”
- After Top, dipping at least 0.4 below the peak and curling up again before settling at the bottom gives “Straighten at the bottom.” These form checks do not change rep counting.

## Band triceps extension rep rule

The overhead triceps extension is filmed from the side, because from the front the hands hide behind the head at the start. Stand side-on to the phone, facing either way. The arm nearer the phone is tracked: the most confident complete arm, kept until the other is clearly more confident (by 0.2). One band moves both arms. Thresholds live in `TricepsExtensionConfiguration`.

- Signal: `s` = the wrist's height above its elbow in forearm lengths, plus the 2D elbow angle. From the side, the forearm swings in the image plane, so its longest length over the last second is a full ruler at any distance and for any proportions.
- Start when `s ≤ −0.25` and the elbow is at most 100° (hands lowered just below horizontal behind the head, so the start registers before they're hidden). Top when `s ≥ 0.75` and the elbow is at least 140° (straight overhead). The elbow height and ruler are locked at the start, as with curls.
- **Hands hidden behind the head.** Folded behind the head, the hands often drop out of view.
  - Framing needs only a shoulder and elbow (`anyOfRequiredJoints`), so tracking stays reliable.
  - While the tracked arm's elbow stays raised (at least half an upper arm above the shoulder) and the hand was last seen on its way down (below 0.5), a hidden hand counts as folded at the start. The same applies before any hand has been seen, so holding the start with hidden hands still starts the set.
  - A hand last seen overhead is never taken for the start.
  - Joints count down to the live 0.3 confidence floor, since hands behind the head track with low confidence.
  - Device feedback on #20 prompted this change.
- Each rep takes at least 0.8 s.
- Validation: the guide's side-view demonstration reads −0.71 at 40° and 1.00 at 177°. It counts exactly one rep per loop facing either way, with either arm, at ½× and 2× scale, and with either arm segment ±15%.
- **Side-view support**:
  - `ExerciseDefinition.cameraView = .side` gives a profile guide figure and a ghost arm on the nearer shoulder, facing the way the user faces (from the nose).
  - Framing (`anyOfRequiredJoints`) accepts either arm and asks you to "Step into view, standing side-on to the phone."
  - The hold ring, tip placement, and arm measurements work with one shoulder; from the side, measurements are checked against torso length.
  - `ArmMotion.holdsDumbbells = false` hides the dumbbells for band exercises.

## Air squat rep rule

Air squats are filmed from the front or [side-on](#air-squat-side-on) with the whole body in view. From the front, hips, knees, and ankles are required; framing asks you to "Step back until your whole body is in view, head to feet". Front thresholds live in `AirSquatConfiguration`.

- Signal: `d` = how far the hips sit above the knees, in thigh lengths, averaged over both legs. Standing, the thigh is vertical and `d` ≈ 1. Squatting, the thigh points toward the camera, so on screen the hips sink to the knees' height and `d` falls toward 0. The thigh is its own ruler (the longest recent hip-to-knee length, locked while standing), so the rule is the same at any distance and for any build.
- Standing is the start when `d ≥ 0.85`; the counted squat end is `d ≤ 0.45`. A rep takes at least 1 s. The lines are drawn across the hips as **Stand ↑** and **Squat ↓**.
- Validation: the guide's demonstration reads 1.00 standing and 0.19 at the bottom, for any thigh length. It counts exactly one rep per loop at ½×/2× scale and with thigh or shin ±15%. A half-depth squat reads about 0.59 and doesn't count.
- **No hold-to-start** (`ExerciseDefinition.startsByHolding = false`): standing is the start position, so holding it would start sets by accident. Say "start" or tap Start. The status line and prompts say so.
- **Lower-body demonstrations**: keyframes carry a `LegPose` (hip drop and knee spread). The guide figure squats, and the ghost draws legs standing on your own ankles, scaled to your leg length, showing how low to go. Leg joints turn green at the counted squat, since only joints of the moving limbs turn green.

### Air squat side-on

Stand side-on to the phone, facing either way. Framing accepts either side's shoulder, hip, knee, and ankle. `NearLegSelector` tracks the leg nearer the phone: the most confident complete hip–knee–ankle chain at confidence ≥ 0.4, kept until the other is at least 0.2 more confident, or is the only complete one, for 3 frames in a row. While the tracked leg is hidden for fewer frames, the other leg is read in its place. Each rep is credited to both side totals. Thresholds live in `AirSquatSideConfiguration`.

- Signal and thresholds are the front view's: `d` is the near hip's height above its knee in thigh lengths, Stand when `d ≥ 0.85`, Squat when `d ≤ 0.45`, 2 samples each, at least 1 s per rep. Side-on the thigh swings in the picture, so `d` is the cosine of its angle from vertical.
- The ruler is the longest of the last 10 thigh lengths. Knee height and ruler are locked while you're away from standing. A lock expires after 8 s, but the attempt carries on, so a slow squat still counts.
- A near-leg switch keeps the active attempt, since both legs make the same squat. The knee reference moves by the height difference between the two ankles.
- A gap over 0.28 s drops the active attempt. It also releases the chosen leg, so the clearer one is picked afresh after you turn around.
- **Stand ↑** and **Squat ↓** are drawn at hip height, reaching back from your ankle. Which way you face is read from your nose, or a bent knee, and held until a gap or leg switch.
- The ghost is a profile figure that sits its hips back with the knees forward and reaches its arms out. It's sized from the shoulder, hip, knee, and ankle that Ready guarantees.
- Validation: `AirSquatSideAnalyzerTests` count the guide's demonstration facing either way, and scripted squats at ½× and 2× speed with thigh or shin ±15%.

## Sit-to-stand rep rule

Sit-to-stands are filmed from the front or [side-on](#sit-to-stand-side-on) with the whole body in view, on a sturdy chair. From the front, both shoulders, hips, and ankles are required; knees are optional for the knee cue. Framing asks you to "Step back until your whole body is in view, head to feet". Sit near the front of the chair with your feet flat and hip-width apart, stand up without using your hands if you can, then sit back down slowly. Thresholds live in `SitToStandConfiguration`.

- Signals: `u = ankleMidY − shoulderMidY` controls standing, normalized by its standing ruler. A second ruler measures `ankleMidY − hipMidY` and corroborates sitting. Both midpoints average the left and right joints in aspect-correct image coordinates. Synthetic device-shaped seated poses read about `0.73` for shoulder-to-ankle and `0.70–0.81` for hip-to-ankle.
- Rulers: each grows only from the third-longest value in a recent standing window with at least three samples. A short window keeps the previous value, and a single raw sample never overrides the robust value. The rulers only grow while standing. A tracking gap clears them. With all required joints visible, an ankle-midpoint shift over `0.06 × R` in either direction starts relocation detection; after the midpoint settles within `0.02 × R` for 1 s, the cycle and both rulers clear and bootstrap restarts.
- **Cold start.** A provisional seat or standing reference needs at least 0.35 s of continuous samples within 2% of its shoulder-height anchor and 3% of its hip-height anchor; a changing candidate never extends its own hold. The first stand from a seated start requires `u ≥ 1.30 × seat u` (1.17 for the partial variant), with planted ankles. That stand locks both robust rulers and carries the first cycle forward. From a standing start, a held, hip-corroborated first seat locks the already confirmed standing plateau; a single low sample cannot establish a checkpoint. A tracking gap restarts bootstrap.
- Seated is the start (`MovementZone.bottom`) when shoulders have `u/R ≤ 0.80` and hips have hip-to-ankle height `≤ 0.88` of its standing ruler. Partial seats use `0.86` and `0.92`, leaving a 0.04 margin below the higher-seat guide's `0.82` shoulder ratio. Standing is the counted end (`.top`) when shoulder `u/R ≥ 0.90`; hips do not set the Stand line. Each checkpoint takes 2 consecutive samples. The full guide seat reads about `0.74`, and the higher partial seat about `0.82`. A rep also needs a confirmed seat-to-stand rise of at least `0.12 × R` (full) or `0.08 × R` (partial), then returns to a hip-corroborated seat within at least 1.2 s, with planted ankles. A gap over 0.28 s clears the cycle and both rulers. The lines are drawn across the shoulders as **Seat ↓** and **Stand ↑**. The stand-tall cue uses a rise of at least `0.12 × R`; the sit-down control timer starts from the last sample of a confirmed standing plateau (0.35 s full, 0.25 s partial). A single Stand-zone sample does not restart the timer.
- **Partial Sit-to-Stand** is the squat family's floor rung (`squat.sit_to_stand.partial`), a reduced-range variant with the same `sit_to_stand` id (`ExerciseDefinition.reducedRange`, resolved by `ExerciseVariantBridge`). Its Seat line is `u/R ≤ 0.86`, so a higher seat, or lowering only until you touch it, counts. Its guide says "Use a higher seat, or lower only until you touch it" and shows a shallower seated pose and a higher seat line. A full rep also counts for it, and its demonstration does not count for the full variant.
- Validation: the guide reads `u/R = 1.00` standing, about `0.74` at its full seat, and `0.82` at its partial seat. Synthetic seated hip-to-ankle ratios of `0.70`, `0.755`, and `0.81` leave full-seat hip-line margins of `0.18`, `0.125`, and `0.07`; the partial guide pose leaves margins of about `0.123`, `0.086`, and `0.049`. Knees sit near hip height at 0.3 confidence. The analyzer counts one rep per guide loop, including the cold-start loop, across ±15% proportions and both seated- and standing-start calibration. Tests cover robust rulers, continuous bootstrap holds, torso-only bends, partial-band fluctuation, relocation without a gap, controlled descent, a long seat, planted ankles, walking toward the camera, both variants, and the guide demo. These are prototype values to tune on device.
- **No hold-to-start** (`ExerciseDefinition.startsByHolding = false`): people sit still while setting up, so holding the seated pose never begins the set. Say "start" or tap Start.
- The guide is a seated hold, a 1.2 s rise, a 0.4 s stand, and a 1.5 s lowering, with Seat and Stand lines across the shoulders. The set is 2 × 5–10 with 60 s rest, and completes at 10. Its Library thumbnail uses the `figure.seated.side` placeholder until a photo is approved.

### Sit-to-stand side-on

Turn the chair side-on to the phone, facing either way, and sit near its front. Framing accepts either side's shoulder, hip, knee, and ankle. The side nearer the phone is tracked and each rep is credited to both side totals.

- The rep rule is the front view's, read from one side: the same `u` and hip-to-ankle signals, Seat and Stand lines, cold start, rulers, relocation, and 1.2 s minimum. `SitToStandSideAnalyzer` feeds the near side to `SitToStandAnalyzer` as both sides. Thresholds are a second `SitToStandConfiguration`, recorded per view.
- `NearLegSelector` chooses among sides whose shoulder is visible. It switches after the other side's leg has been at least 0.2 more confident, or the only complete one, for 3 frames in a row. While the tracked leg is hidden, those frames are read from the other side. The rep in progress continues across every change of side. Only a gap over 0.28 s releases the side and drops the attempt.
- No reference expires, so a slow rep with long pauses still counts.
- **Seat ↓** and **Stand ↑** are drawn across the near shoulder.
- Cues are "Stand all the way up." and "Sit down slowly." The gap between the knees can't be seen from the side.
- **Partial Sit-to-Stand** has its own side-on definition with the `0.86` Seat line.
- The ghost is a seated profile figure, sized from the shoulder, hip, knee, and ankle that Ready guarantees.
- Known gap: the side ghost has no chair seat yet.
- A turn carries a rep that has reached Stand, from a seat low enough to count with planted ankles. It counts once the new view sees you sit. If the new view only saw you already seated, it counts when you next stand.
- Validation: `SitToStandSideAnalyzerTests` count the side guide from either side, facing either way, at ½× and 2× scale with thigh, shin, or torso ±15%. The side guide reads about `0.74` seated and `0.82` on the higher seat. These are prototype values to tune on device.

## One-arm dumbbell row rep rule

The row is filmed from the side, with the rowing arm nearer the phone, bent forward with the other hand on a bench. The arm nearer the phone is tracked (`NearArmSelector`, shared with the triceps extension). Thresholds live in `DumbbellRowConfiguration`.

- Signal: `e` = the elbow's height above its shoulder in upper-arm lengths, plus the 2D elbow angle. Hanging straight reads about −1, and pulled up past the back about −0.2. The upper arm swings in the image plane, so its longest recent length is a full ruler.
- Start when `e ≤ −0.85` and the elbow is at least 150° (hanging straight). Top when `e ≥ −0.35`. The shoulder height and ruler are locked while the arm hangs. A rep takes at least 0.8 s.
- **Per-side sets** (`ExerciseDefinition.perSide`): the coach names the next arm after the left set; there is no rest between sides. The HUD names the active limb, and History uses "Set 1 L" and "Set 1 R".
- Validation: the guide's bent-over demonstration (torso pitched 50°, `ArmMotion.torsoPitch`) reads −1.00 hanging and −0.17 pulled. It counts exactly one rep per loop facing either way, with either arm, at ½×/2×, and with either segment ±15%.

## Dumbbell shrug rep rule

Shrugs are filmed from the front. Framing requires the nose, both shoulders, elbows, and wrists. One tracker follows the shoulder midpoint. Thresholds live in `DumbbellShrugConfiguration` and are prototype values to tune on device.

- Signal: `lift` = rest gap ratio − (current gap / current shoulder width). The gap is the vertical distance from the nose down to each shoulder. Both the current gap and the stored rest ratio use the same lightly smoothed current shoulder width. The nose is the fixed point, so moving the arms or the whole body (rising onto the toes) reads no lift. The threshold-line ruler is the widest shoulder span over the last second.
- Rest when `lift ≤ 0.04`. Top when `lift ≥ 0.10`. Each needs 2 consecutive 10 Hz samples. A rep takes at least 0.8 s.
- Locked reference: each rest gap is stored per shoulder as a fraction of shoulder width and is locked at the first confirmed Rest. While resting, the ruler follows the user's distance from the phone, but the rest ratio only moves to a rest at least 0.02 lower. A return that stops just inside the Rest line never moves it. After more than 6 s away from Rest, the analyzer clears the active cycle, tracker, and reference before acquiring a new Rest, so a held Top cannot finish the previous rep.
- For this analyzer, a gap over 0.28 s also clears the reference, ruler, and smoothing.
- Holding the start needs Rest with both arms hanging straight: elbows at least 150° and each wrist at least 0.8 arm lengths (upper arm plus forearm) below its shoulder. Arms held out or forward do not start the set.
- Threshold lines: one **Rest ↓** and one **Top ↑** segment across both shoulders, measured down from the smoothed nose, so they show exactly what counts.
- Validation: the guide reads `lift` 0.000 at Rest and 0.167 at Top (a 0.22 upper-arm lift on a figure whose shoulders are 92 units apart). It counts exactly one rep per loop at ½× and 2× scale, with upper arm or forearm ±15%, and with either move duration ±15%. The guide raises no cues.
- The set completes automatically at 12. There is no target-range announcement.
- `DumbbellShrugAnalyzerTests` checks distance changes of 0.75× and 1.33× between reps: relaxed lift stays within 0.02 of zero and the next shrug counts.

## Stiff-legged dumbbell deadlift rep rule

Deadlifts are filmed side-on with the whole body in view. Framing accepts either complete side (shoulder, hip, knee, and ankle), and asks for the full body when a joint is missing. The nearer complete side with the stronger confidence is tracked, with `NearArmSelector`-style stickiness. Wrists are optional for counting.

- Signal: `θ` is the absolute angle from vertical of the near hip-to-shoulder line, in degrees. It is measured in pixels, so it does not depend on image scale or limb proportions.
- Standing is the start when `θ ≤ 15°`; the hinge is the counted end when `θ ≥ 55°`. Each needs 2 consecutive 10 Hz samples. A rep takes at least 1 s.
- Thresholds are short horizontal segments labeled **Stand ↑** and **Hinge ↓**. At each pitch, the segment is centered on the shoulder position projected from the current near hip and the torso length locked while standing; each segment is 0.6 torso lengths wide.
- Validation: the guide reads 0° standing and 62° at the hinge. It counts one rep per loop facing either way at ½× and 2× scale, with thigh, shin, or torso ±15%. The guide raises no cues.
- **No hold-to-start** (`ExerciseDefinition.startsByHolding = false`): standing is the start position, so holding it does not begin the set. Say "start" or tap Start. The status line says so.
- At the hinge, `FigureShape` pitches the guide's torso to 62°, moves the hips back 0.8 thigh lengths, and lowers them 0.12 leg lengths. The shins stay near vertical and the knees soft (about 155°). The figure's torso is long for its legs, so the arms angle back 18° from vertical, keeping the dumbbells about 0.27 thigh lengths in front of the shins at knee height.

## Dumbbell rear lunge rep rule

Rear lunges are filmed side-on with the whole body in view. Framing accepts either complete side (shoulder, hip, knee, and ankle). The selected near leg supplies the ruler; the analyzer does not use Vision's left/right labels to identify which leg steps back.

- Signal: `d` is how far the hip midpoint sits below its standing height, in leg lengths. When only one hip is visible, that hip is used. The ruler is the near leg's hip-to-knee plus knee-to-ankle length, longest over the last second. The standing reference is set at the first confirmed Stand. While counting, it can only move upward toward the true upright hip while the user stays settled at Stand; a return just inside the Stand line cannot lower it rep after rep. Between sets, it follows the standing user freely.
- Standing is the start when `d ≤ 0.08`; the lunge is the counted end when `d ≥ 0.30`. Each needs 2 consecutive samples. A rep takes at least 1 s. The lines are drawn across the hips as **Stand ↑** and **Lunge ↓**.
- A gap or a switch to the other tracked side clears the standing reference and recent leg-length samples. The next upright pose establishes a fresh reference before counting resumes.
- Validation: the guide reads 0.00 standing and 0.38 at the bottom (stride 0.85 leg lengths, hips 0.85 thigh lengths back, rear knee just above the floor, both knees near 90°). It counts exactly one rep per loop at ½×/2× scale, facing either way, and with thigh or shin ±15%. The guide raises no cues.
- **No hold-to-start** (`ExerciseDefinition.startsByHolding = false`): standing is the start position, so holding it does not begin the set. Say "start" or tap Start.
- Each completed lunge is credited to the leg selected by the session. Vision's left/right labels do not determine which leg steps back in profile. After the left-leg set, step back with the right leg without turning around; the ghost follows the direction the user faces.

## Push-up rep rule

Push-ups are filmed by a phone lying on the floor a long step in front of the hands, tilted up to face the head (`ExerciseCameraView.floor`). The hands sit in the lower part of the frame, and the shoulders rise and fall above them. Thresholds live in `PushUpConfiguration`.

- Distance: while setting up, shoulders spanning more than 23% of the image width (`ExerciseDefinition.maximumShoulderSpan`) hold setup with "Move the phone farther from your hands, so you stay in view at the bottom." The warning clears 0.02 inside the limit (`FramingConfiguration.shoulderSpanClearance`), so the span must drop below 21%, and a value near the limit doesn't flicker. If the prompt shows when rest ends, the coach sets up again ("Rest is up. Move the phone…") instead of starting on a hold. Push-ups set no wrist-height limit (`ExerciseDefinition.maximumWristHeightFraction` stays nil): on device the hands sat 72–78% down the frame at every distance, because their height follows the phone's tilt, so moving the phone could never clear it.
- In recordings, a far setup that tracked through the set measured a 0.19 span with the lower wrist at 0.56. Too-close Ready positions measured 0.25–0.30 with wrists at 0.71–0.73, and Vision lost the body or face on most of their reps. Seen from the floor, the span is narrower at Down than at Up (0.17 vs 0.19 far, 0.21 vs 0.25 close), so it is widest in the Ready plank.
- Both checks are guidance only: neither affects tracking reliability, so a set in progress keeps counting. Saying "start" still begins a set.

- Signal: `h` = how far the shoulders sit above the planted hands, in arm lengths (upper arm + forearm), averaged over both arms, plus the average 2D elbow angle. The arms stand roughly upright in the image, so the longest recent arm length, locked at the top, is a full ruler at any distance.
- Up (the start) when `h ≥ 0.8` and the elbows are at least 150°. Down (the counted end) when `h ≤ 0.5` and the elbows are at most 110°. A rep takes at least 0.8 s. The lines are drawn across the shoulders as **Up ↑** and **Down ↓**.
- A shoulder dropout at the bottom can bridge up to 0.8 s when both the last and first visible samples are Down, each planted wrist moves no more than 0.15 arm rulers, and each arm ruler changes no more than 20%. The gap itself confirms Down, even when only one pre-gap sample crossed the line. Push-ups keep framing reliable through the same 0.8 s; other exercises keep their existing 0.3 s grace. A longer gap, a gap during descent or ascent, or moved wrists/rulers rejects the attempt and clears the cycle, locked reference, ruler history, and form monitor. The user must return to Up before another rep can begin.
- Face down at the bottom, Vision often loses the face, and shoulder confidence falls to about 0.3 while both arms stay clearly seen. A shoulder from the 0.3 live floor up to 0.4 still counts while both elbows and both wrists are seen at 0.6 or more and it stays continuous with the last confidently seen arm on its side: within 0.3 arm lengths sideways, no higher than the highest shoulder in that side's latest run of confident straight-arm frames (elbow at least 150°, as at Up), and no lower than its own wrist. Straight arms just below Up early in the descent don't lower that ceiling, so a press that stays face down through lockout still reaches Up. A confident bent arm ends the run, and the next straight arm starts a new one, so a higher shoulder earlier, such as kneeling or standing, stops limiting the height once a bend and a plank Up follow. Faint shoulders keep that reference alive but never move it, and it is forgotten after 0.8 s with no usable shoulder on that side. A confident bent arm after that has no ceiling until the next straight arm. Elbows and wrists estimated past the frame edge are not seen: they neither support a shoulder nor refresh a reference. Standing with arms hanging straight also counts as straight, so faint shoulders on a standing user can keep framing reliable, but no rep counts without Down. `SupportedShoulders` applies the rule from `PushUpConfiguration.supportedShoulders`. The analyzer and framing (`ExerciseDefinition.supportedShoulders`) each keep a copy at the same 0.4 minimum and see the same frames. The pipeline clears framing's references whenever it starts a new analyzer, and a camera restart clears neither, so both accept the same faint shoulders on every frame and a held face-down Down keeps counting with no "I can't see you." Other exercises keep 0.4 for every required joint.
- Validation: the guide's floor-view demonstration reads 1.00 at 180° up and 0.42 at 50° down, whatever the arm proportions. It counts exactly one rep per loop at ½×/2×, mirrored, and with either segment ±15%.
- **Floor-view support**:
  - The guide figure plants its hands on a floor line, with the shoulders above them by the arm pose.
  - The ghost arms rise from your own hands to show where your shoulders go.
  - Framing asks you to "Get into a plank facing the phone".
  - The tilt warning is off (`ExerciseDefinition.warnsAboutTilt = false`), since the phone leans back on purpose.
  - Holding the plank with straight arms for a second starts the set.

### Push-up side-on

Stand the phone upright on the floor beside you, a few steps away, with your whole body in view. The arm nearer the phone is counted, and each rep credits both sides. `PlantedPushUpAnalyzer` runs with `PlantedPushUpConfiguration.floor`.

- Signals: `e` is the 2D elbow angle. `h` is how high the shoulder is above the planted wrist, divided by upper-arm plus forearm length. The ruler is the longest measured arm length over the last second and locks at Up, refreshing only at a settled, straighter return (`h ≥ 0.9`, `e ≥ 160°`).
- Up (the start) when `h ≥ 0.8` and `e ≥ 150°`. Down (the counted end) when `h ≤ 0.75` and `e ≤ 110°`. Each needs two 10 Hz samples, and a rep takes at least 0.8 s. The Up line and the elbow lines are the floor view's. The Down height differs because from the side `h` is the true shoulder height, which a 90° bend only brings to about 0.7.
- A slow push-up, or a long pause at the bottom, still counts: after 6 s away from Up only the locked ruler is dropped, and the next Up locks a new one. Wall and incline push-ups still drop the attempt.
- A gap over 0.28 s drops the active attempt, and the visible arm is chosen again. There is no bottom-gap bridging or faint-shoulder rule; those are for the floor view.
- Body line: `pushup.body_line` is judged at the deepest sample from the shoulder–hip–ankle angle, so it catches hips that sag or pike. It's skipped without the hip or the ankle.
- Threshold lines are level, at the heights the shoulder must pass. The ghost is a side figure with its hands on a floor line.
- Changing views by voice or tap carries a push-up that had reached Down, which counts once the new view confirms Up.

## Wall push-up rep rule

The shared wall/incline gap reset is described in [Shared rep tracking](#shared-rep-tracking).

Stand about an arm's length from a wall with your feet hip-width apart, side-on to the phone. Place both hands on the wall at shoulder height. The phone tracks the more-confident complete arm when it first appears and holds that choice through brief occlusions. If that arm is gone for longer than a tracking gap (0.28 s), for example because you turned around, tracking resets and the visible arm takes over; a half-finished rep is not carried over, so the next rep starts from a fresh Up. Framing accepts either side's shoulder, elbow, and wrist; the hip and ankle are optional for the body-line cue. Side views do not receive centering guidance. Both hands stay planted, and the exercise credits both sides for each rep.

- Signals: `e` is the 2D elbow angle. `h` is the horizontal shoulder-to-wrist distance divided by upper-arm plus forearm length. The arm ruler is the longest measured length over the last second and locks at Up. It first locks on a confirmed Up, then refreshes only at a settled, straighter return (`h ≥ 0.9`, `e ≥ 160°`); a return just inside the Up line cannot ratchet it.
- Up (the start) is `e ≥ 150°` and `h ≥ 0.75`. Full Down is `e ≤ 115°` and `h ≤ 0.72`; Shallow Down is `e ≤ 135°` and `h ≤ 0.92`. The guide's full Down uses `(-65°, +45°)`, which places the elbow about 70° and `h ≈ 0.556`. The shallow guide uses `(-30°, +30°)`, about 120° and `h ≈ 0.866`, with the shoulders level with the hands. A normal 90° full bend gives `h ≈ 0.65–0.70` with upper-arm and forearm lengths varied by ±15%, so it fits the full line. The shallow `e ≤ 135°` line stays 15° below Up's `e ≥ 150°`; the full line stays 35° below it. Each zone needs 2 consecutive samples. Reps take at least 0.8 s.
- Form: an attempt starts after two samples away from Up and ends on the first sample back at Up, one frame before the rep counts, so the last rep's cue still reaches the set. "Deeper" needs the tracker's confirmed Down, so one noisy sample doesn't satisfy it, and a lockout needs a return at least halfway toward Up before the next Down, so holding near the Down line never flags it.
- Threshold segments mark the shoulder's wall-side positions implied by the locked `h` values. A rep credits both sides so the session's displayed count advances.
- The floor rung is **Shallow Wall Push-Up**, a reduced-range variant with the same `wall_push_up` id. Its guide says to bend a little, and its Down segment is labeled **Bend a little ↓**. A full-depth wall push-up also counts for this variant.
- Validation: the demo reads Up `e = 180°`, `h = 1.000`, full Down `e = 70°`, `h = 0.556`, and shallow Down `e = 120°`, `h = 0.866`. A separate 90° wall bend counts with either arm segment varied by ±15%. It counts exactly one rep per guide loop at ½× and 2×, facing either way. The shallow demo counts for the shallow definition. These are prototype values to tune on device.
- The guide shows standing side-on with hands fixed at the wall and the body in one straight line. It starts when straight arms are held for 1 s. The set is 2 × 6–10 with 45 s rest, and completes at 10. Its Library thumbnail uses the `figure.strengthtraining.functional` placeholder until a photo is approved.

## Incline push-up rep rule

The shared wall/incline gap reset is described in [Shared rep tracking](#shared-rep-tracking).

Put both hands on the edge of a sturdy bench, table, or counter, a little wider than your shoulders. Walk your feet back until your body is one straight line about 30–45° from the floor, and stand side-on to the phone. A higher surface is easier. Framing and arm selection follow the wall push-up rule. There is no reduced-range variant.

The incline reuses the wall push-up's analyzer. `PlantedPushUpAnalyzer` takes a `PlantedPushUpConfiguration` with `wall` and `incline` presets, and `WallPushUpAnalyzer` and `InclinePushUpAnalyzer` only pick the default. The preset's `kind` changes the distance signal and the cue ids; the locked ruler, two-sample zones, gap handling, and form timing are shared.

- Signals: `e` is the 2D elbow angle. `r` is the straight-line shoulder-to-wrist distance divided by upper-arm plus forearm length. The straight-line distance works at any body angle, where the wall's horizontal `h` reads only 0.82 for the straight arms of this slope. The ruler is the longest measured arm length over the last second and locks at Up, with the same true-rest refresh as the wall (`r ≥ 0.9`, `e ≥ 160°`).
- Up (the start) is `e ≥ 150°` and `r ≥ 0.85`. Down is `e ≤ 105°` and `r ≤ 0.7`. Each zone needs 2 consecutive samples. Reps take at least 0.8 s.
- Form: as in the wall rule. An attempt ends on the first sample back at Up, so the last rep's cue reaches the set. Down is the confirmed Down. The body-line bend is read at the deepest sample.
- Threshold segments sit where the shoulder would be at the locked `r` values, along the line from the planted wrist through the shoulder, and cross that line square-on.
- Validation: the demo reads Up `e = 180°`, `r = 1.000` (`h = 0.819`) and Down `e = 80.0°`, `r = 0.644`, or at most 0.656 with either arm segment ±15%. The body leans 36° from the floor at Up and 25° at Down, with the hips at the bench's height at Up, and shoulder, hip, and ankle stay one line. It counts exactly one rep per loop at ½× and 2×, facing either way, and with upper arm or forearm ±15%. These are prototype values to tune on device.
- The guide shows a side figure with its hands on a bench line at hip height, the body on one line through the bend, and a floor line. It starts when straight arms are held for 1 s. The set is 2 × 6–10 with 60 s rest, and completes at 10. Its Library thumbnail uses the `figure.strengthtraining.functional` placeholder until a photo is approved.

## Glute bridge rep rule

Set the phone upright at floor level, side-on to you, far enough back to show your shoulders through your feet in portrait. Lie on your back with your knees bent and feet flat. Framing accepts either complete side (shoulder, hip, knee, and ankle), and asks you to lie side-on with your whole body in view. The phone tilt warning stays on because the phone is upright.

- Signal: `φ` is the angle at the hip between the hip-to-shoulder and hip-to-knee lines, measured from unmirrored pixel points. It is scale-free. The angle is signed: 180° is straight, and it exceeds 180° when the hip rises above the shoulder-to-knee line.
- Down is `φ ≤ 145°`; Up is `φ ≥ 165°`. Each checkpoint needs 2 samples. A rep counts when Down is confirmed again and takes at least 1.0 s of movement. The duration clock refreshes while the sample stays Down, so waiting there does not count toward the minimum.
- Form is reported once per attempt on the first sample back in Down. The observation includes every fault collected during that attempt; clean attempts carry an empty flag set. Peak angle and knee angle are judged at the peak sample.
- The analyzer locks the shoulder, knee, hip, and thigh length at confirmed Down. It solves the shoulder-knee-thigh triangle for the hip point at each threshold angle, choosing the branch relative to the locked Down hip. Each ruler is a horizontal segment centered on that point, 1.2 thigh lengths wide. They are labeled **Down ↓** and **Up ↑**. A deeper settled Down may refresh the reference; a return just inside Down cannot ratchet it.
- Validation: the guide's lying-side demo reads `φ = 134.4°` at Down and `φ = 180.0°` at Up. It counts one rep per loop at ½× and 2×, facing either way, and with thigh or shin ±15%. It raises no cues. The demo's arms reach one arm length toward the feet and stay level, so the `MotionEnvelope` covers 1.1 arm lengths outward and 0.1 above and below the shoulder.

| Cue (priority) | Raised when |
|---|---|
| "Lift your hips higher." `bridge.higher` (50) | An attempt rose at least 10° but did not reach Up. |
| "Stop at a straight line." `bridge.straight_line` (40) | The attempt's peak `φ` is at least 195°. |
| "Bring your feet a little closer." `bridge.feet_closer` (30) | The knee angle at the peak is over 120°. |
| "Lower all the way down." `bridge.lower` (20) | After Up, the hips lower at least 10° and lift again without reaching Down. |

Reminders, visual only: "Press through your heels.", "Squeeze at the top.", and "Keep your ribs down." These cues describe geometry and never mention the lower back, spine, or injury.

## Form coaching

While counting, the coach watches how each rep is done and offers a short tip now and then. Corrective cues are spoken and shown as a tip; reminders are only shown. Cues describe movement relative to the user's own set. They never mention grip, wrist rotation, dumbbell orientation, or injury, and they never make medical claims.

**Signals.** `ShoulderPressFormMonitor` only observes; counting never depends on it. It uses the analyzer's own units (wrist height in that arm's length, with the locked shoulder), so readings are the same at any distance. The times when a wrist crosses the drawn Top and Start lines are interpolated between samples, so they don't jump with the 10 Hz cadence. An *attempt* begins once both arms settle at the Start and a wrist rises 0.2 above where it rested, and it ends when both settle again. Attempts that don't count, such as a half press, are judged too, so the coach can say why. All values are prototype heuristics in `ShoulderPressConfiguration`, and the guide's own demonstration raises none of them.

| Cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Press all the way up." (50) | An attempt ends with an arm that never reached the Top, or with a peak 2D elbow angle under 155°. | peak 173° |
| "Lower to just above your shoulders." (40) | After the Top, a wrist dips at least 0.2 below its peak and presses back to the Top without reaching the Start. | never |
| "Lower with control." (30) | A wrist takes less than 0.15 s from the Top line down to the Start line, a full lowering faster than about 0.8 s. | 0.29 s for a 1.5 s lowering |
| "Keep your torso centered." (20, continuous) | The shoulder midpoint's sideways offset from the hip midpoint drifts more than 0.12 arm lengths from where it was at the start of the set (the mean of 5 samples at the Start). Skipped while hips aren't visible. | 0 |
| "Press both arms evenly." (10) | The wrists cross the Top line more than 0.3 s apart, or differ in height by more than 0.25 on the way up. | 0 s / 0 |

Reminders, visual only: "Brace your core.", "Breathe out as you press.", "Keep your ribs down."

Side-on, the monitor judges the near arm in forearm lengths and ends an attempt on the first sample back at the Start, so its tip arrives before the rep counts. An attempt there needs 2 samples away from the Start and a rise of 0.4 above where the wrist rested. "Press all the way up." (50), "Lower to just above your shoulders." (40, a dip of 0.4), and "Lower with control." (30) work as above. The two arm and sideways checks are replaced by these:

| Side-on cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Keep your body upright." (20, continuous, `press.body_upright`) | The near shoulder moves behind the near hip by more than 12° from where it was at the start of the set (the mean of 5 samples at the Start). Leaning forward doesn't raise it. Skipped while the hip isn't visible. | 0° |
| "Press straight up." (10, `press.straight_up`) | At the top, the wrist is more than 0.6 forearm lengths in front of or behind the shoulder: the median over the Top samples within 0.15 of the highest. | about 0.1 |

Wall push-ups (`PlantedPushUpFormMonitor`) judge a single side-view arm while counting uses only the Up and Down checkpoints. The ankle is optional; when visible, body-line bend is saved at the deepest sample.

| Cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Bend your elbows a little more." `wallpush.deeper` (50) | The attempt returns to Up without reaching the Down line (or the shallow line for the reduced-range variant). | never |
| "Keep your body in a straight line." `wallpush.body_line` (40) | At the deepest sample, the shoulder–hip–ankle angle bends by more than 20°. Needs the ankle. | 0° bend |
| "Press all the way back." `wallpush.lockout` (30) | After Down, another Down is confirmed before Up is reached. | never |

Reminders, visual only: "Hands at shoulder height." and "Breathe out as you press."

Side-on push-ups use the same monitor with the push-up's cues.

| Cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Go a little lower." `pushup.lower` (50) | The attempt returns to Up without reaching the Down line. | never |
| "Push all the way up." `pushup.full_extension` (40) | After Down, another Down is confirmed before Up is reached. | never |
| "Keep your body in a straight line." `pushup.body_line` (35) | At the deepest sample, the shoulder–hip–ankle angle bends by more than 20°, sagging or piking. Needs the ankle. | 0° bend |

"Lower with control." is judged from the floor view only.

Incline push-ups use the same monitor with their own cues, judged by `r` instead of `h`.

| Cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Lower your chest a little more." `incline.deeper` (50) | The attempt returns to Up without reaching the Down line. | never |
| "Keep your hips in line." `incline.body_line` (40) | At the deepest sample, the shoulder–hip–ankle angle bends by more than 20°. Needs the ankle. | 0° bend |
| "Press all the way up." `incline.lockout` (30) | After Down, another Down is confirmed before Up is reached. | never |

Reminders, visual only: "Hands under your shoulders." and "Breathe out as you press."

Hammer curls (`HammerCurlFormMonitor`) judge each arm's attempts separately. An attempt begins once an arm settles hanging straight and its wrist rises 0.5 above where it hung.

| Cue (priority) | Raised when | Guide demo |
|---|---|---|
| "Curl all the way up." (50) | An arm's attempt ends without reaching the Top. | never |
| "Straighten at the bottom." (40) | After the Top, a wrist dips at least 0.4 and curls up again without hanging straight. | never |
| "Keep your elbows by your sides." (20, continuous) | An elbow's sideways distance from its shoulder grows by more than 0.25 shoulder widths compared with the start of the set. | 0 |
| "Keep your body still." (10, continuous) | The shoulder midpoint moves more than 0.35 upper-arm lengths relative to the hip midpoint compared with the start of the set. Skipped while hips aren't visible. | 0 |

Triceps extension (drafted wording, for review): "Straighten both arms fully." (50: Top missed or peak elbow under 155°), "Lower behind your head." (40: extended again after dipping 0.5 without reaching the Start), "Lower with control." (30: Top line to Start line in under 0.3 s; the demo's 1.5 s lowering reads 0.49 s), "Keep your elbows pointing up." (20, continuous: the upper arm tips more than 25° from where it pointed at the start of the set). Reminders: "Keep your ribs down.", "Elbows close to your head.", "Breathe out as you extend."

Air squat (drafted wording, for review):
- "Squat a little deeper." (50): an attempt that dropped at least 0.3 but never reached the Squat line.
- "Stand all the way up." (40): after the squat, rose at least 0.3 and squatted again without standing.
- "Keep your knees in line with your toes." (20, continuous, while squatting below 0.6): a knee moved inside its ankle by more than 0.25 hip widths compared with standing.
- "Keep your chest up." (10, continuous, while squatting below 0.6): the shoulders-to-hips height shrank below 75% of standing, which is a forward lean seen from the front. Needs shoulders.

Side-on, "Squat a little deeper." and "Stand all the way up." work as above, and an attempt ends on the first sample back at standing, so its tip arrives before the rep counts. The knee cue doesn't apply: knees caving in can't be seen from the side. "Keep your chest up." (10) is judged once per rep, at the deepest point: the line from the near hip to the near shoulder is more than 55° from upright. The guide leans 38°. It needs the near shoulder.

Reminders: "Weight in your heels.", "Brace your core.", "Breathe in on the way down."

Sit-to-stand (`SitToStandFormMonitor`, drafted wording, for review):
- "Stand all the way up." `sitstand.stand_tall` (50): an attempt raised the shoulders at least `0.12 × R` above where they rested, then sat back down without the tracker confirming Standing.
- "Sit down slowly." `sitstand.control` (40): standing to seated took under 0.35 s (0.25 s partial), from the last sample above the standing line to the first below the seat line. The demo's lowering takes about 0.7 s.
- "Keep your knees apart." `sitstand.knees` (30): while rising, the knee gap was under 70% of the ankle gap for 2 consecutive samples, counted from the first sample away from the seat. Needs both knees and ankles.

An attempt starts after the seat has been left for 2 samples and ends on the first sample back at the seat, one frame before the rep counts, so the last rep's cue still reaches the set. A rise under `0.12 × R` is leaning forward, not an attempt. An estimated shoulder, hip, knee, or ankle drops the attempt and skips form until the next confirmed seat; counting continues. Reminders: "Feet flat on the floor.", "Lean forward to stand."

Stiff-legged dumbbell deadlift:
- "Hinge a little deeper." (50): an attempt rises at least 25° from standing but never reaches the 55° Hinge line.
- "Push your hips back, knees soft." (40): the near knee angle at the attempt's deepest point is under 140°.
- "Stand all the way up." (30): after reaching the Hinge line, the torso rises by at least 20° and hinges again before reaching Stand.
- "Keep the weights close to your legs." (20, continuous while `θ ≥ 40°`): the wrist is more than 0.35 standing thigh lengths horizontally from the knee-to-ankle line at the same height. Skipped without the wrist.

Reminders: "Soft knees, hips back.", "Brace your core.", "Keep your neck neutral."

Dumbbell rear lunge:
- "Lower a little deeper." (50): an attempt drops at least 0.12 leg lengths but misses the 0.30 Lunge line.
- "Step back a little farther." (40): at the deepest point, the horizontal ankle gap is under 0.6 leg lengths. Needs both ankles.
- "Stand all the way up." (30): after the lunge, the hip rises at least 0.1 leg lengths and lowers again before reaching Stand.
- "Keep your chest up." (20, continuous while `d ≥ 0.2`): the hip-to-shoulder line leans more than 20° from vertical. Needs the shoulder.

Reminders: "Front foot stays planted.", "Brace your core.", "Breathe in on the way down."

One-arm row (drafted wording, for review):
- "Pull your elbow up past your back." (50): an attempt that rose at least 0.3 but missed the Top.
- "Lower all the way down." (40): after the Top, dipped at least 0.35 and pulled again without hanging straight.
- "Lower with control." (30): Top line to Start line in under 0.25 s. The demo's 1.5 s lowering reads about 0.5 s.
- "Keep your back still." (20, continuous): the shoulder-to-hip line tipped more than 15° from the start of the set. Needs the hip.

Reminders: "Squeeze your shoulder blade.", "Keep your neck neutral.", "Brace your core."

Dumbbell shrug (drafted wording, for review):
- "Lift your shoulders higher." (50): an attempt rose at least 0.05 but missed the Top.
- "Lift both shoulders evenly." (40): at the attempt's peak sample, the two shoulders' rises differ by more than 0.05 shoulder widths.
- "Keep your arms straight." (30, continuous while `lift ≥ 0.05`): either elbow angle is under 150°.
- "Keep your torso still." (20, continuous): the shoulder midpoint's sideways offset from the hip midpoint drifts more than 0.12 shoulder widths from the start of the set (the mean of 5 Rest samples). Needs the hips.

Reminders: "Pause at the top.", "Lower all the way.", "Keep your chin level." The motion envelope runs 0.2 arm lengths above the shoulders, 1.1 below, and 0.3 out to each side. Its "Last rep" line shows the last rep's peak `lift` and side difference `Δh` at the peak, plus the live lower elbow angle and torso drift.

Push-up (drafted wording, for review):
- "Go a little lower." (50): an attempt that dropped at least 0.2 but missed the Down line.
- "Push all the way up." (40): after the bottom, rose at least 0.2 and went down again without straightening.
- "Lower with control." (30): Up line to Down line in under 0.2 s. The demo's 1.5 s lowering reads 0.43 s.

Reminders: "Brace your core.", "Hands under your shoulders.", "Breathe out as you push."

Curl reminders: "Elbows stay close.", "Lower slowly.", "Stand tall." The curl's motion envelope runs from the shoulders down past the hanging dumbbells, and out past them to the sides. Its "Last rep" line shows each arm's last top and hanging heights, plus the live flare and sway drift.

**Scheduling.** `CoachingCueScheduler` keeps cues sparse:

- A continuous signal must hold for 0.5 s. A per-rep cue needs the newest attempt and 2 of the last 3 attempts to raise it.
- Each cue waits 10 s before it can repeat. Cues start at least 4 s apart, unless a higher-priority cue replaces the one on screen.
- One tip shows at a time, for 3 s. A higher-priority cue replaces a lower one immediately; a lower one waits.
- A corrective cue doesn't start while the coach is speaking, so the tip and its spoken line stay together and cues never pile up in the speech queue. Cues never interrupt speech, and they go through the normal speech path, so coach mute, half-duplex listening, and ducking apply. "Repeat that" can repeat a cue.
- Reminders: one at set start, then one after 25 s without any cue, rotating through the list across sets.
- Pausing or losing tracking clears signals in progress. Restarting, finishing, or switching clears everything, including the tip.

**Tips.** `WorkoutTipLayout.placement(size:container:protected:reserved:previous:)` keeps a tip clear of three areas:

- the body (`ProtectedBodyGeometry`);
- the exercise's motion envelope (for the press, from the shoulders up one arm length overhead, 0.75 arm lengths out to each side, and 0.3 below);
- both HUD regions (`WorkoutHUDRects`).

It keeps the current slot while it stays valid. Otherwise it tries these slots in order:

1. below the top HUD (center, left, right);
2. above the bottom HUD (center, left, right);
3. the left and right gutters, scanning from mid-height outward.

The tip is measured on one line (up to 320 pt) and as a compact, wrapped tip (up to 120 pt), which fits beside the hips when the user stands close. At typical distances the tip sits under the top HUD. When the body fills the frame from head to ankles, there's no room, so a corrective cue is only spoken and a reminder is skipped. Tips fade in and out over 0.25 s, instantly with Reduce Motion. A muted coach still shows tips, silently.

**Emphasis.** While a corrective tip shows, the joints it refers to are drawn amber: elbows and wrists for the arm cues, and shoulders and hips (with their lines) for the torso cue. Amber takes precedence over the green end position. Gray for missing joints still takes precedence. The overlay never uses red.

## Overlay and HUD

- The ghost figure shows during setup, including rest, and threshold lines show during a set. Both are drawn beneath the joints. See [Guidance](#guidance).
- The overlay draws only the focus segments (each shoulder→elbow→wrist chain plus thin shoulder and hip lines) and their joints. Joints are cyan when tracked, green while that arm holds the counted top position, and amber while a form tip refers to them. Joints missing for up to 0.3 s turn muted gray, then disappear. The overlay never uses red.
- The camera HUD keeps its state-colored instruction pill and edge glow above the preview, with the title, plan subtitle, speaker and microphone toggles in the top row. Rep count, primary action, progress, set summary, and next line stay at the bottom; Guide and the skip button sit in the right-edge toolbar, which leaves while an effort, bonus or Too hard card is open ([Workout buttons](#workout-buttons)). Long-press the microphone for Voice Commands and mic mute controls. The HUD regions publish their frames (`WorkoutHUDRects`), and form tips keep clear of them.
- The idle timer is disabled while the screen is open.

## Speech and audio

The shared speech synthesizer, queue, and audio-session behavior are described in [Audio architecture](audio.md). This document owns workout-specific voice commands, phrase precedence, and settling rules under [Voice control](#voice-control).

## Workout observation and adaptive persona delivery

`WorkoutObserving` is a read-only, nonthrowing seam whose callbacks receive values, including a value identifying a newly opened Too Hard, effort, or bonus offer. `WorkoutCoachFactory` passes no presentation observer today, so `WorkoutPresentationEvent` and `WorkoutPresentationMapper` remain dormant internal tools. Production adaptive-event delivery is a separate connection: `AppEnvironment` attaches `WorkoutReminderCoordinator` to `AdaptiveTrainingCoordinator`; see [Events and cache](adaptive-training.md#events-and-cache) for buffering and save correlation.

The route back is read-only. An adaptive notification's tap or **Open Today's Session** button opens the Train hero; only
the hero's **Start** button issues a prescription and opens the coach. A tap during a workout or calibration is ignored.
See [Adaptive notifications](notifications.md#adaptive-notifications).

Callbacks follow their production action. `workoutDidHandle` follows effects and bookkeeping; synchronous speech activity can dispatch a nested event whose callback finishes before the outer one. The history callback follows repository commit and reminder update, and skips calibration probes and failed saves. Observers must not re-enter the model synchronously. In DEBUG, a model drops and logs only sends made while it is notifying its own observer; a model without an observer does not check or drop sends.

`WorkoutGoldenTraceTests` and the model speech activity trace compare traces with no observer, a recording observer,
and a CPU-heavy observer. The trace must remain byte-for-byte identical in all three modes. `WorkoutObservationTests`
pins callback/action order, save delivery through the non-View helper called by the view, adaptive forwarding, semantic
mapping from observed transitions, and the DEBUG per-model re-entrancy guard.

## Effort and offer flow

An eligible finished item opens an effort card. For multiple sets, its amount is labeled **each set**; the controls change the amount by 1 rep or 5 seconds and never below zero. Starting another set, ending the workout, or leaving closes the open card; a preselected Too Hard answer is recorded, otherwise closing without a choice is unrated. If another item finishes while a card is open, the prior card settles before the new one opens. An unfinished eligible item at workout end is recorded once as `.endedWorkout`, without a rating card. See [Evidence mapping](adaptive-training.md#evidence-mapping) for the facts sent to the package.

## Voice control

The microphone and speech-recognition prompts follow the camera prompt, in that order. Without voice, the touch controls keep working and prompts say "Tap" instead of "Say".

### Effort and offer answers

While an effort card is open, `EffortPhraseParser` checks the raw transcript before `VoiceCommandParser`, because the command parser treats "okay" as filler. An answer must be one of the listed phrases plus polite filler only. If it is not an answer, the transcript falls through to command parsing: a recognized command runs and may close the card; unmatched speech leaves it open. Final answers run immediately; a partial answer waits for final recognition or 0.6 s without a change. Too Hard aliases are "too hard", "this is too hard", "too difficult", and "it's too hard"; `TooHardPhrases` supplies these to both the effort parser and the Too Hard command. Effort aliases also include "that was too hard", "okay"/"ok"/"fine"/"good"/"that was okay", and "easy"/"too easy"/"that was easy".

For a bonus offer, "one more"/"one more rep"/"sure"/"yes" accepts; "I'm done"/"I am done"/"no thanks"/"no"/"done" declines. It uses the same raw-transcript precedence and final-or-0.6-second settle rule. Both an accept and decline in one transcript ("yes no") is not an answer; rejected text falls through to command parsing as above.

When no effort or bonus card is open, the mid-set Too Hard command accepts one of those four aliases with polite filler only. Negations or other words invalidate the affirmative, so "not too hard" does not flag the set and "this is too hard, pause" runs Pause. A partial Too Hard command waits for final recognition or 0.6 s without a change before flagging the active set.

- **Commands.** Start ("begin", "let's go"). Pause ("stop", "hold on", "wait"; "stop workout" also pauses; "wait" alone runs after 1 s, in case it was "weight"). Resume ("continue", "keep going"). Start over ("restart set", "reset set"). Next set ("finish set", "end set"). Change exercise ("switch exercise"), or name one ("switch to shoulder press", "dumbbell press instead"; aliases come from `ExerciseDefinition.voiceAliases`). Camera view for an exercise with view choices: "side view" / "side-on view" / "side on", "front view" / "front on", or "auto view" / "automatic view"; say the phrase on its own. Cancel ("never mind"). How many reps. Which set. Repeat that ("say that again"). Voice commands ("what can I say", "help", "show commands"). Close ("done", "go back"). Mute ("mute coach", "be quiet") and unmute ("talk to me") the coach. Weights ("my weights are 17.5 pounds", "add weight seventeen point five pounds", "weight 8 kilograms", "using the red band"). Stop listening ("mute microphone"). End workout ("finish workout", "quit workout").
- **Parsing.** `VoiceCommandParser` lowercases and strips punctuation and apostrophes, then takes the longest known phrase (the most recent on ties). Destructive commands (end workout, restart set, next set, change or select exercise, and camera-view choices) count only when they're nearly the whole utterance: at most 2 extra words, not counting fillers such as "please", "okay", "coach", and "let's". Voice Commands marks these phrases "Say it on its own." A match that could still become a different command ("start" → "start over") waits for a final result or for the transcript to settle for 0.6 s; anything else runs immediately.
- **Listening.** `OnDeviceSpeechRecognizer` uses `SFSpeechRecognizer` for the current locale if it's English, or en-US otherwise. It requires on-device support; without it the microphone shows unavailable and touch controls remain. Requests set `requiresOnDeviceRecognition`, partial results, `contextualStrings` from the parser's vocabulary, and no punctuation. Tasks restart after every command and final result, after 1.2 s of unchanged transcript (so old words can't combine with new ones), and every 50 s. Errors back off 0.5–4 s; after 5 in a row, voice reports unavailable until the microphone is tapped.
- **Half-duplex.** `WorkoutVoiceController` stops recognition, discarding any partial transcript, before the coach speaks, and resumes once the speech queue drains. The coach never hears itself.
- **Sound and microphone.** Two stable toggles sit at the top right; their icons never swap. Both settings are remembered between workouts (`workoutCoach.micMuted`, `workoutCoach.coachMuted`).
  - **🎙 Microphone.** Green while listening. The same mic, dimmed, while the coach speaks; listening resumes afterward. A red disc when muted, gray when paused by the system, and orange when it needs permission or is unavailable.
    - Tap to mute or unmute, or to retry after a system pause. In a problem state, tapping opens Voice Commands, with Open Settings or Try Again.
    - Long-press for **Voice Commands** and **Mute/Unmute Microphone**.
    - Say "stop listening" to mute it (said on its own). Unmuting is touch-only, since a muted microphone can't hear.
    - While it's muted, nothing listens, no permission is requested, and prompts say "Tap".
  - **🔊 Coach voice.** Tap to mute or unmute; a red disc shows it's muted. Muting cuts the current line.
    - By voice: "mute" or "be quiet" (said on its own) to mute, and "unmute" or "talk to me" to unmute. Unmuting replies "Coach voice on." The coach can't hear while it's talking, so mute by voice between lines, or tap anytime.
    - A muted coach is fully silent: no announcements, replies, or spoken tips, and no music ducking. Form tips still appear on screen. The guide's Read Aloud still plays, because it's an explicit tap.
- **Heard chip.** A "Heard: …" chip confirms each recognized command for 1.5 s.
- **Voice Commands help.** A full-height sheet with large type, readable from across the room. It opens by voice ("what can I say", "help", "voice commands") or by long-pressing the microphone and choosing **Voice Commands**.
  - **Content:** `VoiceCommandHelp` generates every command from the parser's alias table, grouped as Sets, Exercises, Camera view, Info, Weights, Sound, and Finish; recording markers appear under Diagnostics while recording. Each shows its main phrase, a short description, and its alternates, and destructive commands are marked "Say it on its own". Because the list comes from the same table the parser uses, it always matches what's recognized.
  - **Header:** a "Right now" section shows the commands that fit the current phase (`WorkoutSession.suggestedCommands`). The header also shows the microphone state, with Open Settings or Try Again when needed, and live set progress.
  - **Toggles:** the header repeats both sound toggles, and shows an Unmute Microphone banner while muted.
  - **Behavior:** the workout keeps counting behind the sheet. "Close", "done", "go back", or "cancel" dismiss it. Info and sound commands (how many reps, which set, repeat that, mute, unmute) keep it open. Any command that changes the workout closes it and then runs. Opened by voice, the coach also says, "Here's everything you can say. Try start, pause, or how many reps. Say close when you're done."
- **Discovery.**
  - The first time voice works on this install, the coach says once after its intro: "Say 'what can I say' anytime to see voice commands" (`workoutCoach.voiceTipSpoken`).
  - While ready, the status line alternates every 4 s with "Say 'what can I say' for commands".
  - The how-to guide has a voice-commands row with a **Show Voice Commands** button.
- **Interruptions.** Calls and Siri pause the workout, stop listening, and restore other audio. Voice resumes when the system says to; the workout stays paused. Headphone route changes reinstall the microphone tap. A media-services reset rebuilds the audio engine.
- **Limits.** English only. Recognition can mishear in noisy rooms or with music from the phone's speaker; headphones help. Non-destructive commands such as "pause" are recognized anywhere in a sentence.

## Automated validation

The XCTest suite uses synthetic poses and injected services, so camera, microphone, speaker, and motion hardware are not needed. Run a focused class with:

    xcodebuild test -project PostureAnalysisApp.xcodeproj -scheme PostureAnalysisApp -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -only-testing:PostureAnalysisAppTests/WorkoutSessionTests

- **Guides and geometry:** ReadyGhostInvariantTests require every Ready-valid guide pose to calibrate; GhostCalibrationTests cover the fit and steady-tracking gates. WorkoutFramePipelineTests, WorkoutVisualStateTests, WorkoutGhostGeometryTests, and GeometryTests cover fallback sizing, bounds, mirroring, calibrated labels, interpolation, solver limits, and overlay resets.
- **Framing and off-screen joints:** OffscreenJointEstimatorTests cover edge, movement, age, rotation, planted joints, and reset. Framing and pipeline tests verify estimates affect counting only during a set, and invalidate form without stopping a rep.
- **Analyzers:** ShoulderPress, LateralRaise, HammerCurl, TricepsExtension, AirSquat, SitToStand, StiffLegDeadlift, RearLunge, DumbbellRow, DumbbellShrug, PushUp, WallPushUp, InclinePushUp, and GluteBridge analyzer tests run the guide motions through thresholds and rejected attempts. They cover scale/proportion changes, confirmation windows, per-side counts, gap recovery, locked references, and exercise-specific form cues. In particular, shrug and planted-push-up tests guard against reference ratcheting; wall/incline tests cover side reacquisition; push-up tests cover the conditional bottom dropout bridge; sit-to-stand tests cover bootstrap and relocation; bridge tests judge peak form at its peak.
- **Reducer and storage:** WorkoutSessionTests cover start holds, rest, stale events, count credit, plan changes, completion, and lifecycle behavior. SavedExerciseSetTests, BuiltInRoutinesTests, BuiltInRoutineRepositoryTests, RoutineEstimatorTests, and WorkoutHistoryTests cover stable routine data, estimate rules, and saved history.
- **Coaching and voice:** CoachingCueSchedulerTests and WorkoutTipLayoutTests cover scheduling and placement; VoiceCommandParserTests check phrase precedence, settling, weights, and that help matches aliases; PhoneTiltDetectorTests check the 1 s settle and 15°/10° hysteresis.
- **Regression tests:** Every new regression test must fail when its fix is reverted. Keep a synthetic failing case; never use a real recording.

New exercises should run their focused analyzer, session-count, and Ready-ghost tests before the full suite. The broad test inventory is in the named test classes; exercise-specific thresholds and rejection behavior are described above.

### Golden traces

`WorkoutGoldenTraceTests` pin the coach model's recorded events and effects, speech text and order, saved records, and the audio-session calls the model itself makes. Each scenario drives the real `WorkoutCoachModel` through `WorkoutCoachHarness` (manual clock and scheduler, fake camera, speech, audio session, and voice controller), with clock times and one line per recorded call:

- `>` lines are what the scenario did: appearing, camera and voice status, intents, voice commands, card taps, speech activity, and each batch of frames as one line, such as `> frames demo air_squat 553 frames @0.1 (55.3s)`.
- `t=` lines are what happened, on the coach's clock: recorded reducer inputs and commands, effective pipeline controls, tips, every spoken line with its exact text (muted or not, status or interrupting), repeats, model-issued audio-session calls, calls received by the fake voice controller, adaptive evidence, saved history records, and a `state` line whenever the phase, set, reps, camera, microphone, mutes, effort card, or offers change.

The scenarios are two full air-squat sets with rest, a two-item routine, pause and resume mid-set and Pause/Resume commands during rest, a muted coach, voice repeat, framing lost and regained, a corrective tip and its cooldown, a self-reported timed hold, Today's Session (bonus taken, bonus declined, Too Hard with the easier version), a calibration sample, and saving once. During rest, Pause produces the resting status hint and Resume produces the Start prompt; the rest timer continues and reaches its normal end. Each scenario runs twice without an observer and again with recording and CPU-heavy observers; all traces must match. The expected traces are string literals in `Tests/Support/WorkoutGoldenTraces.swift`.

The model sends `.sessionPhase` to the frame pipeline before processing a frame. The trace logs that control when it changes the pipeline's control state, along with other effective controls. It does not record repeated no-op controls or every raw reducer effect, including redundant effects. State sampling may also miss a transient change that reverts before the next trace call.

A mismatch fails with the first differing line, the expected and actual line, and nearby context. Set `FMP_GOLDEN_PRINT=1` directly or, through `xcodebuild`, run:

    TEST_RUNNER_FMP_GOLDEN_PRINT=1 xcodebuild test -project PostureAnalysisApp.xcodeproj -scheme PostureAnalysisApp -destination 'platform=iOS Simulator,name=iPhone 15 Pro' -only-testing:PostureAnalysisAppTests/WorkoutGoldenTraceTests

Each actual trace is printed ready to paste and attached to the result; tests still fail until the literal is replaced. Change a golden only for an intended behaviour change, and give the reviewed reason in the PR: which lines changed and why.

Limits: `FakeSpeechCoach` bypasses real speech activity, ducking, queue handling, and synthesizer callbacks; scenarios drive speech activity themselves. `FakeVoiceController` bypasses the production voice controller's listening and audio calls, including recognizer stop/restart behavior. Camera and tilt start/stop calls are not logged. `WorkoutObservationTests` exercises the production `WorkoutCoachHistory.save` helper and successful-save observer delivery; it does not exercise the SwiftUI view's `historySaved` lifecycle guard, which remains untested. The audio facade PR preserved the voice and audio parity tests (`VoiceListeningParityTests`, `AudioSessionParityTests`, `SpeechActivityTraceTests`).

## Adding an exercise

Every new camera-tracked exercise ships with full guidance, even when the request only names it:

For a self-reported exercise, use this lighter checklist: add the guide and Read Aloud steps, a demo figure where possible, presentation metadata, documentation, and a placeholder thumbnail until an approved photo is ready. Do not add a ghost, analyzer, or threshold lines.

1. One folder under `Workout/Exercises` (definition, configuration, analyzer) and one line in `ExerciseCatalog`.
2. Guide: follow [Workout Exercise Guidance](../AGENTS.md#workout-exercise-guidance). Add the exercise's steps, Read Aloud, start instruction, motion keyframes, and needed `FigureShape` values; make the first `ArmMotion` keyframe the start pose; ensure `ExerciseDemoFigureView.bounds(for:cameraView:)` fits the full motion.
3. Setup ghost: follow the [Ready-joint sizing invariant](../AGENTS.md#workout-exercise-guidance). `ReadyGhostInvariantTests` checks every catalog exercise. Use a fallback in `WorkoutFramePipeline.metricsReference` or `WorkoutGhostGeometry`; don't tighten framing or add required joints just for ghost sizing.
4. Threshold lines that match the movement's direction. Don't assume "top" means higher wrists.
5. Validate the thresholds by running the guide's own demonstration through the analyzer. Expect exactly one rep per loop at any scale and proportions, with a scale-invariant ruler such as arm length. Report any deviation from the planned thresholds.
6. Coaching: corrective cues with stable `CoachingCueID`s, priorities, and emphasized joints; visual-only reminders; and a `MotionEnvelope`. The demonstration should raise no cues.
7. Declare `plantedJoints` for joints that rest on the floor during a rep.
8. Voice aliases (`ExerciseDefinition.voiceAliases`); the parser, the help list, and the every-phrase test pick them up.
9. Docs: the rep rule section, the coaching cues, and physical-device checklist items.
10. Presentation: add the short name, muscles, filter groups, gradient token, SF Symbol, equipment and camera-setup lines, plus watch items keyed to the exercise's own cue IDs in `Workout/Exercises/ExercisePresentation.swift` (`ExerciseCatalogTests` enforces this).
11. Non-diagnostic wording: never comment on grip, wrist rotation, dumbbell orientation, or injury.
12. Session recordings: make `<Name>Configuration` `Codable` and pass `diagnostics: ExerciseDiagnostics(configuration, definition: definition(configuration:))`, so recordings capture the tuning and replay can rebuild it (`ExerciseDiagnosticsTests` enforces this).
13. Rejections: wherever the analyzer lets an attempt go without counting it, add a `RepRejection` to `ExerciseAnalysis.rejections`. Use `RepRejection.lost` for a gap, a counting stop, a side switch, or an expired reference, since nothing is lost at the start position. Report a counted end reached too quickly as `.tooFast`, and paired exercises report `.partialEnd`. `RepRejectionTests` runs every catalog demonstration clean, with a mid-rep gap, and with counting stopped mid-rep.
14. Camera views: consider both front and side-on views for each camera-tracked exercise, following [Workout Exercise Guidance](../AGENTS.md#workout-exercise-guidance). Implement both where the movement is visible in both; record why a view does not apply in the [Camera views](#camera-views) table. With both views, implement `ExerciseAnalyzing.attemptInProgress()` and `resume(_:)` so an attempt past its counted end carries across a turn; the defaults carry nothing.

**Rep rejections.** Every analyzer says why it let an attempt go: `tooFast` (duration, minimum), `partialEnd` (which arms reached the end), `trackingGap` (seconds, maximum), `countingStopped`, `sideSwitched`, and `referenceExpired`. Each of the last four also records how far the attempt had got: `moving` or `reachedEnd`. Recordings write them on the frame (`rej`). The viewer rings them in the reps lane and logs "Attempt not counted", and the MCP overview lists them, so a missed rep reads as form (too fast, one arm short) or tracking (a gap, counting stopped). Shallow attempts are judged as form attempts instead (`forms`). Rejections are diagnostic only: counting never reads them.

## Future options

- `VNDetectHumanBodyPose3DRequest` (iOS 17) could reduce front-view foreshortening of elbow angles.
- RTMPose would need a bundled model, a person detector, and Core ML conversion. That is a lot of added work for little gain on front-view arm joints.

## Physical-device checklist

Simulator tests cannot validate the camera, Vision detections, speech, or audio ducking. On an iPhone 15 Pro (`make ios`):


### Guide, setup, and camera behavior

- [ ] **1.** On a fresh install (deleting the app resets the guide), opening the coach shows the guide before any permission prompt. Read Aloud lowers your music and then restores it. Start Workout leads to the camera. Reopening the coach skips the guide. The ⓘ title reopens it, and doing so mid-set pauses the set.
- [ ] **1a.** The workout shows five buttons: Close, sound, mic, Guide and the skip button. A tap on the skip button opens one card beside it, pointing at it, while the other four fade: before a set, Switch exercise (and Skip to next exercise in a Saved Set); mid-set, Next set nearest the button, then those and Restart set. No row reads as the label of another button. Each row does what it says and closes the card. Also close it with a second tap, a tap elsewhere (nothing else happens, Pause and the faded buttons included), by folding, and by waiting 6 s. Touch and hold opens nothing. Try it in a tent both ways and in a laptop. With VoiceOver: "Next set and more", collapsed or expanded; focus moves to the first row, the faded buttons are skipped, a two-finger scrub closes it, and it stays open.
- [ ] **2.** Grant camera access and follow the framing guidance. Verify the headroom prompt when standing too close, and the left/right prompts.
- [ ] **3.** For every exercise, the ghost figure loops at the ideal spot as soon as the coach opens, before you're in view, and nothing starts. About 0.6 s after you're in view it glides onto you, with your arms or legs exact and the body around them. About 1 s after you step out, it glides back. Hold-to-start from Ready works as before. For shoulder press, holding the dumbbells just above your shoulders shows the Hold ring beside you, filling over about 1 s, and then starts the set. Letting go early hides the ring. During rest it never starts before the timer ends.
  - [ ] Getting into position with a hand out of frame does not make the exercise Ready.
  - [ ] During rest, the ghost figure stays visible; in a Saved Set, the rest before the next exercise previews that exercise.
  - [ ] With Reduce Motion, the ghost shows two still poses and no glide.
  - [ ] The posture assessment's reference overlay looks unchanged.
- [ ] **4.** Turn on Joint angles (Settings, under Workout) before opening the coach. At the start position, each arm should read below 0.6 and 115° (↓). At the top, above 0.8 and 140° (↑). Do the same press close to the phone and far from it: the readings should be about the same. Each arm's Start segment turns solid at the start, and its Top segment turns solid green only once the wrist passes it with the arm nearly straight. The segments shouldn't drift while you press.
- [ ] **5.** Lean the phone back more than 15°: after about a second, the tilt warning appears and is spoken. Stand it upright and the warning clears.
- [ ] **6.** Do 10 presses and check that the count is exactly 10, with no double counts when pausing near either threshold. A half press must not count, and neither must a rep finished after stepping out of view mid-rep.
  - [ ] Stand close enough that your hands leave the top edge at lockout: reps still count, and the coach doesn't say "I can't see you."
  - [ ] Walk out of frame mid-set: counting pauses and the coach says it can't see you, as before.
- [ ] **6a. Shoulder press, side-on:**
    - Leave Camera setup on Auto. Face the phone, then turn side-on at Ready: the coach says “Side-on view.”, the HUD tag shows “Side-on”, and the ghost redraws in profile and fits the arm nearer the phone. Hold the dumbbells just above your shoulders to start.
    - Do 10 presses close to the phone and 10 farther away, facing each way; every set counts to 10. Ten clean reps bring no corrective cues.
    - Do two half presses in a row: neither counts, and the coach says “Press all the way up.” after the second half press, not after the first.
    - Press slowly, 3 s up, a 1 s hold, and 3 s down: every rep counts.
    - Lean back during a press: “Keep your body upright.” Finish a few presses with your hands well in front of your shoulders: “Press straight up.” With your hips out of view, the upright cue never appears.
    - Turn mid-set from facing to side-on and back: the phase and counted reps stay, and there's no “I can't see you” prompt. Press up, turn, lower: the rep counts once. Watch that pressing overhead while facing the phone never switches the view.
    - Lock Side-on by voice (“side view”), then lock Front by tapping the workout title; both keep the reps and survive a relaunch.
- [ ] **7a.** Mid-set, open Control Center, then Notification Center, then the app switcher: nothing counts, and on return the set resumes by itself. Repeat during a timed hold and a rest: neither has advanced.
- [ ] **7.** Background the app or lock the phone mid-set. The set must be paused on return, with no added reps. Then resume.
- [ ] **8.** Leave the screen idle for longer than the auto-lock interval and confirm it never locks.

### iPhone Duo

- [ ] **Duo clock.** On the phone, send the `fold` probe ([Probing](foldable.md#probing)) and see whether the system reports the clock and battery as an occlusion region. It has not been checked; without a report, the layouts take the block from `DuoPostures`.

### Voice, audio, and permissions

- [ ] **9.** With Spotify or Music playing, the music must lower only while the coach speaks and must never stay lowered, including after ending the workout or closing the screen mid-sentence.
- [ ] **10.** Voice, for a whole set without touching the phone: allow the microphone and speech prompts (they follow the camera prompt). Then say "start", "how many reps", "pause", "resume", "next set", and "end workout". Each one shows a "Heard" chip.
- [ ] **11.** The coach never reacts to its own speech, and "stop" pauses rather than ending. Chatting in sentences such as "I might end workout later today" doesn't end the workout.
- [ ] **12.** Turn on airplane mode: voice commands still work, because recognition is on-device.
- [ ] **13.** Deny the microphone or speech permission. The microphone shows "permission needed", tapping it offers Settings, and the buttons still work. Grant it in Settings and return.
- [ ] **14.** During a set, take a phone call or invoke Siri. The set pauses and music isn't left lowered. Afterward voice resumes, and saying "resume" continues the set.
- [ ] **15.** With AirPods playing music, voice commands still work and the music stays in the headphones.
- [ ] **16.** Voice Commands help:
    - Mid-set, say "what can I say". The sheet opens, the coach explains it, and reps keep counting; the header's count updates.
    - "How many reps" answers with the sheet still open. "Close" dismisses it. Reopen it and say "pause": it closes and the set pauses.
    - It also opens by long-pressing the microphone and choosing **Voice Commands**.
    - With the microphone or speech permission denied, the sheet shows Open Settings.
- [ ] **17.** On a fresh install:
    - the coach says the "what can I say" tip once after its intro, and not on later opens;
    - while ready, the status line alternates with the commands hint;
    - the guide's **Show Voice Commands** button closes the guide and opens the help.
- [ ] **18.** Sound and microphone:
    - While the coach speaks, 🎙 stays a microphone (dimmed).
    - Tap 🔊 mid-sentence: speech stops and music returns to full volume immediately. Nothing more is spoken until you tap 🔊 again or say "unmute", which replies "Coach voice on."
    - Say "mute" between lines to mute the coach by voice.
    - Tap 🎙 while it's listening: it turns red, and prompts switch to "Tap". Tap again to resume listening.
    - Say "stop listening": the mic mutes. Long-press 🎙 and choose Voice Commands.
    - Close and reopen the coach: both mutes are remembered, and a muted mic doesn't start listening (no orange recording dot).

### Form coaching and overlays

- [ ] **19.** Form tips (turn on Joint angles to see the "Last rep" values):
    - Do a few half presses: after the second, the coach says and shows "Press all the way up." with your elbows and wrists amber.
    - Drop the weights quickly from the top for a few reps: "Lower with control."
    - Press with one arm clearly behind the other: "Press both arms evenly."
    - From the top, lower only to forehead height and press again, twice: "Lower to just above your shoulders."
    - With your hips in view, lean sideways for a second: "Keep your torso centered." With hips out of view, it never appears.
    - Ten clean reps at the guide's pace bring no corrective cues.
- [ ] **20.** No cue repeats within 10 s. Cues start at least 4 s apart, except when a more important cue replaces the one on screen. A cue never cuts off a voice reply or announcement.
- [ ] **21.** Tips never cover your arms or the HUD during the press, at the bottom or the top of the rep, standing far or close. Standing so close that your body fills the screen, cues are spoken without a tip.
- [ ] **22.** A reminder (for example "Brace your core.") appears at set start, isn't spoken, and another appears about every 25 s while reps stay clean.
- [ ] **23.** Mute the coach: tips still appear, silently. With Reduce Motion on, tips appear and disappear without fading.
- [ ] **24.** Voice commands keep working mid-set while cues are spoken. Saying "repeat that" right after a cue repeats it.
- [ ] **25.** Restarting the set, finishing it, or switching exercise clears the tip and the amber joints immediately.

### Exercise, routine, and history coverage

- [ ] **26.** Exercise launch: start shoulder press from Train quick start and confirm the camera opens after its guide. Open Library, choose hammer curl, and verify the first-use guide appears before the camera prompt. Closing the camera returns to the screen that launched it.
- [ ] **27.** Hammer curls, simultaneous: with both arms hanging straight, the Hold ring fills and the set starts. Curl both arms together 10 times; the count reaches 10 and the set completes. The HUD shows "L · R" counts, and each arm's Start line sits below its elbow and its Top line above it, with labels clear of the arms.
- [ ] **28.** Hammer curls, alternating: curl left, then right, and so on. The count goes up once both arms have done a rep ("L 3 · R 2" shows 2). Curling one arm up again from halfway, without hanging straight, doesn't count; after two of those, "Straighten at the bottom." plays. Half curls get "Curl all the way up."
- [ ] **28a. Hammer curls, side-on:** Stand side-on with the near arm's shoulder, elbow, and wrist visible. Complete 10 curls close to the phone and 10 farther away; both sets count to 10. Drift the elbow by more than 0.35 upper-arm lengths from its hanging baseline and the coach says “Keep your elbows by your sides.” Lean so the shoulder-to-hip position changes by more than 0.35 upper-arm lengths and it says “Keep your body still.” Present the other arm as the clearer complete arm by at least 0.2 confidence; the selector changes arms, drops any curl in progress, and counts the next full curl once.
- [ ] **28b. Camera views:** Start Hammer Curl in Auto facing the phone and count reps. Turn side-on mid-set; Side-on appears after the stance holds, the phase and counted reps stay, and there is no “I can't see you” prompt during the turn. Turn, then curl straight away: the rep counts. Curl up, turn, lower: the rep counts once. Form tips wait until the turn ends. Turn back and Front returns. Hold a three-quarter stance; the view stays settled without flapping. Lock Side-on by voice, then choose Front by tapping the workout title mid-set; both changes keep the phase and counted reps and update the HUD tag. Relaunch and confirm the lock remains. On Exercise Detail, choose Camera setup and confirm Auto, Front, and Side-on appear with the saved choice selected. Set Auto, start a new set, and turn at Ready; hear “Side-on view.” Turn during rest and hear no automatic view announcement.
- [ ] **29.** Switching mid-set: during a press set with a few reps, tap the skip button, choose **Switch exercise**, then Hammer Curl. It asks to discard the reps; confirm, and the curl guide (first time) or setup line follows, with no leftover tip, amber joints, or press lines. Say "change exercise", then "cancel": you're back where you were. Switch back to the press: it resumes at its next set.
- [ ] **30.** Completion: finish both sets of a standalone exercise. The completion card fades in with each set's reps and the total, and the coach names the buttons (no more "push end").
    - **Another Round** (or say "another round") starts set 1 again.
    - **Choose Exercise** (or "change exercise") opens the chooser; Cancel returns to the card.
    - **End Workout** (or "end workout") returns to Train without a duplicate summary. Finish a Saved Set and confirm its full workout summary appears, with Done returning to Train.
    - Ending mid-set with the stop button still asks for confirmation and shows the summary. Check that the message matches what History then shows: before any rep, mid-set with reps, and on a self-reported set not marked done.
- [ ] **31.** Band triceps extension, side-on:
    - Stand side-on with the band under your feet. Framing asks you to stand side-on until one arm is in view.
    - The ghost figure appears on your nearer shoulder, facing your way, with no dumbbells.
    - Stand close with your hips out of frame and your hands behind your head: the ghost figure still appears.
    - Holding your hands behind your head fills the Hold ring. Ten extensions count exactly 10.
    - Turn to face the other way between sets: tracking follows the nearer arm.
    - Folding your hands fully behind your head (where the camera can't see them) still counts. The coach doesn't say it can't see you, and the next rep starts.
    - Stand close enough that lockout takes your hands above the top edge; the rep still counts. Hands behind the head behave as before.
    - Half extensions get "Straighten both arms fully."
    - Letting the elbows drift forward gets "Keep your elbows pointing up."
- [ ] **32.** Air squats:
    - Step back until framing stops asking to see your whole body. Standing still doesn't start the set; the status says to say "start".
    - The ghost figure shows how low to go.
    - Lower the phone until your head and shoulders are cropped: the ghost figure still appears.
    - Fifteen squats to thighs-level count exactly 15, and half squats don't count ("Squat a little deeper.").
    - Squatting again from halfway gets "Stand all the way up."
    - Letting the knees cave in gets "Keep your knees in line with your toes."
- [ ] **32b.** Air squats, side-on:
    - Leave Camera setup on Auto. Face the phone, then turn side-on at Ready: the coach says “Side-on view.”, the HUD tag shows “Side-on”, and the ghost redraws in profile, fitted to your body and facing your way. Say "start".
    - Do 10 squats facing each way, close to the phone and farther away; every set counts 10. Half squats don't count and get “Squat a little deeper.” Ten clean reps bring no corrective cues.
    - **Stand ↑** and **Squat ↓** sit at hip height behind you and hold still while you move, even when you turn your head at the bottom.
    - A slow squat counts once: 3 s down, 3 s paused, 3 s up, and again with a 10 s pause.
    - Fold well forward at the bottom of a few squats: “Keep your chest up.” A normal forward lean never triggers it.
    - Squatting again from halfway gets "Stand all the way up."
    - Turn mid-set from facing to side-on and back: the phase and counted reps stay, and there's no “I can't see you” prompt. Squat down, turn, stand: the rep counts once. Watch that squatting while facing the phone never switches the view.
- [ ] **32a.** Sit-to-stand, front-on with a sturdy chair behind you:
    - Stand in view until framing stops asking to see your whole body, then sit near the front of the chair. The ghost figure shows the seated pose with a seat line under the hips, sized to your shins. Sitting still doesn't start the set; the status says to say "start".
    - Press Start while seated, without standing first: ten stand-and-sit reps count exactly 10, the first included. Joint angles reads about 0.2 seated and about 1 standing once you have stood, and **Seat ↓** and **Stand ↑** stay still while you move.
    - Press Start while standing: nothing counts and no seated checkpoint appears. Sit, stand, and sit again is the first rep.
    - Rising partway and sitting back gets "Stand all the way up."
    - Dropping into the chair gets "Sit down slowly."
    - Letting the knees fall toward each other while rising gets "Keep your knees apart."
    - When Today's Session prescribes the floor rung, the exercise reads Partial Sit-to-Stand, and lowering only until you touch a higher seat counts.
- [ ] **32c.** Sit-to-stand, side-on:
    - Leave Camera setup on Auto. Turn the chair side-on and sit: the coach says “Side-on view.”, the HUD tag shows “Side-on”, and the ghost shows a seated profile fitted to your body, facing your way. Say "start".
    - Do 10 reps facing each way, close to the phone and farther away; every set counts 10. Ten clean reps bring no corrective cues.
    - **Seat ↓** and **Stand ↑** stay still while you move.
    - Take one rep very slowly, pausing halfway up and standing for 15 s: it counts once.
    - Rising partway and sitting back gets "Stand all the way up." Dropping into the chair gets "Sit down slowly."
    - With Today's Session on the floor rung, lowering only until you touch a higher seat counts side-on too.
    - Stand up facing the phone, turn the chair side-on, and sit: the rep counts once, and the counted reps stay. Try it the other way round.
    - With Camera setup still on Auto, sit facing the phone and do 10 reps, leaning forward to stand each time: the set counts 10 and the coach never says “Side-on view.”
- [ ] **33.** One-arm row:
    - Stand side-on with your left arm nearer the phone, bent forward with a hand on a bench. Holding the dumbbell straight down fills the Hold ring and starts "Set 1 of 2 · Left arm".
    - Keep your hip out of frame: the ghost figure still appears.
    - Row 8–10; at 10 (or "next set") the coach says to switch to your right arm, with no rest timer.
    - Turn around; the ghost turns with you, and the right arm's set starts the same way. After both arms, rest starts.
    - Half pulls get "Pull your elbow up past your back."
    - The summary and completion card list "Set 1 L", "Set 1 R", and so on.
- [ ] **34.** Push-ups:
    - Lay the phone on the floor a long step in front of your hands, propped to lean back, and get into a plank facing it. No tilt warning appears.
    - With your shoulders about a fifth of the frame width apart and your hands a little below the middle of the screen, no distance prompt appears and the coach says "Looks good…".
    - The ghost figure rises from your hands. Holding the plank fills the Hold ring.
    - Move the phone closer until your shoulders span about a quarter of the frame width: the coach says "Move the phone farther from your hands…", doesn't say "Looks good…", and the Hold ring doesn't fill. Move it back: the prompt clears and Ready returns.
    - With your shoulders about a fifth of the width apart, Ready passes wherever your hands sit vertically in the frame.
    - Ten push-ups to the Down line count exactly 10. Shallow ones get "Go a little lower."
    - Say "start" with your hands near the bottom edge of the frame; reps still count.
    - A brief shoulder dropout at Down still counts once; a dropout during lowering, raising, or after moving the hands resets the attempt.
    - Hold the bottom for about five seconds with your face down, then push up. It counts once, and the coach never says "I can't see you."
    - Lower with your face down and keep it down as you push back to straight arms. Hold the top for a second before looking up. It counts once, and the coach never says "I can't see you."
    - Dropping fast gets "Lower with control."
- [ ] **34a.** Push-ups, side-on:
    - With Camera setup on Auto, stand the phone upright on the floor beside you, a few steps away, and get into a plank side-on to it. The coach says "Side-on view.", the HUD title shows **Side-on**, and Ready returns with a side ghost whose hands rest on a floor line.
    - Ten push-ups count exactly 10, facing either way. Shallow ones get "Go a little lower."
    - Let your hips sag at the bottom, then pike them: each gets "Keep your body in a straight line."
    - Do one very slow push-up with an eight-second pause at the bottom. It counts once.
    - Mid-set and during rest, kneel up facing the phone: the view does not change.
    - Between workouts, put the phone back in front of you: setup returns to the floor view, and the coach says "Floor view."
    - Starting from the floor view, get into the side-on plank quickly and hold still. The set starts only after "Side-on view.", never in the floor view.
    - Say "side view" and "front view" during setup; each switches, and the choice is kept after relaunch.
    - With Joint angles on: compare `h` and the elbow angle at your real top and bottom with 0.8 / 150° and 0.75 / 110°.
- [ ] **35.** Wall Push-Up, side-on:
    - Stand an arm's length from a wall with your feet hip-width apart, hands on the wall at shoulder height, and turn side-on to the phone. Framing accepts either side's shoulder, elbow, wrist, and hip; the ankle is optional.
    - The ghost shows a standing side figure leaning into a wall. Its hands stay on the wall line, and the shoulder, hip, knee, and ankle stay in one straight line through the bend.
    - Holding straight arms against the wall fills the Hold ring and starts the set. The Up and Down segments sit at the shoulder positions implied by `h`; 10 complete reps finish the set, with 45 seconds of rest.
    - Turn to face the other way before a set and confirm it still counts. With Joint angles on, check Up at `e ≥ 150°`, `h ≥ 0.75` and Down at `e ≤ 115°`, `h ≤ 0.6`.
    - A short bend gets "Bend your elbows a little more." Letting the hips sag or pike with the ankle visible gets "Keep your body in a straight line." Bending again before returning to Up gets "Press all the way back."
    - The shallow variant labels its Down segment "Bend a little ↓" and counts its own shallower demo; a full-depth rep also counts. Its thumbnail remains a symbol placeholder until a photo is approved.
- [ ] **36.** Incline Push-Up, side-on:
    - Put your hands on the edge of a sturdy bench, table, or counter, a little wider than your shoulders, and walk your feet back until your body is one straight line, 30–45° from the floor. Turn side-on to the phone. Framing accepts either side's shoulder, elbow, wrist, and hip; the ankle is optional.
    - The guide and ghost show a side figure leaning about 35° with its hands on a bench line at hip height. The hands stay on the bench and the body stays one line while the chest lowers to the edge. It does not look like the wall or floor push-up.
    - Holding straight arms on the bench fills the Hold ring and starts the set. The Up and Down segments sit at the shoulder positions implied by `r`, square to the line from your hand to your shoulder. Ten complete reps finish the set, with 60 seconds of rest.
    - Try a low surface and a high one, and facing either way. With Joint angles on, check Up at `e ≥ 150°`, `r ≥ 0.85` and Down at `e ≤ 105°`, `r ≤ 0.7`. The slope should not change what counts; record `e` and `r` at the bottom of your usual rep.
    - A short lowering gets "Lower your chest a little more." Letting the hips sag or pike with the ankle visible gets "Keep your hips in line." Lowering again before pressing to straight arms gets "Press all the way up."
    - Turn around between sets: the other arm takes over without carrying half a rep. Its thumbnail is a symbol placeholder until a photo is approved.
- [ ] **37.** Stiff-legged dumbbell deadlift, side-on:
    - Stand side-on with your whole body in view. Framing asks for both until one side's shoulder, hip, knee, and ankle are visible.
    - The guide and ghost show standing → hip hinge → standing, with soft knees and the dumbbells close to the legs at shin level.
    - Standing still does not start the set; the status says to say "start" or tap Start.
    - Hinge to the Hinge line and return fully to Stand. The coach announces the target range at 8 and completes at 10; rest is 60 seconds.
    - Turn to face the other way: tracking and the ghost follow the visible side.
    - A shallow hinge gets "Hinge a little deeper." Squatting gets "Push your hips back, knees soft." Re-hinging before standing gets "Stand all the way up."
    - Let the weights drift away from the shin: "Keep the weights close to your legs." When the wrist is out of view, this cue stays off.
- [ ] **38.** Dumbbell rear lunge, side-on:
    - Stand side-on with your whole body in view. Framing asks for one side's shoulder, hip, knee, and ankle.
    - The guide and ghost show standing → rear step and lowered lunge → standing. The front foot stays planted, both knees bend, the torso stays upright, and the dumbbells hang at your sides.
    - Standing still does not start the set; the status says to say "start" or tap Start.
    - Lunge until the hip passes the Lunge line, then return fully to Stand. Eight reps complete each leg set; rest is 60 seconds.
    - Start with the left leg stepping back. After its set, the coach says "Left leg done, N reps. Switch: step back with your right leg." The HUD names each leg, the two sets switch without rest, and you do not turn around between legs.
    - Face the other way between workouts: the ghost follows you, and the analyzer still counts a rear lunge without inferring the stepping leg from Vision's left/right labels.
    - A shallow lunge gets "Lower a little deeper." A short step gets "Step back a little farther." Re-lowering before standing gets "Stand all the way up." Leaning forward gets "Keep your chest up."
- [ ] **39.** Lateral Raise, front-on:
    - Stand tall with one dumbbell in each hand at your sides. The guide and ghost show the arms down → out to shoulder height → down, and the whole arm span stays inside the figure bounds.
    - Start requires `h ≤ −0.75`; Top requires `h ≥ −0.2` and `o ≥ 0.75`. Joint angles should be stable close to and far from the phone. A front raise and a half raise do not count.
    - Ten lateral raises count exactly 10. Try one arm late, a low or bent arm, a shrug, and a sideways torso drift; verify each cue and that the shrug cue needs the nose and torso cue needs the hips.
- [ ] **40.** Dumbbell Shrug, front-on:
    - Stand tall facing the phone with a dumbbell in each hand at your sides and your head in view. The guide and ghost show the shoulders rising toward the ears and lowering, with straight arms and the head and hips still. Over your relaxed shoulders, the ghost's shoulders and arms rise above yours.
    - Holding the start with straight arms fills the Hold ring. Twelve shrugs count exactly 12, and the set completes at 12.
    - With Joint angles on, `lift` reads near 0 relaxed and above 0.10 at the top, both close to and far from the phone. Record the values for tuning the 0.04 Rest and 0.10 Top thresholds.
    - Rising onto your toes, bending your elbows, or curling without lifting the shoulders does not count.
    - Half shrugs get "Lift your shoulders higher." One shoulder lower than the other gets "Lift both shoulders evenly." Bent elbows while lifting get "Keep your arms straight." With hips in view, a sideways drift gets "Keep your torso still"; with hips out of view, it never appears.
- [ ] **41.** Glute Bridge, supine side-on:
    - Stand the phone upright at floor level, side-on, and far enough back to frame your shoulders through your feet. The guide shows your head and shoulder on the floor, feet planted, arms reaching toward your feet, and a straight shoulder–hip–knee line at the top. The upright-phone tilt warning remains available.
    - Lie on your back with bent knees and flat feet. Framing accepts either full side and asks for your whole body. The ghost matches the starting shoulder, hip, knee, and ankle, then follows the bridge using the measured torso, thigh, and shin to reach a straight top while keeping its near-side labels aligned.
    - With Joint angles on: Down and Up rulers stay fixed through the rep and read **Down ↓** and **Up ↑**. Compare `φ` at a close and far distance and facing either direction. Do not expect lying still to auto-start; tap Start or say "start".
    - Complete 12 reps in each set. Count each rep on the confirmed Down return; wait at Down for two seconds before a quick lift and confirm it does not count. A half bridge gets "Lift your hips higher." An over-arched peak gets "Stop at a straight line." Feet too far away get "Bring your feet a little closer." Re-lifting before returning to Down gets "Lower all the way down." Clean reps get no corrective cues, and visual reminders appear during the set.
- [ ] **42.** Saved Sets:
    - Create "Upper Body" with shoulder press 2 × 8–10, hammer curl 2 × 10, and shoulder press again 1 × 12. Reorder by dragging, save, quit the app, and reopen: it's still there in order. Duplicate it and delete the copy.
    - Start it: the HUD shows "Exercise 1 of 3".
    - After the last press set, rest begins with "Up next: Hammer Curl"; when rest ends, curls are set up, and nothing counts until you start.
    - Say "next exercise" mid-curl: it skips to the second press, which starts at set 1 of 1.
    - The final card lists the press as completed, curls as skipped, and the last press.
    - In Library, open Hammer Curl and adjust it to 3 × 12, start it, and confirm the set completes at 12. Reset to Default restores 2 × 10.
    - Starter routines appear under **Starter routines** after the user's routines and **Create Routine** tile.
    - Starter routines cannot be edited or deleted. **Duplicate to Edit** opens a fresh editable copy; cancelling leaves no copy behind.
    - Start **Upper Body** and confirm it runs Push-Up → Row → Press with one set each, then finishes in under seven minutes.
    - Start **Chest & Arms** and confirm it runs Push-Up → Hammer Curl → Triceps Extension with one set each, then finishes in under seven minutes.
    - Start **Lower Body** and confirm it runs Air Squat 10 → Stiff-Legged Dumbbell Deadlift 8 → Dumbbell Rear Lunge 5 each leg. The estimate is 332 seconds and it finishes in under seven minutes.
    - Start **Shoulders & Arms** and confirm it runs Shoulder Press 8 → Lateral Raise 8 → Hammer Curl 10. The estimate is 344 seconds and it finishes in under seven minutes.
    - Start **Back & Posture** and confirm it runs Dumbbell Row 10 each arm → Dumbbell Shrug 15, two exercises with one set each. The estimate is 285 seconds and it finishes in under seven minutes.
    - Start **Legs & Glutes** and confirm it runs Air Squat 10 → Stiff-Legged Dumbbell Deadlift 8 → Glute Bridge 10, one set each. The estimate is 322 seconds and it finishes in under seven minutes.
- [ ] **43.** History:
    - Finish two press sets and end the workout. Workout History from Progress shows it, newest first.
    - Open it, add 17.5 lb to set 1 with "Also for the later sets", and set 2 shows 17.5 lb too. Change set 2 to 8 kg and remove it again.
    - Band triceps take a band name, and push-ups and squats show no weight control.
    - Closing the coach after a finished set (without ending) still saves it. Opening and closing without a set saves nothing. Swipe to delete a workout.
- [ ] **44.** Weights by voice:
    - Mid-set, say "my weights are seventeen point five pounds". The coach says "17.5 pounds.", the Heard chip shows it, and the HUD shows 17.5 lb.
    - The next set keeps 17.5 lb. Say "weight 8 kilograms" mid-set, and the history shows 17.5 lb for set 1 and 8 kg for set 2.
    - With band triceps, say "using the red band".
    - With music playing, saying "I lost five pounds" in conversation sets nothing.
    - Mid-set, say "weight 17.5 pounds" (often heard as "wait"): the set doesn't pause, the coach says "17.5 pounds.", and the HUD shows 17.5 lb.
    - Say "wait" on its own: the set pauses after about a second. "Pause" and "stop" still pause right away.

### Developer recordings

- [ ] **R1.** With a Debug build, the REC chip shows beside the microphone chip during a workout. Settings › Developer diagnostics › Workout recordings lists the workout afterwards with its length and size. Share sends a readable `FMP <exercise> <date>.json` file that previews as text, and Copy report pastes a text report with the timeline and tracking-loss windows.
- [ ] **R2.** Tap REC mid-set: the chip shows "Marked m:ss" for about 3 s and the coach says "Marked." With the coach muted, the chip still confirms but nothing is spoken.
- [ ] **R2a.** Mid-set, say "mark that, the rep should have counted": about 1.5 s after you stop talking, the chip shows "Marked m:ss", the coach says "Marked.", and the recording's marker carries the note. "Note, pause didn't work" marks without pausing. Voice Commands lists the marker phrases under Diagnostics only while recording.
- [ ] **R3.** Run a Saved Set, then `make diagnostics`: the recording lands in `diagnostics/sessions/`, its id matches the History entry, and its markers and frame count are listed.
- [ ] **R4.** Background the app mid-set and return: the recording continues, with a gap in frames. Force-quit mid-workout: the recording is listed as incomplete with its markers and frame count, and still pulls.
- [ ] **R5.** Turn Record workouts off: the next workout shows no REC chip and adds no recording.

### Posture camera and settings

- [ ] **45.** Afterward, confirm realtime posture correction still works.
- [ ] **46.** In realtime posture correction, open the gear menu labeled **Feedback settings**. Check Camera tilt compensation, Horizon line, Alignment targets, and the 2 / 5 / 10 per second refresh rate. Change each value in the menu and in Settings → Camera & framing; both places should show the same value.
- [ ] **47.** Set Rest between sets to **Exercise default** and confirm shoulder press rests for 90 seconds and hammer curls are 60 seconds. Lateral raises also rest for 60 seconds. Set rest to **45 seconds** and confirm each exercise shows a 45-second countdown and matching progress bar. One-arm rows switch sides without a rest, then rest after the second arm. **Skip rest** still starts the next set immediately.
- [ ] **48.** Set Weight units to **kg**. A new History weight entry starts with kg selected, and saying "my weights are twenty" records 20 kg. Saying "my weights are twenty pounds" records 20 lb. Existing history entries keep their recorded unit and value.
- [ ] **49.** Turn **Start by holding position** off. Holding the shoulder press start position does not begin a set; tapping play and saying "start" do. The ready status says "Tap play to start" without voice and "Say ‘start’ or tap play" when voice is available. Air squats still require an explicit start.
- [ ] **50.** Restore defaults and confirm **Exercise default**, **lb**, and Start by holding on. Verify press rests for 90 seconds and curls and lateral raises rest for 60 seconds; holding the press start position still starts the set.
- [ ] **51.** Today's Session and the effort card (needs a calibrated family; see [Adaptive training](adaptive-training.md)):
    - In Settings → Developer diagnostics → Adaptive training, **Start Today's Session** is enabled only when Today's Session reads as ready. Tap it and the coach opens with a one-item plan named "Today's Session".
    - Finish a 1-rep item. The "How was that?" card appears over the camera, clear of the bottom controls, with the amount (1 rep), − and +, **Too Hard**, **Okay**, **Easy**, and **Skip**. Rate it, then close the coach.
    - The completion screen waits for the answer, then reads "Today's session complete", with the real length (such as "40 s") instead of "<1m".
    - Reopen the Adaptive training page: Recent evidence shows the item with its prescribed and confirmed amounts, the effort you chose, and the decision and codes the engine made. Repeat with − to change the amount (confirmation reads "user") and with **Skip** (Effort reads "Not rated").
    - With the card open, say "okay": it rates Okay once you pause for about half a second. Saying "okay, start" starts the next set and does not rate it, and "not easy" rates nothing. "Skip exercise" is still a command, not an answer. Starting the next set with the card open closes it unrated and does not delay the set.
    - Skip a Today item after a few reps (or seconds of a hold): the card opens at that amount, not at 0. Do a shallow main item then its full-range sample: the sample counts reps.
    - A routine or Quick Start exercise that is a calibrated family's current rung shows the same card, and its evidence source reads "manual". An exercise from a family that isn't active asks nothing.
- [ ] **52.** Optional bonus after Easy (see [Bonus reps](adaptive-training.md#bonus-reps)):
    - Finish a Today's Session main item and rate it **Easy**. The card turns into "That felt easy. Want one more?" in the same place, with large **One more** and **I'm done** buttons. Rating Okay or Too Hard, skipping the item, or stopping it early offers nothing, and neither does a routine or Quick Start exercise.
    - Tap **I'm done**: the workout moves on at once. Reopen the Adaptive training page: the item's evidence shows one row, rated Easy and completed, with the bonus declined. Nothing was saved as a bonus set.
    - Tap **One more** (or say "one more"): the coach sets up one more rep, or five more seconds of a hold, of the same exercise and variant, with no rest. Do it, then read the card, which asks "How was the bonus?" with the amount, − and +, the three ratings, and **Skip**. In History the workout shows a "Bonus: …" entry beside the main item, not as skipped or optional, and the Exercises count does not grow.
    - The evidence row now shows the accepted bonus with the amount you confirmed and your rating if you gave one. Tomorrow's prescription is the same as it would have been after declining. With a harder sample due, the bonus runs before it.
    - With the offer open, say "I'm done" or "no thanks" to decline and "okay, start" to start the next set (which declines the offer and does not answer it). Starting the next set, tapping End Workout, or closing the screen with the offer open records it as declined, once. Ending or closing the screen during the bonus records it once as taken, with what you had done (a 5-second hold closed after 3 seconds shows 3 s). Choosing Next Exercise after 3 of the 5 seconds opens the bonus card at 3 s, and History shows "Bonus: …" with 3 s and no "Skipped".
    - Lose the camera during a rep bonus, finish it, and set the amount to 1: the evidence shows 1 rep confirmed, not a failed bonus. Leave the amount alone and tap a rating: the bonus carries no amount.
- [ ] **53.** Mid-set **Too hard?** (see [Mid-set Too hard](adaptive-training.md#mid-set-too-hard)):
    - Start a set of a camera exercise, a self-reported one, and a timed hold. The large **Too hard?** button sits at the lower left, above the controls, only while a set is under way (not in framing, Ready, rest, or after the last set). Its VoiceOver hint reads "Tells the coach this is too hard. The set keeps going unless you choose an option."
    - Tap it mid-set: a small card appears above the controls, and the set keeps counting (or the hold keeps running). Ignore it, or tap ×, and finish the set: the card goes away by itself, and the effort card opens as usual. In Recent evidence the item shows Mid-set Too Hard: Yes and the tracker's count unchanged.
    - Say "too hard" mid-set (also "this is too hard", "too difficult", "it's too hard"): the same card. Say it with the effort card open: it answers the card as Too Hard and does not open the offer. Each of the four phrases works both ways. "This is too hard, pause" pauses and does not open the offer.
    - Tap **Stop here, it counts** after a few reps: the item ends at once with those reps, and the effort card opens with **Too Hard** highlighted. Change the amount or the answer if you like. Start the next set without choosing: the highlighted answer is recorded. On a self-reported set the amount starts at the prescribed amount; correct it down. Do this in a Quick Start exercise with two or more sets too: it ends there with the card open at once, and no rest starts, so set two never begins (wait past the usual rest to check).
    - In Today's Session, tap **Easier version**: the main item ends with what you did (evidence "Switched to easier", rated Too Hard), and the coach sets up the easier rung or dose (maybe another exercise, such as a hold) as "Easier: <name>", with no rest. Start it: the main item's card closes and records Too Hard. Finish it: its own card appears, and its evidence points at its own prescription (role easier swap). History shows "Easier: <name>" and no "Skipped"; the Exercises count does not grow.
    - A routine or Quick Start exercise, and Today's harder sample, offer only **Stop here**. At the easiest rung and dose the offer shows only Stop here too.
    - Lose the camera mid-set and tap **Too hard?**, then Stop here: the evidence keeps the tracker as lost, and the amount is confirmed only if you change it on the card.
- [ ] **54.** Find my starting point: calibrate push and squat (see [Calibration](adaptive-training.md#calibration)):
    - In Settings → Developer diagnostics → Adaptive training, tap **Find my starting point**. The screen reads "Let's find a comfortable starting point. A few tiny samples, no tests." It never says test, score, level, or beginner.
    - Equipment: both answers are optional. Tap **Continue** with neither chosen. Areas: Push and Squat are selected; the others appear only once their gentlest exercise exists. Turn both off and **Continue** dims.
    - For each area, "Which feels closest to what you can do comfortably today?" lists the rungs by name plus **Not sure**. Answer Push with the hardest push-up: the first sample is still the wall push-up (2 reps), because an answer starts no higher than the middle rung. Answer Squat with **Not sure**: the first sample is the partial sit-to-stand.
    - **Start sample** opens the coach with a one-item plan, "Finding your starting point". Do the reps and rate it on the card. The coach closes by itself and the screen moves on. No bonus is offered and there is no "Easier version". A sample never appears in History, however you leave it: finish it and close the coach before rating, or tap End Workout after a rep or two. Check History and the reminder schedule are unchanged each time.
    - Rate the push sample **Easy**: a "slightly harder one?" offer appears at 1 rep. **No, stay here** settles on the Easy sample's own dose (2 reps, no higher). **Try it** runs the harder rung; rate it **Too Hard** and the start settles on the earlier rung. Rate a sample **Too Hard** first and the next sample is the easier rung at 1 rep; at the floor it settles at 1 rep with no more samples.
    - Close the coach before rating, or skip the card: the screen says the sample didn't get a rating and offers it again, or **Skip this area**.
    - The summary reads one plain line per area, such as "Push: Wall Push-Up × 2". **Use these** saves them; the page's Today's Session line stops reading "Needs calibration". Recent evidence shows each sample with the source "calibration".
    - Leave with **×** at the quiz (no question), and mid-sample or at the summary (it asks first). **Leave without saving** at the summary also leaves. Each leaves the Adaptive training page's current prescriptions exactly as they were.

- [ ] **55.** Settings › Adaptive Training:
    - With no starting point, open **Adaptive Training**, choose **Find your starting point**, finish it, and confirm calibration returns to the Adaptive Training page with the saved areas.
    - Choose **Recalibrate**. Current areas do not get a closeness question. Rate the current rung **Okay** and confirm its amount stays the same. Leave before **Use these** and confirm the saved prescriptions do not change.
    - Choose **Add an area** and confirm only inactive areas are offered and none starts selected. Add one and confirm the existing areas stay as they were.
    - Remove an area. Confirm the prompt names the area and says its history stays. Cancel once, then confirm removal. The last area has no Remove action.
    - Change the equipment toggles. Remove dumbbells and confirm a dumbbell exercise is no longer offered.
    - While calibration is pushed inside Settings, swipe back does nothing; the close button and leave confirmation control how the page exits.

- [ ] **56.** Train and the launch invitation:
    - On a fresh install, confirm the Adaptive Training invitation appears. Tap **Not now** and confirm it stays hidden
      for a week (or advance the date to the snooze end). Dismiss it three times and confirm it stops appearing.
    - Check the Train hero for **Find your starting point**, a ready Today's Session, a completed session with its next
      area, and **Nice work.** when there is no next area.
    - From a ready hero, tap **Start** and confirm Today's Session opens. When a routine is saved, tap **Or start …**
      and confirm the routine workout opens.

- [ ] **57.** Adaptive notifications (turn on Character reminders):
    - In Settings → Developer diagnostics → Notification preview, pick a message under **Today's Session**, send it, and
      lock the phone. Long-press the notification and confirm it offers **Open Today's Session**.
    - Tap the button, then repeat and tap the notification itself. Each opens the Home tab at the Today's Session card,
      including when a Train detail page was open and from a closed app. Nothing starts until you tap **Start**.
    - Send another and dismiss it. The app does not open.
    - Send one, start a workout before it arrives, and tap it. The workout stays on screen.
    - Back on Notification preview, tap **Refresh** under **On this iPhone**. A delivered adaptive message shows its
      title, body, adaptive category, and **Open Today's Session**.

These checks remain manual; a passing simulator run does not imply they were performed.
