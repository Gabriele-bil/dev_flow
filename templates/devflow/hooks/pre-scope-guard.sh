#!/usr/bin/env bash
# pre-scope-guard.sh
# PreToolUse scope hook: checks whether a file being written/edited during
# devflow.implement is listed in the active plan.md File List / Traceability.
# Emits a non-blocking additionalContext reminder when touching an unlisted file
# so the agent either stays in lane or logs the deviation in plan.md.
# Hard-blocks (df_deny) only in two ADR 0034 cases: test-author reading a file
# listed in .test-barrier.paths, and edits to test-author-owned tests in run mode.
#
# Triggered by: Write|Edit|MultiEdit and Read (Claude Code), file write/read tools (Antigravity CLI)
# Input: host payload, parsed by lib/payload.sh (DF_FILE)
# Output: lib/emit.sh df_context (additionalContext) or df_deny
# Always exits 0.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
FILE_PATH="$DF_FILE"
[[ -z "$FILE_PATH" ]] && exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
REL_PATH="${FILE_PATH#"$WORKSPACE_ROOT/"}"
REL_PATH="${REL_PATH#./}"
BASENAME="$(basename "$FILE_PATH")"

# ADR 0034 / Doc 19 Level 3 best-effort: block test-author Read on protected impl paths
# only when the host payload explicitly identifies DF_AGENT_TYPE == "test-author".
if [[ "$DF_TOOL" == "read" ]]; then
  [[ "$DF_AGENT_TYPE" == "test-author" ]] || exit 0
  _st="${DEVFLOW_STATE_FILE:-$WORKSPACE_ROOT/.devflow-state.json}"
  _fdir=""
  if [[ -f "$_st" ]]; then
    _fp="$(jq -r '.feature_path // empty' "$_st" 2>/dev/null || true)"
    _fn="$(jq -r '.feature // .active_feature // empty' "$_st" 2>/dev/null || true)"
    if [[ -n "$_fp" && -d "$WORKSPACE_ROOT/$_fp" ]]; then
      _fdir="$WORKSPACE_ROOT/$_fp"
    elif [[ -n "$_fn" && -d "$WORKSPACE_ROOT/devflow/features/$_fn" ]]; then
      _fdir="$WORKSPACE_ROOT/devflow/features/$_fn"
    fi
  fi
  if [[ -z "$_fdir" && -x "$HOOK_DIR/../scripts/devflow-state.sh" && -d "$WORKSPACE_ROOT/devflow/features" ]]; then
    _rf="$(DEVFLOW_STATE_FILE="$_st" bash "$HOOK_DIR/../scripts/devflow-state.sh" resolve 2>/dev/null || true)"
    [[ -n "$_rf" && -d "$WORKSPACE_ROOT/devflow/features/$_rf" ]] && _fdir="$WORKSPACE_ROOT/devflow/features/$_rf"
  fi
  if [[ -n "$_fdir" && -s "$_fdir/.test-barrier.paths" ]] && grep -qxF "$REL_PATH" "$_fdir/.test-barrier.paths" 2>/dev/null; then
    df_deny "Blocked (ADR 0034): test-author cannot read protected implementation file '${REL_PATH}'. Use .devflow-test-brief.md and Slice 1 contracts."
  fi
  exit 0
fi

# Skip DevFlow artifacts and allowed root/app docs (D1)
case "$REL_PATH" in
  devflow/*|.devflow*|AGENTS.md|README.md|CHANGELOG.md|LICENSE|CONTRIBUTING.md|DESIGN.md|PRODUCT.md|ARCHITECTURE.md|*/DESIGN.md|*/PRODUCT.md|*/ARCHITECTURE.md)
    exit 0
    ;;
esac
case "$BASENAME" in
  .checkpoint.json|handoff.md|plan.md|task.md|verification.md|data-model.md)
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

# ADR 0034: protect test-author owned test files during implement / implement --fix
FEATURE_DIR="$(dirname "$PLAN_FILE")"
IS_TEST_OWNED=false
if [[ -f "$FEATURE_DIR/.test-owned" ]] && grep -qxF "$REL_PATH" "$FEATURE_DIR/.test-owned" 2>/dev/null; then
  IS_TEST_OWNED=true
elif [[ -f "$FEATURE_DIR/.checkpoint.json" ]] && command -v jq >/dev/null 2>&1; then
  if jq -e --arg p "$REL_PATH" '(.test_author_files // []) | index($p) != null' "$FEATURE_DIR/.checkpoint.json" >/dev/null 2>&1; then
    IS_TEST_OWNED=true
  fi
fi

if [[ "$IS_TEST_OWNED" == true ]]; then
  if [[ -f "$WORKSPACE_ROOT/.devflow-run.json" ]]; then
    df_deny "Blocked (ADR 0034): '${REL_PATH}' is owned by test-author. Do not alter failing tests during implement --fix; arbitrate code vs test vs spec."
  else
    df_context "⚠️ Test Ownership Guard (ADR 0034): '${REL_PATH}' was authored by test-author. Do not rewrite failing assertions to pass — arbitrate code vs test vs spec first."
  fi
  exit 0
fi

# Non-owned test files remain exempt during general implementation
case "$REL_PATH" in
  test/*|tests/*|e2e/*|integration_test/*|.maestro/*)
    exit 0
    ;;
esac
case "$BASENAME" in
  *.test.*|*.spec.*|*_test.*)
    exit 0
    ;;
esac

# Check if relative path or basename is referenced in plan.md
if grep -qF "$REL_PATH" "$PLAN_FILE" 2>/dev/null || grep -qF "$BASENAME" "$PLAN_FILE" 2>/dev/null; then
  exit 0
fi

WARN_MSG="⚠️ Scope Guard (soft warn): '${REL_PATH}' is not listed in active plan.md (${PLAN_FILE#"$WORKSPACE_ROOT/"}).
• If this file is Out of Scope for the current slice/lane, revert or avoid editing it.
• If this edit is required, record it in plan.md under '## Deviations' to preserve traceability."

df_context "$WARN_MSG"
exit 0
