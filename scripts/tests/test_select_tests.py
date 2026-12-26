import fnmatch
import importlib.util
import re
import subprocess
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
        chosen, reasons = selection.select(["PostureAnalysisApp/Features/WorkoutCamera/WorkoutCameraSkipCardLayer.swift"])
        self.assertEqual(chosen, ["audit-workout", "drawn-workout", "movement"])
        self.assertTrue(reasons)
        args = selection.arguments(chosen)
        self.assertIn("-skip-testing:PostureAnalysisAppTests/StoryPlayerViewTests", args)
        self.assertNotIn("-skip-testing:PostureAnalysisAppTests/WorkoutSkipCardTests", args)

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

    def test_a_file_another_feature_uses_brings_that_features_groups(self):
        """The real files: Home's style draws Story, and Story's rating is drawn by the audit of the other screens."""
        for path, needed in [("Features/Train/HomeStyle.swift", {"audit-story", "drawn-story", "drawn-home", "audit-other"}),
                             ("Features/Train/HomeAccessibility.swift", {"audit-story", "drawn-story"}),
                             ("Features/Story/StoryRatingView.swift", {"audit-other"}),
                             ("Features/Story/StoryPlayerView.swift", {"drawn-home"}),
                             # Only through the player, which DuoScreenRenderTests draws.
                             ("Features/Story/StoryPane.swift", {"drawn-home"}),
                             ("Features/Story/StoryWorkoutSeams.swift", {"audit-workout", "drawn-workout"}),
                             ("Features/WorkoutComplete/WorkoutCompleteScreen.swift", {"audit-workout"}),
                             ("Workout/Exercises/ExerciseDefinition.swift", set(EVERYTHING))]:
            chosen, reasons = selection.select(["PostureAnalysisApp/" + path])
            self.assertLessEqual(needed, set(chosen), path)
            self.assertTrue(any(f"uses PostureAnalysisApp/{path}" in reason for reason in reasons), path)

    def test_a_file_that_is_gone_brings_its_own_groups(self):
        self.assertEqual(selection.select(["PostureAnalysisApp/Features/Story/Gone.swift"])[0], ["audit-story", "drawn-story"])
        self.assertEqual(selection.select(["Packages/Narrative/Tests/Gone.swift"])[0], ["audit-story", "drawn-story"])

    def test_users_are_found_in_the_source(self):
        app = "PostureAnalysisApp/"
        sources = {
            app + "Features/Train/Shared.swift": "struct Card {}\nprivate struct Hidden {}\nextension View {\n"
                                                 "    func framedCard() -> some View { self }\n    var body: Int { 1 }\n}",
            app + "Features/Story/ByType.swift": "let view = Card()",
            app + "Features/History/ByMember.swift": "Text(\"a\").framedCard()",
            app + "Features/Library/NotAUser.swift": "// Card\nstruct Hidden { let body = 1 }",
            app + "Brand/Middle.swift": "struct Middle { let card: Card }",
            app + "Workout/ThroughMiddle.swift": "let middle: Middle",
            app + "App/AppShellView.swift": "let shell = Card()\nstruct Shell {}",
            app + "Features/Settings/OfTheShell.swift": "let shell: Shell",
            app + "Tests/HomeLayoutTests.swift": "_ = (Card(), DuoAuditManifest.self)",
            app + "Features/WorkoutCamera/Inner.swift": "struct Inner {}",
            app + "Features/WorkoutCamera/Outer.swift": "struct Outer { let inner: Inner }",
            app + "Tests/Support/Fixture.swift": "enum Fixture { static let outer = Outer() }",
            app + "Tests/StoryRatingViewTests.swift": "_ = Fixture.outer",
            app + "Tests/Support/DuoAuditManifest.swift": "enum DuoAuditManifest { static let inner = Inner() }",
            app + "Tests/OtherTests.swift": "struct Probe { let inner: Inner }",
            app + "Features/Library/OwnProbe.swift": "private struct Probe {}",
        }
        using = selection.users(sources)
        shared = app + "Features/Train/Shared.swift"
        self.assertEqual({path.rsplit("/", 1)[1] for path in using[shared]},
                         {"ByType.swift", "ByMember.swift", "Middle.swift", "AppShellView.swift", "HomeLayoutTests.swift"})
        found = selection.groups_of_users(shared, using)
        self.assertEqual(sorted(found), ["audit-other", "audit-story", "audit-workout", "drawn-home", "drawn-story",
                                         "drawn-workout", "movement"])
        self.assertTrue(found["movement"].endswith("ThroughMiddle.swift"), "followed through a file of no feature")
        self.assertTrue(found["audit-other"].endswith("ByMember.swift"), "and not through the shell")
        nested = selection.groups_of_users(app + "Features/WorkoutCamera/Inner.swift", using)
        self.assertEqual(nested.get("drawn-story"), app + "Tests/StoryRatingViewTests.swift",
                         "followed through a feature's own file and a test fixture")
        self.assertNotIn("drawn-home", nested, "and not through the audit's fixtures of every screen")
        self.assertNotIn("audit-other", nested, "and the app does not use a test's type of the same name")

    def test_ci_starts_for_every_file_that_can_change_a_result(self):
        """A workflow that never starts cannot select anything. Markdown is the one kind of file it ignores."""
        workflow = (ROOT / ".github/workflows/ci.yml").read_text()
        ignored = {}
        for trigger, body in re.findall(r"^  (push|pull_request):\n((?:    .*\n)+)", workflow, re.M):
            ignored[trigger] = re.findall(r"^      - '([^']+)'", body.split("paths-ignore:")[1], re.M)
        self.assertEqual(sorted(ignored), ["pull_request", "push"])
        files = subprocess.check_output(["git", "-C", str(ROOT), "ls-files"], text=True).splitlines()
        self.assertIn("scripts/orchestrate/test-halves.txt", files)
        for trigger, patterns in ignored.items():
            self.assertTrue(patterns)
            for pattern in patterns:
                quiet = [file for file in files if fnmatch.fnmatch("/" + file, pattern.replace("**", "*"))]
                self.assertEqual([file for file in quiet if not file.endswith((".md", ".mdx"))], [], f"{trigger}: {pattern}")
        for path in ["scripts/orchestrate/test-halves.txt", "scripts/orchestrate/utc-classes.txt"]:
            self.assertEqual(selection.select([path])[0], EVERYTHING, path)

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

    def test_a_skip_argument_leaves_out_exactly_what_it_names(self):
        tests = [f"PostureAnalysisAppTests/{name}()" for name in ["A/one", "A/two", "AB/one", "B/one"]]
        self.assertEqual(selection.not_skipped(tests, ["-skip-testing:PostureAnalysisAppTests/A"]), tests[2:])
        self.assertEqual(selection.not_skipped(tests, ["-skip-testing:PostureAnalysisAppTests/A/two"]),
                         [tests[0], *tests[2:]])


if __name__ == "__main__":
    unittest.main()
