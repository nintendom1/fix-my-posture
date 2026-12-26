#!/usr/bin/env python3
"""Run a command under a deadline, in its own process group, and stop the whole tree when it must end early.

    run_bounded.py --timeout SECONDS [--grace SECONDS] -- command...

The command's output goes where this process's output goes. The group gets SIGTERM, then SIGKILL after the grace period,
on the deadline, on SIGINT or SIGTERM sent to this process, and processes the command left behind are swept up even
after a normal exit. Exit status: the command's own; 124 on timeout; 128 plus the signal after an interruption.
"""
import argparse
import os
import signal
import subprocess
import sys
import time


def _signal_group(pgid: int, signum: int) -> None:
    try:
        os.killpg(pgid, signum)
    except (ProcessLookupError, PermissionError):
        pass


def _group_alive(pgid: int) -> bool:
    try:
        os.killpg(pgid, 0)
    except (ProcessLookupError, PermissionError):
        return False
    return True


def stop_tree(proc: subprocess.Popen, grace: float) -> None:
    """Ask the group to end, force it after `grace`, and reap the leader."""
    pgid = proc.pid
    _signal_group(pgid, signal.SIGTERM)
    deadline = time.monotonic() + grace
    while time.monotonic() < deadline:
        if proc.poll() is not None and not _group_alive(pgid):
            return
        time.sleep(0.05)
    _signal_group(pgid, signal.SIGKILL)
    proc.wait()


def run(command: list[str], timeout: float, grace: float = 5.0) -> int:
    received: list[int] = []
    previous = {sig: signal.signal(sig, lambda signum, _frame: received.append(signum))
                for sig in (signal.SIGINT, signal.SIGTERM)}
    try:
        proc = subprocess.Popen(command, start_new_session=True)
    except OSError as error:
        print(f"run_bounded: cannot run {command[0]}: {error}", file=sys.stderr)
        return 127
    status = None
    deadline = time.monotonic() + timeout
    try:
        while True:
            if received:
                status = 128 + received[0]
                break
            code = proc.poll()
            if code is not None:
                status = code if code >= 0 else 128 - code
                break
            if time.monotonic() >= deadline:
                print(f"run_bounded: timed out after {timeout:g}s: {os.path.basename(command[0])}", file=sys.stderr)
                status = 124
                break
            time.sleep(0.05)
    finally:
        if proc.poll() is None or _group_alive(proc.pid):
            stop_tree(proc, grace)
        for sig, handler in previous.items():
            signal.signal(sig, handler)
    return status


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout", type=float, required=True)
    parser.add_argument("--grace", type=float, default=5.0)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args(argv)
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("no command")
    return run(command, args.timeout, args.grace)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
