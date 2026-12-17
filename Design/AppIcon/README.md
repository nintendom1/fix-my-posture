# App Icon Source

The app icon is the companion's face over the Re:Phase gradient, with a small posture badge.
[`export-character-icon.py`](export-character-icon.py) builds
`PostureAnalysisApp/Assets.xcassets/AppIcon.appiconset/FixMyPosture-AppIcon-1024.png` from committed art. It only
selects layers, composites, crops and resizes. No generative AI is used. The file keeps its old name so the asset
catalog does not change.

## Layers

| Layer | Source |
|---|---|
| Background | Linear gradient, top left to bottom right: `#9EB7C9` → `#D4E0E7` @0.55 → `#F5EBD9` (the Re:Phase hero colours, in the icon's own direction) |
| Portrait | `Resources/Art/Sprites/full/base.png` with `face-smile.png`, cropped to the square at (135, 165), side 735, resized to 1024 with Lanczos |
| Badge | [`posture-glyph.svg`](posture-glyph.svg), 260 px, 56 px in from the bottom right corner |

The portrait is Sutemo's sprite; its terms are in [`../RePhase/SOURCES.md`](../RePhase/SOURCES.md).

The badge glyph is Tabler Icons
[`icons/outline/body-scan.svg`](https://github.com/tabler/tabler-icons/blob/main/icons/outline/body-scan.svg), taken
from v3.49.0 (commit `ab7315d`). Tabler Icons is MIT-licensed, Copyright (c) 2020-2026 Paweł Kuna; see
[`TABLER-LICENSE.txt`](TABLER-LICENSE.txt). The path data is verbatim. It is scaled 7×, drawn in white on a `#34465C`
circle with a 1.7 stroke, and the head is filled.

The PNG is opaque RGB with no metadata; iOS applies the corner mask.

## Exporting the PNG

Needs Pillow and numpy (the pinned versions in
[`../NotificationCharacter/requirements.txt`](../NotificationCharacter/requirements.txt), which
`make notification-character` installs into `build/notification-character/venv`) and `resvg` (`brew install resvg`). The committed PNG was exported with resvg 0.48.1.

```bash
build/notification-character/venv/bin/python Design/AppIcon/export-character-icon.py          # write the PNG
build/notification-character/venv/bin/python Design/AppIcon/export-character-icon.py --check  # fail if it is stale
```
