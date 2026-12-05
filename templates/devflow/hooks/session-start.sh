#!/bin/bash
# dev-flow session start hook
# Injects pipeline orientation into every new session.
# Active project with known next_step in state → compact pointer (~150 tokens).
# Active project without usable state → full orientation decision tree.
# Inactive project → one-line pointer.
# Output: lib/emit.sh df_context (SessionStart additionalContext on Claude Code).

COMPACT_MODE=false
[ "${1:-}" = "--compact" ] && COMPACT_MODE=true

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(dirname "$SCRIPT_DIR")"
META_SKILL="${DEVFLOW_META_SKILL:-$PLUGIN_ROOT/references/orientation.md}"

. "$SCRIPT_DIR/lib/payload.sh"
. "$SCRIPT_DIR/lib/emit.sh"

if ! df_read_input; then
  # No jq: plain stdout is still added as context on SessionStart (Claude Code)
  echo "dev-flow: jq required for session-start hook but not found. Install jq (brew install jq) to enable pipeline orientation. Skills remain available individually."
  exit 0
fi
DF_EVENT="${DF_EVENT:-SessionStart}"
if [ -n "${DF_RAW:-}" ]; then
  [ "$(printf '%s' "$DF_RAW" | jq -r '.source // empty' 2>/dev/null)" = "compact" ] && COMPACT_MODE=true
fi

AGY_ROOT_HINT=""
if [ "$DF_HOST" = "antigravity" ]; then
  AGY_ROOT_HINT="
Plugin root (\${DEVFLOW_PLUGIN_ROOT}): $PLUGIN_ROOT — expand \${DEVFLOW_PLUGIN_ROOT}/ to this directory when reading or executing plugin files."
fi

WORKSPACE_ROOT="$DF_WORKSPACE"
# Project config lives in the consumer repo (written by devflow.setup), never in
# the plugin dir — the plugin's config.md is an unconfigured template.
CONFIG_FILE="${DEVFLOW_CONFIG_FILE:-$WORKSPACE_ROOT/devflow/config.md}"
STATE_FILE="${DEVFLOW_STATE_FILE:-$WORKSPACE_ROOT/.devflow-state.json}"

# Only a consumer project actively using devflow gets orientation injected
# (IMPORTANT priority). Signal: a devflow/ dir, a state file, or a config.md
# already configured (no [TODO placeholders). Otherwise this is just a
# project with the plugin installed but not yet in use — a short INFO
# pointer avoids paying for orientation content every session for nothing.
PROJECT_ACTIVE=false
if [ -d "$WORKSPACE_ROOT/devflow" ] || [ -f "$STATE_FILE" ]; then
  PROJECT_ACTIVE=true
elif [ -f "$CONFIG_FILE" ] && ! grep -q "\[TODO" "$CONFIG_FILE"; then
  PROJECT_ACTIVE=true
elif [ -f "$WORKSPACE_ROOT/constitution.md" ] || [ -f "$WORKSPACE_ROOT/REGISTRY.md" ] || [ -f "$WORKSPACE_ROOT/docs/product.md" ] || [ -d "$WORKSPACE_ROOT/docs/adr" ] || [ -f "$WORKSPACE_ROOT/.devflow/config.md" ]; then
  PROJECT_ACTIVE=true
fi

if [ "$PROJECT_ACTIVE" != true ]; then
  df_context "dev-flow available but not set up in this project. Run /devflow.setup to start a spec-driven pipeline.${AGY_ROOT_HINT}"
  exit 0
fi

# Preflight: warn if config.md is unconfigured or layout version < 3 (shared by both branches)
CONFIG_WARN=""
if [ -f "$CONFIG_FILE" ] && grep -q "\[TODO" "$CONFIG_FILE"; then
  CONFIG_WARN="

---
⚠️  devflow not configured: run /devflow.setup before any pipeline command.
Adapter is not set — config.md still has placeholder values."
elif [ -f "$CONFIG_FILE" ]; then
  LAYOUT_VER=$(sed -nE 's/^\*\*Layout version:\*\*[[:space:]]*([0-9]+).*/\1/p' "$CONFIG_FILE" | head -1)
  if [ -z "$LAYOUT_VER" ] || [ "$LAYOUT_VER" -lt 3 ] 2>/dev/null; then
    CONFIG_WARN="

---
⚠️  Obsolete DevFlow layout (expected Layout version: 3) → run /devflow.setup to upgrade (legacy 2.x paths are unsupported)."
  fi
