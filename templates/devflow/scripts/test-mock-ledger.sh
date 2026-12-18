#!/usr/bin/env bash
# test-mock-ledger.sh — Tests for scripts/mock-ledger.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LEDGER="$SCRIPT_DIR/mock-ledger.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }
assert_has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "output lacks '$3': $2" ;; esac; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
del_line() { sed -i.bak "/$1/d" "$2" && rm -f "$2.bak"; }

write_spec() { # $1 = Mock value for P-02.A1
  cat > "$T/spec.md" <<SPEC
---
summary: Mockup spec — demo
code_root: $T/site
---
# Mockup spec — Demo

## P-01 — Sign in

| ID | Action | Type | Mock | Mock behaviour | Real logic |
|----|--------|------|------|----------------|------------|
| P-01.A1 | Sign in | form submit | fake | 600 ms delay → P-02 | POST /auth/session |
| P-01.A2 | Forgot password | navigation | real | → P-03 | — |

### P-01.A1 — Sign in

## P-02 — Pet list

| ID | Action | Type | Mock | Mock behaviour | Real logic |
|----|--------|------|------|----------------|------------|
| P-02.A1 | Load pets | data load | $1 | fixtures/pets.ts | GET /pets |

### P-02.A1 — Load pets
SPEC
}

mkdir -p "$T/site/node_modules/x"
cat > "$T/site/app.js" <<'JS'
// MOCK(P-01.A1): resolves after 600 ms
export const signIn = () => new Promise((r) => setTimeout(r, 600));
// MOCK(P-02.A1): fixture list
export const loadPets = () => Promise.resolve([]);
JS
echo '// MOCK(P-09.A9) vendored, ignored' > "$T/site/node_modules/x/i.js"
echo 'MOCK(P-09.A9) in markdown, ignored' > "$T/site/notes.md"

echo "── mock-ledger.sh ──────────────────────────────────────"

bash "$LEDGER" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

bash "$LEDGER" bogus >/dev/null 2>&1
assert_eq "T2: unknown command exits 2" "$?" "2"

write_spec fake
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T3: in sync (code_root from frontmatter) exits 0" "$rc" "0"
assert_has "T3: summary counts fake actions" "$out" "3 action(s), 2 fake"

del_line 'MOCK(P-02.A1)' "$T/site/app.js"
out=$(bash "$LEDGER" check "$T/spec.md" "$T/site"); rc=$?
assert_eq "T4: fake action without marker exits 1" "$rc" "1"
assert_has "T4: names the missing marker" "$out" "P-02.A1 is fake but no MOCK(P-02.A1) marker"

write_spec real
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T5: action turned real with marker removed exits 0" "$rc" "0"

echo '// MOCK(P-01.A2) stale' >> "$T/site/app.js"
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T6: real action with marker exits 1" "$rc" "1"
assert_has "T6: names the stale marker" "$out" "P-01.A2 is real but MOCK(P-01.A2) is still in code"

del_line 'P-01.A2' "$T/site/app.js"
echo '// MOCK(P-05.A1) unknown' >> "$T/site/app.js"
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T7: marker without spec row exits 1" "$rc" "1"
assert_has "T7: names the orphan marker" "$out" "MOCK(P-05.A1) in code has no action row"
del_line 'P-05.A1' "$T/site/app.js"

write_spec fake
echo '// MOCK(P-02.A1)' >> "$T/site/app.js"
del_line '^### P-02.A1' "$T/spec.md"
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T8: fake action without details exits 1" "$rc" "1"
assert_has "T8: names the undescribed action" "$out" "no '### P-02.A1' details"

write_spec maybe
out=$(bash "$LEDGER" check "$T/spec.md"); rc=$?
assert_eq "T9: invalid Mock value exits 1" "$rc" "1"
assert_has "T9: names the bad value" "$out" "Mock column is 'maybe'"

printf -- '---\nsummary: x\n---\n# empty\n' > "$T/empty.md"
bash "$LEDGER" check "$T/empty.md" "$T/site" >/dev/null 2>&1
assert_eq "T10: spec without action rows exits 2" "$?" "2"

out=$(bash "$LEDGER" residual "$T/site"); rc=$?
assert_eq "T11: residual with markers exits 1" "$rc" "1"
assert_has "T11: lists file:line ID" "$out" "app.js:1 P-01.A1"

out=$(bash "$LEDGER" residual "$T/site" --ids P-03.A1); rc=$?
assert_eq "T12: residual scoped to clean IDs exits 0" "$rc" "0"

out=$(bash "$LEDGER" residual "$T/site" --ids P-02.A1,P-03.A1); rc=$?
assert_eq "T13: residual scoped to a marked ID exits 1" "$rc" "1"
assert_has "T13: lists only the scoped marker" "$out" "1 MOCK marker(s) left"

rm "$T/site/app.js"
out=$(bash "$LEDGER" residual "$T/site"); rc=$?
assert_eq "T14: residual with no markers exits 0" "$rc" "0"

bash "$LEDGER" residual "$T/missing" >/dev/null 2>&1
assert_eq "T15: missing code root exits 2" "$?" "2"

echo ""
echo "mock-ledger: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
