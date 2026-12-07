#!/usr/bin/env bash
# test-status-json.sh — Behavioral tests for skills/devflow-status/scripts/status-json.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STATUS_SH="$SCRIPT_DIR/status-json.sh"

PASS=0
FAIL=0
ORIG_DIR="$PWD"
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
}
teardown() {
  local tmp="$T"
  cd "$ORIG_DIR"
  rm -rf "$tmp"
  T=""
}

echo "── status-json.sh ──────────────────────────────────────"

# T1: --help exits 0
out=$(bash "$STATUS_SH" --help)
rc=$?
assert_eq "T1: --help exit 0" "$rc" "0"

# T2: no devflow/config.md -> exit 1, health=no-pipeline
setup
set +e
out=$(bash "$STATUS_SH")
rc=$?
set -e
assert_eq "T2: no config exit 1" "$rc" "1"
assert_eq "T2: health=no-pipeline" "$(printf '%s' "$out" | jq -r '.health')" "no-pipeline"
teardown

# T3: healthy implementing plan -> exit 0, progress & next_step accurate
setup
mkdir -p devflow/features/001_login
printf '# Config\n**Layout version:** 3\n**Adapter:** flutter\n' > devflow/config.md
cat > devflow/features/001_login/plan.md <<'EOF'
# Plan
**Status:** implementing
**Complexity:** 8 (standard)

## File List
### 001. `lib/a.dart` [done]
### 002. `lib/b.dart` [pending]
EOF
out=$(bash "$STATUS_SH" 001_login)
rc=$?
assert_eq "T3: healthy exit 0" "$rc" "0"
assert_eq "T3: adapter=flutter" "$(printf '%s' "$out" | jq -r '.adapter')" "flutter"
assert_eq "T3: next_step=devflow.implement" "$(printf '%s' "$out" | jq -r '.next_step')" "devflow.implement"
assert_eq "T3: done=1" "$(printf '%s' "$out" | jq -r '.progress.done')" "1"
assert_eq "T3: pending=1" "$(printf '%s' "$out" | jq -r '.progress.pending')" "1"
assert_eq "T3: health=healthy" "$(printf '%s' "$out" | jq -r '.health')" "healthy"
teardown

# T4: inconsistent state (implemented with pending files) -> exit 2
setup
mkdir -p devflow/features/001_login
printf '# Config\n**Layout version:** 3\n**Adapter:** angular\n' > devflow/config.md
cat > devflow/features/001_login/plan.md <<'EOF'
# Plan
**Status:** implemented

## File List
### 001. `src/a.ts` [pending]
EOF
set +e
out=$(bash "$STATUS_SH" 001_login)
rc=$?
set -e
assert_eq "T4: inconsistent exit 2" "$rc" "2"
assert_eq "T4: health=inconsistent" "$(printf '%s' "$out" | jq -r '.health')" "inconsistent"
teardown

# T5: --learnings silent when files absent, emits line when present
setup
out=$(bash "$STATUS_SH" --learnings)
assert_eq "T5: silent when absent" "$out" ""
printf '{"a":1}\n{"a":2}\n' > .devflow-learnings.jsonl
out=$(bash "$STATUS_SH" --learnings)
if printf '%s' "$out" | grep -qF "2 auto-detected"; then
  pass "T5: --learnings counts jsonl rows"
else
  fail "T5: --learnings counts jsonl rows" "got='$out'"
fi
teardown

# T6: quarantined_tests counts devflow/test-quarantine.md entries when present
setup
mkdir -p devflow/features/001_login
printf '# Config\n**Layout version:** 3\n**Adapter:** nextjs\n' > devflow/config.md
printf '# Plan\n**Status:** tested\n' > devflow/features/001_login/plan.md
printf -- '- e2e/a.spec.ts | flaky timer | 2026-12-06\n- e2e/b.spec.ts | network race | 2026-12-06\n' > devflow/test-quarantine.md
set +e
out=$(bash "$STATUS_SH" 001_login)
set -e
assert_eq "T6: quarantined_tests == 2" "$(printf '%s' "$out" | jq -r '.quarantined_tests')" "2"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
