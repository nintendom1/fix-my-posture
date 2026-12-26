# Presentation: Opening, Home, Continue Story

Package 6 of the Re:Phase run (#204). Home, the cold-launch opening and the Continue Story overlay.

## Tokens

- Home uses the light Re:Phase tokens (`RePhaseColors`, `RePhasePanelShape`, `rePhasePrimary`) and `HomeStyle` (margin 18, section spacing 22, tight spacing 12). No raw colors in views.
- Type (`HomeStyle`, all scaling with Dynamic Type): Home title regular serif 34; story heading regular serif 28; section heading medium serif 22; body regular sans 15; main button semibold 17 (the only semibold text besides the selected tab label); day record medium 13; small labels medium 11-12; tab labels 11, medium, semibold when selected.
- Surfaces: translucent white glass (`homeGlass`, 60% for adaptive training, 45% for Quick Start tiles and the last workout) with a fine white edge, over the gradient. The seven-day record and heading have no card at all.
- `ColorTokens.palette()` defaults to `.dark`, so screens pass `.light` explicitly (`lightMenuScreen()` gives a menu screen Home's look). The live camera overlay keeps `.dark`.
- The tab bar uses the light style (`TabBarStyle.design`): the selected item is ink on a mint plate, filled where the symbol has a filled form, and bounces once (`TabBarBounce`, not with Reduce Motion); the others are faded muted ink. The visible title of `AppTab.train` is "Home". The internal name stays `train`.
- Settings is the last tab, with no Done or Back at its root. It keeps its page while another tab is shown; choosing it again returns to its root. A calibration inside it hides the tab bar, as the routine editor does, and is left only by its own close button.
- Views read `\.effectiveReduceMotion`, never `\.accessibilityReduceMotion`, so the DEBUG bridge's request reaches them.

## Tab changes

The stock `TabView` animates nothing, so each tab's root runs its own change when it is selected (`TabChangeModifier`, values in `ShellMotion`). Over `tabChangeDuration` (0.25 s) it fades in, sharpens from a 12 pt blur and slides 12 pt from the side of the chosen tab, all on one ease-out curve (`Motion.tabChangeCurve`). The fade ends at 0.18 s, so text is readable soon. With Reduce Motion it only fades.

The motion starts only after the incoming screen has been laid out and drawn once. A first visit can block the main thread for hundreds of milliseconds; a clock started at the tap would run out before anything was drawn. Until then the screen waits at opacity 0.02, not 0, so it and its blur really are drawn.

`TabView` stays, so scroll positions and open screens survive. Inside each tab, the pages' own ground (`HomeBackground`) lies under the arriving screen: the system's page there is opaque white and would flash. The slide is an animation of the page's layer (`PageSlide`), never an `.offset`: beside the Duo's side strip an offset changes the page's distance to the strip, so the system fits its content anew in every frame and it looks squeezed. The tab takes touches at once, a new selection starts the change again, and at rest the values are exactly opacity 1 and blur 0.

## Home layout

Top to bottom (scrolling; Quick Start may fall below the fold):

1. The story hero, 285 pt, edge to edge, with the gym running up behind the status bar. The date and "Home" sit on a soft gradient at the top left, away from her face. At the bottom: `Day M` with the seven dots, then Continue Story (near full width, 54 pt). Today's dot is ringed and never filled unless that day is also complete; completed days are filled mint with a check.
2. Adaptive training: eyebrow, heading ("Find your starting point" when calibrating), a line of body text, one full-width 50 pt button ("Start Calibration" when calibrating, "Start" otherwise; its accessibility label stays the full title), and the alternative ("Or start <routine>") on its own row, at least 44 pt.
3. Quick Start with All Exercises, the tiles (88 pt thumbnails), the last workout.

`HomeLayout` (pure) holds the hero height, lift, sprite size, whether it stacks and the tile columns; `HomeCompanionHeroView` draws it from a picture (`HomeHeroPicture`) and actions (`HomeHeroActions`). An ordinary phone (`WindowShape.phone`) gets the phone values; the foldable shapes (short, tall, wide, laptop, tent) resolve to their own arrangements, described under *Foldable shapes* below and in [foldable.md](foldable.md).

At accessibility text sizes the hero stacks: heading, then the picture, then the day record, then Continue Story, all in flow.

**Companion presence and the day.** Home reads `StoryHomeState` from `StoryHomeStateProviding`, which the app backs with the saved story (`StoryProgressHomeStateProvider`). Week numbers are never shown. `isCompanionPresent` decides whether the sprite stands in the gym (the rule is in [narrative.md](narrative.md#story-progress-rules-packagesstoryprogress)). When she is away the gym is shown alone with an even wash, and the text, dots and button keep their places, so nothing leans toward an empty side.

The heading wears `openingLayer(0)`, the hero picture and Continue Story layer 1, training layer 2, the day record layer 3, the Quick Start title layer 4 and the tiles layer 5. Layer 6 is the tab bar, which is UIKit, so a cover rectangle fades it in during the opening.

**Foldable shapes.** `HomeLayout` also takes the measured window (`HomeWindow`) and the `WindowShape`; it is a pure value with literal-number tests in `DuoScreenLayoutTests` and `TentModeTests`, and it keeps her head above the middle. Short scales the hero to 33% of the height. Wide pins the gym and the girl on the left, with the heading, day record, Continue Story, Today's Session and Quick Start scrolling in a column on the right. There is no empty hero there: the heading, Day strip and Continue Story are one compact group (`hugsHero`) at the top of the column, so Today's Session shows without scrolling, and the pinned picture's sprite is 0.95 of the window's height; with a gutter, the column starts past it and the picture ends before it. With the top inset at 0 the camera cutout sits in the content, so the heading starts 70 pt down. Laptop keeps the phone arrangement, ends the hero 20 pt above the fold, and starts the sections 20 pt below it, so no button sits on the fold at the top scroll position. The picture stays put through `visualEffect`, so the scroll view keeps one tree. The window's safe top is measured inside the safe area, so the laptop hero ends a margin above the fold whatever the inset. The 84 pt dock strip is a safe area the scroll view already honours. A tent (`.shortWide`) takes the phone arrangement scaled to the window: the hero across the top takes about 55% of the height (`HomeLayout.tentHeroShare`), the sections scroll below, and the content stays inside the strip's safe area on either side.

**No transform after the opening.** `openingLayer` wraps a layer in the moving `TimelineView` only while the opening plays (`OpeningLayerWrapping.wraps`). Settled, skipped or never played, the content is returned bare. Leaving the wrapper in place kept the touch area each control had mid-slide, so a button did not answer a touch until a scroll re-laid the screen out. `storyDissolve` wraps the scrolled content the same way, only while Continue Story opens.

## Timelines

Both timelines are pure functions of time.

- `OpeningTimeline.frame(at:)`: title in and out, veil, seven layers sliding in by index, reflection, glass and flare. It lasts about 5 s (`OpeningModel.duration(reduced:)`).
- `StoryTransitionTimeline`: Home dissolves and blurs, then the veil, the gym focus, the companion and the dialogue slide in. The scene is ready at `readyAt`.
- Drawing uses `TimelineView(.animation)`, and only while a timeline runs. Once settled, nothing wraps Home (see "No transform after the opening").

No code may read the music position to drive an animation, or the reverse (owner decision 2026-12-14, see THIRD_PARTY_NOTICES.md).

## While inactive

The opening, the Continue Story transition, the edge glow pulse and the exercise detail demonstration hold while the app is inactive and carry on from the same point (`AppActivity`, `ActiveSleep.swift`); none jumps to its end.

New code that must pause follows the same rules: wait with `ActiveSleep.sleep`, not `Task.sleep`; measure elapsed time with `AppActivity.shared.activeElapsed`, not by subtracting dates; pause a `TimelineView(.animation)` with `paused: !AppActivity.shared.isActive` and read its date through `AppActivity.shared.activeDate` or `activeElapsed`; and add `.freezingWhenInactive` to a timed `Animation`. Workouts have their own [inactive rules](workout.md#session-state-machine), and sound its own ([audio.md](audio.md#app-music-and-effects-204)).

## Opening rules

- Plays on cold launch only, as an overlay on the real Home. It shows the app title (Re:Mamoritai) with "Fix My Posture" as the line above it (`Branding`).
- A tap skips it. A launch from a notification skips it. The bridge launch option `skipOpening` skips it.
- The adaptive invitation sheet waits until the opening is settled or skipped (`AdaptiveInvitationModel.openingDidSettle()`).

## Continue Story

A router-driven overlay above the tab view (`AppRouter.isStoryOpen`, `storyOpenedAt`); it and the opening blur in and out (`AnyTransition.blurFade`). It plays what the story plan names ([story-mode.md](story-mode.md), [story-player.md](story-player.md)). Opening a route or a full-screen cover closes it. Direct training (Quick Start, Today's Session, routines) never needs a scene.

Sound: Home uses the home music area; Continue Story uses the story area. `SynthCue.tabSwitch` plays on a tap on the tab bar and `.storyContinue` on Continue Story, through `AudioDirector.play`.

## Reduce Motion

- Opening: no effects, a 0.2 s fade only; a tap does not need to skip it.
- Continue Story: the overlay appears at its ready frame.
- The tab bar follows `ShellMotion`; a tab change fades only, with no slide.

## Previews and snapshots

`HomeLayoutTests`, `OpeningModelTests` and `ContinueStoryOverlayTests` write PNGs to `build/agents/<name>/snapshots`: Home at standard and largest text and with Reduce Motion, the opening at t = 1, 3.5 and 4.2, and Continue Story at t = 1.0, 1.5 and ready. Layout tests assert frames at 393×852 (a 270-300 pt hero, Continue Story 52-56 pt, training on the first screen, Quick Start free to fall below the fold) and no overlap at the largest text size or on iPhone SE (375×667). Positions after a settle are read from the anchor's magenta marker in the picture, because the anchor registry reports size changes reliably but not always position-only ones.

## Device check

The unit tests cannot dispatch a real touch to SwiftUI buttons. `HomeLayoutTests` proves the controls return to their resting frames after the opening (skip and natural completion) and that a hit-test there finds a view; it does not prove Continue Story or Start fire. Its fixture also leaves out the production `TabChangeModifier`. On the phone, after skipping the opening, after it finishes on its own, and after a tab change and back, tap Continue Story and Start and confirm each responds without scrolling first.

Bridge (DEBUG only): routes `continueStory`, `closeStory`, `home`; actions `continueStory`, `closeStory`, `skipOpening`; `state` reports `storyOpen`, `opening`, `openingActive`.
