#!/usr/bin/env bash
# test-scaffold.sh — Tests for skills/devflow-init/scripts/scaffold.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SC_SH="$SCRIPT_DIR/scaffold.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

echo "── scaffold.sh ─────────────────────────────────────────"

bash "$SC_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

out=$(bash "$SC_SH" --stack angular --name my-app --dry-run)
if printf '%s' "$out" | grep -qF "@angular/cli@latest"; then pass "T2: angular dry-run"; else fail "T2" "$out"; fi

out=$(bash "$SC_SH" --stack nextjs --nx --name mono --dry-run)
if printf '%s' "$out" | grep -qF "create-nx-workspace@latest mono --preset=next"; then pass "T3: nx dry-run"; else fail "T3" "$out"; fi

set +e
bash "$SC_SH" --stack flutter --nx --name bad --dry-run >/dev/null 2>&1
rc=$?
set -e
assert_eq "T4: unsupported nx stack exits 2" "$rc" "2"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
