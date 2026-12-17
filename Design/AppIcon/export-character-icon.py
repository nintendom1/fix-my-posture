#!/usr/bin/env python3
"""Export the app icon: the companion's face over the Re:Phase gradient, with the posture badge.

Only layer selection, compositing, crop and resize of committed art. Needs Pillow and numpy (the versions in
Design/NotificationCharacter/requirements.txt) and resvg (`brew install resvg`;
the committed PNG was exported with 0.48.1).

    build/notification-character/venv/bin/python Design/AppIcon/export-character-icon.py          # write the PNG
    build/notification-character/venv/bin/python Design/AppIcon/export-character-icon.py --check  # fail if stale
"""

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image

SIZE = 1024
DESIGN_DIR = Path(__file__).resolve().parent
REPO_ROOT = DESIGN_DIR.parent.parent
ART = REPO_ROOT / "PostureAnalysisApp/Resources/Art/Sprites/full"
GLYPH = DESIGN_DIR / "posture-glyph.svg"
OUTPUT = REPO_ROOT / "PostureAnalysisApp/Assets.xcassets/AppIcon.appiconset/FixMyPosture-AppIcon-1024.png"

FACE = "smile"
CROP = (135, 165, 735)  # left, top, side, in sprite pixels
BADGE_INSET = 56
# The Re:Phase hero gradient (RePhaseColors heroStart, heroMiddle, heroEnd), top left to bottom right.
STOPS = [(0.0, 0x9EB7C9), (0.55, 0xD4E0E7), (1.0, 0xF5EBD9)]


def background():
    y, x = np.mgrid[0:SIZE, 0:SIZE] / (SIZE - 1)
    position = (x + y) / 2
    channels = [np.interp(position, [stop for stop, _ in STOPS], [(color >> shift) & 0xFF for _, color in STOPS])
                for shift in (16, 8, 0)]
    return Image.fromarray(np.dstack(channels).round().astype(np.uint8), "RGB").convert("RGBA")


def badge():
    with tempfile.TemporaryDirectory() as folder:
        target = Path(folder) / "badge.png"
        subprocess.run(["resvg", str(GLYPH), str(target)], check=True)
        return Image.open(target).convert("RGBA").copy()


def render():
    """The finished icon: square, opaque, no metadata. iOS applies the corner mask."""
    sprite = Image.open(ART / "base.png").convert("RGBA")
    sprite.alpha_composite(Image.open(ART / f"face-{FACE}.png").convert("RGBA"))
    left, top, side = CROP
    portrait = sprite.crop((left, top, left + side, top + side)).resize((SIZE, SIZE), Image.LANCZOS)
    icon = background()
    icon.alpha_composite(portrait)
    mark = badge()
    icon.alpha_composite(mark, (SIZE - mark.width - BADGE_INSET, SIZE - mark.height - BADGE_INSET))
    return icon.convert("RGB")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check", action="store_true", help="fail if the committed PNG is stale")
    args = parser.parse_args()
    icon = render()
    if not args.check:
        icon.save(OUTPUT)
        print(f"Wrote {OUTPUT.relative_to(REPO_ROOT)}")
        return
    committed = Image.open(OUTPUT)
    if committed.mode != "RGB" or committed.size != (SIZE, SIZE) or committed.tobytes() != icon.tobytes():
        sys.exit("Error: the app icon PNG is stale. Run this script without --check.")
    print("The app icon is up to date.")


if __name__ == "__main__":
    main()
