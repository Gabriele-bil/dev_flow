#!/usr/bin/env bash
# test-check-page-coverage.sh — Tests for skills/devflow-init/scripts/check-page-coverage.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK="$SCRIPT_DIR/check-page-coverage.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

write_pages() { # $1 = tasks cell for P-02
  cat > "$T/pages.md" <<PAGES
# Pages — Demo

| ID | Page | Route | App | Personas | Features | Tasks |
|----|------|-------|-----|----------|----------|-------|
| P-01 | Sign in | \`/sign-in\` | — | Customer | Auth | TASK-001 |
| P-02 | Pet list | \`/pets\` | — | Customer | Pets | $1 |

## P-01 — Sign in
## P-02 — Pet list
PAGES
}
write_blueprint() { # $1 = extra coverage rows
  cat > "$T/bp.md" <<BP
# Project Blueprint — Demo

## Page Coverage

| Page | App | Tasks |
|------|-----|-------|
| P-01 Sign in | — | TASK-001 |
$1

## Execution Guide
BP
}

echo "── check-page-coverage.sh ──────────────────────────────"

bash "$CHK" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

write_pages "TASK-002"; write_blueprint "| P-02 Pet list | — | TASK-002 |"
out=$(bash "$CHK" "$T/pages.md" "$T/bp.md"); rc=$?
assert_eq "T2: full coverage exits 0" "$rc" "0"
grep -q "2 page(s) covered" <<< "$out" && pass "T2b: counts pages" || fail "T2b" "$out"

write_pages "—"; write_blueprint "| P-02 Pet list | — | TASK-002 |"
out=$(bash "$CHK" "$T/pages.md" "$T/bp.md"); rc=$?
assert_eq "T3: page without owning task exits 1" "$rc" "1"
grep -q "P-02 has no owning TASK-NNN" <<< "$out" && pass "T3b: names the page" || fail "T3b" "$out"

write_pages "TASK-002"; write_blueprint ""
out=$(bash "$CHK" "$T/pages.md" "$T/bp.md"); rc=$?
assert_eq "T4: page missing from blueprint coverage exits 1" "$rc" "1"
grep -q "P-02 missing from Page Coverage" <<< "$out" && pass "T4b: names the page" || fail "T4b" "$out"

write_pages "TASK-002"; printf '## P-03 — Orphan\n' >> "$T/pages.md"; write_blueprint "| P-02 Pet list | — | TASK-002 |"
out=$(bash "$CHK" "$T/pages.md" "$T/bp.md"); rc=$?
assert_eq "T5: section without index row exits 1" "$rc" "1"

bash "$CHK" "$T/missing.md" "$T/bp.md" >/dev/null 2>&1; rc=$?
assert_eq "T6: missing file exits 2" "$rc" "2"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
