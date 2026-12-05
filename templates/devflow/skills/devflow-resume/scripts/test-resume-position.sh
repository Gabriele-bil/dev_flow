#!/usr/bin/env bash
# test-resume-position.sh — Tests for skills/devflow-resume/scripts/resume-position.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RP_SH="$SCRIPT_DIR/resume-position.sh"

PASS=0 FAIL=0 ORIG_DIR="$PWD" T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
  mkdir -p devflow/features/001_demo
  cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Status:** implementing
## File List
### 001. `src/a.ts` [done]
### 002. `src/b.ts` [pending]
EOF
  printf '{"slice":"Slice 1"}\n' > devflow/features/001_demo/.checkpoint.json
  printf '# Handoff\n' > devflow/features/001_demo/handoff.md
}
teardown() { cd "$ORIG_DIR"; rm -rf "$T"; T=""; }

echo "── resume-position.sh ──────────────────────────────────"

bash "$RP_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
out=$(bash "$RP_SH" 001_demo)
assert_eq "T2a: exit 0" "$?" "0"
assert_eq "T2b: checkpoint_present=true" "$(printf '%s' "$out" | jq -r '.checkpoint_present')" "true"
assert_eq "T2c: handoff_present=true" "$(printf '%s' "$out" | jq -r '.handoff_present')" "true"
assert_eq "T2d: plan_status=implementing" "$(printf '%s' "$out" | jq -r '.plan_status')" "implementing"
if printf '%s' "$out" | jq -r '.first_pending_entry' | grep -qF "src/b.ts"; then
  pass "T2e: first_pending_entry points to 002. src/b.ts"
else
  fail "T2e" "$out"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
