#!/usr/bin/env bash
# Writes the picture-only snapshots (pictures a person looks at; they assert nothing) to build/agents/p0*/snapshots.
# The normal run skips these classes; this is the one command that runs just them.
# Other classes that draw screens write their pictures only here too: name them as well.
# Usage: scripts/orchestrate/pictures.sh [--sim <id>] [<TestClass> ...]
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export TEST_RUNNER_FMP_PICTURES=1
exec "$SCRIPT_DIR/test.sh" --name pictures "$@" \
    MenuReskinSnapshotTests SettingsResultsSnapshotTests CameraGlassSnapshotTests LightMenuSnapshotTests
