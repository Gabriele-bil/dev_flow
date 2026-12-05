#!/usr/bin/env bash
# test-check-scope.sh — Tests for skills/devflow-implement/scripts/check-scope.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK_SH="$SCRIPT_DIR/check-scope.sh"

PASS=0 FAIL=0 ORIG_DIR="$PWD" T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
  git init -q -b main && git config user.email t@t && git config user.name t
  mkdir -p src devflow/features/001_demo
  echo "base" > src/a.ts
  git add -A && git commit -qm base
  git checkout -qb feat/001_demo
  cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
## File List
### 001. `src/a.ts` [done]
### 002. `src/b.ts` [pending]
EOF
}
teardown() { cd "$ORIG_DIR"; rm -rf "$T"; T=""; }

echo "── check-scope.sh ──────────────────────────────────────"

bash "$CHK_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
echo "changed" > src/a.ts
out=$(bash "$CHK_SH" devflow/features/001_demo/plan.md --base main)
assert_eq "T2a: in-scope change exits 0" "$?" "0"
if printf '%s' "$out" | grep -qF "PENDING_IN_PLAN: src/b.ts"; then pass "T2b: reports pending file"; else fail "T2b" "$out"; fi

echo "rogue" > src/rogue.ts
set +e
out=$(bash "$CHK_SH" devflow/features/001_demo/plan.md --base main)
rc=$?
set -e
assert_eq "T3a: out-of-scope file exits 1" "$rc" "1"
if printf '%s' "$out" | grep -qF "OUT_OF_SCOPE: src/rogue.ts"; then pass "T3b: names out-of-scope file"; else fail "T3b" "$out"; fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
