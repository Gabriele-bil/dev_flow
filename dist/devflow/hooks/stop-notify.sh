#!/bin/bash
# stop-notify.sh — Stop hook: macOS desktop notification when Claude finishes a response.
# Receives JSON stop event on stdin, outputs nothing meaningful to stdout.
# DEVFLOW_NOTIFY=off disables the notification (CI, tests, headless runs).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"

# Consume stdin and resolve the workspace; no jq or not a DevFlow project → silent
df_read_input || exit 0

[ "${DEVFLOW_NOTIFY:-on}" = "off" ] && exit 0

# Only run on macOS
if [ "$(uname -s)" != "Darwin" ]; then
  exit 0
fi

WORKSPACE_ROOT="${DF_WORKSPACE:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
STATE_FILE="${DEVFLOW_STATE_FILE:-$WORKSPACE_ROOT/.devflow-state.json}"
TITLE="DevFlow"
BODY="Claude is done"

if [ -f "$STATE_FILE" ]; then
  # Use jq if available, otherwise fall back to basic grep/sed
  if command -v jq > /dev/null 2>&1; then
    FEATURE=$(jq -r '.feature // empty' "$STATE_FILE" 2>/dev/null) || true
    NEXT_STEP=$(jq -r '.next_step // empty' "$STATE_FILE" 2>/dev/null) || true
  else
    FEATURE=$(grep -o '"feature"[[:space:]]*:[[:space:]]*"[^"]*"' "$STATE_FILE" 2>/dev/null | sed 's/.*: *"//' | sed 's/"$//' | head -1) || true
    NEXT_STEP=$(grep -o '"next_step"[[:space:]]*:[[:space:]]*"[^"]*"' "$STATE_FILE" 2>/dev/null | sed 's/.*: *"//' | sed 's/"$//' | head -1) || true
  fi

  if [ -n "$FEATURE" ]; then
    TITLE="DevFlow: $FEATURE"
  fi

  if [ -n "$NEXT_STEP" ]; then
    # Strip leading "devflow." prefix if present
    STEP_LABEL="${NEXT_STEP#devflow.}"
    BODY="Ready for devflow.$STEP_LABEL"
  fi
fi

# Send macOS notification (run in background to be non-blocking). Text goes in
# as argv, never spliced into the AppleScript source.
(osascript -e 'on run argv' -e 'display notification (item 1 of argv) with title (item 2 of argv)' -e 'end run' \
  "$BODY" "$TITLE" > /dev/null 2>&1) &

exit 0
