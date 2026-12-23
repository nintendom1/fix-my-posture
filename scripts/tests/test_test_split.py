"""Tests for the two-halves split, the UTC list and the combined totals (scripts/orchestrate/test_split.py)."""

from __future__ import annotations

import importlib.util
import re
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("test_split", REPO_ROOT / "scripts/orchestrate/test_split.py")
split = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(split)


class RealListsTests(unittest.TestCase):
    def test_lists_are_current(self) -> None:
        """The UTC list holds every class of a time-using test file, and both lists name real classes."""
        self.assertEqual(split.main(["check"]), 0)

    def test_half_a_and_b_cover_every_class_exactly_once(self) -> None:
        classes = set(split.test_classes())
        half_a = set(split.read_list(split.HALF_A))
        self.assertTrue(half_a <= classes)
        only = {arg.split("/", 1)[1] for arg in split.selection_args("a")}
        skipped = {arg.split("/", 1)[1] for arg in split.selection_args("b")}
        self.assertEqual(only, skipped)
        self.assertTrue(all(arg.startswith("-skip-testing:") for arg in split.selection_args("b")))
        self.assertTrue(0 < len(half_a) < len(classes))

    def test_utc_halves_partition_the_utc_list(self) -> None:
        utc = set(split.read_list(split.UTC_LIST))
        a = {arg.split("/", 1)[1] for arg in split.selection_args("utc-a") if arg.startswith("-only")}
        b = {arg.split("/", 1)[1] for arg in split.selection_args("utc-b") if arg.startswith("-only")}
        self.assertEqual(a | b, utc)
        self.assertEqual(a & b, set())

    def test_picture_script_names_exactly_the_skipping_classes(self) -> None:
        skipping = {
            name for path in split.TESTS.rglob("*.swift")
            for name in split.CLASS.findall(path.read_text(encoding="utf-8"))
            if "try skipUnlessPicturesRequested()" in path.read_text(encoding="utf-8")
        }
        script = (REPO_ROOT / "scripts/orchestrate/pictures.sh").read_text(encoding="utf-8")
        named = set(re.findall(r"\b(\w+SnapshotTests)\b", script))
        self.assertEqual(named, skipping)
        self.assertEqual(len(skipping), 4)


class UtcListTests(unittest.TestCase):
    def make_tests(self, files: dict[str, str]) -> Path:
        directory = Path(tempfile.mkdtemp())
        self.addCleanup(lambda: __import__("shutil").rmtree(directory, ignore_errors=True))
        for name, body in files.items():
            (directory / name).write_text(body, encoding="utf-8")
        return directory

    def test_time_using_class_missing_from_the_list_is_reported(self) -> None:
        tests = self.make_tests({
            "ClockTests.swift": "final class ClockTests: XCTestCase { func t() { _ = Calendar.current } }",
            "PlainTests.swift": "final class PlainTests: XCTestCase { func t() {} }",
        })
        self.assertEqual([name for name, _ in split.missing_from_utc([], tests)], ["ClockTests"])
        self.assertEqual(split.missing_from_utc(["ClockTests"], tests), [])

    def test_every_time_name_counts(self) -> None:
        for word in ("Date", "Calendar", "TimeZone", "DateFormatter", "DateComponents", "ISO8601DateFormatter"):
            tests = self.make_tests({"XTests.swift": f"final class XTests: XCTestCase {{ let a = {word}() }}"})
            self.assertEqual([name for name, _ in split.missing_from_utc([], tests)], ["XTests"], word)

    def test_stale_list_entry_is_reported(self) -> None:
        tests = self.make_tests({"ATests.swift": "final class ATests: XCTestCase {}"})
        self.assertEqual(split.unknown_classes(["ATests", "GoneTests"], tests), ["GoneTests"])


class TotalsTests(unittest.TestCase):
    def test_totals_add_up(self) -> None:
        line, ok = split.combine(["PASS 10 tests, 1 skipped, 0 failed (5s)", "PASS 5 tests, 0 skipped, 0 failed (1s)"], 15)
        self.assertTrue(ok)
        self.assertEqual(line, "PASS 15 tests, 1 skipped, 0 failed")

    def test_one_failed_half_fails_the_run(self) -> None:
        line, ok = split.combine(["PASS 10 tests, 0 skipped, 0 failed (5s)", "FAIL 5 tests, 0 skipped, 2 failed (1s)"], 15)
        self.assertFalse(ok)
        self.assertTrue(line.startswith("FAIL 15 tests, 0 skipped, 2 failed"))

    def test_a_half_without_a_summary_fails_the_run(self) -> None:
        line, ok = split.combine(["PASS 15 tests, 0 skipped, 0 failed (5s)", "Error: no bundle"], 15)
        self.assertFalse(ok)
        self.assertIn("half 2 produced no summary", line)

    def test_fewer_tests_than_the_bundle_holds_fails(self) -> None:
        line, ok = split.combine(["PASS 10 tests, 0 skipped, 0 failed (5s)", "PASS 4 tests, 0 skipped, 0 failed (1s)"], 15)
        self.assertFalse(ok)
        self.assertIn("ran 14 tests but the bundle holds 15", line)

    def test_expected_count_filters_the_utc_classes(self) -> None:
        enumeration = {"values": [{"enabledTests": [
            {"identifier": "PostureAnalysisAppTests/ClockTests/testA()"},
            {"identifier": "PostureAnalysisAppTests/ClockTests/testB()"},
            {"identifier": "PostureAnalysisAppTests/PlainTests/testC()"},
            # A slow test, which the UTC pass skips by its method, in a class it lists.
            {"identifier": "PostureAnalysisAppTests/DuoAuditTests/testStoryMatrix()"},
        ]}]}
        self.assertEqual(split.expected_count(enumeration, "local"), 4)
        original = split.read_list
        split.read_list = lambda path: ["ClockTests", "DuoAuditTests"]
        try:
            self.assertEqual(split.expected_count(enumeration, "utc"), 2)
        finally:
            split.read_list = original


class BalanceTests(unittest.TestCase):
    def test_balance_splits_measured_time_evenly(self) -> None:
        result = {"testNodes": [{"nodeType": "Unit test bundle", "children": [
            {"nodeType": "Test Suite", "name": name, "children": [
                {"nodeType": "Test Case", "name": "t()", "durationInSeconds": seconds}]}
            for name, seconds in (("Big", 10.0), ("MidA", 6.0), ("MidB", 4.0), ("Tiny", 0.0))]}]}
        durations = split.class_durations(result)
        self.assertEqual(durations["Big"], 10.0)
        half = split.balance(durations)
        a = sum(durations[name] for name in half)
        self.assertAlmostEqual(a, 10.0, delta=1.0)


if __name__ == "__main__":
    unittest.main()
