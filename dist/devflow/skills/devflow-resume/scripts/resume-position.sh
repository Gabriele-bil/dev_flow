#!/usr/bin/env bash
# resume-position.sh — Collect resume position (checkpoint, handoff, drift, first pending entry) in JSON
# Usage: bash resume-position.sh [feature]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: resume-position.sh [feature]
Prints a single JSON object summarizing checkpoint, handoff.md, state drift, and first [pending] File List entry.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq required" >&2; exit 2; }

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"

FEAT="${1:-}"
[ -n "$FEAT" ] || FEAT=$(bash "$DEVFLOW_STATE" resolve 2>/dev/null || true)
[ -n "$FEAT" ] || { echo '{"error":"no active feature resolved"}'; exit 1; }

FDIR="devflow/features/$FEAT"
PLAN="$FDIR/plan.md"
CKPT="$FDIR/.checkpoint.json"
HANDOFF="$FDIR/handoff.md"

CKPT_PRESENT=false
CKPT_JSON="null"
if [ -f "$CKPT" ]; then
  CKPT_PRESENT=true
  CKPT_JSON=$(cat "$CKPT" 2>/dev/null || echo "null")
fi

HANDOFF_PRESENT=false
[ -f "$HANDOFF" ] && HANDOFF_PRESENT=true

DRIFT=$(bash "$DEVFLOW_STATE" drift "$FEAT" 2>/dev/null || echo "none")
FIRST_PENDING=""
PLAN_STATUS=""
if [ -f "$PLAN" ]; then
  PLAN_STATUS=$(grep -m1 '^\*\*Status:\*\*' "$PLAN" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r' || true)
  FIRST_PENDING=$(grep -m1 -E '^### [0-9]+\..*\[pending\]' "$PLAN" 2>/dev/null | sed 's/^### //' || true)
fi

jq -n \
  --arg f "$FEAT" --arg ps "$PLAN_STATUS" --arg fp "$FIRST_PENDING" \
  --arg dr "$DRIFT" --argjson hp "$HANDOFF_PRESENT" \
  --argjson cp "$CKPT_PRESENT" --argjson ck "$CKPT_JSON" \
  '{feature: $f, plan_status: $ps, first_pending_entry: $fp, handoff_present: $hp, checkpoint_present: $cp, checkpoint: $ck, drift: $dr}'
