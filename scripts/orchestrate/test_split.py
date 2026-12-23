#!/usr/bin/env python3
"""Test selection for the fast local run: the two halves, the UTC list, and the combined totals.

Half A names its classes (scripts/orchestrate/test-halves.txt). Half B skips exactly those, so it runs everything
else, and a class added later lands in B without anyone listing it. The UTC pass runs the classes in
scripts/orchestrate/utc-classes.txt, which `check-utc` keeps complete.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from select_tests import GROUPS, not_skipped  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
TESTS = ROOT / "PostureAnalysisApp" / "Tests"
SOURCES = ROOT / "PostureAnalysisApp"
HALF_A = Path(__file__).with_name("test-halves.txt")
UTC_LIST = Path(__file__).with_name("utc-classes.txt")
BUNDLE = "PostureAnalysisAppTests"

# A test file that uses one of these can behave differently in another time zone or at another moment.
TIME_NAMES = re.compile(r"\b(Date|Calendar|TimeZone|DateFormatter|DateComponents|ISO8601DateFormatter)\b")
# Code that reads the time zone or calendar (plain `Date` alone is the same everywhere); tests that touch a type
# declared in such a file are included in the UTC pass.
ZONE_NAMES = re.compile(r"\b(Calendar|TimeZone|DateFormatter|DateComponents|ISO8601DateFormatter)\b")
CLASS = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase\b", re.M)
TYPE_DECL = re.compile(r"^\s*(?:@\w+\s+)*(?:public\s+|private\s+|fileprivate\s+|internal\s+)?(?:final\s+)?"
                       r"(?:struct|class|enum|actor|protocol)\s+(\w+)", re.M)
SKIP = re.compile(r"^(?:\s*//.*)?$")


def read_list(path: Path) -> list[str]:
    names = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.split("#", 1)[0].strip()
        if line:
            names.append(line)
    return names


def test_classes(tests: Path = TESTS) -> dict[str, Path]:
    """Every XCTestCase subclass under the tests folder, with the file declaring it."""
    found: dict[str, Path] = {}
    for path in sorted(tests.rglob("*.swift")):
        for name in CLASS.findall(path.read_text(encoding="utf-8")):
            found[name] = path
    return found


def time_dependent_files(tests: Path = TESTS) -> list[Path]:
    return [path for path in sorted(tests.rglob("*.swift")) if TIME_NAMES.search(path.read_text(encoding="utf-8"))]


def missing_from_utc(listed: list[str], tests: Path = TESTS) -> list[tuple[str, Path]]:
    """Classes in files that use the time names but are not in the UTC list."""
    classes = test_classes(tests)
    listed_set = set(listed)
    out = []
    for path in time_dependent_files(tests):
        for name in CLASS.findall(path.read_text(encoding="utf-8")):
            if name not in listed_set:
                out.append((name, path))
    return out


def unknown_classes(listed: list[str], tests: Path = TESTS) -> list[str]:
    classes = test_classes(tests)
    return [name for name in listed if name not in classes]


def suggest_utc(tests: Path = TESTS, sources: Path = SOURCES) -> list[str]:
    """The classes to put in the UTC list: the direct users, plus tests of types declared in zone-dependent files."""
    classes = test_classes(tests)
    chosen = {name for path in time_dependent_files(tests) for name in CLASS.findall(path.read_text(encoding="utf-8"))}
    declared: set[str] = set()
    for path in sources.rglob("*.swift"):
        if "Support/MovementLab" in path.as_posix():
            continue  # the Movement Lab pins UTC itself (TimeZone(secondsFromGMT: 0)), so it cannot vary with the zone
        text = path.read_text(encoding="utf-8")
        if ZONE_NAMES.search(text) and not path.is_relative_to(tests):
            declared.update(TYPE_DECL.findall(text))
        elif path.is_relative_to(tests) and ZONE_NAMES.search(text) and not CLASS.search(text):
            declared.update(TYPE_DECL.findall(text))  # fixtures and fakes under Tests/Support
    declared = {name for name in declared if len(name) > 3}
    if declared:
        pattern = re.compile(r"\b(" + "|".join(sorted(map(re.escape, declared))) + r")\b")
        for name, path in classes.items():
            if name not in chosen and pattern.search(path.read_text(encoding="utf-8")):
                chosen.add(name)
    return sorted(chosen)


def utc_skips() -> list[str]:
    """The slow drawn and Movement Lab tests show the same in any time zone, so the UTC pass leaves them out."""
    return [f"-skip-testing:{BUNDLE}/{test}" for tests in GROUPS.values() for test in tests]


def selection_args(kind: str) -> list[str]:
    classes = test_classes()
    half = read_list(HALF_A)
    if kind in ("utc-a", "utc-b"):
        # The UTC list, cut along the same line as the two halves, so both simulators share the UTC pass too.
        names = [name for name in read_list(UTC_LIST) if (name in half) == (kind == "utc-a")]
        return [f"-only-testing:{BUNDLE}/{name}" for name in names] + utc_skips()
    if kind == "a":
        return [f"-only-testing:{BUNDLE}/{name}" for name in half]
    return [f"-skip-testing:{BUNDLE}/{name}" for name in half]


class NotComparable(Exception):
    """The lists that show whether every selected test ran cannot be read, so the run proves nothing."""


def enumerated_tests(enumeration: object, classes: set[str]) -> list[str]:
    """Test identifiers (Bundle/Class/method()) from `xcodebuild -enumerate-tests -test-enumeration-format json`.
    Raises unless the list has the known form and names a test of every one of `classes`."""
    try:
        errors = enumeration["errors"]  # type: ignore[index]
        found = [item["identifier"] for value in enumeration["values"] for item in value["enabledTests"]]  # type: ignore[index]
    except (KeyError, TypeError) as error:
        raise NotComparable(f"Xcode's list of tests has an unknown form ({type(error).__name__}: {error})") from error
    if errors:
        raise NotComparable(f"Xcode could not list the tests: {errors}")
    if not found:
        raise NotComparable("Xcode listed no tests")
    for identifier in found:
        if not re.fullmatch(rf"{BUNDLE}/\w+/\w+\(\)", str(identifier)):
            raise NotComparable(f"Xcode listed a test in an unknown form: {identifier!r}")
    unlisted = sorted(classes - {identifier.split("/")[1] for identifier in found})
    if unlisted:
        raise NotComparable(f"Xcode listed no test of {', '.join(unlisted[:5])}")
    return found


def selected_tests(identifiers: list[str], mode: str, skips: list[str]) -> set[str]:
    """What a pass must run, as Class/method(): the bundle for `local`, the UTC list's quick tests for `utc`, both
    without what the skip arguments name."""
    if mode == "utc":
        listed = set(read_list(UTC_LIST))
        identifiers = [item for item in identifiers if item.split("/")[1] in listed]
        skips = skips + utc_skips()
    selected = {item.split("/", 1)[1] for item in not_skipped(identifiers, skips)}
    if not selected:
        raise NotComparable("nothing was selected")
    return selected


def bundle_tests(bundle: str) -> list[str]:
    """Every test a result bundle holds an outcome for, as Class/method()."""
    process = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", bundle],
                             capture_output=True, text=True, check=False, timeout=300)
    try:
        tests = json.loads(process.stdout)
    except json.JSONDecodeError as error:
        raise NotComparable(f"cannot read the tests in {bundle}: {process.stderr.strip() or error}") from error
    found: list[str] = []

    def walk(node: dict) -> None:
        if node.get("nodeType") == "Test Case":
            found.append(str(node.get("nodeIdentifier")))
        else:
            for child in node.get("children", []):
                walk(child)

    for node in tests.get("testNodes", []):
        walk(node)
    return found


def differences(selected: set[str], ran: list[str]) -> list[str]:
    """What keeps the tests that ran from being exactly the selected ones, once each."""
    def some(names: list[str]) -> str:
        return ", ".join(names[:5]) + (f" and {len(names) - 5} more" if len(names) > 5 else "")

    seen: set[str] = set()
    twice = sorted({name for name in ran if name in seen or seen.add(name)})  # type: ignore[func-returns-value]
    return [f"{text}: {some(names)}" for text, names in (
        ("selected but never ran", sorted(selected - seen)),
        ("ran without being selected", sorted(seen - selected)),
        ("ran twice", twice),
    ) if names]


def parse_header(line: str) -> tuple[str, int, int, int]:
    match = re.match(r"^(PASS|FAIL) (\d+) tests, (\d+) skipped, (\d+) failed", line)
    if not match:
        raise ValueError(f"not a test summary line: {line!r}")
    return match.group(1), int(match.group(2)), int(match.group(3)), int(match.group(4))


def combine(headers: list[str], problems: list[str]) -> tuple[str, bool]:
    """One honest line for several halves: totals add up, and any failed half or problem fails the whole run."""
    total = skipped = failed = 0
    ok = not problems
    notes = list(problems)
    for index, header in enumerate(headers):
        try:
            status, count, skip, fail = parse_header(header.strip())
        except ValueError:
            ok = False
            notes.append(f"half {index + 1} produced no summary")
            continue
        total += count
        skipped += skip
        failed += fail
        if status != "PASS" or fail:
            ok = False
    status = "PASS" if ok else "FAIL"
    line = f"{status} {total} tests, {skipped} skipped, {failed} failed"
    if notes:
        line += " (" + "; ".join(notes) + ")"
    return line, ok


def class_durations(result_json: dict) -> dict[str, float]:
    """Seconds per XCTestCase class from `xcresulttool get test-results tests` JSON (a suite under the bundle)."""
    durations: dict[str, float] = {}

    def cases(node: dict):
        if node.get("nodeType") == "Test Case":
            yield node
        for child in node.get("children", []):
            yield from cases(child)

    def walk(node: dict) -> None:
        if node.get("nodeType") == "Unit test bundle":
            for suite in node.get("children", []):
                durations[suite["name"]] = sum(float(case.get("durationInSeconds") or 0) for case in cases(suite))
            return
        for child in node.get("children", []):
            walk(child)

    for node in result_json.get("testNodes", []):
        walk(node)
    return durations


def balance(durations: dict[str, float]) -> list[str]:
    """Greedy: the classes for half A so that A and B take about the same time."""
    ordered = sorted(durations.items(), key=lambda item: -item[1])
    a, b = 0.0, 0.0
    names = []
    for name, seconds in ordered:
        if a <= b:
            a += seconds
            names.append(name)
        else:
            b += seconds
    return sorted(names)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    args_cmd = sub.add_parser("args", help="print xcodebuild selection arguments")
    args_cmd.add_argument("kind", choices=["a", "b", "utc-a", "utc-b"])
    sub.add_parser("check", help="fail if the lists are out of date")
    sub.add_parser("suggest-utc", help="print the classes the UTC list should hold")
    combine_cmd = sub.add_parser("combine", help="add up the halves' summaries and check that every selected test ran")
    combine_cmd.add_argument("--tests", required=True, metavar="ENUM_JSON", help="what the bundle holds")
    combine_cmd.add_argument("--mode", choices=["local", "utc"], default="local")
    combine_cmd.add_argument("--skip", action="append", default=[], metavar="ARG", help="a -skip-testing: argument of the run")
    combine_cmd.add_argument("--half", action="append", required=True, nargs=2, metavar=("SUMMARY", "BUNDLE"))
    timing_cmd = sub.add_parser("balance", help="suggest half A from a `tests` JSON file of a full run")
    timing_cmd.add_argument("json_file")
    ns = parser.parse_args(argv)

    if ns.command == "args":
        print("\n".join(selection_args(ns.kind)))
        return 0
    if ns.command == "suggest-utc":
        print("\n".join(suggest_utc()))
        return 0
    if ns.command == "combine":
        try:
            listed = enumerated_tests(json.loads(Path(ns.tests).read_text(encoding="utf-8")), set(test_classes()))
            ran = [test for _, bundle in ns.half for test in bundle_tests(bundle)]
            problems = differences(selected_tests(listed, ns.mode, ns.skip), ran)
        except (NotComparable, OSError, json.JSONDecodeError, subprocess.TimeoutExpired) as error:
            problems = [str(error)]
        line, ok = combine([summary for summary, _ in ns.half], problems)
        print(line)
        return 0 if ok else 1
    if ns.command == "balance":
        durations = class_durations(json.loads(Path(ns.json_file).read_text()))
        print("\n".join(balance(durations)))
        return 0
    problems = []
    classes = test_classes()
    for name in unknown_classes(read_list(HALF_A)):
        problems.append(f"test-halves.txt names {name}, which is not a test class")
    for name in unknown_classes(read_list(UTC_LIST)):
        problems.append(f"utc-classes.txt names {name}, which is not a test class")
    for name, path in missing_from_utc(read_list(UTC_LIST)):
        problems.append(f"{path.relative_to(ROOT)} uses dates or time zones but {name} is not in utc-classes.txt")
    for problem in problems:
        print(f"Error: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
