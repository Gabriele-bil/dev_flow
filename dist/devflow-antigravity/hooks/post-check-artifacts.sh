#!/bin/bash
# PostToolUse async hook: runs deterministic check-*.sh validators when task.md,
# plan.md, or source files under an implementing plan are written/edited.
# Never blocks or crashes the session (no set -e).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
df_is_edit || exit 0

FILE_PATH="$DF_FILE"
[ -n "$FILE_PATH" ] || exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
PLUGIN_ROOT="$(cd "$HOOK_DIR/.." && pwd)"
[ -d "$WORKSPACE_ROOT" ] && cd "$WORKSPACE_ROOT" || exit 0

CHECK_NAME=""
OUT=""
RC=0

if echo "$FILE_PATH" | grep -qE 'devflow/features/[0-9]{3}_[^/]+/task\.md$'; then
  CHECK_NAME="check-task"
  CHK="$PLUGIN_ROOT/skills/devflow-task/scripts/check-task.md.sh"
  [ -x "$CHK" ] && OUT=$(bash "$CHK" "$FILE_PATH" 2>&1) || RC=$?
elif echo "$FILE_PATH" | grep -qE 'devflow/features/[0-9]{3}_[^/]+/plan\.md$'; then
  CHECK_NAME="check-plan"
  CHK="$PLUGIN_ROOT/skills/devflow-plan/scripts/check-plan.sh"
  [ -x "$CHK" ] && OUT=$(bash "$CHK" "$FILE_PATH" 2>&1) || RC=$?
else
  # Scope check only for source files: skip DevFlow artifacts and docs by their
  # workspace-relative prefix (same convention as pre-scope-guard.sh), so names
  # that merely start with "devflow"/"docs" (src/docsearch.ts, a devflow-app/
  # workspace) are still checked.
  REL_PATH="$(df_rel_path "$FILE_PATH")"
  REL_PATH="${REL_PATH#./}"
  case "$REL_PATH" in
    devflow/*|docs/*|.devflow*) STATE_SH="" ;;
    *) STATE_SH="$PLUGIN_ROOT/scripts/devflow-state.sh" ;;
  esac
  # Only check scope when an implementing plan is active
  if [ -n "$STATE_SH" ] && [ -f "$STATE_SH" ]; then
    FEAT=$(bash "$STATE_SH" resolve 2>/dev/null || true)
    PLAN_FILE="devflow/features/$FEAT/plan.md"
    if [ -n "$FEAT" ] && [ -f "$PLAN_FILE" ]; then
      PSTAT=$(grep -m1 '^\*\*Status:\*\*' "$PLAN_FILE" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r' || true)
      if [ "$PSTAT" = "implementing" ]; then
        CHECK_NAME="check-scope"
        CHK="$PLUGIN_ROOT/skills/devflow-implement/scripts/check-scope.sh"
        [ -x "$CHK" ] && OUT=$(bash "$CHK" "$PLAN_FILE" 2>&1) || RC=$?
      fi
    fi
  fi
fi

if [ -n "$CHECK_NAME" ]; then
  TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
  ROW=$(jq -cn --arg ts "$TS" --arg chk "$CHECK_NAME" --arg file "$FILE_PATH" --argjson rc "$RC" \
    '{schema: 2, ts: $ts, check: $chk, file: $file, exit_code: $rc}' 2>/dev/null || true)
  [ -n "$ROW" ] && df_metric checks "$ROW"
  if [ "$RC" -ne 0 ] && [ -n "$OUT" ]; then
    SUMMARY=$(printf '%s\n' "$OUT" | head -5 | tr '\n' '; ')
    df_context "$CHECK_NAME flagged: $SUMMARY"
  fi
fi

exit 0
