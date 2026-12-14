#!/bin/bash
# test-post-task-create.sh — Unit tests for post-task-create.sh feature numbering
# Usage: bash templates/devflow/hooks/tests/test-post-task-create.sh
# Exit code: 0 = all pass, non-zero = failure

set -euo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/post-task-create.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
PASS=0
FAIL=0
ERRORS=()

tmpdir() {
  local d; d=$(mktemp -d 2>/dev/null || mktemp -d -t devflow-test)
  df_fixture_project "$d"
  printf '%s\n' "$d"
}

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $label"); echo "  FAIL: $label"
  fi
}

run_hook() {
  local workdir="$1" file_path="$2"
  local payload
  payload=$(jq -cn --arg fp "$file_path" '{tool_use: {input: {file_path: $fp}}}')
  (cd "$workdir" && printf '%s' "$payload" | bash "$HOOK") || true
}

echo "=== test-post-task-create.sh ==="
echo ""

# T1: task.md write updates next_feature_number
echo "--- T1: counter from task.md path ---"
D=$(tmpdir)
run_hook "$D" "devflow/features/007_user-profile/task.md"
got=$(jq -r '.next_feature_number // empty' "$D/.devflow-state.json" 2>/dev/null)
[ "$got" = "8" ] \
  && assert "next_feature_number is 008" pass \
  || assert "next_feature_number is 008 (got '$got')" fail
rm -rf "$D"

# T2: non-matching path → no state file
echo "--- T2: non-task writes ignored ---"
D=$(tmpdir)
run_hook "$D" "lib/main.dart"
[ ! -f "$D/.devflow-state.json" ] \
  && assert "no state file for source write" pass \
  || assert "no state file for source write" fail
run_hook "$D" "devflow/features/007_user-profile/plan.md"
[ ! -f "$D/.devflow-state.json" ] \
  && assert "no state file for plan.md write" pass \
  || assert "no state file for plan.md write" fail
rm -rf "$D"

# T3: existing state fields preserved on merge
echo "--- T3: merge preserves existing fields ---"
D=$(tmpdir)
printf '{"feature":"003_older","plan_status":"tested"}' > "$D/.devflow-state.json"
run_hook "$D" "devflow/features/004_newer/task.md"
feature=$(jq -r '.feature // empty' "$D/.devflow-state.json" 2>/dev/null)
next=$(jq -r '.next_feature_number // empty' "$D/.devflow-state.json" 2>/dev/null)
[ "$feature" = "003_older" ] \
  && assert "existing feature field preserved" pass \
  || assert "existing feature field preserved (got '$feature')" fail
[ "$next" = "5" ] \
  && assert "next_feature_number merged as 005" pass \
  || assert "next_feature_number merged as 005 (got '$next')" fail
rm -rf "$D"

# T4: absolute-style path with prefix still matches
echo "--- T4: nested path prefix ---"
D=$(tmpdir)
run_hook "$D" "/repo/devflow/features/099_last/task.md"
got=$(jq -r '.next_feature_number // empty' "$D/.devflow-state.json" 2>/dev/null)
[ "$got" = "100" ] \
  && assert "099 rolls to 100" pass \
  || assert "099 rolls to 100 (got '$got')" fail
rm -rf "$D"

# T5: features.jsonl start event
echo "--- T5: feature start telemetry ---"
D=$(tmpdir)
mkdir -p "$D/devflow/features/012_checkout"
printf '# Task\n\n**Status:** draft\n**Branch:** feat/012_checkout\n' > "$D/devflow/features/012_checkout/task.md"
run_hook "$D" "$D/devflow/features/012_checkout/task.md"
event=$(jq -r '.event // empty' "$D/.devflow-metrics/features.jsonl" 2>/dev/null | head -1)
feat=$(jq -r '.feature // empty' "$D/.devflow-metrics/features.jsonl" 2>/dev/null | head -1)
[ "$event" = "start" ] && [ "$feat" = "012_checkout" ] \
  && assert "features.jsonl records start event" pass \
  || assert "features.jsonl records start event (event='$event', feat='$feat')" fail
rm -rf "$D"

# T6: hooks.json fires post-task-create on Write|Edit|MultiEdit (F11)
echo "--- T6: hooks.json matcher includes Write|Edit|MultiEdit ---"
HOOKS_JSON="$(cd "$(dirname "$0")/.." && pwd)/hooks.json"
m=$(jq -r '.hooks.PostToolUse[] | select(.hooks[].command | test("post-task-create")) | .matcher' "$HOOKS_JSON" 2>/dev/null)
[ "$m" = "Write|Edit|MultiEdit" ] \
  && assert "post-task-create matcher is Write|Edit|MultiEdit" pass \
  || assert "post-task-create matcher is Write|Edit|MultiEdit (got '$m')" fail

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
