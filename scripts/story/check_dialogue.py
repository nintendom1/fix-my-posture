#!/usr/bin/env python3
"""Fidelity check: do the shipped story scenes carry exactly the owner's words?

    python3 scripts/story/check_dialogue.py --source <path to the owner's script>

The script file is read from wherever the owner keeps it. It is never copied into the repository, and this tool
prints only word-level differences (never the whole script).

What it does
------------
* Splits the script into sections at `***` lines. Section N belongs to scene N of SECTION_SCENES.
* Strips what is not spoken or narrated: `[[...]]` conditions, `[...]` stage directions, code fences, the leading
  `Me:`, double quotation marks and the `(Placeholder text)` note.
* Maps `[[COUNT...]]` to `{story_workouts}`.
* A reaction block is the run of lines after a "poor form" or "complete sets" condition, up to the first blank
  line after its first spoken line. Lines after the block are shared by both results.
* Walks each scene from its entry node, once for a rough workout (`workout_rough` = 1) and once for a complete one,
  collecting the words of every line (a `random` node contributes all its texts in order).
* Nodes marked `"extra": true` are the app's own lines, not the script's. An extra line adds no words, an extra jump
  is followed, and an extra branch is walked both ways, so every combination of extra lines is checked: whichever of
  them play, the script's words must be left exactly.
* Compares the word lists. Any added, missing or changed word fails with a diff and exit code 1.

Words are compared exactly: same spelling, same punctuation inside lines, same order. Only double quotation marks
are ignored, because they separate speech from narration and the scenes decide where boxes (and labels) go.
"""

from __future__ import annotations

import argparse
import difflib
import json
import re
import sys
from pathlib import Path

# The script's sections, in order, and the scene each one is.
SECTION_SCENES = ["first-run", "wipe-first", "wipe-again", "daily", "day-7"]

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SCENES_DIR = REPO_ROOT / "PostureAnalysisApp" / "Resources" / "Story" / "scenes"

QUOTES = '"“”'
COUNT_RE = re.compile(r"\[\[\s*COUNT[^\]]*\]\]", re.IGNORECASE)
CONDITION_LINE_RE = re.compile(r"^\s*\[\[.*\]\]\s*$")
DIRECTION_RE = re.compile(r"\[[^\[\]]*\]")
CONDITION_RE = re.compile(r"\[\[[^\]]*\]\]")
PLACEHOLDER_NOTE_RE = re.compile(r"\(\s*placeholder text\s*\)", re.IGNORECASE)
SEPARATOR_RE = re.compile(r"^\s*\*\*\*\s*$")
FENCE_RE = re.compile(r"^\s*```")


class CheckError(Exception):
    pass


def tokens_of(text: str) -> list[str]:
    """Words of a piece of text: whitespace-separated, double quotation marks removed."""
    for quote in QUOTES:
        text = text.replace(quote, "")
    return text.split()


def clean_script_line(line: str) -> list[str]:
    line = COUNT_RE.sub("{story_workouts}", line)
    line = CONDITION_RE.sub("", line)
    line = DIRECTION_RE.sub("", line)
    line = PLACEHOLDER_NOTE_RE.sub("", line)
    line = re.sub(r"^\s*Me:\s*", "", line)
    return tokens_of(line)


def parse_section(lines: list[str]) -> dict[str, list[str]]:
    """The words of one script section, as {"rough": [...], "complete": [...]}."""
    items: list[tuple[str, list[str]]] = []  # kind is "c" common, "r" rough, "k" complete
    block: str | None = None
    block_has_content = False

    for raw in lines:
        if FENCE_RE.match(raw):
            continue
        stripped = COUNT_RE.sub("{story_workouts}", raw)
        if CONDITION_LINE_RE.match(stripped):
            lowered = stripped.lower()
            if "poor form" in lowered:
                block, block_has_content = "r", False
            elif "complete sets" in lowered:
                block, block_has_content = "k", False
            continue
        words = clean_script_line(raw)
        if not words:
            if block and block_has_content and not raw.strip():
                block = None
            continue
        if block:
            items.append((block, words))
            block_has_content = True
        else:
            items.append(("c", words))

    def variant(own: str) -> list[str]:
        result: list[str] = []
        for kind, words in items:
            if kind in ("c", own):
                result.extend(words)
        return result

    return {"rough": variant("r"), "complete": variant("k")}


def parse_script(text: str) -> list[dict[str, list[str]]]:
    sections: list[list[str]] = [[]]
    for line in text.splitlines():
        if SEPARATOR_RE.match(line):
            sections.append([])
        else:
            sections[-1].append(line)
    return [parse_section(section) for section in sections if any(s.strip() for s in section)]


