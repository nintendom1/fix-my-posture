#!/usr/bin/env python3
"""Chooses what a change needs tested. The quick tests always run; only the slow groups are chosen, by path.

    select_tests.py --base <ref>              prints what it chose and why
    select_tests.py --base <ref> --args       xcodebuild arguments, one a line (`none` when Xcode is not needed)
    select_tests.py --count <enum.json> ...   how many tests those arguments must run

A path no rule names selects everything, so a mistake here makes a run longer, never shorter.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BUNDLE = "PostureAnalysisAppTests"


def _audit(*methods: str) -> list[str]:
    return [f"DuoAuditTests/{method}" for method in methods]


# The slow groups. A test named in none of them is quick and always runs.
GROUPS: dict[str, list[str]] = {
    "audit-story": _audit("testStoryMatrix", "testStoryTurnsLikeAFreshWindow",
                          "testTheNextLineAfterATurnIsDrawnLikeAFreshWindow", "testHerCloseUpNeverPumps",
                          "testAQuickLookAtAPageDoesNotPumpHer",
                          "testAFoldDuringTheSheetsGrowthSettlesOnTheNewPosture"),
    "audit-workout": _audit("testWorkoutMatrix", "testWorkoutTurnsLikeAFreshWindow"),
    "audit-other": _audit("testOtherScreensMatrix", "testOtherScreensTurnLikeAFreshWindow"),
    "drawn-story": ["StoryPlayerViewTests", "StoryChooserBackTests", "StoryRatingViewTests"],
    "drawn-workout": ["WorkoutSkipCardTests"],
    "drawn-home": ["HomeLayoutTests", "DuoScreenRenderTests"],
    "movement": ["MovementLabPictureShapeTests", "MovementLabTests", "MovementScenarioTests",
                 "MovementLabRegressionTests"],
}

APP = "PostureAnalysisApp/"
# The first rule that matches a path wins. None selects everything, [] needs no Xcode at all.
RULES: list[tuple[str, list[str] | None]] = [
    # The selection itself, the validation and anything that drives it.
    (r"^(scripts/(orchestrate/|validate\.sh|pbxproj\.py|agent/)|\.github/)", None),
    (r"^tools/story-editor/test/fixtures/", ["audit-story", "drawn-story"]),
    (r"^(docs/|tools/|scripts/)|\.(md|txt)$", []),
    (APP + r"(Story/|Features/Story/)|^Packages/(Narrative|StoryProgress)/|\.scene$", ["audit-story", "drawn-story"]),
    (APP + r"(Workout/|Features/(WorkoutCamera|WorkoutRecordings)/)", ["audit-workout", "drawn-workout", "movement"]),
    (APP + r"Features/WorkoutComplete/", ["audit-other"]),
    (APP + r"Features/Train/", ["audit-other", "drawn-home"]),
    (APP + r"Features/(Assessment|ExerciseDetail|History|Library|PostureHome|Progress|RoutineEditor|Routines|Settings)/",
     ["audit-other"]),
]


def select(paths: list[str]) -> tuple[list[str] | None, list[str]]:
    """The chosen groups (None when Xcode is not needed) and one line for each reason."""
    chosen: set[str] = set()
    reasons: list[str] = []
    needs_xcode = False
    for path in paths:
        # A test class of its own brings only itself; the quick tests run with it either way.
        own = re.fullmatch(APP + r"Tests/(\w+Tests)\.swift", path)
        if own:
            needs_xcode = True
            groups = [name for name, tests in GROUPS.items() if any(t.split("/")[0] == own[1] for t in tests)]
            if set(groups) - chosen:
                reasons.append(f"{', '.join(sorted(set(groups) - chosen))}: {path}")
            chosen.update(groups)
            continue
        for pattern, groups in RULES:
            if re.search(pattern, path):
                break
        else:
            groups = None
        if groups is None:
            return sorted(GROUPS), [f"everything: {path} is shared or unmapped"]
        if groups:
            needs_xcode = True
            new = sorted(set(groups) - chosen)
            if new:
                reasons.append(f"{', '.join(new)}: {path}")
            chosen.update(groups)
    if not needs_xcode:
        return None, ["no Xcode: nothing the app or its tests compile changed"]
    return sorted(chosen), reasons


def arguments(chosen: list[str] | None) -> list[str]:
    if chosen is None:
        return ["none"]
    return [f"-skip-testing:{BUNDLE}/{test}" for name in sorted(GROUPS) if name not in chosen for test in GROUPS[name]]


def not_skipped(tests: list[str], args: list[str]) -> list[str]:
    """The tests those skip arguments leave. xcodebuild lists a test as `Bundle/Class/method()`; an argument has no `()`."""
    skipped = [arg.split(":", 1)[1] for arg in args if arg.startswith("-skip-testing:")]
    return [test for test in tests
            if not any(test.removesuffix("()") == skip or test.startswith(skip + "/") for skip in skipped)]


def expected_count(enumeration: dict, args: list[str]) -> int:
    """How many of the bundle's tests those skip arguments leave."""
    tests = [item["identifier"] for value in enumeration.get("values", []) for item in value.get("enabledTests", [])]
    return len(not_skipped(tests, args))


def changed_paths(base: str) -> list[str]:
    """Every path that differs from where this branch left `base`, committed or not."""
    def git(*command: str) -> str:
        return subprocess.check_output(["git", "-C", str(ROOT), *command], text=True)

    merge_base = git("merge-base", base, "HEAD").strip()
    # Both sides of a rename, so moving a file out of a folder still selects that folder's tests.
    changed = git("diff", "--name-only", "--no-renames", merge_base).splitlines()
    changed += git("ls-files", "--others", "--exclude-standard").splitlines()
    return sorted(set(changed))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base", help="the ref this change will merge into")
    parser.add_argument("--args", action="store_true")
    parser.add_argument("--count", metavar="ENUM_JSON")
    ns, rest = parser.parse_known_args(argv)
    if ns.count:
        print(expected_count(json.loads(Path(ns.count).read_text()), rest))
        return 0
    if not ns.base:
        parser.error("--base is required")
    try:
        chosen, reasons = select(changed_paths(ns.base))
    except subprocess.CalledProcessError:
        chosen, reasons = sorted(GROUPS), [f"everything: cannot compare with {ns.base}"]
    for reason in reasons:
        print(f"selected {reason}", file=sys.stderr if ns.args else sys.stdout)
    if ns.args:
        print("\n".join(arguments(chosen)))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
