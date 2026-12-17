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


def extra_branch(node_id, fact, then_target, else_target):
    return {"type": "branch", "id": node_id, "extra": True, "thenTarget": then_target, "elseTarget": else_target,
            "condition": {"type": "fact", "fact": fact, "comparison": "equal", "value": 1}}


def extra_line(node_id, text="Something the app adds."):
    return {"type": "line", "id": node_id, "text": text, "extra": True}


def extra_jump(node_id, target):
    return {"type": "jump", "id": node_id, "extra": True, "target": {"scene": "s", "node": target}}


def with_extras(scene_dict, before, extras):
    """A copy of the scene with `extras` inserted before the node `before`."""
    copy = json.loads(json.dumps(scene_dict))
    at = next(i for i, node in enumerate(copy["nodes"]) if node["id"] == before)
    copy["nodes"][at:at] = json.loads(json.dumps(extras))
    return copy


def extra_chain(end, mid="x-b"):
    """Two made-up extra lines, at most one of which plays, then on to `end`."""
    return [
        extra_branch("x-a", "one", "x-a-line", mid),
        extra_line("x-a-line"),
        extra_jump("x-a-done", end),
        extra_branch("x-b", "two", "x-b-line", end),
        {"type": "random", "id": "x-b-line", "texts": ["Added one.", "Added two."], "extra": True},
    ]


class ExtraLineTests(unittest.TestCase):
    def test_extra_words_are_not_compared_and_branches_over_any_fact_are_followed(self):
        extended = with_extras(MAIN_SCENE, "n12", extra_chain("n12"))
        self.assertEqual(check_with(extended, SECOND_SCENE), [])
        self.assertEqual(len(cd.scene_word_variants(extended, False)), 1)

    def test_a_scripted_line_only_one_extra_path_skips_is_caught(self):
        # The second extra branch's "false" side jumps past the scripted line n12: only that way through drops words.
        extras = extra_chain("n12")
        extras[3]["elseTarget"] = "n13"
        problems = check_with(with_extras(MAIN_SCENE, "n12", extras), SECOND_SCENE)
        self.assertIn("MISSING", "\n".join(problems))
        self.assertIn("sun", "\n".join(problems))

    def test_a_scripted_line_one_extra_line_skips_is_caught(self):
        extras = extra_chain("n12")
        extras[2]["target"]["node"] = "n13"
        self.assertIn("MISSING", "\n".join(check_with(with_extras(MAIN_SCENE, "n12", extras), SECOND_SCENE)))

    def test_an_unmarked_line_among_the_extras_is_an_added_word(self):
        extras = extra_chain("n12")
        del extras[1]["extra"]
        problems = check_with(with_extras(MAIN_SCENE, "n12", extras), SECOND_SCENE)
        self.assertIn("ADDED", "\n".join(problems))

    def test_extras_before_a_random_closing_keep_it(self):
        extras = extra_chain("r3")
        self.assertEqual(check_with(MAIN_SCENE, with_extras(SECOND_SCENE, "r3", extras)), [])

    def test_an_unmarked_branch_over_another_fact_is_still_refused(self):
        extras = extra_chain("n12")
        del extras[0]["extra"]
        with self.assertRaises(cd.CheckError):
            check_with(with_extras(MAIN_SCENE, "n12", extras), SECOND_SCENE)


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
