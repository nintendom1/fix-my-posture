# Foldable iPhones

The app picks its layout from the window, never from the device model. `WindowShape` (`DesignSystem/WindowShape.swift`) names the shape, and views read it from `@Environment(\.windowShape)`. Its default is `.phone`, so every ordinary iPhone keeps today's layout.

## WindowShape

| Shape | When | Example |
| --- | --- | --- |
| `.phone` | Anything that is not one of the shapes below, and any zero size. | Every ordinary iPhone; 375×667 to 440×956 pt. |
| `.tall` | Taller than wide and 600 pt or wider. Home and Story keep the phone layout. | The inner screen held upright, 669×951 pt. |
| `.short` | Narrower than 600 pt and under 1.6 times as tall as wide. | The outer screen, 466×678 pt. |
| `.wide(gutter:)` | Wider than tall. `gutter` is a vertical fold with 200 pt or more on each side. | The inner screen held sideways, 951×669 pt. |
| `.laptop(fold:)` | A horizontal fold with 200 pt or more above and below it. | Inner screen half open: fold band at (0, 455.5, 669, 40). |
| `.shortWide` | Wider than tall, under 500 pt high, and no usable fold. From size only. | Tent mode, the outer screen sideways: 678×466 pt. |

A fold too near an edge is ignored. `WindowShape.resolve(size:fold:)` is a pure function, tested in `WindowShapeTests`.

## Window chrome

`WindowChrome` (`DesignSystem/WindowChrome.swift`) is the one description of the window's hardware: size, safe area, divisions (folds, active or not), occlusions (the clock and battery block, the camera cutout, anything else) and the dock strip, all in window coordinates. Layouts read it from `@Environment(\.windowChrome)`, fitted to their container (`fitted(size:safeInsets:)`, which keeps the window's shape). `\.windowShape` and `\.isHalfFolded` are derived from it and set together by `readsWindowShape()` or `.windowChrome(_:)`.

