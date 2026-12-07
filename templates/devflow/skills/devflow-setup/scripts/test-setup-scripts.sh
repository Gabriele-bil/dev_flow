#!/usr/bin/env bash
# test-setup-scripts.sh — Tests for token-budget.sh and ensure-gitignore.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TB_SH="$SCRIPT_DIR/token-budget.sh"
GI_SH="$SCRIPT_DIR/ensure-gitignore.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; }

echo "── devflow-setup helper scripts ────────────────────────"

bash "$TB_SH" --help >/dev/null && bash "$GI_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
mkdir -p "$T/devflow/context"
printf 'short agents file\n' > "$T/AGENTS.md"
printf 'short registry\n' > "$T/devflow/context/registry.md"
printf 'short product\n' > "$T/devflow/context/product.md"
printf 'short constitution\n' > "$T/devflow/context/constitution.md"
bash "$TB_SH" "$T" >/dev/null
assert_eq "T2: under-budget files pass" "$?" "0"

yes word | head -n 250 > "$T/AGENTS.md"
set +e
bash "$TB_SH" "$T" >/dev/null
rc=$?
set -e
assert_eq "T3: over-budget AGENTS.md fails exit 1" "$rc" "1"

mkdir -p "$T/repo/.git"
bash "$GI_SH" "$T/repo/.gitignore" >/dev/null
bash "$GI_SH" "$T/repo/.gitignore" >/dev/null
cnt=$(grep -c '^\.devflow-state\.json$' "$T/repo/.gitignore")
assert_eq "T4: ensure-gitignore is idempotent" "$cnt" "1"
assert_eq "T4b: handoff.md ignored" "$(grep -c '^devflow/\*\*/handoff\.md$' "$T/repo/.gitignore")" "1"
assert_eq "T4c: test-author markers ignored" "$(grep -c '^devflow/\*\*/\.test-' "$T/repo/.gitignore")" "2"

printf 'devflow/\n' >> "$T/repo/.gitignore"
gi_warn=$(bash "$GI_SH" "$T/repo/.gitignore" 2>&1)
if printf '%s' "$gi_warn" | grep -qF "WARN:"; then pass "T5: ensure-gitignore warns on excluded devflow/"; else fail "T5: warn" "$gi_warn"; fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
