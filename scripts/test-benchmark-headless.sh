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
if grep -qF "3.1.0 → 3.2.0" <<< "$TXT_OUT"; then
  pass "T3: text compare prints version comparison table"
else
  fail "T3: text compare prints version comparison table" "missing header"
fi

# T4: --compare-dirs statistics and the token regression gate (offline)
mk_side() { # mk_side <dir> <tokens per run...> ; PASS verifications unless MK_FAILS=n
  local d="$1"; shift; mkdir -p "$d"; : > "$d/turns.jsonl"; : > "$d/verifications.jsonl"
  local i=0 t
  for t in "$@"; do
    i=$((i + 1))
    jq -cn --arg s "s$i" --argjson t "$t" '{session:$s, step:"devflow.implement", input_tokens:$t, output_tokens:0, estimated_cost_usd:($t/100000)}' >> "$d/turns.jsonl"
    if [ "$i" -le "${MK_FAILS:-0}" ]; then r=FAIL; else r=PASS; fi
    jq -cn --arg s "s$i" --arg r "$r" '{session:$s, result:$r}' >> "$d/verifications.jsonl"
  done
}
G=$(mktemp -d)
mk_side "$G/base" 1000 1200 1100
mk_side "$G/ok" 1150 1200 1250
mk_side "$G/bad" 1500 1400 1600
OUT=$(bash "$BENCH_SH" --compare-dirs "$G/base" "$G/ok" --json); rc=$?
assert_eq "T4a: +9.1% within 15% → exit 0" "$rc" "0"
assert_eq "T4b: base mean/sd per run" "$(printf '%s' "$OUT" | jq -c '[.base.runs, .base.tokens_mean, .base.tokens_sd]')" "[3,1100,100]"
set +e
OUT=$(bash "$BENCH_SH" --compare-dirs "$G/base" "$G/bad" --json); rc=$?
set -e
assert_eq "T4c: +36.4% regression → exit 3" "$rc" "3"
assert_eq "T4d: gate reason names the regression" "$(printf '%s' "$OUT" | jq -r '.gate.status')" "fail"
MK_FAILS=1 mk_side "$G/base" 1000 1200 1100
set +e
bash "$BENCH_SH" --compare-dirs "$G/base" "$G/bad" --json >/dev/null; rc=$?
set -e
assert_eq "T4e: regression accepted when pass rate improves" "$rc" "0"
TXT=$(bash "$BENCH_SH" --compare-dirs "$G/base" "$G/ok")
grep -qF "Gate: PASS" <<< "$TXT" && pass "T4f: text report prints the gate" || fail "T4f: text report" "$TXT"

# T5: --compare-ref end to end with a stub runner (no model calls)
STUB="$G/stub-runner.sh"
cat > "$STUB" <<'STUBEOF'
#!/bin/sh
# stub-runner.sh --plugin-dir <dir> <prompt>: one turn row per run
[ -f devflow/config.md ] || exit 1
jq -cn --arg s "$$-$(date +%s%N)" '{session:$s, step:"devflow.task", input_tokens:900, output_tokens:100}' >> "$DEVFLOW_METRICS_DIR/turns.jsonl"
STUBEOF
chmod +x "$STUB"
cp "$SCRIPT_DIR/benchmarks/tasks.json" "$G/tasks.json"
set +e
OUT=$(bash "$BENCH_SH" --compare-ref HEAD --runner "$STUB --plugin-dir {plugin_dir}" --tasks "$G/tasks.json" --runs 2 --out "$G/ab" --update-baselines --json 2>/dev/null); rc=$?
set -e
assert_eq "T5a: same tokens on both sides → exit 0" "$rc" "0"
assert_eq "T5b: runs per side = tasks × runs" "$(printf '%s' "$OUT" | jq -c '[.base.runs, .head.runs]')" "[6,6]"
assert_eq "T5c: baselines measured per task" "$(jq -c '[.[] | .baseline_tokens, .baseline_source] | unique' "$G/tasks.json")" '[1000,"measured"]'
grep -q "base-tree" <<< "$(git -C "$SCRIPT_DIR/.." worktree list)" && fail "T5d: worktree cleaned up" "left behind" || pass "T5d: worktree cleaned up"
rm -rf "$G"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
