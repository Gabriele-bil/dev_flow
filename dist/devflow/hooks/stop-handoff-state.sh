#!/bin/bash
# Stop fallback hook (ADR 0031, D10): keeps handoff.md ## State up to date when
# a session ends after a state change without a newer narrative handoff.
# Never overwrites a newer narrative handoff. Silent, synchronous, no set -e.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(dirname "$HOOK_DIR")"
. "$HOOK_DIR/lib/payload.sh"

df_read_input || exit 0
WORKSPACE_ROOT="$DF_WORKSPACE"
[ -d "$WORKSPACE_ROOT" ] && cd "$WORKSPACE_ROOT" || exit 0

STATE_FILE="${DEVFLOW_STATE_FILE:-$WORKSPACE_ROOT/.devflow-state.json}"
CONFIG_FILE="${DEVFLOW_CONFIG_FILE:-$WORKSPACE_ROOT/devflow/config.md}"
[ -f "$STATE_FILE" ] || exit 0

# Honor optional ## Sessions handoff: off (P6)
if [ -f "$CONFIG_FILE" ] && grep -q '^## Sessions' "$CONFIG_FILE" 2>/dev/null; then
  HOFF_MODE=$(awk '
    /^## Sessions/ { on=1; next }
    on && /^## / { exit }
    on && /^\|/ {
      n = split($0, c, "|")
      k = c[2]; v = c[3]
      gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", k)
      gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", v)
      if (k == "handoff") { print tolower(v); exit }
    }
  ' "$CONFIG_FILE")
  [ "$HOFF_MODE" = "off" ] && exit 0
fi

FEATURE=$(jq -r '.feature // .active_feature // empty' "$STATE_FILE" 2>/dev/null || true)
SAVED_AT=$(jq -r '.saved_at // empty' "$STATE_FILE" 2>/dev/null || true)
NEXT_STEP=$(jq -r '.next_step // empty' "$STATE_FILE" 2>/dev/null || true)
[ -n "$FEATURE" ] && [ -n "$SAVED_AT" ] || exit 0

FDIR="$WORKSPACE_ROOT/devflow/features/$FEATURE"
[ -d "$FDIR" ] || exit 0

# Skip terminal features (pr-opened / done)
if [ -f "$FDIR/plan.md" ]; then
  PST=$(grep -m1 '^\*\*Status:\*\*' "$FDIR/plan.md" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r ' || true)
  [ "$PST" = "pr-opened" ] && exit 0
elif [ -f "$FDIR/task.md" ]; then
  TST=$(grep -m1 '^\*\*Status:\*\*' "$FDIR/task.md" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r ' || true)
  [ "$TST" = "done" ] && exit 0
fi

HOFF="$FDIR/handoff.md"
if [ -f "$HOFF" ]; then
  WRITTEN=$(grep -m1 '^\*\*Written:\*\*' "$HOFF" 2>/dev/null | sed -nE 's/^\*\*Written:\*\*[[:space:]]*([^[:space:]·]+).*/\1/p' || true)
  # Never overwrite a newer (or equal-timestamp) handoff
  if [ -n "$WRITTEN" ] && { [[ "$WRITTEN" > "$SAVED_AT" ]] || [ "$WRITTEN" = "$SAVED_AT" ]; }; then
    exit 0
  fi
fi

STATE_SH="$PLUGIN_ROOT/scripts/devflow-state.sh"
[ -f "$STATE_SH" ] || exit 0

STEP_TARGET="${NEXT_STEP:-devflow.resume}"
if [ -f "$HOFF" ]; then
  # Refresh ## State block while preserving existing narrative sections
  TMP_BODY=$(mktemp "${TMPDIR:-/tmp}/df-stop-hoff.XXXXXX" 2>/dev/null) || exit 0
  awk '
    /^<!-- generated: devflow-state\.sh handoff/ { in_gen=1; next }
    /^<!-- \/generated -->/ { in_gen=0; next }
    in_gen { next }
    /^# Handoff/ || /^\*\*Written:\*\*/ || /^\*\*Consumed:\*\*/ { next }
    /^## State[[:space:]]*$/ { skip=1; next }
    /^## / { skip=0 }
    !skip { print }
  ' "$HOFF" > "$TMP_BODY" 2>/dev/null || true
  bash "$STATE_SH" handoff write "$FEATURE" --step "$STEP_TARGET" --next "$STEP_TARGET" --reason auto-fallback --body "$TMP_BODY" >/dev/null 2>&1 || true
  rm -f "$TMP_BODY" 2>/dev/null || true
else
  bash "$STATE_SH" handoff write "$FEATURE" --step "$STEP_TARGET" --next "$STEP_TARGET" --reason auto-fallback --body - >/dev/null 2>&1 <<EOF || true
## Done this session
- State snapshot updated at stop boundary (no narrative handoff written)
## Next action
/${STEP_TARGET}
## Read first
- \`devflow/features/${FEATURE}/plan.md\`
EOF
fi

exit 0
