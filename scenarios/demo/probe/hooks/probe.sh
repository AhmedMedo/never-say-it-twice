#!/bin/sh
# The demo rehearsal's load probe, loaded beside once by scenarios/demo/rehearse. It is never part of once. For each
# instruction file Claude Code loads, it appends "load", the file, and why it loaded, tab-separated, to DEMO_LOADS_LOG.
# It needs jq.
in=$(cat)
[ -n "${DEMO_LOADS_LOG:-}" ] || exit 0
printf '%s' "$in" | jq -r '"load\t" + (.file_path // "?") + "\t" + (.load_reason // "?")' >>"$DEMO_LOADS_LOG" 2>/dev/null
exit 0