- **Strip:** one side inset of at least `WindowChrome.stripMinimum` (52 pt) while the other is narrower. Every measured strip is 84 pt.
- **Reported first:** on iOS 27.1 `WindowShapeReader` reads `reservedRegions(kind: .division, options: .includeInactive)` and `.occlusion`; `WindowChrome.classify` names the clock (the largest region 40–150 pt wide in a corner) and cutouts (70×70 at most). Reported geometry is never replaced.
- **Fallback per category:** `DuoPostures` holds one measured row per posture (closed, tentRight, tentLeft, flat, book, splitFlat, splitBook, laptop, tall, splitLeft, splitLeftBook), keyed by shape, strip side and whether a division was reported. Divisions, the clock and the cutout each come from the report when it has them, else from the row (re-anchored to the window's nearer edges, marked `isFallback`). `source` says `.system`, `.mixed`, `.fallback` or `.none`. An ordinary iPhone has no strip and no row, so nothing is added. With nothing reported a split looks closed and gets the closed row. These rows are the only hardware numbers in the app. The tent rows were measured on the simulator, the rest on the phone. The closed clock block is 174 pt tall, a flat window's 124 pt at the top of its right strip, and a tent's 82 pt at the bottom of a right strip and the top of a left one. `DuoPostures.drift` compares reported fields with the table.
- **Helpers:** `dockColumn(count:)` (a column in the strip against the clock, 12 pt clear), `clear(_:)` (rule R1: 8 pt from every occlusion, off an active fold), `topClearance(over:)` (below the top occlusions over a span: the flat cutout's 62 + 8), `keepOut(_:)`, `content`, `beside`, `isMirrored`.
- **Layouts:** `StoryLayout`, `HomeLayout`, `WorkoutHUDLayout`, `WorkoutCompleteLayout` and `StoryRatingLayout` are pure; the first three take a chrome, the last two the shape (and the finish page whether the strip is on the left). The workout takes the split layout in a laptop and the book layout in a book. Every other window, tents included, takes the dock where it has a strip and the classic layout where it has none. Kept as layout policy, not hardware: the 20 pt fold margins, the shape thresholds and every gap and share.

## Postures

"Rows" are the `DuoPostures` names, which the layout audit also uses. A split is the app on one side of the open inner screen.

| Posture | Rows | Window | Shape | Strip | Workout layout | Camera picture |
| --- | --- | --- | --- | --- | --- | --- |
| Closed, outer screen | `closed` | 466×678 | `.short` | right | dock | standard |
| Open flat, upright | `tall` | 669×951 | `.tall` | none | classic, slim bar | 3:4 |
| Open flat, sideways | `flat` | 951×669 | `.wide(gutter: nil)` | right | dock | 4:3 |
| Half open, laptop | `laptop` | 669×951 | `.laptop` | none | split | 4:3 |
| Half open, book | `book` | 951×669 | `.wide(gutter:)` | right | book | 3:4 |
| Right split, flat or half open | `splitFlat`, `splitBook` | 469×669 | `.short` | right | dock | standard |
| Left split, flat or half open | `splitLeft`, `splitLeftBook` | 469×669 | `.short` | none | classic, slim bar | standard |
| Tent, outer screen sideways | `tentRight`, `tentLeft` | 678×466 | `.shortWide` | the side in the name | dock | 4:3 |

A left split has no strip, clock block or cutout: only a 34 pt bottom inset. Its division runs down its right edge, 13.5 pt wide with 20 pt side margins. A split's division is too near the edge to count as a fold.

## Tent mode

Standing in a V with the outer screen sideways. **Sideways numbers, measured on the simulated Duo (iOS 27.3), `fold` with `left` or `right`:** window 678×466 pt, safe insets bottom 34, top 0. Turned left (interface orientation 4, hinge on top) the strip is on the right: right inset 84, clock block (594, 384, 84, 82), bottom right, cutout (612, 400, 37, 37). Turned right (orientation 3) it is on the left: left inset 84, clock block (0, 0, 84, 82), top left, cutout (29, 29, 37, 37). Upright, it reports window 466×678, insets right 84, bottom 34, a clock block at (382, 0, 84, 174) and a hinge reading "closed". With the strip on the left, the workout's buttons, Pause and "Too hard?" move left with it (`WorkoutHUDLayout.isMirrored`), and the finish page puts its results on that side. Read the real insets; nothing here depends on them being exact.

- **Turning rule.** From iOS 27 only a scene delegate can widen Info.plist (the older app delegate method is ignored), so `WorkoutReminderAppDelegate` installs `TurningSceneDelegate`, which returns `OrientationPolicy.supported(isFoldable:)`: portrait, plus landscape left and right only on a foldable. An ordinary iPhone returns exactly portrait. `FoldableProbe` detects a foldable by its hinge: `UIHingeInteraction` (iOS 27.1, added to the window by `WindowShapeReader`) reports a hinge on a foldable, even closed, and none on an ordinary iPhone. It needs no camera and no permission. The hinge says only "is this a foldable", never which layout. Until its first report (shortly after launch) the answer is portrait; then `setNeedsUpdateOfSupportedInterfaceOrientations` is called. Info.plist stays portrait-only. With rotation lock on, tent mode is expected to stay upright.
- **Workout.** The dock layout, as when flat, with the tent's sizes and tilt limits: [workout.md](workout.md#architecture).

- **Finish page:** see [Workout complete at the fold](#workout-complete-at-the-fold). **Story and Home:** see [Story and Home sideways](#story-and-home-sideways). Other menus scroll.
- **Camera.** The outer screen's landscape cases already map through `CameraRotation.angle`; `TentModeTests` pins them with literal numbers (landscape left or right, not the inner screen).

## Story and Home sideways

Both use the upper half, with her head above the middle.

- **Story.** One sheet in every posture; the posture picks only the rectangles ([Story player, Layout](story-player.md#layout)).
- **Home.** Its wide and tent arrangements are under *Foldable shapes* in [presentation.md](presentation.md#home-layout).

## Panes

Panes are Apple's standard full-width sheets. A pane covers the window's side strip (the Duo's dock with the clock and battery), and its content runs across the strip with the usual margins, so there is no blank band. `fullWidthSheet` (`DesignSystem/FullWidthSheet.swift`) is applied to the root view of every `.sheet` except the system camera picker. It sets the sheet's background, corner radius and grabber (nil keeps the system default) and ignores the horizontal container safe area. A custom card that stopped at the strip was tried and still showed Apple's panel behind the strip, so it was removed.

Where hardware would meet the content, the content steps in and the pane stays (`WindowChrome.sheetPadding(for:)`):

| Hardware over the sheet | The content |
| --- | --- |
| A side strip's clock or cutout | keeps out of that side strip |
| A camera over the top 60 pt | starts below it |
| A camera against a side edge, further down | steps in on both sides |
| An upright half-open fold | stays right of it if 280 pt remain there, else left of it if 280 pt remain there |

From iOS 18, a centred card widens to hold 280 pt on one side of an upright fold (`cardWidthBesideFold`). iOS 17 has no fallback: no foldable runs it. An ordinary iPhone has no hardware, so its sheets are unchanged.

## Menus clear of the hardware

`DesignSystem/HardwareClearance.swift` is the one rule for menu screens. Content may still scroll past the hardware; at rest it stands clear. An ordinary iPhone has no regions, so these add nothing.

| Modifier | Put it on | What it does | Used by |
| --- | --- | --- | --- |
| `hardwareColumn(margin:)` | a scrolling column | Keeps right of an upright half-open fold if 280 pt remain there, else left of it. Steps in on both sides past a camera against a side edge. | Settings, Posture, Progress, Routines |
| `restsClear(in:origin:)` | a block of scroll content | Moves it down if it would rest on a clock, a camera or a flat half-open fold. | Cards on those screens, Home's header, Close on Workout complete, the rating's dots |
| `stopsAboveFold()` | a scroll view that fills the rest of a page or sheet | Ends it above a flat half-open fold. | The Adaptive Training invitation |

Home takes the same side padding through `HomeLayout.sideInset`.

## Tab bar

The bar is the system's, with five items in every posture; nothing of ours draws a tab or a Settings button in the strip. Where the window has a side strip, a real Duo stands the bar in it, at the bottom or right above a clock that is there. Elsewhere it lies along the bottom.

**Test windows always draw it along the bottom.** The system decides from the real scene, which a test's window does not change. So `DuoAuditTests` checks that the five items exist, not where they stand in the strip, and cannot see one of our own buttons meeting them there. Check that on the simulated Duo. A screen that puts its own controls in the strip must cover or hide the bar, as Story and the workout do.

The standing bar has no bounce: the system keeps its items outside the `UITabBar`, where `TabBarBounce` does not look.

## Camera and tilt

The camera picture is turned by `CameraRotation.angle(interface:isInnerScreen:mount:isFoldableDevice:)`, a pure function. `mount` is the camera's fixed angle for each way of holding the phone, from `AVCaptureDevice.RotationCoordinator.videoRotationAngleRelative(toDeviceOrientation:)` (iOS 27). Nil, meaning an older system or a failed read, gives 90, as does every ordinary iPhone.

- **Screens.** The outer screen shares the device's frame. The inner screen is turned a quarter against it: interface portrait is device landscapeRight, landscapeLeft is portrait, landscapeRight is portraitUpsideDown, portraitUpsideDown is landscapeLeft. The window is on the inner screen when it reports any `.division` region, active or not.
- **Foldable camera.** A camera uses the mapping when the window is on the inner screen, when the phone is a foldable by its hinge (`isFoldableDevice`, default false, carried in `CameraRotationContext`), or when its portrait angle is not 90 (the Duo's front camera is 270). The hinge condition covers the back camera on the outer screen, whose portrait angle is 90. An ordinary iPhone's camera reports 90 in portrait and never reports a fold, so it keeps 90 in every orientation. No device model name is read, and it works when the phone is closed.
- **Angles.** Front camera upright angle: closed 270, laptop 0, flat landscape or split 270. Back camera: closed 90, laptop 0, flat landscape or split 90. On the outer screen the Duo's back camera follows its mount in landscape too: portrait 90, landscapeRight 0, landscapeLeft 180; an ordinary iPhone, never told it is foldable, stays 90. Tests use these literal numbers.
- **One source.** `CameraRotationState` holds the window's orientation and screen, read from the main actor by `CameraPreviewUIView` when it lays out. Capture (`PortraitCameraSession`) reads the wanted angle from it.
- **One applied angle.** The capture queue turns the buffers first, then publishes the applied angle with a revision. The preview follows the applied angle, so it never turns before the buffers do. With no capture running, it uses the wanted angle.
- **Acknowledged angle.** The preview does not read the applied angle directly. Every `configureConnection` path (layout, `updateUIView`, the window observer) reads the acknowledged angle, which the main queue sets in a callback queued after the status events. So a layout pass between capture's turn and the pause keeps the old angle over the old skeleton. The first report of a session counts as acknowledged, since no overlay exists yet, and an ordinary iPhone stays at 90 from the first frame. Stopping capture clears it, so a restart at another angle starts clean.
- **Refused angles.** The supported angle is the wanted one, else 90, else the current one. Capture and preview use that same result.
- **During a fold.** Frames queued or captured before the turn are dropped (`RotationFrameGate`). The pause and tracking reset reach the model before any frame at the new angle. An ordinary iPhone keeps 90 and pauses nothing.
- **Changing mid-set.** A new angle sends the workout `.interrupted` then `.running`, which pauses the set and resets tracking. Reps already counted stay. Realtime Posture shows "searching" until the next frame. An interruption that ends also re-reads the angle, so unfolding recovers.
- **Landscape buffers.** In laptop posture the buffers are landscape. Rules that use a fraction of image width or height read it per axis, so they still work, but their meaning shifts.
- **Tilt.** While `\.isHalfFolded` is true the workout passes no pitch, so the tilt warning clears and stays quiet. Otherwise, on iOS 27, `WindowMotionBinder` sets `deviceMotionBody` to the window, so gravity is in the window's own axes and the pitch and roll formulas stay as they are. `HorizonMonitor` does the same. Before iOS 27 nothing changes.

## Camera picture

`WindowShape.cameraPicture` says which upright picture a shape wants: standard (the camera's 16:9), tall (3:4) or wide (4:3). Only the workout's front camera on a foldable acts on it; everything else keeps the standard picture.

- **Camera.** For tall or wide, capture switches to the front ultra-wide, whose square sensor (1280×1280, unbinned) takes `setDynamicAspectRatio` (iOS 26, behind `#if compiler(>=6.4)`), with geometric distortion correction where supported. Standard keeps the wide camera and the `.high` preset exactly. `CameraCapturePlan.resolve` decides; it never leaves standard on an ordinary iPhone (`CameraRotation.isFoldable` is false), on the back camera, or in Realtime Posture.
- **Sensor names.** Shapes are named before the connection's rotation: at 90 or 270 an upright tall picture is sensor 4×3 and an upright wide one 3×4; at 0 or 180 they match the name.
- **A turn.** A change of camera, shape or angle is handled like a fold: the capture queue switches, `RotationFrameGate` marks old frames stale, and the workout gets `.interrupted`. A turn with no shape before or after keeps today's order (`.running`, then the preview follows once acknowledged). A switch of shape holds both back: `PictureSwitch` (pure) keeps the requested picture apart from the applied one, drops frames until a buffer has the new size, and only then sends `.running` and publishes the picture. Until then the stage and preview keep the last acknowledged picture. A first shaped picture at the start is published the same way, and the stage shows the standard fit until then. The skeleton is never drawn from the old picture.
- **Failure.** If the switch is refused (no format, lock fails, the angle can't be applied), capture falls back to the standard camera and does not try again that run, so the set never sticks. A switch also gives up after 60 old-size frames or 3 s with no frame at all (the limit is cancelled by a second switch or a stop, and waits out a system interruption), and goes back to the standard camera. If the standard camera fails too, the workout gets `.failed`, never `.running`.
- **Fill.** `WorkoutStageView` gives its contents a frame with the applied picture's own shape that covers the stage, centred and clipped (`WorkoutStageFill`). Overlays keep their aspect-fit math, so `CoordinateConverter` is unchanged. Tips are laid out in the visible stage, not the cropped frame. A standard picture stays fitted, except in a `.tall` window where it grows to cover half of the height the fit leaves empty.
- **Shape in use.** The stage reads the acknowledged picture (`AppliedCameraPicture`), never the wanted one. The `fold` probe reports `wantedPicture`, and per preview `appliedPicture` and `acknowledgedPicture`.
- **Rules that use fractions of the picture.** `MovementLabPictureShapeTests` runs the push-up and air squat presets in 9:16, 3:4 and 4:3 canvases, the body keeping its pixel size, and requires the same reps, outcomes and rejections.

## Workout screen at the fold

The workout keeps the person's body visible in every Duo posture; where each part goes is in [workout.md](workout.md#architecture) (`WorkoutHUDLayout`).

## Where the fold comes from

`WindowShapeReader.swift` adds `.readsWindowShape()`, applied once in `AppShellView` so overlays and full-screen covers inherit it. A geometry reader in a background measures the window, safe areas included. On iOS 27.1 it also asks `GeometryProxy.reservedRegions` for divisions and occlusions and builds the `WindowChrome` (above); the active division is the fold. Older systems report no fold. It also sets `\.isHalfFolded`, true while an active fold exists.

It never changes the content's identity, so folding mid-set or mid-line keeps view state. Layout code changes values that place content and never branches the camera, the model or a timer on the shape. The workout's buttons and cards hold no state, and a fold between layout kinds rebuilds them.

## Probing

With a Debug build running, send the bridge's `fold` command (see `docs/agent-testing.md`):

```bash
scripts/agent/app.sh <sim-id|device|udid> send '{"command":"fold"}'
```

It reports the window, safe area, fold regions (active and not), hinge state and angle, gravity, camera angles and preview pictures. Send it twice: motion and hinge updates arrive after the first reply. Compare the fold rectangle with the table above.

## Workout complete at the fold

The finish page's arrangement in each posture is in [workout.md](workout.md#workout-complete-at-the-fold).

## Layout audit

`DuoAuditTests` draws the screens in every `DuoPostures` row and on three ordinary iPhones (`se`, `pro`, `proMax`), mostly at the standard and the largest text size. It also folds and turns a running screen, and runs the layouts on random windows. After any fold or turn the running screen must be drawn exactly as one opened in that posture: every audited screen but the sheet and the scrolled Home (`home-quickStart`) is turned and compared pixel by pixel, because anchors tell where a view was put, not what is still drawn of it. `DuoAuditManifest` lists the screens and what each must draw.

Home is also drawn scrolled to its end, where the lazy Quick Start tiles are, and at the largest text to each tile in turn. There R1 lets content lie on the clock, the camera or a flat fold where one place in its scroll is clear of all of them; an upright fold still binds it.

| Rule | Passes when |
| --- | --- |
| M | Every listed part is drawn once, and every control is listed. |
| R1 | Nothing read or tapped is within 8 pt of a clock or camera, or across a half-open fold. |
| R2 | Controls are at least 44 pt, shown or scrolled to, and do not overlap. |
| R3 | A part is drawn where its layout planned it. |
| R4 | Dock controls stand in the strip, and no text or card goes under it. A button in the strip is 20 pt or more from the window's top and side edges, and from its bottom edge or the bottom safe area, whichever is more. |
| R5 | A bottom surface reaches the bottom edge, and the cut edge of her picture is covered. |
| R6 | Text shows all of itself, or scrolls to it. |
| R9 | In a posture held in the hand, dock controls are on the strip's side. |

```bash
scripts/orchestrate/test.sh --sim <iPhone 15 Pro id> DuoAuditTests
TEST_RUNNER_DUO_AUDIT_PICTURES=1 scripts/orchestrate/test.sh --sim <id> DuoAuditTests
TEST_RUNNER_DUO_FUZZ_SEED=7 scripts/orchestrate/test.sh --sim <id> DuoAuditTests
```

Findings go to `build/design/duo/audit-findings-<family>.txt`. The second command also saves each picture there with the hardware drawn over it. The third picks other random windows.

Two lists in `PostureAnalysisApp/Tests/Support/` record the known problems:

| List | Covers | Holds now |
| --- | --- | --- |
| `DuoAuditKnownFailures.all` (and `.fuzz`) | The Duo postures (and random windows) | The system's tab bar buttons. In `.fuzz`: the finish page on a laptop and Story's buttons in tents, with hardware no phone has reported. |
| `DuoAuditPhoneBaseline.all` | The three ordinary iPhones | The longest exercise name on Workout complete, which an SE shows shrunk on two lines. It may only shrink. |

A violation must match its list exactly. A new one fails the run. A fixed one also fails until its entry is removed. An entry may be limited to some iOS versions (`minimumOS`, `maximumOS`), since CI runs iOS 18.
