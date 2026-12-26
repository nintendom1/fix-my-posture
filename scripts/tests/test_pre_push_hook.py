"""Tests for the push guard: what it lets through and what it blocks."""

from __future__ import annotations

import os
import subprocess
import tempfile
import unittest
from pathlib import Path


HOOK = Path(__file__).resolve().parents[2] / "scripts" / "hooks" / "pre-push"
ZERO = "0" * 40
TIP = "a" * 40
MOVED = "b" * 40


class PrePushHookTests(unittest.TestCase):
    def setUp(self) -> None:
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)

    def push(self, *lines: str, merged: str | None = f"refs/heads/feat/done {TIP}") -> subprocess.CompletedProcess[str]:
        """Runs the hook on these ref lines. `merged` is gh's answer; None makes gh fail."""
        gh = self.root / "gh"
        calls = self.root / "calls"
        calls.write_text("")
        answer = "echo offline >&2; exit 1" if merged is None else f"echo '{merged}'"
        gh.write_text(f'#!/bin/sh\necho "$@" >> "{calls}"\n{answer}\n')
        gh.chmod(0o755)
        result = subprocess.run(
            ["sh", str(HOOK), "origin", "url"], input="".join(f"{line}\n" for line in lines), text=True,
            capture_output=True, cwd=self.root, env={**os.environ, "PATH": f"{self.root}:{os.environ['PATH']}"},
        )
        self.calls = calls.read_text().splitlines()
        return result

    @staticmethod
    def delete(branch: str, tip: str = TIP) -> str:
        return f"(delete) {ZERO} refs/heads/{branch} {tip}"

    def test_a_merged_branch_can_be_deleted(self) -> None:
        self.assertEqual(self.push(self.delete("feat/done")).returncode, 0)
        self.assertIn("--state merged", self.calls[0])

    def test_several_deletions_ask_github_once(self) -> None:
        both = f"refs/heads/one {TIP}\nrefs/heads/two {MOVED}"
        self.assertEqual(self.push(self.delete("one"), self.delete("two", MOVED), merged=both).returncode, 0)
        self.assertEqual(len(self.calls), 1)

    def test_other_deletions_are_blocked(self) -> None:
        cases = {
            "no merged pull request": (self.delete("feat/open"), f"refs/heads/feat/done {TIP}"),
            "moved since the merge": (self.delete("feat/done", MOVED), f"refs/heads/feat/done {TIP}"),
            "part of a merged name": (self.delete("done"), f"refs/heads/feat/done {TIP}"),
            "nothing has merged": (self.delete("feat/done"), ""),
            "gh failed": (self.delete("feat/done"), None),
        }
        for name, (line, merged) in cases.items():
            with self.subTest(name):
                result = self.push(line, merged=merged)
                self.assertEqual(result.returncode, 1)
                self.assertIn("deletion blocked", result.stderr)

    def test_one_unmerged_branch_blocks_the_whole_push(self) -> None:
        self.assertEqual(self.push(self.delete("feat/done"), self.delete("feat/open")).returncode, 1)

    def test_main_stays_blocked(self) -> None:
        for line in (self.delete("main"), f"refs/heads/x {TIP} refs/heads/main {MOVED}"):
            result = self.push(line, merged=f"refs/heads/main {TIP}")
            self.assertEqual(result.returncode, 1)
            self.assertIn("push to main blocked", result.stderr)

    def test_only_fast_forwards_pass(self) -> None:
        def git(*args: str) -> str:
            return subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", *args],
                                  cwd=self.root, check=True, capture_output=True, text=True).stdout.strip()

        git("init", "-q")
        git("commit", "-q", "--allow-empty", "-m", "one")
        old = git("rev-parse", "HEAD")
        git("commit", "-q", "--allow-empty", "-m", "two")
        new = git("rev-parse", "HEAD")
        self.assertEqual(self.push(f"refs/heads/x {new} refs/heads/x {old}").returncode, 0)
        self.assertEqual(self.push(f"refs/heads/x {new} refs/heads/x {ZERO}").returncode, 0)
        self.assertIn("non-fast-forward", self.push(f"refs/heads/x {old} refs/heads/x {new}").stderr)
        self.assertIn("fetch first", self.push(f"refs/heads/x {new} refs/heads/x {MOVED}").stderr)


if __name__ == "__main__":
    unittest.main()
