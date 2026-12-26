# Design system and screen layout reference

The local, read-only design bundle records the current app screens. `make design-reference` extracts its 21 `#t2` frames, renders them in Playwright WebKit, and writes updated `Design/Metrics/design-metrics.json`. Reference PNGs and the Google Fonts cache go under ignored `build/design/`. The bundle must be present at `fix-my-posture-mobile-app-design/project/Fix My Posture Redesign.dc.html`; these commands do not modify it. #132 leaves the current visual references and screens unchanged; game-style screen work belongs to a later feature phase.

`scripts/design/anchors.mjs` maps each stable frame ID to text or structural locators. Anchor names use `<screen>.<element>` (for example, `train.hero.cta` and `camera.repCount`). Every design frame currently has a fixture; `PendingFrames.ids` is empty.

Position tests were retired by issue 204: tests and the `design-diff`/`design-check` make targets no longer compare element positions with `Design/Metrics/design-metrics.json` or the reference images. `make design-snapshots` remains and runs the snapshot harness with a fixed 393×852 window (iPhone 15 Pro points; safe-area insets top 59, bottom 34), writing images to `build/design/actual/`. Run `make design-reference` to regenerate the committed metrics and local references.

## Layout goldens

`LayoutGoldenTests` pins today's positions on ordinary iPhones, so layouts for other window shapes can't move them. It compares the design anchors of Home, Story, Continue Story and the workout camera with `PostureAnalysisApp/Tests/Design/LayoutGoldens.json` at 393×852, 375×667 and 430×932 (0.5 pt for boxes, 2 pt for text). These are the app's own measured positions, not design-bundle values.

The shared scheme runs tests in US English. A simulator's other languages change the system font's line height, so without that the same screen measures a few points differently from one simulator to the next.

After an intended layout change, record again and review the JSON diff:

```bash
TEST_RUNNER_FMP_RECORD_LAYOUT=1 scripts/orchestrate/test.sh --sim <iPhone 15 Pro id> LayoutGoldenTests
```

Recording is refused on CI: `scripts/validate.sh` fails if the flag is set there, and sets `TEST_RUNNER_FMP_CI=1` so the test also fails before writing anything. Xcode forwards only `TEST_RUNNER_` variables to XCTest.

The snapshot classes `MenuReskinSnapshotTests`, `SettingsResultsSnapshotTests`, `CameraGlassSnapshotTests` and `LightMenuSnapshotTests` only write pictures for a person to look at; they skip unless `FMP_PICTURES=1`. Run `scripts/orchestrate/pictures.sh` (optionally `--sim <id>`) to write them. `EveryScreenOpensTests` keeps a quick render of every main screen in the normal run. See [baseline.md](baseline.md).

Pass `pinsSafeArea: true` to `SnapshotHost.render` when positions matter: otherwise the simulator's own status bar can push the content down.

## Screen, frame, and feature map

| Screen | Design frame IDs | Feature folder |
|---|---|---|
| Home (internal tab `train`) | `train` (Today hero has no design frame; the Re:Phase Home is specified in [presentation.md](presentation.md)) | `Features/Train/` |
| Routines list and detail | `routines`, `routine` | `Features/Routines/` |
| Routine editor | `editor`, `editor-picker`, `editor-new` | `Features/RoutineEditor/` |
| Exercise library | `library` | `Features/Library/` |
| Exercise detail | `exercise` | `Features/ExerciseDetail/` |
| Workout camera | `camera-ready`, `camera-active`, `camera-paused`, `camera-tip`, `camera-rest-coach-muted`, `camera-lost-mic-off`, `camera-tilt` | `Features/WorkoutCamera/` |
| Workout completion | `complete` | `Features/WorkoutComplete/` |
| Progress | `progress` | `Features/Progress/` |
| Workout history | `history` | `Features/History/` |
| Posture home | `posture` | `Features/PostureHome/` |
| Saved posture assessment | `assessment` | `Features/Assessment/` |
| Settings | `settings` | `Features/Settings/` |

Train can show Today's Session in the existing hero slot when adaptive training has an offer. It keeps the routine hero's
height, gradient, and radius, with only the `train.hero` container anchor. The design fixture has no adaptive coordinator,
so it has no Today hero design frame; the routine hero and its anchors remain the design reference.

Home matrix (393×852; light Re:Phase tokens; `AppTab.train` keeps its internal name, the visible title is "Home"):

