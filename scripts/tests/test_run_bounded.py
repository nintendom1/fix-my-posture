"""Tests for the deadline runner (scripts/orchestrate/run_bounded.py): a stub that hangs, forks or fails."""

from __future__ import annotations

import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
RUNNER = [sys.executable, str(REPO_ROOT / "scripts/orchestrate/run_bounded.py")]

# A parent that starts a grandchild, writes both pids to a file, then sleeps.
TREE = (
    "import os, subprocess, sys, time\n"
    "child = subprocess.Popen([sys.executable, '-c', 'import time; time.sleep(60)'])\n"
    "open(sys.argv[1], 'w').write(f'{os.getpid()} {child.pid}')\n"
    "time.sleep(60)\n"
)


def alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    # A zombie that nobody reaped still answers; the runner reaps its own child, a grandchild is reparented to init.
    return True


def wait_for(path: Path, seconds: float = 10) -> list[int]:
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if path.exists() and path.read_text().count(" "):
            return [int(part) for part in path.read_text().split()]
        time.sleep(0.05)
    raise AssertionError("stub never started")


def gone(pids: list[int], seconds: float = 5) -> bool:
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if not any(alive(pid) for pid in pids):
            return True
        time.sleep(0.05)
    return False


class RunBoundedTests(unittest.TestCase):
    def test_exit_status_passes_through(self) -> None:
        self.assertEqual(subprocess.run(RUNNER + ["--timeout", "10", "--", "sh", "-c", "exit 3"]).returncode, 3)
        self.assertEqual(subprocess.run(RUNNER + ["--timeout", "10", "--", "true"]).returncode, 0)

    def test_a_hung_command_and_its_child_are_killed_on_timeout(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            pids_file = Path(tmp) / "pids"
            started = time.monotonic()
            result = subprocess.run(RUNNER + ["--timeout", "1", "--grace", "1", "--", sys.executable, "-c", TREE, str(pids_file)])
            self.assertEqual(result.returncode, 124)
            self.assertLess(time.monotonic() - started, 8)
            self.assertTrue(gone(wait_for(pids_file)))

    def test_sigterm_stops_the_whole_tree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            pids_file = Path(tmp) / "pids"
            runner = subprocess.Popen(RUNNER + ["--timeout", "60", "--grace", "1", "--", sys.executable, "-c", TREE, str(pids_file)])
            pids = wait_for(pids_file)
            runner.send_signal(signal.SIGTERM)
            self.assertEqual(runner.wait(timeout=10), 128 + signal.SIGTERM)
            self.assertTrue(gone(pids))

    def test_sigint_stops_the_whole_tree(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            pids_file = Path(tmp) / "pids"
            runner = subprocess.Popen(RUNNER + ["--timeout", "60", "--grace", "1", "--", sys.executable, "-c", TREE, str(pids_file)])
            pids = wait_for(pids_file)
            runner.send_signal(signal.SIGINT)
            self.assertEqual(runner.wait(timeout=10), 128 + signal.SIGINT)
            self.assertTrue(gone(pids))

    def test_a_command_that_ignores_sigterm_is_forced(self) -> None:
        stubborn = "import signal, time; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(60)"
        started = time.monotonic()
        result = subprocess.run(RUNNER + ["--timeout", "1", "--grace", "1", "--", sys.executable, "-c", stubborn])
        self.assertEqual(result.returncode, 124)
        self.assertLess(time.monotonic() - started, 8)

    def test_a_missing_command_is_reported(self) -> None:
        self.assertEqual(subprocess.run(RUNNER + ["--timeout", "5", "--", "/no/such/command"]).returncode, 127)


if __name__ == "__main__":
    unittest.main()
