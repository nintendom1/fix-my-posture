"""Tests for check_dialogue.py. Every line of text here is made up; the owner's script is never used."""

import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_dialogue as cd  # noqa: E402

SCRIPT = """\
[[Condition: First Run]]

The lamp is lit. Nobody is home.
[show bg]
"Hello there" says the cat.
Me: "Meow back" I say.

[[Begin exercise]]

[[ Condition: 50% or more Poor form or incomplete sets ]]

"Rough day, huh?"

[[ Condition: Complete sets ]]

"Great day!"
The cat purrs.

The sun sets.
Me: "I've done this [[COUNT: Number of things]] already."

***

[[Condition: Another]]
```
"Alpha one"
"Beta two"
```
[Exercise]
"Gamma three" (Placeholder text)
"""


def scene(nodes, entry="n1", scene_id="s"):
    return {"id": scene_id, "entry": entry, "nodes": nodes}


def line(node_id, text):
    return {"type": "line", "id": node_id, "text": text}


MAIN_SCENE = scene([
    {"type": "stage", "id": "n0"},
    line("n1", "The lamp is lit. Nobody is home."),
    line("n2", "\"Hello there\""),
    line("n3", "says the cat."),
    {"type": "line", "id": "n4", "speaker": "me", "text": "Meow back"},
    line("n5", "I say."),
    {"type": "workout", "id": "n6"},
    {"type": "branch", "id": "n7", "condition": {"type": "fact", "fact": "workout_rough", "comparison": "equal", "value": 1},
     "thenTarget": "n8", "elseTarget": "n10"},
    line("n8", "\"Rough day, huh?\""),
    {"type": "jump", "id": "n9", "target": {"scene": "s", "node": "n12"}},
    line("n10", "\"Great day!\""),
    line("n11", "The cat purrs."),
    line("n12", "The sun sets."),
    {"type": "line", "id": "n13", "speaker": "me", "text": "I've done this {story_workouts} already."},
    {"type": "end", "id": "n14"},
], entry="n0", scene_id="one")

SECOND_SCENE = scene([
    {"type": "random", "id": "r1", "texts": ["\"Alpha one\"", "\"Beta two\""]},
    {"type": "workout", "id": "r2"},
    line("r3", "\"Gamma three\""),
    {"type": "end", "id": "r4"},
], entry="r1", scene_id="two")


def check_with(main_scene, second_scene, script=SCRIPT):
    with tempfile.TemporaryDirectory() as folder:
        scenes = Path(folder)
        (scenes / "one.json").write_text(json.dumps(main_scene), encoding="utf-8")
        (scenes / "two.json").write_text(json.dumps(second_scene), encoding="utf-8")
        return cd.check(script, scenes, ["one", "two"])


def mutated(scene_dict, node_id, **changes):
    copy = json.loads(json.dumps(scene_dict))
    for node in copy["nodes"]:
        if node["id"] == node_id:
            node.update(changes)
    return copy


class ParseTests(unittest.TestCase):
    def test_strips_directions_conditions_labels_quotes_and_notes(self):
        sections = cd.parse_script(SCRIPT)
        self.assertEqual(len(sections), 2)
        self.assertEqual(sections[1]["complete"], ["Alpha", "one", "Beta", "two", "Gamma", "three"])

    def test_reaction_blocks_split_and_shared_lines_follow_both(self):
        first = cd.parse_script(SCRIPT)[0]
        self.assertIn("Rough", first["rough"])
        self.assertNotIn("Great", first["rough"])
        self.assertIn("Great", first["complete"])
        self.assertNotIn("Rough", first["complete"])
        self.assertEqual(first["rough"][-2:], ["{story_workouts}", "already."])
        self.assertEqual(first["complete"][-2:], ["{story_workouts}", "already."])

    def test_block_ends_at_the_first_blank_line(self):
        first = cd.parse_script(SCRIPT)[0]
        self.assertIn("purrs.", first["complete"])
        self.assertNotIn("purrs.", first["rough"])
        self.assertIn("sets.", first["rough"])
        self.assertIn("sets.", first["complete"])


class CheckTests(unittest.TestCase):
    def test_matching_scenes_pass(self):
        self.assertEqual(check_with(MAIN_SCENE, SECOND_SCENE), [])

    def test_a_changed_word_fails_with_a_diff(self):
        problems = check_with(mutated(MAIN_SCENE, "n1", text="The lamp is dark. Nobody is home."), SECOND_SCENE)
        self.assertTrue(problems)
        joined = "\n".join(problems)
        self.assertIn("CHANGED", joined)
        self.assertIn("dark.", joined)

    def test_an_added_word_fails(self):
        problems = check_with(mutated(MAIN_SCENE, "n11", text="The cat purrs loudly."), SECOND_SCENE)
        self.assertIn("complete workout", "\n".join(problems))

    def test_a_missing_line_fails(self):
        trimmed = json.loads(json.dumps(MAIN_SCENE))
        trimmed["nodes"] = [n for n in trimmed["nodes"] if n["id"] != "n3"]
        problems = check_with(trimmed, SECOND_SCENE)
        self.assertIn("MISSING", "\n".join(problems))

    def test_reordered_lines_fail(self):
        swapped = json.loads(json.dumps(MAIN_SCENE))
        by_id = {n["id"]: n for n in swapped["nodes"]}
        by_id["n2"]["text"], by_id["n3"]["text"] = by_id["n3"]["text"], by_id["n2"]["text"]
        self.assertTrue(check_with(swapped, SECOND_SCENE))

    def test_punctuation_inside_a_line_is_compared(self):
        problems = check_with(mutated(MAIN_SCENE, "n12", text="The sun sets"), SECOND_SCENE)
        self.assertTrue(problems)

    def test_each_result_is_checked_separately(self):
        problems = check_with(mutated(MAIN_SCENE, "n8", text="\"Rough day, then?\""), SECOND_SCENE)
        self.assertTrue(any("rough workout" in p for p in problems))
        self.assertFalse(any("complete workout" in p for p in problems))

    def test_a_random_text_is_compared(self):
        changed = mutated(SECOND_SCENE, "r1", texts=["\"Alpha one\"", "\"Beta too\""])
        self.assertTrue(check_with(MAIN_SCENE, changed))

    def test_the_count_placeholder_must_be_in_the_scene(self):
        problems = check_with(mutated(MAIN_SCENE, "n13", text="I've done this once already."), SECOND_SCENE)
        self.assertTrue(problems)

    def test_wrong_section_count_is_reported(self):
        with tempfile.TemporaryDirectory() as folder:
            problems = cd.check("Just one section.\n", Path(folder), ["one", "two"])
        self.assertIn("sections", problems[0])

    def test_quote_marks_and_labels_are_ignored(self):
        plain = mutated(MAIN_SCENE, "n2", text="Hello there")
        self.assertEqual(check_with(plain, SECOND_SCENE), [])


class MainTests(unittest.TestCase):
    def test_exit_codes(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            scenes = root / "scenes"
            scenes.mkdir()
            source = root / "script.txt"
            source.write_text("Only a line.\n", encoding="utf-8")
            # One section, five expected: the check fails (exit 1) rather than crashing.
            self.assertEqual(cd.main(["--source", str(source), "--scenes", str(scenes)]), 1)
            self.assertEqual(cd.main(["--source", str(root / "missing.txt"), "--scenes", str(scenes)]), 2)


if __name__ == "__main__":
    unittest.main()
