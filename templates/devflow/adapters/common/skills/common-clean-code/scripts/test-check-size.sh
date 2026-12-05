#!/usr/bin/env bash
# test-check-size.sh — Positive & negative fixtures for common-clean-code/scripts/check-size.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK="$SCRIPT_DIR/check-size.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── check-size.sh ───────────────────────────────────────"

bash "$CHK" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/good.ts" <<'EOF'
export function add(a: number, b: number): number {
  return a + b;
}
EOF
bash "$CHK" "$T/good.ts" >/dev/null
assert_eq "T2: small file passes (0)" "$?" "0"

cat > "$T/bad.ts" <<'EOF'
export function tooMany(a: number, b: number, c: number, d: number, e: number): number {
  return a + b + c + d + e;
}
EOF
set +e
out=$(bash "$CHK" --max-lines 20 --max-params 4 "$T/bad.ts")
rc=$?
set -e
assert_eq "T3a: >4 params fails (1)" "$rc" "1"
grep -qF "5 parameters" <<< "$out" && pass "T3b: reports param count" || fail "T3b" "$out"

# File line limit fixture
{
  for i in $(seq 1 12); do echo "export const x$i = $i;"; done
} > "$T/long.ts"
set +e
out=$(bash "$CHK" --max-lines 10 "$T/long.ts")
rc=$?
set -e
assert_eq "T4a: >max-lines fails (1)" "$rc" "1"
grep -qF "12 lines (>10)" <<< "$out" && pass "T4b: reports file line count" || fail "T4b" "$out"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
