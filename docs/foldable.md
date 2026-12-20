# Foldable iPhones

The app picks its layout from the window, never from the device model. `WindowShape` (`DesignSystem/WindowShape.swift`) names the shape, and views read it from `@Environment(\.windowShape)`. Its default is `.phone`, so every ordinary iPhone keeps today's layout.

## WindowShape

| Shape | When | Example |
| --- | --- | --- |
| `.phone` | Anything that is not one of the shapes below, and any zero size. | Every ordinary iPhone; the inner screen held upright, 669×951 pt. |
| `.short` | Narrower than 600 pt and under 1.6 times as tall as wide. | The outer screen, 466×678 pt. |
| `.wide(gutter:)` | Wider than tall. `gutter` is a vertical fold with 200 pt or more on each side. | The inner screen held sideways, 951×669 pt. |
| `.laptop(fold:)` | A horizontal fold with 200 pt or more above and below it. | Inner screen half open: fold band at (0, 455.5, 669, 40). |

A fold too near an edge is ignored. `WindowShape.resolve(size:fold:)` is a pure function, tested in `WindowShapeTests`.

## Postures

| Posture | Window | Fold | Shape |
| --- | --- | --- | --- |
| Closed, outer screen | 466×678 | none | `.short` |
| Open flat, upright | 669×951 | none | `.phone` |
| Open flat, sideways | 951×669 | none | `.wide(gutter: nil)` |
| Half open, laptop | 669×951 | horizontal | `.laptop` |
| Half open, book | 951×669 | vertical | `.wide(gutter:)` |

## Where the fold comes from

`WindowShapeReader.swift` adds `.readsWindowShape()`, applied once in `AppShellView` so overlays and full-screen covers inherit it. A geometry reader in a background measures the window, safe areas included. On iOS 27.1 it also asks `GeometryProxy.reservedRegions(kind: .division)` for the active fold. Older systems report no fold. It also sets `\.isHalfFolded`, true while an active fold exists.

It never changes the content's identity, so folding mid-set or mid-line keeps view state. Layout code changes values that place content and never branches a stateful view on the shape.

## Probing

With a Debug build running, send the bridge's `fold` command (see `docs/agent-testing.md`):

```bash
scripts/agent/app.sh <sim-id|device|udid> send '{"command":"fold"}'
```

It reports the window, safe area, fold regions (active and not), hinge state and angle, gravity, camera angles and preview pictures. Send it twice: motion and hinge updates arrive after the first reply. Compare the fold rectangle with the table above.
