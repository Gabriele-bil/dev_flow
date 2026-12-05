#!/usr/bin/env bash
# test-post-check-artifacts.sh — Behavioral tests for hooks/post-check-artifacts.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
HOOK_SH="$SCRIPT_DIR/../post-check-artifacts.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

setup() { T=$(mktemp -d); mkdir -p "$T/devflow/features/001_demo"; }
teardown() { rm -rf "$T"; }

echo "── post-check-artifacts.sh ─────────────────────────────"

# T1: invalid task.md triggers check-task context + metric row
setup
cat > "$T/devflow/features/001_demo/task.md" <<'EOF'
# Task - Broken
Only a stub.
EOF
PAYLOAD=$(jq -cn --arg cwd "$T" --arg fp "$T/devflow/features/001_demo/task.md" \
  '{hook_event_name:"PostToolUse", tool_name:"Write", cwd:$cwd, tool_input:{file_path:$fp}}')
out=$(printf '%s' "$PAYLOAD" | DEVFLOW_METRICS_DIR="$T/.devflow-metrics" bash "$HOOK_SH")
if printf '%s' "$out" | grep -qF "check-task flagged"; then
  pass "T1a: emits check-task context on broken task.md"
else
  fail "T1a: output" "$out"
fi
if [ -f "$T/.devflow-metrics/checks.jsonl" ] && grep -qF '"check":"check-task"' "$T/.devflow-metrics/checks.jsonl"; then
  pass "T1b: records checks.jsonl metric row"
else
  fail "T1b: missing checks.jsonl" ""
fi
teardown

# T2: non-devflow write without active implementing plan exits 0 silently
setup
echo "x" > "$T/foo.ts"
PAYLOAD=$(jq -cn --arg cwd "$T" --arg fp "$T/foo.ts" \
  '{hook_event_name:"PostToolUse", tool_name:"Write", cwd:$cwd, tool_input:{file_path:$fp}}')
out=$(printf '%s' "$PAYLOAD" | DEVFLOW_METRICS_DIR="$T/.devflow-metrics" bash "$HOOK_SH")
if [ -z "$out" ]; then pass "T2: silent when no active implementing plan"; else fail "T2" "$out"; fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
