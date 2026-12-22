#!/bin/bash
# Shared body of the double-click launchers in the repo root (`Story Editor.command`, `Session Replay.command`).
# Usage: scripts/launch-tool.sh <make-target> <window-title>
set -uo pipefail

target="${1:?usage: launch-tool.sh <make-target> <window-title>}"
title="${2:-$target}"

# Finder starts a double-clicked file in $HOME, and its shell may not have Homebrew on PATH.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

printf '\033]0;%s\007' "$title"

pause_then_exit() {
    echo
    echo "$1"
    read -r -p "Press Return to close."
    exit 1
}

command -v node >/dev/null 2>&1 || pause_then_exit "Node 20 or later is required (brew install node)."
node_major="$(node -p 'process.versions.node.split(".")[0]')"
[[ "$node_major" -ge 20 ]] || pause_then_exit "Node 20 or later is required; found $(node -v)."

make "$target"
status=$?
# 130 is Ctrl-C, the normal way to stop a server.
if [[ $status -ne 0 && $status -ne 130 ]]; then
    pause_then_exit "'make $target' failed (exit $status)."
fi
exit 0
