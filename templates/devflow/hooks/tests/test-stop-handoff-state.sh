#!/usr/bin/env bash
# test-stop-handoff-state.sh — Behavioral tests for hooks/stop-handoff-state.sh (ADR 0031, D10).
# Usage: bash templates/devflow/hooks/tests/test-stop-handoff-state.sh

set -uo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/stop-handoff-state.sh"
PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }
assert_contains() { printf '%s' "$2" | grep -qF -- "$3" && pass "$1" || fail "$1" "'$3' not in: $2"; }

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/devflow/features/001_demo"
  printf '# DevFlow Config\n**Layout version:** 3\n**Adapter:** nextjs\n' > "$T/devflow/config.md"
  printf '# Task\n**Status:** draft\n**Branch:** feat/001_demo\n' > "$T/devflow/features/001_demo/task.md"
  printf '# Plan\n**Status:** implementing\n\n## File List\n### 001. `src/a.ts` - create [pending]\n' > "$T/devflow/features/001_demo/plan.md"
  printf '{"feature":"001_demo","next_step":"devflow.implement","plan_status":"implementing","saved_at":"2026-12-06T10:00:00Z"}\n' > "$T/.devflow-state.json"
}
teardown() { rm -rf "$T"; }

echo "=== test-stop-handoff-state.sh ==="

# T1: creates auto-fallback handoff when state changed and no handoff.md exists
setup
out=$(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' 2>&1)
assert_eq "T1a: silent stdout on Stop" "$out" ""
HOFF="$T/devflow/features/001_demo/handoff.md"
assert_eq "T1b: handoff.md created" "$([ -f "$HOFF" ] && echo yes || echo no)" "yes"
assert_contains "T1c: reason is auto-fallback" "$(cat "$HOFF")" "**Reason:** auto-fallback"
assert_contains "T1d: generated State reflects plan status" "$(cat "$HOFF")" "Plan status: implementing"
teardown

# T2: never overwrites a newer narrative handoff
setup
HOFF="$T/devflow/features/001_demo/handoff.md"
cat > "$HOFF" <<'EOF'
# Handoff — 001_demo

**Written:** 2099-12-31T23:59:59Z · **Step:** devflow.implement → devflow.test · **Reason:** planned-boundary
**Consumed:** —

## Done this session
- Narrative preserved
## Next action
/devflow.test
## Read first
- `devflow/features/001_demo/plan.md`
EOF
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_contains "T2a: newer narrative reason untouched" "$(grep -m1 '^\*\*Written:\*\*' "$HOFF")" "**Reason:** planned-boundary"
assert_contains "T2b: newer narrative content untouched" "$(cat "$HOFF")" "Narrative preserved"
teardown

# T3: refreshes stale handoff ## State while preserving narrative Carry forward
setup
HOFF="$T/devflow/features/001_demo/handoff.md"
cat > "$HOFF" <<'EOF'
# Handoff — 001_demo

**Written:** 2026-12-06T09:00:00Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** —

## Done this session
- Approved plan
## Next action
/devflow.implement
## Read first
- `devflow/features/001_demo/plan.md`
## Carry forward
- No new deps
EOF
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_contains "T3a: refresh keeps the narrative header (Reason/Written)" "$(grep -m1 '^\*\*Written:\*\*' "$HOFF")" "2026-12-06T09:00:00Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary"
assert_contains "T3b: Carry forward preserved on refresh" "$(cat "$HOFF")" "No new deps"
assert_contains "T3c: updated ## State status" "$(cat "$HOFF")" "Plan status: implementing"
assert_contains "T3d: Consumed stays unconsumed" "$(cat "$HOFF")" "**Consumed:** —"
assert_eq "T3e: Refreshed line added once" "$(grep -c '^\*\*Refreshed:\*\*' "$HOFF")" "1"
assert_contains "T3f: Done this session untouched" "$(cat "$HOFF")" "Approved plan"
teardown

# T6: a consumed handoff is never resurrected with its old narrative
setup
HOFF="$T/devflow/features/001_demo/handoff.md"
cat > "$HOFF" <<'EOF'
# Handoff — 001_demo

**Written:** 2026-12-06T09:00:00Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** 2026-12-06T09:30:00Z

## Done this session
- Approved plan
## Next action
/devflow.implement — Slice 1 only
## Read first
- `devflow/features/001_demo/plan.md`
## Open questions
- Which cache TTL?
EOF
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_contains "T6a: fresh state-only fallback written" "$(cat "$HOFF")" "**Reason:** auto-fallback"
if grep -q "Slice 1 only" "$HOFF"; then fail "T6b: old Next action dropped" "stale narrative resurrected"; else pass "T6b: old Next action dropped"; fi
if grep -q "Approved plan" "$HOFF"; then fail "T6c: old Done this session dropped" "stale narrative resurrected"; else pass "T6c: old Done this session dropped"; fi
assert_contains "T6d: Open questions carried forward" "$(cat "$HOFF")" "Which cache TTL?"
teardown

# T7: a second Stop on a refreshed handoff refreshes again without duplicating State
setup
HOFF="$T/devflow/features/001_demo/handoff.md"
printf '# Handoff — 001_demo\n\n**Written:** 2026-12-06T09:00:00Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary\n**Consumed:** —\n\n## Next action\n/devflow.implement\n' > "$HOFF"
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
printf '{"feature":"001_demo","next_step":"devflow.implement","plan_status":"implementing","saved_at":"2099-01-01T00:00:00Z"}\n' > "$T/.devflow-state.json"
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_eq "T7a: exactly one ## State block" "$(grep -c '^## State' "$HOFF")" "1"
assert_eq "T7b: exactly one Refreshed line" "$(grep -c '^\*\*Refreshed:\*\*' "$HOFF")" "1"
teardown

# T4: skips when ## Sessions handoff is off
setup
printf '\n## Sessions\n\n| Key | Value |\n| --- | --- |\n| handoff | off |\n' >> "$T/devflow/config.md"
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_eq "T4: skips when handoff: off" "$([ -f "$T/devflow/features/001_demo/handoff.md" ] && echo yes || echo no)" "no"
teardown

# T5: skips terminal pr-opened features
setup
printf '# Plan\n**Status:** pr-opened\n' > "$T/devflow/features/001_demo/plan.md"
(cd "$T" && DEVFLOW_METRICS_DIR=off bash "$HOOK" <<< '{"hook_event_name":"Stop","cwd":"'"$T"'"}' >/dev/null 2>&1)
assert_eq "T5: skips terminal pr-opened feature" "$([ -f "$T/devflow/features/001_demo/handoff.md" ] && echo yes || echo no)" "no"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
