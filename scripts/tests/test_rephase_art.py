import hashlib
import json
import struct
import unittest
from pathlib import Path

ART = Path(__file__).resolve().parents[2] / "PostureAnalysisApp/Resources/Art"
MANIFEST = json.loads((ART / "manifest.json").read_text())


def png_header(path):
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", path
    width, height, depth, color = struct.unpack(">IIBB", data[16:26])
    return width, height, depth, color


def jpeg_size(data):
    index = 2
    while index < len(data):
        assert data[index] == 0xFF, "bad marker"
        marker = data[index + 1]
        length = struct.unpack(">H", data[index + 2:index + 4])[0]
        if marker in (0xC0, 0xC1, 0xC2):
            height, width = struct.unpack(">HH", data[index + 5:index + 9])
            return width, height
        index += 2 + length
    raise AssertionError("no SOF marker")


EXPORTER_GYM_SHA = [line for line in (Path(__file__).resolve().parents[2] / "Design/RePhase/export_art.py").read_text().splitlines()
                    if line.startswith("GYM_SHA = ")][0].split('"')[1]


class RePhaseArtTests(unittest.TestCase):
    def test_every_file_matches_the_manifest(self):
        for relative, digest in MANIFEST["files"].items():
            self.assertEqual(hashlib.sha256((ART / relative).read_bytes()).hexdigest(), digest, relative)

    def test_no_untracked_art_files(self):
        on_disk = {p.relative_to(ART).as_posix() for p in ART.rglob("*") if p.is_file() and p.name not in ("manifest.json", "README.md")}
        self.assertEqual(on_disk, set(MANIFEST["files"]))

    def test_sprites_are_aligned_rgba_layers_with_the_same_expression_ids(self):
        sizes = {"full": (1011, 1145), "chibi": (400, 600)}
        for kind, size in sizes.items():
            base = png_header(ART / f"Sprites/{kind}/base.png")
            self.assertEqual(base[:2], size)
            self.assertEqual(base[3], 6, "RGBA colour type")
            for expression in MANIFEST["expressions"]:
                self.assertEqual(png_header(ART / f"Sprites/{kind}/face-{expression}.png"), base)
        self.assertEqual(len(MANIFEST["expressions"]), 11)

    def test_only_the_silver_hoodie_character_ships(self):
        names = {p.name for p in (ART / "Sprites/full").iterdir()}
        self.assertEqual(names, {"base.png"} | {f"face-{e}.png" for e in MANIFEST["expressions"]})

    def test_gym_derivatives_are_cropped_and_sized_for_the_phone(self):
        for name in ("gym.jpg", "gym-blur.jpg"):
            data = (ART / "Backdrops" / name).read_bytes()
            self.assertEqual(data[:2], b"\xff\xd8")
            self.assertEqual(jpeg_size(data), tuple(MANIFEST["gymSize"]), name)
        self.assertEqual(MANIFEST["sources"]["gymPhotoSha256"], EXPORTER_GYM_SHA)
        self.assertEqual(MANIFEST["gymCrop"], [1328, 0, 1919, 1281])
        self.assertEqual(MANIFEST["gymSize"], [1182, 2562])

    def test_no_photoshop_files_are_tracked_for_the_full_sprite(self):
        root = Path(__file__).resolve().parents[2]
        self.assertEqual([p for p in root.joinpath("Design/RePhase").rglob("*.psd")], [])


if __name__ == "__main__":
    unittest.main()
