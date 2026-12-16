#!/usr/bin/env python3
"""Exports the Re:Phase story art as transparent layers and gym backdrops.

Outputs (all under PostureAnalysisApp/Resources/Art/):
  Sprites/full/{base,face-<id>}.png    Sutemo's full sprite: silver long hair, hoodie, 1011x1145
  Sprites/chibi/{base,face-<id>}.png   dicortesia's chibi (the notification character), 400x600
  Backdrops/gym.jpg, gym-blur.jpg      the Pexels gym photo, cropped; plus a deterministic blurred copy
  manifest.json                        SHA-256 of every output and of every source

Every pixel comes from the sources: crop, resize, and a Gaussian blur only. No generative tools.
Sutemo's PSD is never committed: pass it with SUTEMO_PSD (or --sutemo-psd). `--check` needs no PSD.
Run with the notification-character venv: build/notification-character/venv/bin/python
"""
import argparse
import hashlib
import io
import json
import os
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ART = REPO / "PostureAnalysisApp/Resources/Art"
CHIBI_PSD = REPO / "Design/NotificationCharacter/Source/chibis_600x400.psd"
CHIBI_SHA = "d0a47af46065ba5bbfe34b987f31a80f44742458f291c832ae4e9d6f139d34cd"
FULL_SHA = "2bd8236648b0e1ba711e9f6ba41a83cc2fc0e3d1638fe9c266eb213ccb33cb4d"
GYM_SHA = "24bd85984760d7eacb1a64857126185dc2049a4c25db6f50a3f6b977f3cf7dcf"  # Pexels 7031705, original download
GYM_CROP = (1328, 0, 1919, 1281)
GYM_SIZE = (1182, 2562)
GYM_BLUR_RADIUS = 18

EXPRESSIONS = ["smile", "smile2", "normal", "laugh", "delighted", "sad", "angry", "annoyed", "smug", "sleepy", "shocked"]
FULL_FACE_NAMES = {"smile": "Smile", "smile2": "Smile 2", "normal": "normal", "laugh": "Laugh", "delighted": "Delighted",
                   "sad": "Sad", "angry": "Angry", "annoyed": "Annoyed", "smug": "Smug", "sleepy": "Sleepy",
                   "shocked": "Shocked"}
FULL_BASE = [("Hair behind", "Long Hair / Hime Cut", "Silver"), ("Base Body",), ("Blush", "1"), ("Costume", "Hoodie 1"),
             ("Hair front", "Long Hair", "Silver")]
CHIBI_BASE = [("hair back", "long", "silver"), ("body", "skin2"), ("body", "blush", "blush1"), ("outfit", "hoodie"),
              ("hair front", "long", "silver")]


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def sha256_file(path):
    return sha256_bytes(Path(path).read_bytes())


def find_layer(psd, path):
    node = psd
    for name in path:
        matches = [child for child in node if child.name.strip() == name]
        if len(matches) != 1:
            raise SystemExit(f"layer path {path}: expected one match for {name!r}, found {len(matches)}")
        node = matches[0]
    return node


def composite(psd, paths, size):
    from PIL import Image
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    for path in paths:
        layer = find_layer(psd, path)
        piece = layer.topil().convert("RGBA")
        placed = Image.new("RGBA", size, (0, 0, 0, 0))
        placed.paste(piece, (layer.left, layer.top))
        canvas = Image.alpha_composite(canvas, placed)
    return canvas


def png_bytes(image):
    buffer = io.BytesIO()
    image.save(buffer, format="PNG", optimize=True)
    return buffer.getvalue()


def sprite_files(psd, base_paths, face_path_for, size):
    files = {"base.png": png_bytes(composite(psd, base_paths, size))}
    for expression in EXPRESSIONS:
        files[f"face-{expression}.png"] = png_bytes(composite(psd, [face_path_for(expression)], size))
    return files


def gym_files(photo_path):
    from PIL import Image, ImageFilter
    image = Image.open(photo_path).convert("RGB").crop(GYM_CROP).resize(GYM_SIZE, Image.LANCZOS)
    blurred = image.filter(ImageFilter.GaussianBlur(GYM_BLUR_RADIUS))
    out = {}
    for name, picture in (("gym.jpg", image), ("gym-blur.jpg", blurred)):
        buffer = io.BytesIO()
        picture.save(buffer, format="JPEG", quality=86, optimize=True, subsampling=0)
        out[name] = buffer.getvalue()
    return out


def generate(args):
    from psd_tools import PSDImage
    sutemo = Path(args.sutemo_psd or os.environ.get("SUTEMO_PSD", ""))
    if not sutemo.is_file():
        raise SystemExit("Set SUTEMO_PSD (or --sutemo-psd) to Female Sprite by Sutemo 2.psd. It is never committed.")
    photo = Path(args.gym_photo or os.environ.get("GYM_PHOTO", ""))
    if not photo.is_file():
        raise SystemExit("Set GYM_PHOTO (or --gym-photo) to pexels-artbovich-7031705.jpg")
    if sha256_file(sutemo) != FULL_SHA:
        raise SystemExit("Sutemo PSD checksum differs from the recorded source")
    if sha256_file(photo) != GYM_SHA:
        raise SystemExit("gym photo checksum differs from the recorded Pexels 7031705 download")
    if sha256_file(CHIBI_PSD) != CHIBI_SHA:
        raise SystemExit("chibi PSD checksum differs from the recorded source")
    full = PSDImage.open(sutemo)
    chibi = PSDImage.open(CHIBI_PSD)
    outputs = {}
    for name, data in sprite_files(full, [p for p in FULL_BASE], lambda e: ("Expression", FULL_FACE_NAMES[e]), (1011, 1145)).items():
        outputs[f"Sprites/full/{name}"] = data
    for name, data in sprite_files(chibi, [p for p in CHIBI_BASE], lambda e: ("face", e), (400, 600)).items():
        outputs[f"Sprites/chibi/{name}"] = data
    for name, data in gym_files(photo).items():
        outputs[f"Backdrops/{name}"] = data
    for relative, data in outputs.items():
        target = ART / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    manifest = {
        "sources": {"sutemoFullPsdSha256": FULL_SHA, "chibiPsdSha256": CHIBI_SHA,
                    "gymPhotoSha256": sha256_file(photo)},
        "gymCrop": list(GYM_CROP), "gymSize": list(GYM_SIZE), "gymBlurRadius": GYM_BLUR_RADIUS,
        "expressions": EXPRESSIONS,
        "files": {relative: sha256_bytes(data) for relative, data in sorted(outputs.items())},
    }
    (ART / "manifest.json").write_text(json.dumps(manifest, indent=2, sort_keys=True) + "\n")
    print(f"wrote {len(outputs)} files and manifest.json")


def check(_args):
    manifest = json.loads((ART / "manifest.json").read_text())
    problems = []
    for relative, digest in manifest["files"].items():
        path = ART / relative
        if not path.is_file():
            problems.append(f"missing {relative}")
        elif sha256_file(path) != digest:
            problems.append(f"checksum differs: {relative}")
    if problems:
        print("\n".join(problems))
        return 1
    print(f"{len(manifest['files'])} files match manifest.json")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="verify committed files against manifest.json (no PSD needed)")
    parser.add_argument("--sutemo-psd")
    parser.add_argument("--gym-photo")
    args = parser.parse_args(argv)
    if args.check:
        return check(args)
    generate(args)
    return 0


if __name__ == "__main__":
    sys.exit(main())
