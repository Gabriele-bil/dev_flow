#!/usr/bin/env bash
# test-post-check-artifacts.sh — Behavioral tests for hooks/post-check-artifacts.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$SCRIPT_DIR/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
HOOK_SH="$SCRIPT_DIR/../post-check-artifacts.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

setup() { T=$(mktemp -d); mkdir -p "$T/devflow/features/001_demo"; df_fixture_project "$T"; }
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
if grep -qF "check-task flagged" <<< "$out"; then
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

# T3: workspace and file names that merely start with devflow/docs still get the
# scope check (path filter is workspace-relative and exact-prefix)
T=$(mktemp -d); T=$(cd "$T" && pwd -P); W="$T/devflow-app"
mkdir -p "$W/devflow/features/001_demo" "$W/src" "$W/docs"
df_fixture_project "$W"
printf '# Plan - Demo\n\n**Status:** implementing\n\n## File List\n\n### 001. `src/a.ts` - create [pending]\n' \
  > "$W/devflow/features/001_demo/plan.md"
echo "x" > "$W/src/docsearch.ts"
PAYLOAD=$(jq -cn --arg cwd "$W" --arg fp "$W/src/docsearch.ts" \
  '{hook_event_name:"PostToolUse", tool_name:"Write", cwd:$cwd, tool_input:{file_path:$fp}}')
printf '%s' "$PAYLOAD" | DEVFLOW_METRICS_DIR="$W/.devflow-metrics" bash "$HOOK_SH" >/dev/null
if grep -qF '"check":"check-scope"' "$W/.devflow-metrics/checks.jsonl" 2>/dev/null; then
  pass "T3a: src/docsearch.ts in a devflow-* workspace runs check-scope"
else
  fail "T3a: check-scope not run" "$(cat "$W/.devflow-metrics/checks.jsonl" 2>/dev/null)"
fi
rm -f "$W/.devflow-metrics/checks.jsonl"
echo "x" > "$W/docs/guide.md"
PAYLOAD=$(jq -cn --arg cwd "$W" --arg fp "$W/docs/guide.md" \
  '{hook_event_name:"PostToolUse", tool_name:"Write", cwd:$cwd, tool_input:{file_path:$fp}}')
printf '%s' "$PAYLOAD" | DEVFLOW_METRICS_DIR="$W/.devflow-metrics" bash "$HOOK_SH" >/dev/null
if ! grep -qF '"check":"check-scope"' "$W/.devflow-metrics/checks.jsonl" 2>/dev/null; then
  pass "T3b: docs/ stays excluded"
else
  fail "T3b: docs/guide.md was scope-checked" ""
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
