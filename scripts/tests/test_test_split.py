"""Tests for the two-halves split, the UTC list and the combined totals (scripts/orchestrate/test_split.py)."""

from __future__ import annotations

import importlib.util
import re
import tempfile
import unittest
from pathlib import Path
from unittest import mock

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
        line, ok = split.combine(["PASS 10 tests, 1 skipped, 0 failed (5s)", "PASS 5 tests, 0 skipped, 0 failed (1s)"], [])
        self.assertTrue(ok)
        self.assertEqual(line, "PASS 15 tests, 1 skipped, 0 failed")

    def test_one_failed_half_fails_the_run(self) -> None:
        line, ok = split.combine(["PASS 10 tests, 0 skipped, 0 failed (5s)", "FAIL 5 tests, 0 skipped, 2 failed (1s)"], [])
        self.assertFalse(ok)
        self.assertTrue(line.startswith("FAIL 15 tests, 0 skipped, 2 failed"))

    def test_a_half_without_a_summary_fails_the_run(self) -> None:
        line, ok = split.combine(["PASS 15 tests, 0 skipped, 0 failed (5s)", "Error: no bundle"], [])
        self.assertFalse(ok)
        self.assertIn("half 2 produced no summary", line)

    def test_a_problem_fails_a_run_whose_halves_passed(self) -> None:
        line, ok = split.combine(["PASS 15 tests, 0 skipped, 0 failed (5s)"], ["selected but never ran: ATests/testA()"])
        self.assertFalse(ok)
        self.assertEqual(line, "FAIL 15 tests, 0 skipped, 0 failed (selected but never ran: ATests/testA())")


def listing(*names: str) -> dict:
    """What `xcodebuild -enumerate-tests` writes for these Class/method names."""
    return {"errors": [], "values": [{"testPlan": "App", "disabledTests": [], "enabledTests": [
        {"identifier": f"PostureAnalysisAppTests/{name}()"} for name in names]}]}


class RanWhatWasSelectedTests(unittest.TestCase):
    def test_the_selection_filters_the_utc_classes_and_the_skipped_tests(self) -> None:
        # testStoryMatrix is a slow test, which the UTC pass skips by its method, in a class it lists.
        listed = split.enumerated_tests(listing("ClockTests/testA", "ClockTests/testB", "PlainTests/testC",
                                                "DuoAuditTests/testStoryMatrix"), set())
        self.assertEqual(len(split.selected_tests(listed, "local", [])), 4)
        self.assertEqual(split.selected_tests(listed, "local", ["-skip-testing:PostureAnalysisAppTests/ClockTests"]),
                         {"PlainTests/testC()", "DuoAuditTests/testStoryMatrix()"})
        with mock.patch.object(split, "read_list", lambda path: ["ClockTests", "DuoAuditTests"]):
            self.assertEqual(split.selected_tests(listed, "utc", []), {"ClockTests/testA()", "ClockTests/testB()"})

    def test_a_list_of_tests_that_says_nothing_fails(self) -> None:
        for listed in ({}, [], None, {"errors": [], "values": []}, {"errors": [], "values": [{}]}, {"values": []},
                       {"errors": [], "values": [{"enabledTests": []}]}, {"errors": [], "values": [{"enabledTests": [{}]}]},
                       {"errors": ["no such scheme"], "values": listing("ATests/testA")["values"]},
                       {"errors": [], "values": [{"enabledTests": [{"identifier": "ATests"}]}]}):
            with self.assertRaises(split.NotComparable, msg=str(listed)):
                split.enumerated_tests(listed, set())
        self.assertEqual(split.enumerated_tests(listing("ATests/testA"), {"ATests"}), ["PostureAnalysisAppTests/ATests/testA()"])
        with self.assertRaisesRegex(split.NotComparable, "no test of BTests"):
            split.enumerated_tests(listing("ATests/testA"), {"ATests", "BTests"})
        with self.assertRaises(split.NotComparable):
            split.selected_tests(["PostureAnalysisAppTests/ATests/testA()"], "local", ["-skip-testing:PostureAnalysisAppTests/ATests"])

    def test_tests_are_compared_by_name(self) -> None:
        selected = {"ATests/one()", "ATests/two()", "BTests/one()"}
        self.assertEqual(split.differences(selected, sorted(selected)), [])
        # As many as were selected, but one half ran a test of the other's: the numbers alone would pass.
        self.assertEqual(split.differences(selected, ["ATests/one()", "ATests/one()", "BTests/one()"]),
                         ["selected but never ran: ATests/two()", "ran twice: ATests/one()"])
        self.assertEqual(split.differences(selected, [*selected, "CTests/one()"]), ["ran without being selected: CTests/one()"])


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
