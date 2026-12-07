#!/usr/bin/env bash
# status-json.sh — Machine-readable pipeline status emitter for devflow.status --json
# Usage:
#   bash status-json.sh [feature]
#   bash status-json.sh --learnings
#   bash status-json.sh --help
# Exit codes (JSON mode): 0 = healthy, 1 = no-pipeline, 2 = inconsistent state.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"

usage() {
  cat <<'EOF'
Usage: status-json.sh [feature] | --learnings | --help
  [feature]    Emit JSON status (schema_version 1) for active or named feature.
  --learnings  Print one-line learnings/instincts summary when store files exist.
  -h, --help   Show this help.
EOF
}

case "${1:-}" in
  -h|--help)
    usage
    exit 0
    ;;
  --learnings)
    [ -f .devflow-learnings.jsonl ] || [ -f .devflow-instincts.yaml ] || exit 0
    n=0
    m=0
    if command -v jq >/dev/null 2>&1 && [ -f .devflow-learnings.jsonl ]; then
      n=$(jq -s 'length' .devflow-learnings.jsonl 2>/dev/null || echo 0)
    fi
    if command -v yq >/dev/null 2>&1 && [ -f .devflow-instincts.yaml ]; then
      m=$(yq '[.instincts[]? | select(.contested == true)] | length' .devflow-instincts.yaml 2>/dev/null || echo 0)
    fi
    echo "Learnings:   $n auto-detected (retry loops etc.) · $m contested instincts — see devflow.learn list"
    exit 0
    ;;
esac

command -v jq >/dev/null 2>&1 || {
  echo '{"schema_version":1,"health":"no-pipeline","error":"jq missing"}'
  exit 1
}
[ -f devflow/config.md ] || {
  jq -n '{schema_version:1, health:"no-pipeline"}'
  exit 1
}
if ! bash "$DEVFLOW_STATE" check-layout >/dev/null 2>&1; then
  jq -n '{schema_version:1, health:"inconsistent", error:"obsolete DevFlow layout — run /devflow-setup"}'
  exit 2
fi

IS_MONOREPO=false
grep -q '^## Apps' devflow/config.md 2>/dev/null && IS_MONOREPO=true

ADAPTER=$(grep -m1 '^\*\*Adapter:\*\*' devflow/config.md 2>/dev/null | sed 's/^\*\*Adapter:\*\*[[:space:]]*//' | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
[ -z "$ADAPTER" ] && ADAPTER="unknown"

FEATURE=$(bash "$DEVFLOW_STATE" resolve "${1:-}" 2>/dev/null || true)
PLAN_FILE="devflow/features/$FEATURE/plan.md"
if [ -z "$FEATURE" ] || [ ! -f "$PLAN_FILE" ]; then
  jq -n --arg a "$ADAPTER" '{schema_version:1, adapter:$a, health:"no-pipeline"}'
  exit 1
fi

APP=""
if [ "$IS_MONOREPO" = true ]; then
  APP=$(grep -m1 '^\*\*App:\*\*' "$PLAN_FILE" 2>/dev/null | sed 's/^\*\*App:\*\*[[:space:]]*//' | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
  if [ -n "$APP" ]; then
    ADAPTER=$(awk -F'|' -v app="$APP" '{gsub(/^[ \t]+|[ \t]+$/, "", $2); gsub(/^[ \t]+|[ \t]+$/, "", $4); if ($2 == app) { print $4; exit }}' devflow/config.md || true)
    [ -z "$ADAPTER" ] && ADAPTER="unknown"
  else
    ADAPTER="unknown"
  fi
fi

PLAN_STATUS=$(grep -m1 '^\*\*Status:\*\*' "$PLAN_FILE" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
COMPLEXITY=$(grep -m1 '^\*\*Complexity:\*\*' "$PLAN_FILE" 2>/dev/null | grep -oE 'quick|standard|thorough' | head -1 || true)
[ -z "$COMPLEXITY" ] && COMPLEXITY="standard"

DONE=$(grep -cE '^###.*\[done\]' "$PLAN_FILE" 2>/dev/null || true)
DONE=$(echo "$DONE" | tr -d '[:space:]')
[ -z "$DONE" ] && DONE=0
PENDING=$(grep -cE '^###.*\[pending\]' "$PLAN_FILE" 2>/dev/null || true)
PENDING=$(echo "$PENDING" | tr -d '[:space:]')
[ -z "$PENDING" ] && PENDING=0
PENDING_JSON=$({ grep -E '^###.*\[pending\]' "$PLAN_FILE" 2>/dev/null || true; } | { grep -oE '`[^`]+`' 2>/dev/null || true; } | tr -d '`' | jq -Rn '[inputs | select(length > 0)]' 2>/dev/null || echo "[]")

# Status -> next_step (keep in sync with state-machine.md)
case "$PLAN_STATUS" in
  ready|implementing) NEXT="devflow.implement" ;;
  implemented)        NEXT="devflow.test"      ;;
  beautified)         NEXT="devflow.test"      ;;
  tested)             NEXT="devflow.ship"      ;;
  shipped)            NEXT="devflow.pr"        ;;
  pr-opened)          NEXT="devflow.task"      ;;
  blocked)            NEXT="devflow.resume"    ;;
  *)                  NEXT="unknown"           ;;
esac

HEALTH="healthy"
EXIT=0
[ "$NEXT" = "unknown" ] && { HEALTH="inconsistent"; EXIT=2; }
case "$PLAN_STATUS" in
  implemented|beautified|tested|shipped|pr-opened)
    [ "$PENDING" -gt 0 ] && { HEALTH="inconsistent"; EXIT=2; }
    ;;
esac

CKPT=false
[ -f "devflow/features/$FEATURE/.checkpoint.json" ] && CKPT=true

DRIFT=false
STATE_STATUS=""
if [ -f .devflow-state.json ]; then
  STATE_STATUS=$(jq -r '.plan_status // empty' .devflow-state.json 2>/dev/null || true)
fi
[ -n "$STATE_STATUS" ] && [ "$STATE_STATUS" != "$PLAN_STATUS" ] && DRIFT=true

QUARANTINE_CNT=0
if [ -f devflow/test-quarantine.md ]; then
  QUARANTINE_CNT=$(grep -cE '^(\|[^-]|-[[:space:]]+[^[:space:]])' devflow/test-quarantine.md 2>/dev/null || true)
  QUARANTINE_CNT=$(echo "$QUARANTINE_CNT" | tr -d '[:space:]')
  [ -z "$QUARANTINE_CNT" ] && QUARANTINE_CNT=0
fi

jq -n \
  --arg a "$ADAPTER" --arg app "$APP" --arg f "$FEATURE" --arg p "$PLAN_FILE" \
  --arg s "$PLAN_STATUS" --arg n "$NEXT" --arg c "$COMPLEXITY" --arg h "$HEALTH" \
  --argjson done "$DONE" --argjson pending "$PENDING" --argjson pf "$PENDING_JSON" \
  --argjson ckpt "$CKPT" --argjson drift "$DRIFT" --argjson qcnt "$QUARANTINE_CNT" \
  '{schema_version: 1, generated_at: (now | todate), adapter: $a, app: $app, feature: $f,
    plan_path: $p, plan_status: $s, next_step: $n, complexity: $c,
    progress: {done: $done, pending: $pending, total: ($done + $pending)},
    pending_files: $pf, checkpoint_present: $ckpt, state_drift: $drift,
    quarantined_tests: $qcnt, health: $h}'
exit $EXIT
