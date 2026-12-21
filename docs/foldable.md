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
| `.shortWide` | Wider than tall, under 500 pt high, and no usable fold. From size only. The picture is tall (3:4), filling a stage that is 52% of the width the strip leaves. | Tent mode, the outer screen sideways: 678×466 pt. |

A fold too near an edge is ignored. `WindowShape.resolve(size:fold:)` is a pure function, tested in `WindowShapeTests`.

## Window chrome

`WindowChrome` (`DesignSystem/WindowChrome.swift`) is the one description of the window's hardware: size, safe area, divisions (folds, active or not), occlusions (the clock and battery block, the camera cutout, anything else) and the dock strip, all in window coordinates. Layouts read it from `@Environment(\.windowChrome)`, fitted to their container (`fitted(size:safeInsets:shape:)`, which honours an injected `\.windowShape`). `\.windowShape`, `\.isHalfFolded` and `\.dockClock` are derived from it and set together by `readsWindowShape()` or `.windowChrome(_:)`.

- **Strip:** one side inset of at least `WindowChrome.stripMinimum` (52 pt) while the other is narrower. Every measured strip is 84 pt.
- **Reported first:** on iOS 27.1 `WindowShapeReader` reads `reservedRegions(kind: .division, options: .includeInactive)` and `.occlusion`; `WindowChrome.classify` names the clock (the largest region 40–150 pt wide in a corner) and cutouts (70×70 at most). Reported geometry is never replaced.
- **Fallback per category:** `DuoPostures` holds one measured row per posture (closed, tentRight, tentLeft, flat, book, splitFlat, splitBook, laptop, tall), keyed by shape, strip side and whether a division was reported. Divisions, the clock and the cutout each come from the report when it has them, else from the row (re-anchored to the window's nearer edges, marked `isFallback`). `source` says `.system`, `.mixed`, `.fallback` or `.none`. An ordinary iPhone has no strip and no row, so nothing is added. With nothing reported a split looks closed and gets the closed row. These rows are the only hardware numbers in the app; the closed clock is the phone's 196 pt, and the simulator's 174 pt is kept only for `DuoPostures.drift`, which compares reported fields with the table.
- **Helpers:** `dockColumn(count:)` (a column in the strip against the clock, 12 pt clear), `clear(_:)` (rule R1: 8 pt from every occlusion, off an active fold), `topClearance(over:)` (below the top occlusions over a span: the flat cutout's 62 + 8), `keepOut(_:)`, `content`, `beside`, `isMirrored`.
- **Layouts:** `StoryLayout`, `HomeLayout`, `WorkoutHUDLayout`, `WorkoutCompleteLayout` and `StoryRatingLayout` each take a chrome; the old signatures forward through `WindowChrome.legacy`. The workout chooses its kind from the shape first (laptop split, book, tent) and asks the strip only for the flat shapes. Kept as layout policy, not hardware: the 20 pt fold margins, the shape thresholds and every gap and share.

## Postures

| Posture | Window | Fold | Shape |
| --- | --- | --- | --- |
| Closed, outer screen | 466×678 | none | `.short` |
| Open flat, upright | 669×951 | none | `.tall` |
| Open flat, sideways | 951×669 | none | `.wide(gutter: nil)` |
| Half open, laptop | 669×951 | horizontal | `.laptop` |
| Half open, book | 951×669 | vertical | `.wide(gutter:)` |
| Tent, outer screen sideways (measured on the simulated Duo) | 678×466 | none | `.shortWide` |

## Tent mode

Standing in a V with the outer screen sideways. **Sideways numbers, measured on the simulated Duo (iOS 27.3), `fold` with `left` or `right`:** window 678×466 pt, safe insets bottom 34, top 0. Turned left (interface orientation 4, hinge on top) the strip is on the right: right inset 84, clock block (594, 384, 84, 82), bottom right, cutout (612, 400, 37, 37). Turned right (orientation 3) it is on the left: left inset 84, clock block (0, 0, 84, 82), top left, cutout (29, 29, 37, 37). Upright, it reports window 466×678, insets right 84, bottom 34, a clock block at (382, 0, 84, 174) and a hinge reading "closed". The camera always sits on the strip's side, so the stage goes there and the panel keeps its width: with the strip on the left the whole workout panel is mirrored (`WorkoutHUDLayout.isMirrored`, one flip over the computed slots), the finish page puts the results on the strip's side, and Home's picture starts at the window's edge under the strip (`HomeLayout.pictureBleed`). Read the real insets; nothing here depends on them being exact.

- **Turning rule.** From iOS 27 only a scene delegate can widen Info.plist (the older app delegate method is ignored), so `WorkoutReminderAppDelegate` installs `TurningSceneDelegate`, which returns `OrientationPolicy.supported(isFoldable:)`: portrait, plus landscape left and right only on a foldable. An ordinary iPhone returns exactly portrait. `FoldableProbe` detects a foldable by its hinge: `UIHingeInteraction` (iOS 27.1, added to the window by `WindowShapeReader`) reports a hinge on a foldable, even closed, and none on an ordinary iPhone. It needs no camera and no permission. The hinge says only "is this a foldable", never which layout. Until its first report (shortly after launch) the answer is portrait; then `setNeedsUpdateOfSupportedInterfaceOrientations` is called. Info.plist stays portrait-only. With rotation lock on, tent mode is expected to stay upright.
- **Workout.** The book layout with a zero-width divider: the camera takes 52% of the width the strip leaves, beside the strip and never under it, and the panel the rest; see [workout.md](workout.md). **Finish page:** the book page. **Story and Home:** see [Story and Home sideways](#story-and-home-sideways). Other menus scroll.
- **Smallest height.** The panel's eight 44 pt buttons need a window about 440 pt high. Every window measured on the Duo is at least 466 pt, so there is no layout for less; a shorter one (Display Zoom is not checked) would bring the buttons closer than 44 pt.
- **Tilt.** In tent mode the phone leans on purpose, so the warning waits for 30° and clears under 25° (15° and 10° elsewhere), and says "Fold the phone a little more". Gravity is already in the window's axes on iOS 27.
- **Camera.** The outer screen's landscape cases already map through `CameraRotation.angle`; `TentModeTests` pins them with literal numbers (landscape left or right, not the inner screen).

## Story and Home sideways

Both use the upper half, with her head above the middle (`StoryLayout`, `HomeLayout`, pure values with literal-number tests in `DuoScreenLayoutTests` and `TentModeTests`).

- **Story, `.wide` (flat and book).** She stands on the left half (to the gutter in a book) taller than on a phone: `StoryStagingMath.spriteFrame` takes an eye-line share (0.38, default 0.5), a height share (1.1) and a head margin (5% of the height), so she grows until her head is 5% below the top, 668 pt of 669, eyes at about 48%. The scene spans the whole window. The five controls form a vertical column inside the dock strip (44 pt targets, 12 pt gaps, centred in the strip), starting 12 pt below the clock block. The text floats in a frosted box over the lower picture, right of her (from 44% of the width, and 18 pt right of a gutter), a margin short of the strip, like a visual novel; the workout chooser and problem panel take its place as a bigger box: the text box's frame animates (0.35 s) from the text's height to 45% of the window's height (301 pt flat; the same x and width, so right of the fold gutter in a book), standing on the same bottom edge, so it grows upward and never above the cutout (y 70). The text fades out as the choices fade in, and the ground keeps the text's height so the controls never move. The choices are stacked 64 pt buttons with the two ways out in a row under them; list pages scroll inside the box. With Reduce Motion the frame changes at once and only the contents cross-fade (`StoryLayout.choices`, `StoryChoicesStyle`). The tap pad stays the whole window; nothing readable or tappable crosses a gutter. **Taps in the strip need a real-phone check:** the strip is outside the safe area and the controls ignore it, but it is not confirmed that the system delivers touches there.
- **Story, closed (`.phone`, `.tall` or `.short` with a side inset of 52 pt or more).** The five controls form the same column inside the right dock strip (44 pt targets, 12 pt gaps, centred), 12 pt below the clock block (196 pt tall when closed, `DuoPostures.closed`, when the system reports none), and the row above the text box goes. The ground and text box already stop short of the strip. The standard chooser stands over the text box's place at its own height without growing the ground (so the column never moves) on its own solid porcelain card, and the floor fades out while it shows: one surface. Ordinary iPhones have no side inset and keep the row (`StoryLayout.solidChoices`, `withControlsColumn`). In tent mode the same one-surface rule applies, and the card is sized to its buttons with even 12 pt padding instead of filling the tall box on the root page.
- **The clock block's position** comes from `WindowChrome` (see [Window chrome](#window-chrome)): the system's occlusion regions on iOS 27.1, else the posture's `DuoPostures` entry (124 pt at the top of the right strip flat, 82 pt at the bottom of the right strip and the top of the left strip in tent mode). The column is `WindowChrome.dockColumn(count: 5)`. Whether the system reports the clock as an occlusion region has not been checked on the phone.
- **Story, `.shortWide` (tent).** The phone arrangement in a landscape window: she is centred in what the strip leaves, large, with her cut edge on the porcelain; the text spans the window less the strip with the ground held to about 30% of the height. The five controls are a vertical column inside the strip (`controlsAxis`, 44 pt buttons, 12 pt gaps, centred in its width): above the clock block on the right strip (which has it at the bottom), below it on the left strip (clock at the top); they never move for the chooser. The workout chooser and problem panel take the text box's place as a tall box: about 43% of the window's height (200 pt of 466; at most 45%), the same x and width as the text, growing up from its bottom edge by the same animation (solid porcelain under the glass, since it stands over her cut edge), so she stays visible above it. The three choices are 56 pt buttons in one row when they fit, else stacked (large text); "Not today" and "Never mind" sit under them; list pages scroll inside the box. The side comes from the real insets as in the tent workout (`WindowChrome.isMirrored`).
- **Home, `.wide`.** No empty hero: the heading, Day strip and Continue Story are one compact group (`hugsHero`) at the top of the column, with 70 pt of clearance for the cutout only when the top inset is 0, then Today's session and Quick Start, so Today's session shows without scrolling. The pinned picture's sprite is 0.95 of the window's height.
- **Home, `.shortWide` (tent).** The phone arrangement scaled to the window: the hero across the top takes about 55% of the height (`HomeLayout.tentHeroShare`), the sections scroll below, and the content stays inside the strip's safe area on either side.

## Panes

Panes are Apple's standard full-width sheets. A pane covers the window's side strip (the Duo's dock with the clock and battery), and its content (text, buttons, background) runs across the strip with the usual margins from the real window edges, so there is no blank band. `fullWidthSheet` (`DesignSystem/FullWidthSheet.swift`) is applied to the root view of every `.sheet`: it sets the sheet's own background, corner radius and grabber as plain values (nil keeps the system default) and ignores the horizontal container safe area. An ordinary iPhone has no horizontal safe inset, so it is unchanged. Only a pane that must not be dismissed would call for something else; none exists. A custom card that stopped at the strip was tried and still showed Apple's panel behind the strip, so it was removed.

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

The workout keeps the person's body visible in every Duo posture. Laptop: the camera fills the whole upper half and only the cue, tips and rep flash sit on it; everything else is in the flat half. Book: the camera is the right half and everything else is on the left, ending 20 pt before the fold. Closed, upright and flat-sideways windows use a slim one-row bottom bar, with "Too hard?" at about hip height at the trailing side. Cards, the chooser and the complete card open in the control half. Ordinary iPhones are unchanged. The exact placements are in [workout.md](workout.md) (`WorkoutHUDLayout`).

Laptop and book use light text and a visible progress track on the black half, with a huge shrink-to-fit rep count (150 / 130 pt); the book stacks its set and next lines instead of truncating; tall draws the stage behind the clock; and non-`.phone` shapes ask for light status bar content through `preferredColorScheme(.dark)` with the content pinned light (see docs/workout.md).

## Where the fold comes from

`WindowShapeReader.swift` adds `.readsWindowShape()`, applied once in `AppShellView` so overlays and full-screen covers inherit it. A geometry reader in a background measures the window, safe areas included. On iOS 27.1 it also asks `GeometryProxy.reservedRegions` for divisions and occlusions and builds the `WindowChrome` (above); the active division is the fold. Older systems report no fold. It also sets `\.isHalfFolded`, true while an active fold exists.

It never changes the content's identity, so folding mid-set or mid-line keeps view state. Layout code changes values that place content and never branches a stateful view on the shape.

## Probing

With a Debug build running, send the bridge's `fold` command (see `docs/agent-testing.md`):

```bash
scripts/agent/app.sh <sim-id|device|udid> send '{"command":"fold"}'
```

It reports the window, safe area, fold regions (active and not), hinge state and angle, gravity, camera angles and preview pictures. Send it twice: motion and hinge updates arrive after the first reply. Compare the fold rectangle with the table above.

## Workout complete at the fold

`WorkoutCompleteLayout` (a pure value, like `StoryRatingLayout`) places the results and the actions. Half open like a laptop, the results (check mark, title, stats, exercise list) fill the upper half below the top inset and end 20 pt above the fold; they scroll only when the list is long, and the check mark shrinks first (120 pt down to 48). Below the fold, 20 pt past it, Done (bigger) and View in history are two full-width buttons, with Close in the top-right corner. Half open like a book, the results sit right of the fold and clear of the dock strip, and the buttons and Close (top-left, the buttons below the camera cutout) fill the left half. Without View in history, Done fills the space. Every other shape keeps the one page. The scroll view is the same view in every shape, so folding keeps its position and never dismisses the screen.
