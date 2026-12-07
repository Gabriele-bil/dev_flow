#!/usr/bin/env bash
# test-ac-coverage.sh — Tests for skills/devflow-test/scripts/ac-coverage.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
AC_SH="$SCRIPT_DIR/ac-coverage.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); mkdir -p "$T/test"; }
teardown() { rm -rf "$T"; }

echo "── ac-coverage.sh ──────────────────────────────────────"

bash "$AC_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/task.md" <<'EOF'
## Acceptance Criteria
- [ ] **AC-1 (UC-1) — Login:** GIVEN a WHEN b THEN c
- [ ] **AC-2 (UC-2) — Logout:** GIVEN d WHEN e THEN f
- [~] **AC-3 (UC-2) [wont]:** skipped
EOF
cat > "$T/test/auth.spec.ts" <<'EOF'
it('AC-1 works', () => {});
EOF

set +e
out=$(bash "$AC_SH" "$T/task.md" "$T")
rc=$?
set -e
assert_eq "T2a: missing AC-2 exits 1" "$rc" "1"
assert_eq "T2b: prints UNCOVERED: AC-2" "$out" "UNCOVERED: AC-2"

cat >> "$T/test/auth.spec.ts" <<'EOF'
it('AC-2 works', () => {});
EOF
bash "$AC_SH" "$T/task.md" "$T"
assert_eq "T3: all active ACs covered exits 0 (ignores [wont])" "$?" "0"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