def scene_word_variants(scene: dict, rough: bool) -> list[list[str]]:
    """Every different list of words a player could read in a scene for one workout result, in play order: one for
    each way through the extra branches, with the extra lines' own words left out."""
    nodes = scene["nodes"]
    index_of = {node["id"]: i for i, node in enumerate(nodes)}
    variants: set[tuple[str, ...]] = set()
    ordered: list[list[str]] = []
    start = index_of.get(scene["entry"])
    pending: list[tuple[int | None, tuple[str, ...], int]] = [(start, (), 0)]
    seen: set[tuple[int, tuple[str, ...]]] = set()

    while pending:
        position, words, steps = pending.pop()
        if position is not None and position < len(nodes):
            if (position, words) in seen:
                continue
            seen.add((position, words))
        while position is not None and position < len(nodes):
            steps += 1
            if steps > 10_000:
                raise CheckError(f"scene {scene['id']}: loop while walking the nodes")
            node = nodes[position]
            kind = node["type"]
            extra = node.get("extra", False)
            following = position + 1
            if kind == "line":
                if not extra:
                    words += tuple(tokens_of(node["text"]))
            elif kind == "random":
                if not extra:
                    for text in node.get("texts", []):
                        words += tuple(tokens_of(text))
            elif kind == "end":
                break
            elif kind == "branch":
                condition = node["condition"]
                if extra:
                    pending.append((index_of.get(node["elseTarget"]), words, steps))
                    position = index_of.get(node["thenTarget"])
                elif condition.get("type") == "fact" and condition.get("fact") == "workout_rough":
                    value = 1 if rough else 0
                    position = index_of.get(node["thenTarget"] if condition["value"] == value else node["elseTarget"])
                else:
                    raise CheckError(f"scene {scene['id']}: unsupported branch condition in node {node['id']}")
                continue
            elif kind == "jump":
                position = index_of.get(node["target"]["node"])
                continue
            if "next" in node and node["next"] is not None:
                position = index_of.get(node["next"])
            else:
                position = following if following < len(nodes) else None
        if words not in variants:
            variants.add(words)
            ordered.append(list(words))
    return ordered


def diff_words(expected: list[str], actual: list[str]) -> list[str]:
    """Readable lines describing every difference between the script's words and the scene's."""
    matcher = difflib.SequenceMatcher(a=expected, b=actual, autojunk=False)
    lines: list[str] = []
    for tag, a0, a1, b0, b1 in matcher.get_opcodes():
        if tag == "equal":
            continue
        before = " ".join(expected[max(0, a0 - 4):a0])
        if tag == "delete":
            lines.append(f"  MISSING from scene (after \"{before}\"): {' '.join(expected[a0:a1])}")
        elif tag == "insert":
            lines.append(f"  ADDED in scene (after \"{before}\"): {' '.join(actual[b0:b1])}")
        else:
            lines.append(f"  CHANGED (after \"{before}\"): script has \"{' '.join(expected[a0:a1])}\" but scene has \"{' '.join(actual[b0:b1])}\"")
    return lines


def check(source_text: str, scenes_dir: Path, section_scenes: list[str] = SECTION_SCENES) -> list[str]:
    """All problems found; empty when every scene carries the script's words exactly."""
    sections = parse_script(source_text)
    if len(sections) != len(section_scenes):
        return [f"The script has {len(sections)} sections but {len(section_scenes)} were expected ({', '.join(section_scenes)})."]
    problems: list[str] = []
    for scene_id, section in zip(section_scenes, sections):
        path = scenes_dir / f"{scene_id}.json"
        if not path.exists():
            problems.append(f"{scene_id}: scene file {path.name} not found")
            continue
        scene = json.loads(path.read_text(encoding="utf-8"))
        reported: set[tuple[str, ...]] = set()
        for name, rough in (("rough workout", True), ("complete workout", False)):
            expected = section["rough" if rough else "complete"]
            for actual in scene_word_variants(scene, rough):
                if expected == actual:
                    continue
                found = tuple(diff_words(expected, actual))
                if found in reported:
                    continue
                reported.add(found)
                problems.append(f"{scene_id} ({name}): the words differ")
                problems.extend(found)
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compare the story scenes with the owner's script word for word.")
    parser.add_argument("--source", required=True, type=Path, help="path to the owner's script (never copied into the repository)")
    parser.add_argument("--scenes", type=Path, default=DEFAULT_SCENES_DIR, help="folder holding the scene JSON files")
    args = parser.parse_args(argv)
    try:
        source = args.source.read_text(encoding="utf-8")
        problems = check(source, args.scenes)
    except (OSError, CheckError, json.JSONDecodeError) as error:
        print(f"check_dialogue: {error}", file=sys.stderr)
        return 2
    if problems:
        print("Fidelity check FAILED:")
        print("\n".join(problems))
        return 1
    print(f"Fidelity check passed: {len(SECTION_SCENES)} scenes match the script word for word.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
