#!/bin/bash
# Shared body of the double-click launchers in the repo root (`Story Editor.command`, `Session Replay.command`).
# Usage: scripts/launch-tool.sh <make-target> <window-title>
set -uo pipefail

target="${1:?usage: launch-tool.sh <make-target> <window-title>}"
title="${2:-$target}"

# Finder starts a double-clicked file in $HOME.
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1

printf '\033]0;%s\007' "$title"

pause_then_exit() {
    echo
    echo "$1"
    read -r -p "Press Return to close."
    exit 1
}

has_node() {
    command -v node >/dev/null 2>&1 && [[ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null)" -ge 20 ]]
}

# The shell's own Node wins. Homebrew's places are tried only when that one is missing or too old.
login_path="$PATH"
for place in "" /opt/homebrew/bin: /usr/local/bin:; do
    export PATH="$place$login_path"
    has_node && break
done
has_node || pause_then_exit "Node 20 or later is required (brew install node)."

make "$target"
status=$?
# 130 is Ctrl-C, the normal way to stop a server.
if [[ $status -ne 0 && $status -ne 130 ]]; then
    pause_then_exit "'make $target' failed (exit $status)."
fi
exit 0
