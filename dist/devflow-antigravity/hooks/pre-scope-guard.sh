#!/usr/bin/env bash
# pre-scope-guard.sh
# PreToolUse soft-warning hook: checks whether a file being written/edited during
# devflow.implement is listed in the active plan.md File List / Traceability.
# Emits a non-blocking additionalContext reminder when touching an unlisted file
# so the agent either stays in lane or logs the deviation in plan.md.
#
# Triggered by: Write|Edit|MultiEdit (Claude Code), file-write tools (Antigravity CLI)
# Input: host payload, parsed by lib/payload.sh (DF_FILE)
# Output: lib/emit.sh df_context (additionalContext on Claude Code)
# Always exits 0 (soft warn only, never hard-blocks).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
FILE_PATH="$DF_FILE"
[[ -z "$FILE_PATH" ]] && exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
REL_PATH="${FILE_PATH#"$WORKSPACE_ROOT/"}"
BASENAME="$(basename "$FILE_PATH")"

# Skip DevFlow artifacts, allowed root/app docs, and test files (D1)
case "$REL_PATH" in
  devflow/*|.devflow*|AGENTS.md|README.md|CHANGELOG.md|LICENSE|CONTRIBUTING.md|DESIGN.md|PRODUCT.md|ARCHITECTURE.md|*/DESIGN.md|*/PRODUCT.md|*/ARCHITECTURE.md|test/*|tests/*|e2e/*|integration_test/*|.maestro/*)
    exit 0
    ;;
esac
case "$BASENAME" in
  *.test.*|*.spec.*|*_test.*|.checkpoint.json|handoff.md|plan.md|task.md|verification.md|data-model.md)
    exit 0
    ;;
esac

# Resolve active plan.md (state first, then devflow-state.sh resolve → lowest open NNN)
PLAN_FILE=""
STATE_FILE="${DEVFLOW_STATE_FILE:-$WORKSPACE_ROOT/.devflow-state.json}"
if [[ -f "$STATE_FILE" ]]; then
  FEATURE_PATH="$(jq -r '.feature_path // empty' "$STATE_FILE" 2>/dev/null || true)"
  FN="$(jq -r '.feature // .active_feature // empty' "$STATE_FILE" 2>/dev/null || true)"
  if [[ -n "$FEATURE_PATH" && -f "$WORKSPACE_ROOT/$FEATURE_PATH/plan.md" ]]; then
    PLAN_FILE="$WORKSPACE_ROOT/$FEATURE_PATH/plan.md"
  elif [[ -n "$FN" && -f "$WORKSPACE_ROOT/devflow/features/$FN/plan.md" ]]; then
    PLAN_FILE="$WORKSPACE_ROOT/devflow/features/$FN/plan.md"
  fi
fi

if [[ -z "$PLAN_FILE" && -x "$HOOK_DIR/../scripts/devflow-state.sh" && -d "$WORKSPACE_ROOT/devflow/features" ]]; then
  RF="$(DEVFLOW_STATE_FILE="$STATE_FILE" bash "$HOOK_DIR/../scripts/devflow-state.sh" resolve 2>/dev/null || true)"
  [[ -n "$RF" && -f "$WORKSPACE_ROOT/devflow/features/$RF/plan.md" ]] && PLAN_FILE="$WORKSPACE_ROOT/devflow/features/$RF/plan.md"
fi

if [[ -z "$PLAN_FILE" && -d "$WORKSPACE_ROOT/devflow/features" ]]; then
  PLAN_FILE="$(find "$WORKSPACE_ROOT/devflow/features" -maxdepth 2 -name "plan.md" -type f 2>/dev/null | sort | head -n 1 || true)"
fi

[[ -z "$PLAN_FILE" || ! -f "$PLAN_FILE" ]] && exit 0

# Only enforce during active implementation (Status: implementing)
if ! grep -qE '^\*\*Status:\*\*[[:space:]]*implementing' "$PLAN_FILE" 2>/dev/null; then
  exit 0
fi

# Check if relative path or basename is referenced in plan.md
if grep -qF "$REL_PATH" "$PLAN_FILE" 2>/dev/null || grep -qF "$BASENAME" "$PLAN_FILE" 2>/dev/null; then
  exit 0
fi

WARN_MSG="⚠️ Scope Guard (soft warn): '${REL_PATH}' is not listed in active plan.md (${PLAN_FILE#"$WORKSPACE_ROOT/"}).
• If this file is Out of Scope for the current slice/lane, revert or avoid editing it.
• If this edit is required, record it in plan.md under '## Deviations' to preserve traceability."

df_context "$WARN_MSG"
exit 0
