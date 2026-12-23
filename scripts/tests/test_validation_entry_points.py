"""Runs the real validate.sh, validate-both.sh and validate-fast.sh with a stand-in for Xcode, and looks at what reaches
the tests: whether the run is deep, what is skipped, and whether a run that proves nothing fails."""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
SIM = "12345678-1234-1234-1234-123456789ABC"
CLASSES = ["ClockTests", "HomeLayoutTests", "PlainTests"]

# A test run keeps its arguments and variables in the result bundle's place, so the fake xcresulttool can answer from it.
FAKE_XCODEBUILD = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path

args = sys.argv[1:]
classes = os.environ["FAKE_CLASSES"].split(",")
after = lambda name: Path(args[args.index(name) + 1])
if "build-for-testing" in args:
    app = after("-derivedDataPath") / "Build/Products/Debug-iphonesimulator/PostureAnalysisApp.app"
    (app / "PlugIns/PostureAnalysisAppTests.xctest").mkdir(parents=True, exist_ok=True)
    (app / "Info.plist").write_text('<?xml version="1.0"?><plist version="1.0"><dict><key>CFBundleIdentifier</key>'
                                    "<string>app</string></dict></plist>")
    (app / "PostureAnalysisApp.debug.dylib").write_text("code")
    (app / "PlugIns/PostureAnalysisAppTests.xctest/PostureAnalysisAppTests").write_text("tests")
elif "-enumerate-tests" in args:
    tests = [{"identifier": f"PostureAnalysisAppTests/{name}/testIt()"} for name in classes]
    after("-test-enumeration-output-path").write_text(
        os.environ.get("FAKE_ENUMERATION") or json.dumps({"errors": [], "values": [{"enabledTests": tests}]}))
elif "-resultBundlePath" in args:
    named = lambda kind: {a.split("/")[1] for a in args if a.startswith(f"-{kind}-testing:") and a.count("/") == 1}
    only, skipped = named("only"), named("skip")
    ran = [name for name in classes if (not only or name in only) and name not in skipped]
    swap = os.environ.get("FAKE_SWAP")
    if swap:
        ran = [swap.split(">")[1] if name == swap.split(">")[0] else name for name in ran]
    bundle = after("-resultBundlePath")
    bundle.mkdir(parents=True)
    (bundle / "Info.plist").write_text("result")
    (bundle / "ran.json").write_text(json.dumps(ran))
    with open(os.environ["FAKE_RUNS"], "a") as stream:
        stream.write(json.dumps({"ran": ran, "deep": os.environ.get("TEST_RUNNER_FMP_DEEP"),
                                 "zone": os.environ.get("TEST_RUNNER_TZ")}) + "\n")
'''

FAKE_XCRUN = r'''#!/usr/bin/env python3
import json, sys
from pathlib import Path

args = sys.argv[1:]
if "--show-sdk-version" in args:
    print("18.6")
elif args[:2] == ["simctl", "list"]:
    print(json.dumps({"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-18-6": [
        {"name": name, "udid": udid, "isAvailable": True, "state": "Booted",
         "deviceTypeIdentifier": "com.apple.CoreSimulator.SimDeviceType.iPhone-15-Pro"}
        for name, udid in (("iPhone 15 Pro", "SIM"), ("FMP 15 Pro B", "SECOND"))]}}))
elif args[:2] == ["simctl", "get_app_container"]:
    print("build/validation/Build/Products/Debug-iphonesimulator/PostureAnalysisApp.app")
elif args[:3] == ["xcresulttool", "get", "test-results"]:
    ran = json.loads((Path(args[args.index("--path") + 1]) / "ran.json").read_text())
    if args[3] == "summary":
        print(json.dumps({"totalTestCount": len(ran), "skippedTests": 0, "failedTests": 0, "result": "Passed"}))
    else:
        print(json.dumps({"testNodes": [{"nodeType": "Test Plan", "children": [
            {"nodeType": "Test Case", "nodeIdentifier": f"{name}/testIt()", "result": "Passed"} for name in ran]}]}))
