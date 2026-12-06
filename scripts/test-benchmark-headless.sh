#!/bin/bash
# test-benchmark-headless.sh — Offline smoke tests for scripts/benchmark-headless.sh.
# Usage: bash scripts/test-benchmark-headless.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BENCH_SH="$SCRIPT_DIR/benchmark-headless.sh"

PASS=0
FAIL=0

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then pass "$label"; else fail "$label" "got='$got' want='$want'"; fi
}

echo "benchmark-headless.sh unit tests"
echo "────────────────────────────────"

# T1: --help exits 0
if bash "$BENCH_SH" --help >/dev/null 2>&1; then
  pass "T1: --help exits 0"
else
  fail "T1: --help exits 0" "non-zero exit"
fi

# T2: --dry-run produces synthetic telemetry and compares v1 vs v2
OUT_DIR=$(mktemp -d)
trap 'rm -rf "$OUT_DIR"' EXIT

JSON_OUT=$(bash "$BENCH_SH" --dry-run --runs 2 --compare 3.1.0 3.2.0 --out "$OUT_DIR" --json)
if [ -f "$OUT_DIR/comparison.json" ] && [ -f "$OUT_DIR/.devflow-metrics/turns.jsonl" ]; then
  pass "T2a: --dry-run writes comparison.json and turns.jsonl"
else
  fail "T2a: --dry-run writes comparison.json and turns.jsonl" "missing artifacts"
fi

assert_eq "T2b: v1 turns == 6 (3 tasks * 2 runs)" "$(printf '%s' "$JSON_OUT" | jq -r '.v1.turns')" "6"
assert_eq "T2c: v2 turns == 6 (3 tasks * 2 runs)" "$(printf '%s' "$JSON_OUT" | jq -r '.v2.turns')" "6"
DELTA_TOK=$(printf '%s' "$JSON_OUT" | jq -r '.delta.tokens')
if [ "$DELTA_TOK" -lt 0 ]; then
  pass "T2d: v2 tokens reduced relative to v1 (delta=$DELTA_TOK)"
else
  fail "T2d: v2 tokens reduced relative to v1" "delta=$DELTA_TOK"
fi
assert_eq "T2e: v2 semantic_calls > v1 semantic_calls" "$(printf '%s' "$JSON_OUT" | jq -r '(.delta.semantic_calls > 0)')" "true"

# T3: human-readable output mode works
TXT_OUT=$(bash "$BENCH_SH" --dry-run --runs 1 --compare 3.1.0 3.2.0 --out "$OUT_DIR")
if echo "$TXT_OUT" | grep -qF "3.1.0 → 3.2.0"; then
  pass "T3: text compare prints version comparison table"
else
  fail "T3: text compare prints version comparison table" "missing header"
fi

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
