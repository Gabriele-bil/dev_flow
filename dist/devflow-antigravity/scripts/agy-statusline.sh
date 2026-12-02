#!/usr/bin/env bash
# agy-statusline.sh — Antigravity CLI custom statusLine script for DevFlow.
# Configure in ~/.gemini/antigravity-cli/settings.json:
#   "statusLine": {
#     "type": "command",
#     "command": "~/.gemini/config/plugins/devflow/scripts/agy-statusline.sh",
#     "stack_with_default": true
#   }
# Reads Antigravity statusLine JSON on stdin; prints one concise line (or empty).
set -uo pipefail

RAW="$(cat 2>/dev/null || true)"
CWD=""
if [ -n "$RAW" ] && command -v jq >/dev/null 2>&1; then
  CWD="$(printf '%s' "$RAW" | jq -r '.workspace.project_dir // .workspace.current_dir // .cwd // empty' 2>/dev/null || true)"
fi
[ -n "$CWD" ] && [ -d "$CWD" ] || CWD="$PWD"

WS="$(git -C "$CWD" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$CWD")"
STATE_FILE="$WS/.devflow-state.json"
RUN_FILE="$WS/.devflow-run.json"

if [ ! -f "$STATE_FILE" ] && [ ! -d "$WS/devflow" ]; then
  exit 0
fi

FEATURE=""
NEXT_STEP=""
DONE=0
TOTAL=0
if [ -f "$STATE_FILE" ] && command -v jq >/dev/null 2>&1; then
  FEATURE="$(jq -r '.feature // .active_feature // empty' "$STATE_FILE" 2>/dev/null || true)"
  NEXT_STEP="$(jq -r '.next_step // empty' "$STATE_FILE" 2>/dev/null || true)"
  DONE="$(jq -r '.progress.done // 0' "$STATE_FILE" 2>/dev/null || echo 0)"
  TOTAL="$(jq -r '.progress.total // 0' "$STATE_FILE" 2>/dev/null || echo 0)"
fi

MODE_TAG="devflow"
if [ -f "$RUN_FILE" ] && command -v jq >/dev/null 2>&1; then
  ORCH="$(jq -r '.orchestrator // "run"' "$RUN_FILE" 2>/dev/null || echo "run")"
  MODE_TAG="devflow:${ORCH#devflow.}"
fi

PARTS="$MODE_TAG"
if [ -n "$FEATURE" ]; then
  PARTS="$PARTS: $FEATURE"
  if [ "${TOTAL:-0}" -gt 0 ] 2>/dev/null; then
    PARTS="$PARTS ($DONE/$TOTAL)"
  fi
fi

if [ -n "$NEXT_STEP" ] && [ "$NEXT_STEP" != "none" ] && [ "$NEXT_STEP" != "null" ]; then
  case "$NEXT_STEP" in
    devflow.*) PARTS="$PARTS → /devflow-${NEXT_STEP#devflow.}" ;;
    *) PARTS="$PARTS → $NEXT_STEP" ;;
  esac
elif [ -f "$WS/devflow/config.md" ]; then
  PARTS="$PARTS (ready)"
elif [ -n "$FEATURE" ]; then
  PARTS="$PARTS (idle)"
else
  PARTS="$PARTS: run /devflow-setup"
fi

printf '%s\n' "$PARTS"
exit 0