'''


class EntryPointTests(unittest.TestCase):
    def setUp(self) -> None:
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        # Resolved: the scripts print and compare real paths, and /var is a link.
        base = Path(temp.name).resolve()
        self.repo, self.runs, fakes = base / "repo", base / "runs.jsonl", base / "bin"
        tests = self.repo / "PostureAnalysisApp/Tests"
        for folder in (self.repo / "scripts/tests", tests, fakes, self.repo / "tools/session-replay/test",
                       self.repo / "tools/story-editor/test"):
            folder.mkdir(parents=True)
        shutil.copytree(REPO_ROOT / "scripts/orchestrate", self.repo / "scripts/orchestrate",
                        ignore=shutil.ignore_patterns("__pycache__"))
        shutil.copy(REPO_ROOT / "scripts/validate.sh", self.repo / "scripts/validate.sh")
        (self.repo / "scripts/orchestrate/test-halves.txt").write_text("PlainTests\n")
        (self.repo / "scripts/orchestrate/utc-classes.txt").write_text("ClockTests\nPlainTests\n")
        (self.repo / "scripts/pbxproj.py").write_text("")
        # As in the real repository; else the first run's own output is a changed file that selects everything.
        (self.repo / ".gitignore").write_text("build/\n__pycache__/\n")
        (self.repo / "scripts/tests/test_one.py").write_text(
            "import unittest\nclass One(unittest.TestCase):\n    def test_one(self): pass\n")
        for name in CLASSES:
            (tests / f"{name}.swift").write_text(f"final class {name}: XCTestCase {{ func testIt() {{}} }}\n")
        for name, source in (("xcodebuild", FAKE_XCODEBUILD), ("xcrun", FAKE_XCRUN), ("node", "#!/bin/sh\n"),
                             ("swift", "#!/bin/sh\n")):
            (fakes / name).write_text(source)
            (fakes / name).chmod(0o755)
        self.env = {key: value for key, value in os.environ.items()
                    if not key.startswith(("FMP_", "TEST_RUNNER_", "GIT_")) and key not in ("CI", "GITHUB_ACTIONS")}
        self.env.update(PATH=f"{fakes}{os.pathsep}{self.env['PATH']}", FAKE_RUNS=str(self.runs),
                        FAKE_CLASSES=",".join(CLASSES), SIMULATOR_DESTINATION=f"platform=iOS Simulator,id={SIM}")
        self.git("init", "--quiet")
        self.git("add", "-A")
        self.git("-c", "user.name=t", "-c", "user.email=t@example.invalid", "-c", "commit.gpgsign=false",
                 "commit", "--quiet", "--no-verify", "-m", "base")
        # A quick test alone: a pull request with it leaves every slow group out.
        with (tests / "ClockTests.swift").open("a") as stream:
            stream.write("// changed\n")

    def git(self, *args: str) -> None:
        subprocess.run(["git", "-C", str(self.repo), *args], check=True, env=self.env, stdout=subprocess.DEVNULL)

    def run_script(self, *command: str, **env: str) -> tuple[subprocess.CompletedProcess[str], list[dict]]:
        self.runs.unlink(missing_ok=True)
        result = subprocess.run([str(self.repo / "scripts" / command[0]), *command[1:]], cwd=self.repo, text=True,
                                capture_output=True, env={**self.env, **env}, timeout=120)
        runs = [json.loads(line) for line in self.runs.read_text().splitlines()] if self.runs.exists() else []
        return result, runs

    def assert_passed(self, result: subprocess.CompletedProcess[str]) -> None:
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_validate_sh_runs_short_and_deep(self) -> None:
        result, runs = self.run_script("validate.sh")
        self.assert_passed(result)
        self.assertEqual(runs, [{"ran": CLASSES, "deep": None, "zone": None}])
        for variable in ("FMP_DEEP", "TEST_RUNNER_FMP_DEEP"):
            result, runs = self.run_script("validate.sh", **{variable: "1"})
            self.assert_passed(result)
            self.assertEqual(runs, [{"ran": CLASSES, "deep": "1", "zone": None}], variable)

    def test_a_deep_run_ignores_what_a_pull_request_would_leave_out(self) -> None:
        result, runs = self.run_script("validate.sh", FMP_BASE_REF="HEAD")
        self.assert_passed(result)
        self.assertEqual(runs[0]["ran"], ["ClockTests", "PlainTests"])
        result, runs = self.run_script("validate.sh", FMP_BASE_REF="HEAD", FMP_DEEP="1")
        self.assert_passed(result)
        self.assertEqual(runs, [{"ran": CLASSES, "deep": "1", "zone": None}])

    def test_the_wrapper_is_deep_in_local_time_only(self) -> None:
        for arguments, env in ((["--deep"], {}), ([], {"FMP_DEEP": "1"}), ([], {})):
            wanted = "1" if arguments or env else None
            with self.subTest(arguments=arguments, env=env):
                result, runs = self.run_script("orchestrate/validate-both.sh", "--serial", *arguments, **env)
                self.assert_passed(result)
                self.assertEqual(runs, [{"ran": CLASSES, "deep": wanted, "zone": None},
                                        {"ran": CLASSES, "deep": None, "zone": "UTC"}])
                self.assertIn("local: PASS 3 tests", result.stdout)

                result, runs = self.run_script("orchestrate/validate-both.sh", *arguments, **env)
                self.assert_passed(result)
                self.assertEqual({(tuple(run["ran"]), run["deep"], run["zone"]) for run in runs},
                                 {(("PlainTests",), wanted, None), (("ClockTests", "HomeLayoutTests"), wanted, None),
                                  (("PlainTests",), None, "UTC"), (("ClockTests",), None, "UTC")})
                self.assertIn(f"local: {'deep' if wanted else 'short'} run", result.stdout)
        result, runs = self.run_script("orchestrate/validate-fast.sh", TEST_RUNNER_FMP_DEEP="1")
        self.assert_passed(result)
        self.assertEqual([run["deep"] for run in runs], ["1", "1", None, None])

    def test_a_run_that_does_not_show_every_selected_test_fails(self) -> None:
        """One test runs in another's place, so every number is right; and lists that say nothing."""
        swapped = ({"FAKE_SWAP": "ClockTests>PlainTests"}, "selected but never ran: ClockTests/testIt()")
        unknown = ({"FAKE_ENUMERATION": "{}"}, "unknown form")
        empty = ({"FAKE_ENUMERATION": '{"errors": [], "values": []}'}, "listed no tests")
        both = "orchestrate/validate-both.sh"
        for (env, message), scripts in ((swapped, (["validate.sh"], [both], [both, "--serial"])),
                                        (unknown, (["validate.sh"],)), (empty, (["validate.sh"], [both]))):
            for script in scripts:
                with self.subTest(env=env, script=script):
                    result, runs = self.run_script(*script, **env)
                    self.assertTrue(runs)
                    self.assertNotEqual(result.returncode, 0, result.stdout)
                    log = self.repo / "build/validation-local.log"
                    self.assertIn(message, result.stdout + (log.read_text() if "--serial" in script else ""))


if __name__ == "__main__":
    unittest.main()
