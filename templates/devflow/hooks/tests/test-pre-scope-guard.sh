#!/bin/bash
# test-pre-scope-guard.sh — Unit tests for pre-scope-guard.sh (soft warn only)
# Usage: bash templates/devflow/hooks/tests/test-pre-scope-guard.sh
# Exit code: 0 = all pass, non-zero = failure

set -uo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/pre-scope-guard.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
PASS=0
FAIL=0
ERRORS=()

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $label"); echo "  FAIL: $label"
  fi
}

D=$(mktemp -d); D=$(cd "$D" && pwd -P); df_fixture_project "$D"
trap 'rm -rf "$D"' EXIT
(cd "$D" && git init -q 2>/dev/null) || true
mkdir -p "$D/devflow/features/001_login"
cat > "$D/devflow/features/001_login/plan.md" <<'EOF'
# Plan
**Status:** implementing

## File List
### `src/auth/login.ts` [pending]
EOF
printf '{"feature":"001_login","feature_path":"devflow/features/001_login"}' > "$D/.devflow-state.json"

run_hook() {
  jq -cn --arg f "$1" --arg cwd "$D" \
    '{hook_event_name: "PreToolUse", cwd: $cwd, tool_name: "Edit", tool_input: {file_path: $f}}' \
    | bash "$HOOK" 2>/dev/null
}

echo "=== test-pre-scope-guard.sh ==="
echo ""

echo "--- T1: file listed in plan → silent ---"
out=$(run_hook "$D/src/auth/login.ts")
[ -z "$out" ] && assert "listed file allowed silently" pass || assert "listed file allowed silently (got '$out')" fail

echo "--- T2: unlisted file during implementing → additionalContext warning, never a deny ---"
out=$(run_hook "$D/src/billing/pay.ts")
printf '%s' "$out" | jq -e '.hookSpecificOutput.hookEventName == "PreToolUse" and (.hookSpecificOutput.additionalContext | test("Scope Guard"))' >/dev/null 2>&1 \
  && assert "soft warning as additionalContext" pass || assert "soft warning as additionalContext (got '$out')" fail
printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision' >/dev/null 2>&1 \
  && assert "never blocks" fail || assert "never blocks" pass
grep -q "## Deviations" <<< "$out" \
  && assert "points to the ## Deviations section" pass || assert "points to the ## Deviations section" fail

echo "--- T3: tests and devflow artefacts are exempt ---"
out=$(run_hook "$D/src/billing/pay.spec.ts")
[ -z "$out" ] && assert "spec file exempt" pass || assert "spec file exempt (got '$out')" fail
out=$(run_hook "$D/devflow/features/001_login/plan.md")
[ -z "$out" ] && assert "plan.md exempt" pass || assert "plan.md exempt (got '$out')" fail
out=$(run_hook "$D/ARCHITECTURE.md")
[ -z "$out" ] && assert "root ARCHITECTURE.md exempt" pass || assert "root ARCHITECTURE.md exempt (got '$out')" fail
out=$(run_hook "$D/apps/web/DESIGN.md")
[ -z "$out" ] && assert "app DESIGN.md exempt" pass || assert "app DESIGN.md exempt (got '$out')" fail

echo "--- T4: plan not in implementing → silent ---"
sed -i.bak 's/implementing/implemented/' "$D/devflow/features/001_login/plan.md"
out=$(run_hook "$D/src/billing/pay.ts")
[ -z "$out" ] && assert "inactive outside implementing" pass || assert "inactive outside implementing (got '$out')" fail

echo "--- T5: degenerate input → silent ---"
out=$(printf '' | bash "$HOOK" 2>/dev/null)
[ -z "$out" ] && assert "empty stdin silent" pass || assert "empty stdin silent" fail

echo "--- T6: test-author owned test while implemented (devflow.test active) → allowed ---"
printf 'tests/auth.spec.ts\n' > "$D/devflow/features/001_login/.test-owned"
out=$(run_hook "$D/tests/auth.spec.ts")
[ -z "$out" ] && assert "test-owned file allowed during devflow.test (Status: implemented)" pass || assert "test-owned file allowed during devflow.test (got '$out')" fail

echo "--- T7: test-author owned test while implementing (interactive --fix) → soft warn ---"
sed -i.bak 's/implemented/implementing/' "$D/devflow/features/001_login/plan.md"
out=$(run_hook "$D/tests/auth.spec.ts")
printf '%s' "$out" | jq -e '.hookSpecificOutput.additionalContext | test("Test Ownership Guard")' >/dev/null 2>&1 \
  && assert "interactive --fix warns on test-author owned file" pass || assert "interactive --fix warns (got '$out')" fail
printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null 2>&1 \
  && assert "interactive --fix does not hard-deny" fail || assert "interactive --fix does not hard-deny" pass

echo "--- T8: test-author owned test while implementing (run mode .devflow-run.json) → deny ---"
printf '{"until":"pr"}\n' > "$D/.devflow-run.json"
out=$(run_hook "$D/tests/auth.spec.ts")
printf '%s' "$out" | jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | test("ADR 0034"))' >/dev/null 2>&1 \
  && assert "run mode denies editing test-author owned file during implement --fix" pass || assert "run mode denies test-author edit (got '$out')" fail
rm -f "$D/.devflow-run.json"

echo "--- T9: Read on .test-barrier.paths denied only when agent_type == test-author (Doc 19 Level 3 best-effort) ---"
printf 'src/auth/login.ts\n' > "$D/devflow/features/001_login/.test-barrier.paths"
out_normal_read=$(jq -cn --arg f "$D/src/auth/login.ts" --arg cwd "$D" \
  '{hook_event_name: "PreToolUse", cwd: $cwd, tool_name: "Read", tool_input: {file_path: $f}}' \
  | bash "$HOOK" 2>/dev/null)
[ -z "$out_normal_read" ] && assert "Read without agent_type=test-author allowed silently" pass || assert "Read without test-author silent (got '$out_normal_read')" fail
out_ta_read=$(jq -cn --arg f "$D/src/auth/login.ts" --arg cwd "$D" \
  '{hook_event_name: "PreToolUse", cwd: $cwd, agent_type: "test-author", tool_name: "Read", tool_input: {file_path: $f}}' \
  | bash "$HOOK" 2>/dev/null)
printf '%s' "$out_ta_read" | jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | test("ADR 0034"))' >/dev/null 2>&1 \
  && assert "Read with agent_type=test-author on barrier path denied" pass || assert "Read with test-author denied (got '$out_ta_read')" fail

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
