# Presentation: Opening, Home, Continue Story

Package 6 of the Re:Phase run (#204). Home, the cold-launch opening and the Continue Story overlay.

## Tokens

- Home uses the light Re:Phase tokens (`RePhaseColors`, `RePhasePanelShape`, `rePhasePrimary`) and `HomeStyle` (margin 20, section spacing 12, serif headings, sans body). No raw colors in views.
- `ColorTokens.palette()` still defaults to `.dark`, so screens outside this package are unchanged. Home passes `.light` explicitly. Camera screens (`Features/WorkoutCamera`) call `.palette(for: .dark)` explicitly.
- The tab bar uses the light style (`TabBarStyle.design`). Tab changes take 0.2 s or less (`ShellMotion.tabChangeDuration`) and can be interrupted.
- The visible title of `AppTab.train` is "Home". The internal name stays `train`.

## Home layers

Top to bottom: heading with `Cycle N · Day M`, companion hero (gym backdrop, bottom-anchored sprite, Continue Story), adaptive training (Today's Session or the routine card, with the alternative), cycle record (7 dots), Quick Start, All Exercises, last workout.

Cycle and day come from `StoryHomeStateProviding`. The stub returns cycle 1, day 1, no dots filled. Home does not link Narrative or StoryProgress.

Each section wears `openingLayer(i)` (layers 0 to 5). Layer 6 is the tab bar, which is UIKit, so a cover rectangle fades it in during the opening.

## Timelines

Both timelines are pure functions of time.

- `OpeningTimeline.frame(at:)`: title in and out, veil, seven layers sliding in by index, reflection, glass and flare. It lasts about 5 s (`OpeningModel.duration(reduced:)`).
- `StoryTransitionTimeline`: Home dissolves and blurs, then the veil, the gym focus, the companion and the dialogue slide in. The scene is ready at `readyAt`.
- Drawing uses `TimelineView(.animation)`. Once settled, each wrapper is paused, so its structure never changes.

No code may read the music position to drive an animation, or the reverse (owner decision 2026-12-14, see THIRD_PARTY_NOTICES.md).

## Opening rules

- Plays on cold launch only, as an overlay on the real Home.
- A tap skips it. A launch from a notification skips it. The bridge launch option `skipOpening` skips it.
- The adaptive invitation sheet waits until the opening is settled or skipped (`AdaptiveInvitationModel.openingDidSettle()`).

## Continue Story

A router-driven overlay above the tab view (`AppRouter.isStoryOpen`, `storyOpenedAt`). The scene is a placeholder: sprite over the gym, the line "[A moment of recognition.]" and a Close button. Opening a route or a full-screen cover closes it. Direct training (Quick Start, Today's Session, routines) never needs a scene.

Sound: Home uses the home music area; Continue Story uses the story area. `SynthCue.tabSwitch` plays on tab changes and `.storyContinue` on Continue Story, through `AudioDirector.play`.

## Reduce Motion

- Opening: no effects, a 0.2 s fade only; a tap does not need to skip it.
- Continue Story: the overlay appears at its ready frame.
- The tab bar and tab changes follow `ShellMotion` with the reduced policy.

## Previews and snapshots

`HomeLayoutTests`, `OpeningModelTests` and `ContinueStoryOverlayTests` write PNGs to `build/agents/<name>/snapshots`: Home at standard and largest text and with Reduce Motion, the opening at t = 1, 3.5 and 4.2, and Continue Story at t = 1.0, 1.5 and ready. Layout tests assert frames at 393×852 (the first Quick Start row ends above the tab bar) and no overlap at the largest text size or on iPhone SE (375×667).

Bridge (DEBUG only): routes `continueStory`, `closeStory`, `home`; actions `continueStory`, `closeStory`, `skipOpening`; `state` reports `storyOpen`, `opening`, `openingActive`.