| State | Contents, top to bottom | Layout test |
|---|---|---|
| Today's Session offered | story hero (285 pt, gym behind the heading, `Day M` with the 7 dots, Continue Story 54 pt), Today's Session card (full-width 50 pt Start, "Or start …" on its own 44 pt row), Quick Start, All Exercises, last workout | `HomeLayoutTests` |
| Routine hero | same, with the routine card (Start Routine, Pick another on its own row) in place of Today's Session | `HomeLayoutTests` |
| Companion away (Day 1) / present | the sprite stands in the gym only when `isCompanionPresent`; away, the gym alone with the same text and button | `HomeLayoutTests` |
| Needs calibration, completed, empty, persona intro | the existing cards, restyled with light tokens ("Start Calibration" on one line) | `HomeLayoutTests` |
| Largest accessibility text | the hero stacks; nothing overlaps | `HomeLayoutTests` |
| iPhone SE (375×667) | nothing overlaps | `HomeLayoutTests` |

On Progress, the week card's four totals stand in one row, and two by two at the accessibility text sizes so their words stay whole.

Quick Start may fall below the fold at 393×852 (#213); Quick Start thumbnails are 88 pt (`DesignMetricsTests`). Camera screens call `.palette(for: .dark)` explicitly; every other screen keeps the default palette until its own package.

These fixtures cover all 21 frames. Realtime posture, photo import, and voice-command help are additional routes without a frame in the current bundle.

## SwiftUI design system

`PostureAnalysisApp/DesignSystem/` holds the design system. Menu screens use the light Re:Phase look (`lightMenuScreen()`); the live camera overlay uses the dark palette. Feature screens use its semantic tokens, motion policy, anchors, and reusable components.

### Colors

`ColorTokens.palette(for:)` returns the semantic dark palette by default and `RePhaseColors.lightPalette` for `.light`. The table below lists the dark values. `Color(hex:)` accepts 3, 4, 6, and 8 digit RGB(A) hex strings, including `#` and `0x` prefixes. The eight digit form is CSS `RRGGBBAA`.

| Role | Value |
|---|---|
| Brand | `#7C4DFF` |
| Accent | `#FF7F9E` |
| Success | `#6EE7B7` |
| Warning | `#FFC46B` |
| Danger | `#FF7B8A` |
| Rest / info | `#6FD6FF` |
| Primary background | `#0E0B16` |
| Card / card border | white at 6% / white at 7% |
| Primary / secondary text | `#F6F3FB` / `#B9B0CC` |
| Muted / subtle text | `#A49CB8` / `#8A82A0` |
| Active / Posture active / inactive tab | `#C9B3FF` / `#9FB0FF` / `#7D758C` |
| HUD toggle off | `rgba(255,90,110,.55)` |
| Selected filter chip background / text | `#F6F3FB` / `#1A1226` |
| Unselected filter chip background / text | white at 8% / `#E4DDF0` |

`ColorTokens.workoutColors(for:)` translates `WorkoutVisualState` into UI tint and glow values. `WorkoutVisualState` remains Foundation-only. Ready and active use `#B9A2FF` with `rgba(124,77,255,.5)` and `.45` glows; paused uses `#D8D0E8` and `rgba(200,190,230,.25)`; tips and tilt use warning, rest uses rest/info, lost tracking uses danger, and completion uses success. Their tint and glow values match the `S` state table in `FMP App.dc.html`.

### Gradients and aura

| Token | CSS definition |
|---|---|
| `trainHero` | `135deg, #6A3DF0, #A64BE0 55%, #FF7F9E` |
| `workoutActive` | `135deg, #7C4DFF, #C04BD8` |
| `workoutAttention` | `135deg, #FF9F43, #FFC46B` |
| `workoutLost` | `135deg, #FF5A6E, #FF9A8A` |
| `progress` | `150deg, #4A2BD8, #7C4DFF 50%, #2FB8A0 130%` |
| `posture` | `150deg, #3B4FD8, #6A6CF0 55%, #56B8D8 120%` |
| `success` | `135deg, #22C38E, #7BE0B4` |
| `rest` | `135deg, #3A8DFF, #6FD6FF` |

`GradientTokens.linearGradient(from:)` converts an exercise's CSS angle and color stops into a SwiftUI `LinearGradient`. CSS angles follow CSS direction semantics: `135deg` runs top-left to bottom-right, and `90deg` runs left to right. Stops beyond 100% extend the gradient line past the view bounds, then normalize stop locations to that extended line; this preserves the intended `120%` and `130%` endpoints.

`AuraBackground` (440 pt and 400 pt radial blobs at the HTML offsets) now appears only in the design gallery; screens use the light ambient ground.

### Metrics and type

`Metrics.Radius` uses 9 pt icon tiles, 14 pt thumbnails, 20 pt rows/cards, 28 pt hero cards, and capsule shapes. `Metrics.Spacing` provides 4, 8, 12, 16, 20 pt screen margin, and 24 pt values. `Metrics.Size` includes 44 pt minimum hit targets, 56 pt primary and 58 pt sticky CTAs, 84 pt camera primary button, 96 pt rep counter, 10 pt progress bar, 86 pt tab bar, 44 pt HUD icon button, 24 pt listening chip, and a 36 pt filter-chip visual inside a 44 pt hit target.

`Typography` builds SF Pro Rounded `UIFont` values with `UIFontMetrics` and provides corresponding SwiftUI `Font` values. `.textStyle(_:)` applies tracking and maps the eyebrow to uppercase; the rep counter uses monospaced digits.

| Style | Base size / weight | Dynamic Type text style |
|---|---|---|
| Large Title | 34 pt Black | `.largeTitle` |
| Title | 30 pt Black | `.title1` |
| Title 2 | 21 pt Black | `.title2` |
| Headline | 16 pt Heavy | `.headline` |
| Body | 15 pt Bold | `.body` |
| Caption 1 | 13 pt Bold | `.caption1` |
| Caption 2 | 12 pt Semibold | `.caption2` |
| Eyebrow | 11 pt Heavy, uppercase, 1 pt tracking | `.caption2` |
| Rep counter | 96 pt Heavy, −3 pt tracking, monospaced digits | `.largeTitle` |

### Material icon map

The 60 Material Symbols mappings used by `Image(material:)` live in [`IconMap.swift`](../PostureAnalysisApp/DesignSystem/IconMap.swift). That file is the source of truth for the Material-to-SF Symbols pairs.

### Base components

`Components/` contains previewed, value-driven building blocks: `PrimaryButton` (gradient or white, 56/58 pt, 18 pt Black label and 24 pt icon), `CapsuleButton`, `FilterChip`, `StatusChip`, `SectionHeader`, `ProgressBar`, `EmptyStateTile`, `SettingsRow`, and `TabRootHeader`. Workout camera components are `HUDPill`, `HUDIconButton`, `EdgeToolbar`, `RepCounter`, and `EdgeGlow`. Interactive chips keep a 44 pt hit target. The filter pill is 36 pt high, uses 14 pt Heavy text and the HTML's selected/unselected colors; the status chip is 24 pt high with a 12 pt Heavy label and green/red text tint. The HUD toggle button is 44 pt. The progress bar is 10 pt high with a 5 pt rounded end, 16% white track, and a gradient fill. The gallery preview shows the tokens, type ramp, icon map, and base components.

Put a card's `.shadow` on its background shape, never on the whole card: a shadow around labels and images redraws them off screen on every frame of a transition and stalls it (`rePhasePanel()`).

### Taps and transitions

Every button is a `TapButton` ([`TapFeedback.swift`](../PostureAnalysisApp/DesignSystem/Components/TapFeedback.swift)): its cue plays on release, before the action, so a cancelled press or a disabled button is silent. The default cue is `.menuSelect`; back, close, cancel, and dismiss-only Done buttons pass `cue: .menuBack`. Never call `playCue` for a menu cue beside a button (`TapFeedbackTests` scans for it). A button the shell already sounds for (opening the story) passes `cue: nil`. Advancing story dialogue keeps `dialogueAdvance` as its only sound.

Plain buttons use `.buttonStyle(.tap(.card))`, `.control`, or `.icon` (the larger the control, the less it shrinks). The rePhase primary and Start styles share the same `PressFeedback`: a spring, a dim instead of scaling with Reduce Motion, and no response while disabled. Stock bordered and default styles keep their look and have no press animation of their own.

During a workout the app's cue player is silent, so `WorkoutCoachView` overrides `playCue` to play taps as system sounds, scaled by the effects volume and never while the coach is speaking. System sounds leave the audio session alone, so coach ducking is unaffected; iOS leaves them out while the microphone is recording (voice commands) and with the silent switch on.

Screens fade with `.transition(.blurFade)`. Small elements over the live camera preview (HUD chips, tips, the question cards, the edge toolbar) stay on `.opacity`.

## Anchors

SwiftUI fixtures may still attach `.designAnchor("screen.element")` so the snapshot harness and scripts can find an element. Position and size comparisons against `Design/Metrics/design-metrics.json` were retired by issue 204, so no test fails when an anchor moves. Keep anchor names stable when moving a view between files, because the icon map and frame coverage tests still read them.

## Adding a screen

Use the feature-folder pattern:

1. Add `Features/<Screen>/` with a view-model protocol, an `@MainActor @Observable` implementation, an Equatable screen state, and an intent enum. The screen renders state and sends intents; service work goes through injectable protocols.
2. Add deterministic fixtures under `Tests/Support/` and a fixed-window design test for each supplied frame.
3. Add stable frame IDs to `ImplementedDesignFixtures`, and add stable `<screen>.<element>` locators to `scripts/design/anchors.mjs`. Attach matching `.designAnchor` modifiers in the screen.
4. Add the frame ID to `PendingFrames.ids` while its fixture and design test are not ready. Once the fixture is covered by a snapshot test, remove the ID. `PendingFrames` is empty today.

## Deferred features

The current design coverage defers richer progress charts, exercise favourites, sharing posture assessments, URL deep links, and exercise photos. Workout reminders now have settings and local scheduling; `DesignMetricsTests` records the settings reminder summary as a variable-content anchor, alongside the favourite, share, and routine action anchors. URL deep links and exercise photos have no frame in this bundle.

## Navigation and routes

`PostureAnalysisApp/App/` owns the composition root and the app shell. `AppEnvironment` constructs the router, preferences, SwiftData container and repositories, exercise catalog, and workout factory once, then provides them through SwiftUI's environment. `PostureAnalysisApp` starts at `AppShellView`.

The native `TabView` order is Train (shown as Home), Routines, Progress, Posture, Settings. Each tab owns a `NavigationStack` and an `[AppRoute]` path managed by the Foundation-only `AppRouter`; Settings has its own stack of `SettingsDestination` pages, in `AppRouter.settingsPath`. Selecting a different tab preserves its path; selecting the active tab again returns it to its root. `AppRoute` is Codable and Hashable so route state can be tested without rendering SwiftUI. `AppRoute.isPresentedFullScreen` and `AppShellView.fullScreenDestination(for:)` cover `workout`, `todaySession`, `calibration`, and `livePostureCheck`. All other routes use their owning tab's stack destination.

| Route | Tab or presentation | Current entry point |
|---|---|---|
| `train`, `library`, `exercise(id)` | Train stack | Train quick-start or routine CTA; **All Exercises** opens Library, then an exercise detail page |
| `routines`, `routine(id)`, `routineEditor(id?)` | Routines stack | Saved Sets tab and its create/edit controls |
| `progress`, `history` | Progress stack | Progress opens Workout History; Train's History control opens the same route |
| `posture`, `postureHistory`, `assessment(id)` | Posture stack | Posture home and saved assessment history/details |
| `photoAssessment(view)`, `capturePosturePhoto(view)`, `importPosturePhoto(view)` | Posture stack | Photo actions on the Posture home |
| `livePostureCheck` | Full-screen over Posture | Live-check card on the Posture home |
| `settings` | Settings tab, at its root | The tab, and the Extra Personable card on Home and Posture. SettingsScreen adds an Adaptive Training group when its provider is available (no design frame yet), followed by coach, workout, camera and posture, and about preferences. |
| `todaySession` | Full-screen over Train | Settings › Developer diagnostics › Adaptive training; Today's Session remains a developer entry point |
| `calibration` | Full-screen over Train | Settings › Developer diagnostics › Adaptive training shortcut. The regular Settings › Adaptive Training page separately pushes initial calibration, add-area, and recalibration flows inside Settings. |
| `workout(exerciseID?, routineID?)` | Full-screen over Train | Train quick-start, exercise detail, or routine |
| `workoutComplete` | Train stack placeholder | No normal entry point; the completion summary appears inside the workout flow |

Workout history and posture assessment history are distinct: `.history` is workout history with weight editing under Progress, while `.postureHistory` is the saved assessment list with baseline selection under Posture. The report's Developer Diagnostics button and assessment landmark editor remain in the Posture assessment flow.

The tab bar is the native one over a light material blur with porcelain at 88% and a muted-ink 18% top hairline. The selected item is ink, with a semibold label and a mint rounded plate (72×46 pt) behind its icon and label; its symbol is filled where SF Symbols has a filled form, and bounces once on selection (not with Reduce Motion). The other items are muted ink at 45%. Labels are 11 pt rounded. `TabBarStyle` holds the testable values; `TabBarAppearance` applies the UIKit appearance once at launch.

`View.stickyCTA { ... }` reserves a 58 pt button, 16 pt horizontal insets, and bottom spacing through a safe-area inset. Routine detail and exercise detail use it; `StickyCTALayoutFixture` also exercises the layout in DEBUG snapshots.

### Assumptions

- The HTML names EmptyStateTile but does not render an example; its surface uses the shared 20 pt card treatment, 16 pt padding, and semantic card colors.
- The HTML provides the CapsuleButton in its component list but no single canonical size; its visible pill is 40 pt with a 44 pt hit target.
- The eyebrow role is not specified in the type ramp; it uses 11 pt Heavy with 1 pt tracking, matching the compact uppercase section labels.
- Caption 1 uses 13 pt Bold and Caption 2 uses 12 pt Semibold, selecting from the HTML's 12–13 pt caption range.
- Assessment history and workout history remain separate: the tested `.history` route belongs to Progress, so Posture uses the additional `.postureHistory` route.
