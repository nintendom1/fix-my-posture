#!/bin/bash
# Double-click in Finder to open the session replay viewer and Movement Lab dashboard (same as `make viewer`).
# Ctrl-C or closing this window stops it.
exec "$(dirname "$0")/scripts/launch-tool.sh" viewer "Session Replay"
