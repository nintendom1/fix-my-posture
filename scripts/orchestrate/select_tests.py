#!/usr/bin/env python3
"""Chooses what a change needs tested. The quick tests always run; only the slow groups are chosen, by path.

    select_tests.py --base <ref>              prints what it chose and why
    select_tests.py --base <ref> --args       xcodebuild arguments, one a line (`none` when Xcode is not needed)

A path no rule names selects everything. A file in a feature's folder also brings the slow groups of every other
feature that uses a type it declares, also through other files, read from the source each time: no list of shared files
to keep up to date.
"""

from __future__ import annotations

import argparse
import functools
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

# Files that only put every screen together: the app's shell, and the Duo audit with its fixtures. They use all features,
# so following them would bring unrelated ones. Each screen's part of the audit comes by its own feature's rule.
COMPOSITION = re.compile(APP + r"(App/App\w+\.swift|AgentBridge/|PostureAnalysisApp\.swift"
                               r"|Tests/(DuoAuditTests|Support/DuoAuditManifest)\.swift)")

_MODIFIERS = (r"(?:@\w+(?:\([^)\n]*\))?\s+)*"
              r"(?:(?:public|package|internal|final|nonisolated|indirect|static|mutating|override)\s+)*")
_KINDS = r"(?:struct|class|enum|actor|protocol|typealias|func|let|var)"
_DECLARED = re.compile(rf"^{_MODIFIERS}{_KINDS}\s+(\w+)", re.M)
_EXTENSION = re.compile(r"^(?:@\w+\s+)*extension\s+(\w+)[^{\n]*\{(.*?)^\}", re.M | re.S)
_MEMBER = re.compile(rf"^    {_MODIFIERS}{_KINDS}\s+(\w+)", re.M)
_COMMENT = re.compile(r'"(?:\\.|[^"\\\n])*"|/\*.*?\*/|//[^\n]*', re.S)


def rule_groups(path: str) -> list[str] | None:
    """The groups of the first rule that names the path, or of the test class it is; None when nothing names it."""
    own = re.fullmatch(APP + r"Tests/(\w+Tests)\.swift", path)
    if own:
        return [name for name, tests in GROUPS.items() if any(test.split("/")[0] == own[1] for test in tests)]
    return next((groups for pattern, groups in RULES if re.search(pattern, path)), None)


def users(sources: dict[str, str]) -> dict[str, set[str]]:
    """For each Swift file, the files that name something it declares: a type, a global, or what it adds to a system type.
    A file that only reaches a type through an inferred value (`model.host.rating`) does not name it and is not found."""
    # Texts stay in: one can hold code, and a chance match only makes a run longer.
    code = {path: _COMMENT.sub(lambda match: match[0] if match[0][0] == '"' else " ", text)
            for path, text in sources.items()}
    declared = {path: set(_DECLARED.findall(text)) for path, text in code.items()}
    ours = set().union(*declared.values())
    for path, text in code.items():
        for name, body in _EXTENSION.findall(text):
            # A short member name (`body`, `title`) is on many types and says nothing.
            if name not in ours:
                declared[path].update(member for member in _MEMBER.findall(body) if len(member) > 5)
    named_in: dict[str, set[str]] = {}
    for path, text in code.items():
        for word in set(re.findall(r"\w+", text)):
            named_in.setdefault(word, set()).add(path)
    # A package cannot use the app, nor the app its tests: there the same name is another thing.
    return {path: {user for user in set().union(*(named_in[name] for name in names)) - {path}
                   if _layer(user) >= _layer(path)} for path, names in declared.items()}


def _layer(path: str) -> int:
    return 0 if path.startswith("Packages/") else 2 if path.startswith(APP + "Tests/") else 1


def groups_of_users(path: str, using: dict[str, set[str]]) -> dict[str, str]:
    """The slow groups of the features and test classes that use this file, each with the file that brings it. Followed
    on through every user, since a view's change shows wherever the view around it is drawn."""
    found: dict[str, str] = {}
    seen, waiting = {path}, [path]
    while waiting:
        for user in sorted(using.get(waiting.pop(), set()) - seen):
            seen.add(user)
            if COMPOSITION.match(user):
                continue
            waiting.append(user)
            for group in rule_groups(user) or []:
                found.setdefault(group, user)
    return found


@functools.lru_cache(maxsize=1)
def app_users() -> dict[str, set[str]]:
    return users({path.relative_to(ROOT).as_posix(): path.read_text(encoding="utf-8")
                  for folder in (ROOT / APP, *ROOT.glob("Packages/*/Sources")) for path in folder.rglob("*.swift")})


def select(paths: list[str]) -> tuple[list[str] | None, list[str]]:
    """The chosen groups (None when Xcode is not needed) and one line for each reason."""
    chosen: set[str] = set()
    reasons: list[str] = []
    needs_xcode = False
    for path in paths:
        groups = rule_groups(path)
        if groups is None:
            return sorted(GROUPS), [f"everything: {path} is shared or unmapped"]
        # A test class of its own brings only itself; the quick tests run with it either way.
        is_test = path.startswith(APP + "Tests/")
        if not groups and not is_test:
            continue
        needs_xcode = True
        new = sorted(set(groups) - chosen)
        if new:
            reasons.append(f"{', '.join(new)}: {path}")
        chosen.update(groups)
        if path.endswith(".swift") and not is_test:
            for group, user in sorted(groups_of_users(path, app_users()).items()):
                if group not in chosen:
                    chosen.add(group)
                    reasons.append(f"{group}: {user} uses {path}")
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
    parser.add_argument("--base", required=True, help="the ref this change will merge into")
    parser.add_argument("--args", action="store_true")
    ns = parser.parse_args(argv)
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
