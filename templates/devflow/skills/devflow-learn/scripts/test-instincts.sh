#!/usr/bin/env bash
# test-instincts.sh — Behavioral tests for skills/devflow-learn/scripts/instincts.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTINCTS_SH="$SCRIPT_DIR/instincts.sh"

PASS=0
FAIL=0
ORIG_DIR="$PWD"
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
}
teardown() {
  local tmp="$T"
  cd "$ORIG_DIR"
  rm -rf "$tmp"
  T=""
}

echo "── instincts.sh ────────────────────────────────────────"

# T1: --help exits 0
out=$(bash "$INSTINCTS_SH" --help)
assert_eq "T1: --help exit 0" "$?" "0"

if ! command -v yq >/dev/null 2>&1 || ! command -v jq >/dev/null 2>&1; then
  echo "  SKIP: yq or jq missing — remaining instincts.sh tests skipped"
  echo ""
  echo "Results: $PASS passed, $FAIL failed"
  exit 0
fi

# T2: init + log + dedup merge + search + list + boost + prune
setup
bash "$INSTINCTS_SH" init >/dev/null
bash "$INSTINCTS_SH" log --trigger "when editing state files" --action "Use devflow-state.sh" --domain devflow --confidence 0.80 >/dev/null
cnt=$(yq '.instincts | length' .devflow-instincts.yaml)
assert_eq "T2a: logged 1 instinct" "$cnt" "1"

bash "$INSTINCTS_SH" log --trigger "when editing state files" --action "Always use devflow-state.sh" --domain devflow --confidence 0.70 >/dev/null
cnt=$(yq '.instincts | length' .devflow-instincts.yaml)
assert_eq "T2b: dedup merged rather than duplicated" "$cnt" "1"
conf=$(yq -r '.instincts[0].confidence' .devflow-instincts.yaml)
assert_eq "T2c: kept max confidence 0.80" "$conf" "0.80"

out=$(bash "$INSTINCTS_SH" search "state")
if printf '%s' "$out" | grep -qF "Always use devflow-state.sh"; then pass "T2d: search finds entry"; else fail "T2d: search" "$out"; fi

bash "$INSTINCTS_SH" boost "when-editing-state-files" >/dev/null
conf=$(yq -r '.instincts[0].confidence' .devflow-instincts.yaml)
assert_eq "T2e: boost +0.1 -> 0.90" "$conf" "0.90"

bash "$INSTINCTS_SH" log --trigger "low signal noise" --action "Ignore" --confidence 0.2 >/dev/null
out=$(bash "$INSTINCTS_SH" prune)
if printf '%s' "$out" | grep -qF "Pruned 1 local instincts"; then pass "T2f: prune removes <0.3"; else fail "T2f: prune" "$out"; fi
teardown

# T3: promote + verified-tree guard + check ratchet
setup
mkdir -p devflow/context
printf '# Registry\n\n## Conventions & Patterns\n' > devflow/context/registry.md
bash "$INSTINCTS_SH" log --trigger "never use raw sql" --action "Use parameterized queries" --domain db --confidence 0.90 --check-cmd "echo 0" --ratchet-max 0 >/dev/null
bash "$INSTINCTS_SH" promote "never-use-raw-sql" >/dev/null
lcnt=$(yq '.instincts | length' .devflow-instincts.yaml)
scnt=$(yq '.instincts | length' .devflow-instincts.shared.yaml)
assert_eq "T3a: local removed after promote" "$lcnt" "0"
assert_eq "T3b: shared has promoted entry" "$scnt" "1"
if grep -qF "### Pattern: never use raw sql" devflow/context/registry.md; then pass "T3c: registry.md updated"; else fail "T3c: registry.md" "missing pattern"; fi

out=$(bash "$INSTINCTS_SH" check)
assert_eq "T3d: check passes when count <= ratchet_max" "$?" "0"

# Deferred promotion when plan is tested
mkdir -p devflow/features/001_x
printf '{"feature":"001_x"}\n' > .devflow-state.json
printf '# Plan\n**Status:** tested\n' > devflow/features/001_x/plan.md
bash "$INSTINCTS_SH" log --trigger "always check null" --action "Guard null" --confidence 0.90 >/dev/null
bash "$INSTINCTS_SH" promote "always-check-null" >/dev/null
if grep -qF "always-check-null" devflow/features/001_x/plan.md && ! grep -qF "always check null" devflow/context/registry.md; then
  pass "T3e: verified-tree guard defers registry.md to plan.md"
else
  fail "T3e: verified-tree guard" "did not defer cleanly"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
