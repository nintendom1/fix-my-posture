import copy
import importlib.util
import json
import re
import struct
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
CHARACTER_DIR = REPO_ROOT / "Design" / "NotificationCharacter"
HAS_IMAGING = all(importlib.util.find_spec(name) for name in ("psd_tools", "PIL", "numpy"))


def load_module(name, filename):
    spec = importlib.util.spec_from_file_location(name, CHARACTER_DIR / filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


scenarios = load_module("notification_scenarios", "notification_scenarios.py")
persona = load_module("persona_content", "persona_content.py")


def png_header(path):
    data = Path(path).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"{path} is not a PNG"
    kinds, offset = [], 8
    while offset < len(data):
        length, kind = struct.unpack(">I4s", data[offset:offset + 8])
        kinds.append(kind.decode())
        if kind == b"IHDR":
            width, height, depth, color_type = struct.unpack(">IIBB", data[offset + 8:offset + 18])
        offset += 12 + length
    return kinds, (width, height, depth, color_type)


def without_stage(rows, stage):
    """The rows with nothing to say in one stage; a row said only there is dropped."""
    result = []
    for row in rows:
        if isinstance(row, str):
            row = {other: row for other in scenarios.STAGES}
        rest = {key: value for key, value in row.items() if key != stage}
        if rest:
            result.append(rest)
    return result


class ScenarioDataTests(unittest.TestCase):
    """Run everywhere: they need only the standard library."""

    def setUp(self):
        self.data = scenarios.load_scenarios()
        self.crops = list(json.loads((CHARACTER_DIR / "characters.json").read_text())["crops"])

    def assertInvalid(self, mutate, message):
        data = copy.deepcopy(self.data)
        mutate(data)
        with self.assertRaisesRegex(scenarios.ScenarioError, message):
            scenarios.validate(data, crop_presets=self.crops)

    def test_committed_scenarios_are_valid(self):
        scenarios.validate(self.data, crop_presets=self.crops)

    def test_every_row_of_the_issue_matrix_is_present(self):
        self.assertGreaterEqual(len(self.data["scenarios"]), 35)
        kinds = {scenario["kind"] for scenario in self.data["scenarios"]}
        self.assertEqual(kinds, {"nudge", "acknowledgment"})

    def test_close_crop_is_the_primary_art_for_exactly_the_heavier_moments(self):
        close = {s["id"] for s in self.data["scenarios"] if s["art"][0]["crop"] == "close"}
        self.assertEqual(close, {
            "established-streak-at-risk", "high-value-streak-at-risk", "first-ignored-reminder",
            "repeated-ignored-reminder", "strong-repeated-dismissal", "late-night-streak-at-risk",
            "final-streak-warning", "rare-escalation", "streak-broken",
        })

    def test_required_images_cover_every_expression_in_both_crops_plus_outfit_variants(self):
        scenario_names = {asset["name"] for asset in scenarios.required_assets(self.data)}
        persona_data = json.loads((CHARACTER_DIR / "persona-content.json").read_text(encoding="utf-8"))
        persona_names = {asset["name"] for asset in persona.required_assets(persona_data, self.data)}
        names = scenario_names | persona_names
        for expression in ("normal", "smile", "smile2", "sad", "annoyed", "sleepy", "smug", "delighted", "laugh", "angry"):
            for crop in ("portrait", "close"):
                self.assertIn(f"{expression}-hoodie-{crop}", scenario_names)
        for name in ("sleepy-pajamas-portrait", "sleepy-pajamas-close", "sad-pajamas-close",
                     "smug-pe-uniform-portrait", "smile-coat-portrait",
                     "laugh-sundress-portrait", "delighted-sundress-portrait"):
            self.assertIn(name, scenario_names)
        self.assertEqual(len(scenario_names), 27)
        self.assertEqual(len(names), 28)
        self.assertIn("shocked-hoodie-close", names)

    def test_every_scenario_image_is_in_the_required_list(self):
        names = {asset["name"] for asset in scenarios.required_assets(self.data)}
        for scenario in self.data["scenarios"]:
            for art in scenario["art"]:
                self.assertIn(scenarios.asset_name(**art), names)

    def test_generated_text_files_are_current(self):
        source_bytes = scenarios.SCENARIOS_PATH.read_bytes()
        for path, expected in scenarios.text_artifacts(self.data, source_bytes).items():
            with self.subTest(path=path.relative_to(REPO_ROOT)):
                self.assertTrue(path.is_file())
                self.assertEqual(path.read_bytes(), expected)

    def test_generated_docs_name_every_scenario_and_line_of_copy(self):
        docs = scenarios.DOCS_PATH.read_text(encoding="utf-8")
        for scenario in self.data["scenarios"]:
            self.assertIn(scenario["id"], docs)
            for row in [scenario["title"], *scenario["copy"]]:
                for line in scenarios.line_texts(row):
                    self.assertIn(line, docs)

    def union_assets(self):
        assets = {asset["name"]: asset for asset in scenarios.required_assets(self.data)}
        persona_data = json.loads(persona.PERSONA_CONTENT_PATH.read_text(encoding="utf-8"))
        assets.update({asset["name"]: asset for asset in persona.required_assets(persona_data, self.data)})
        return list(assets.values())

    def test_every_image_set_is_used_by_scenarios_or_persona_content(self):
        expected = {f"{asset['name']}.imageset" for asset in self.union_assets()}
        found = {folder.name for folder in scenarios.IMAGE_FOLDER.glob("*.imageset")}
        self.assertEqual(found, expected, "run make notification-character to add or remove image sets")

    def test_committed_images_are_flat_8_bit_rgb_pngs_with_only_an_srgb_chunk(self):
        for asset in self.union_assets():
            path = scenarios.IMAGE_FOLDER / f"{asset['name']}.imageset" / f"{asset['name']}.png"
            kinds, (width, height, depth, color_type) = png_header(path)
            self.assertEqual(kinds[:2], ["IHDR", "sRGB"], asset["name"])
            self.assertEqual(set(kinds[2:]), {"IDAT", "IEND"}, asset["name"])
            self.assertEqual((width, height, depth, color_type), (512, 512, 8, 2), asset["name"])

    def test_validation_rejects_bad_data(self):
        self.assertInvalid(lambda d: d["scenarios"][0].update(id="Not Kebab"), "unique kebab-case")
        self.assertInvalid(lambda d: d["scenarios"][1].update(id=d["scenarios"][0]["id"]), "unique kebab-case")
        self.assertInvalid(lambda d: d["scenarios"][0].update(kind="shout"), "kind must be")
        self.assertInvalid(lambda d: d["scenarios"][0]["art"][0].update(outfit="tux"), "unknown outfit")
        self.assertInvalid(lambda d: d["scenarios"][0]["art"][0].update(crop="wide"), "unknown crop")
        self.assertInvalid(lambda d: d["scenarios"][0]["copy"].append("{streek} days"), "unknown token")
        self.assertInvalid(lambda d: d["scenarios"][0]["copy"].append("oops {"), "unbalanced braces")
        self.assertInvalid(lambda d: d["scenarios"][0]["copy"].append("x" * 200), "longer than")
        self.assertInvalid(lambda d: d["scenarios"][0]["copy"].__setitem__(1, d["scenarios"][0]["copy"][0]), "distinct")
        self.assertInvalid(lambda d: d["scenarios"][0].update(title="T" * 60), "title is longer")
        self.assertInvalid(lambda d: d["baselineAssets"].pop("crops"), "baselineAssets")
        self.assertInvalid(lambda d: d["cropPresets"].update(close="nope"), "unknown crop")
        self.assertInvalid(lambda d: d["scenarios"][0]["art"][0].update(expression="unknown-expression"), "unknown expression")
        self.assertInvalid(lambda d: d["tokens"].pop("days"), "document exactly")
        # early-streak-forming uses {streak}, so its sample must provide it.
        index = next(i for i, s in enumerate(self.data["scenarios"]) if s["id"] == "early-streak-forming")
        self.assertInvalid(lambda d: d["scenarios"][index].update(sample={}), "sample is missing")
        # Fewer copy lines than art entries would make an alternate image unreachable.
        index = next(i for i, s in enumerate(self.data["scenarios"]) if len(s["art"]) > 1)
        self.assertInvalid(lambda d: d["scenarios"][index].update(copy=d["scenarios"][index]["copy"][:1]), "as many copy lines")


class ScenarioVoiceTests(unittest.TestCase):
    def setUp(self):
        self.data = scenarios.load_scenarios()

    def assertInvalid(self, mutate, message, index=0):
        data = copy.deepcopy(self.data)
        mutate(data["scenarios"][index])
        with self.assertRaisesRegex(scenarios.ScenarioError, message):
            scenarios.validate(data)

    def test_every_scenario_needs_a_title_and_a_line_in_every_stage(self):
        for index, scenario in enumerate(self.data["scenarios"]):
            for stage in scenarios.STAGES:
                with self.subTest(scenario=scenario["id"], stage=stage):
                    self.assertInvalid(
                        lambda s: s.update(copy=without_stage(s["copy"], stage)),
                        f"copy has nothing to say in {stage}", index,
                    )
                    self.assertInvalid(
                        lambda s: s.update(title=without_stage([s["title"]], stage)[0]),
                        f"title has nothing to say in {stage}", index,
                    )

    def test_a_line_that_needs_memory_does_not_cover_a_stage(self):
        def mutate(scenario):
            rows = without_stage(scenario["copy"], "stranger")
            scenario["copy"] = [{**row, "stranger": {"week": f"Line {number}."}} for number, row in enumerate(rows)]
        self.assertInvalid(mutate, "copy has nothing to say in stranger")

    def test_neutral_never_speaks_in_the_first_person(self):
        for line in ("I am here.", "Tell me.", "Shall we?", "I’m here.", "We’re on."):
            with self.subTest(line=line):
                self.assertInvalid(lambda s: s["copy"].append({"neutral": line}), "Neutral must not say")
                self.assertInvalid(lambda s: s["copy"].append(line), "Neutral must not say")
                self.assertInvalid(lambda s: s.update(title=line), "Neutral must not say")

    def test_first_person_is_matched_by_whole_words(self):
        data = copy.deepcopy(self.data)
        data["scenarios"][0]["copy"].append("Time for a weekly meet.")
        scenarios.validate(data)

    def test_rows_reject_unusable_wordings(self):
        def add(row):
            return lambda s: s["copy"].append(row)
        self.assertInvalid(add({"friend": "Hi."}), "unknown voice stage")
        self.assertInvalid(add({"neutral": {"reported": "Your log says hi."}}), "neutral wording must be")
        self.assertInvalid(add({"neutral": {"art": "smile"}}), "neutral wording must be")
        self.assertInvalid(add({"stranger": {"month": "Hi."}}), "unknown memory tag")
        self.assertInvalid(add({"stranger": {"none": "Hi.", "reported": "Log: hi."}}), "both 'none' and 'reported'")
        self.assertInvalid(add({"forgotten": {"reported": "x" * 111}}), "copy is longer")
        self.assertInvalid(add({"forgotten": {"reported": "{streek}"}}), "unknown token")

    def test_partial_schedule_titles_replace_a_title_of_the_scenario(self):
        index = next(i for i, s in enumerate(self.data["scenarios"]) if "partialScheduleTitles" in s)
        title = next(iter(self.data["scenarios"][index]["partialScheduleTitles"]))
        for partial, message in (
            ({"No such title": "Seven"}, "partialScheduleTitles must map"),
            ({title: "T" * 37}, "title is longer"),
            ({title: "We did it"}, "Neutral must not say"),
        ):
            self.assertInvalid(lambda s: s.update(partialScheduleTitles=partial), message, index)

    def test_stages_match_the_swift_voice_stages(self):
        source = (REPO_ROOT / "Packages/StoryProgress/Sources/StoryProgress/StoryVoice.swift").read_text(encoding="utf-8")
        body = source.split("enum StoryVoiceStage", 1)[1].split("\n}", 1)[0]
        cases = {name for line in re.findall(r"^\s*case ([a-zA-Z, ]+)$", body, re.M) for name in re.split(r",\s*", line)}
        self.assertEqual(cases, set(scenarios.STAGES))


@unittest.skipUnless(HAS_IMAGING, "psd-tools, Pillow and numpy are not installed; run `make notification-character`")
class GeneratedAssetTests(unittest.TestCase):
    def test_generated_images_match_a_fresh_render(self):
        renderer = load_module("render_character", "render_character.py")
        config = renderer.load_config()
        psd = renderer.open_psd(config)
        index = renderer.index_layers(psd)
        expressions = renderer.children_of(index, "face")
        data, source_bytes = renderer.load_scenario_data(config, expressions)
        persona_data, persona_bytes = renderer.load_persona_content(config, data, expressions)
        self.assertEqual(
            renderer.check_assets(config, psd, index, data, source_bytes, persona_data, persona_bytes, expressions),
            28,
        )

    def test_the_stdlib_expression_list_matches_the_psd(self):
        renderer = load_module("render_character", "render_character.py")
        config = renderer.load_config()
        index = renderer.index_layers(renderer.open_psd(config))
        self.assertEqual(sorted(renderer.children_of(index, "face")), sorted(scenarios.PSD_EXPRESSIONS))


if __name__ == "__main__":
    unittest.main()
