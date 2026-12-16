#!/usr/bin/env bash
# Installs the repo's commit and push guards into the shared .git/hooks (covers every worktree).
set -euo pipefail
ROOT="$(git rev-parse --show-toplevel)"
COMMON="$(git rev-parse --git-common-dir)"
for hook in pre-commit pre-push; do
    install -m 0755 "$ROOT/scripts/hooks/$hook" "$COMMON/hooks/$hook"
    echo "installed $hook"
done
