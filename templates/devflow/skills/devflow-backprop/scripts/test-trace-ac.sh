#!/usr/bin/env bash
# test-trace-ac.sh — Tests for skills/devflow-backprop/scripts/trace-ac.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TR_SH="$SCRIPT_DIR/trace-ac.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; }

echo "── trace-ac.sh ─────────────────────────────────────────"

bash "$TR_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/plan.md" <<'EOF'
# Plan
## Traceability
| UC-1 | AC-1 | src/auth.ts |
## File List
### 001. `src/auth.ts` [done]
- **Test:** `test/auth.spec.ts` asserts token expiry
EOF

out=$(bash "$TR_SH" "auth.spec.ts" "$T/plan.md")
assert_eq "T2a: traces via File List Test bullet" "$?" "0"
if printf '%s' "$out" | grep -qF "AC-1"; then pass "T2b: prints AC-1"; else fail "T2b" "$out"; fi

set +e
bash "$TR_SH" "nonexistent" "$T/plan.md" >/dev/null
rc=$?
set -e
assert_eq "T3: unmatched query exits 1" "$rc" "1"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
