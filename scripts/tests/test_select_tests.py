import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("select_tests", ROOT / "scripts" / "orchestrate" / "select_tests.py")
selection = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(selection)

EVERYTHING = sorted(selection.GROUPS)


class SelectTestsTests(unittest.TestCase):
    def test_every_slow_group_is_reachable(self):
        reachable = {name for _, groups in selection.RULES for name in groups or []}
        self.assertEqual(sorted(reachable), EVERYTHING)

    def test_a_new_or_shared_file_selects_everything(self):
        for path in ["PostureAnalysisApp/Brand/New.swift", "PostureAnalysisApp/DesignSystem/Tokens.swift",
                     "PostureAnalysisApp/App/AppRoute.swift", "PostureAnalysisApp/Tests/Support/SnapshotHost.swift",
                     "PostureAnalysisApp.xcodeproj/project.pbxproj", "scripts/orchestrate/select_tests.py",
                     ".github/workflows/ci.yml", "something.swift"]:
            chosen, _ = selection.select(["docs/a.md", path])
            self.assertEqual(chosen, EVERYTHING, path)
        self.assertEqual(selection.arguments(EVERYTHING), [])

    def test_a_screen_selects_its_own_groups_and_keeps_the_quick_tests(self):
        chosen, reasons = selection.select(["PostureAnalysisApp/Features/Story/StoryPlayerView.swift"])
        self.assertEqual(chosen, ["audit-story", "drawn-story"])
        self.assertTrue(reasons)
        args = selection.arguments(chosen)
        self.assertIn("-skip-testing:PostureAnalysisAppTests/WorkoutSkipCardTests", args)
        self.assertNotIn("-skip-testing:PostureAnalysisAppTests/StoryPlayerViewTests", args)

    def test_a_test_class_brings_its_own_group_and_a_quick_one_brings_none(self):
        self.assertEqual(selection.select(["PostureAnalysisApp/Tests/WorkoutSkipCardTests.swift"])[0], ["drawn-workout"])
        self.assertEqual(selection.select(["PostureAnalysisApp/Tests/BonusRepsTests.swift"])[0], [])

    def test_settings_brings_the_screens_audit_and_always_its_own_tests(self):
        chosen, _ = selection.select(["PostureAnalysisApp/Features/Settings/SettingsScreen.swift"])
        self.assertEqual(chosen, ["audit-other"])
        # The fifth tab: its place in the bar and its page through a fold are quick tests, so they never wait for a rule.
        self.assertFalse(any("SettingsTabTests" in test for tests in selection.GROUPS.values() for test in tests))
        # The shell and its tab bar are shared by every screen.
        for path in ["App/AppShellView.swift", "App/TabBarStyle.swift", "App/AppRouter.swift"]:
            self.assertEqual(selection.select(["PostureAnalysisApp/" + path])[0], EVERYTHING, path)

    def test_a_change_the_app_never_compiles_skips_xcode(self):
        chosen, _ = selection.select(["docs/baseline.md", "tools/session-replay/server.mjs", "README.md"])
        self.assertIsNone(chosen)
        self.assertEqual(selection.arguments(chosen), ["none"])

    def test_every_named_test_exists(self):
        sources = "".join(path.read_text() for path in (ROOT / "PostureAnalysisApp" / "Tests").rglob("*.swift"))
        for tests in selection.GROUPS.values():
            for test in tests:
                name, _, method = test.partition("/")
                self.assertIn(f"class {name}", sources)
                if method:
                    self.assertIn(f"func {method}(", sources)

    def test_the_expected_count_leaves_out_exactly_what_is_skipped(self):
        enumeration = {"values": [{"enabledTests": [{"identifier": f"PostureAnalysisAppTests/{name}()"} for name in
                                                    ["A/one", "A/two", "AB/one", "B/one"]]}]}
        self.assertEqual(selection.expected_count(enumeration, ["-skip-testing:PostureAnalysisAppTests/A"]), 2)
        self.assertEqual(selection.expected_count(enumeration, ["-skip-testing:PostureAnalysisAppTests/A/two"]), 3)


if __name__ == "__main__":
    unittest.main()
