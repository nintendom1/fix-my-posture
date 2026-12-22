#!/bin/bash
# Double-click in Finder to open the story editor (same as `make story`). Ctrl-C or closing this window stops it.
exec "$(dirname "$0")/scripts/launch-tool.sh" story "Story Editor"