elif [ -f "$WORKSPACE_ROOT/constitution.md" ] || [ -f "$WORKSPACE_ROOT/REGISTRY.md" ] || [ -f "$WORKSPACE_ROOT/docs/product.md" ] || [ -d "$WORKSPACE_ROOT/docs/adr" ] || [ -f "$WORKSPACE_ROOT/.devflow/config.md" ]; then
  CONFIG_WARN="

---
⚠️  Obsolete DevFlow layout (legacy 2.x files detected) → run /devflow.setup to upgrade (legacy paths are unsupported)."
fi

# Read pipeline state (consumer project cwd)
NEXT_STEP=""
FEATURE=""
if [ -f "$STATE_FILE" ]; then
  NEXT_STEP=$(jq -r '.next_step // empty' "$STATE_FILE" 2>/dev/null) || NEXT_STEP=""
  FEATURE=$(jq -r '.feature // .active_feature // empty' "$STATE_FILE" 2>/dev/null) || FEATURE=""
fi

# ── Compact branch: state already names the entry point ──────────────────────
# The full decision tree is redundant when next_step is a known pipeline step.
KNOWN_STEP=false
case "$NEXT_STEP" in
  devflow.discover|devflow.setup|devflow.task|devflow.blueprint|devflow.plan| \
  devflow.implement|devflow.test|devflow.ship| \
  devflow.pr|devflow.resume|devflow.backprop|devflow.run)
    KNOWN_STEP=true
    ;;
esac

if [ "$KNOWN_STEP" = true ]; then
  FEATURE_LABEL=""
  if [ -n "$FEATURE" ]; then
    FEATURE_LABEL=" (feature: $FEATURE)"
  fi
  # Slash form per host (skills are the commands): /devflow:<step> on Claude
  # Code, /devflow-<step> on Antigravity. The build rewrites literal names, not
  # this one, which comes from the state file.
  if [ "$DF_HOST" = "antigravity" ]; then RUN="/devflow-${NEXT_STEP#devflow.}"; else RUN="/devflow:${NEXT_STEP#devflow.}"; fi
  COMPACT_NOTE=""
  if [ "$COMPACT_MODE" = true ] && [ -f "$STATE_FILE" ]; then
    P_STATUS=$(jq -r '.plan_status // empty' "$STATE_FILE" 2>/dev/null || true)
    P_DONE=$(jq -r '.progress.done // empty' "$STATE_FILE" 2>/dev/null || true)
    P_TOT=$(jq -r '.progress.total // empty' "$STATE_FILE" 2>/dev/null || true)
    P_PEND=$(jq -r '(.pending_files // [])[:5] | join(", ")' "$STATE_FILE" 2>/dev/null || true)
    COMPACT_NOTE=" [post-compaction restored: status=${P_STATUS:-unknown}"
    [ -n "$P_DONE" ] && [ -n "$P_TOT" ] && COMPACT_NOTE="${COMPACT_NOTE}, progress=${P_DONE}/${P_TOT}"
    [ -n "$P_PEND" ] && COMPACT_NOTE="${COMPACT_NOTE}, next files: ${P_PEND}"
    COMPACT_NOTE="${COMPACT_NOTE}]"
    if [ -n "$FEATURE" ] && [ -f "$WORKSPACE_ROOT/devflow/features/$FEATURE/handoff.md" ] && grep -qE '^\*\*Consumed:\*\*[[:space:]]*—' "$WORKSPACE_ROOT/devflow/features/$FEATURE/handoff.md" 2>/dev/null; then
      COMPACT_NOTE="${COMPACT_NOTE} Unconsumed handoff.md present — run /devflow.resume."
    fi
  fi
  MSG="dev-flow active$FEATURE_LABEL.${COMPACT_NOTE} Next step: $NEXT_STEP — run $RUN, or /devflow.resume to re-orient after an interruption.
User orchestrates; only ship/run/auto/hotfix chain other steps. Full orientation: $PLUGIN_ROOT/references/orientation.md.$CONFIG_WARN${AGY_ROOT_HINT}"
  df_context "$MSG"
  exit 0
fi

# ── Full branch: no state, or next_step empty/unknown/unparsable ─────────────
if [ -f "$META_SKILL" ]; then
  CONTENT=$(cat "$META_SKILL")

  BASE_MSG="dev-flow loaded. Use the decision tree below to find correct pipeline entry point.

$CONTENT"

  df_context "${BASE_MSG}${CONFIG_WARN}${AGY_ROOT_HINT}"
else
  df_context "dev-flow: orientation reference not found. Run devflow.setup if this is a new project.${AGY_ROOT_HINT}"
fi
