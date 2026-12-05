#!/usr/bin/env bash
# test-protected-blocks.sh — Tests for skills/devflow-beautify/scripts/protected-blocks.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PB_SH="$SCRIPT_DIR/protected-blocks.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; }

echo "── protected-blocks.sh ─────────────────────────────────"

bash "$PB_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
F="$T/sample.js"
cat > "$F" <<'EOF'
const a = 1;
// devflow-beautify-ignore-start: perf critical
const b = a ^ 2;
// devflow-beautify-ignore-end
const c = 3;
EOF

out=$(bash "$PB_SH" list "$F")
assert_eq "T2: list finds range 2-4" "$out" "$F:2-4"

bash "$PB_SH" snapshot "$T/snap" "$F"
sed -i.bak 's/const c = 3;/const c = 4;/' "$F"
bash "$PB_SH" verify "$T/snap" "$F"
assert_eq "T3: editing outside protected block passes verify" "$?" "0"

sed -i.bak 's/a \^ 2/a ^ 9/' "$F"
set +e
bash "$PB_SH" verify "$T/snap" "$F" >/dev/null
rc=$?
set -e
assert_eq "T4: editing inside protected block fails verify (exit 1)" "$rc" "1"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
