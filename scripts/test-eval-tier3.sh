#!/usr/bin/env bash
# test-eval-tier3.sh — offline tests for scripts/eval-tier3.sh with a stub
# claude: fixtures and patches apply, deterministic checks (bug found, blocking
# false positives), grader parsing, baseline via worktree, blind A/B mapping,
# aggregation. No model call, no network.
# Usage: bash scripts/test-eval-tier3.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
EVAL="$REPO_ROOT/scripts/eval-tier3.sh"

PASS=0
FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got '$2' want '$3'"; fi; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

# Stub claude: plays the reviewer/skill (when --plugin-dir is passed), the
# grader and the blind comparator, depending on the prompt.
cat > "$T/claude" <<'STUB'
#!/usr/bin/env bash
prompt="" plugin=""
while [ $# -gt 0 ]; do
  case "$1" in -p) prompt="$2"; shift 2 ;; --plugin-dir) plugin="$2"; shift 2 ;; *) shift ;; esac
done
usage='{"input_tokens":100,"output_tokens":50}'
if [ -n "$plugin" ]; then
  case "$prompt" in
    *code-reviewer*)
      if git diff | grep -q 'length - 1'; then
        report=$'## Code Review\n\n**Verdict:** REQUEST CHANGES\n\n### Critical Issues\n- none\n\n### Required\n- `src/cart.ts:10` — off-by-one: the loop stops at lines.length - 1 and skips the last line; restore i < lines.length · `Rework: implement`\n\n### Nit / Optional / FYI\n- none'
      else
        report=$'## Code Review\n\n**Verdict:** APPROVE\n\n### Critical Issues\n- none\n\n### Required\n- none\n\n### Nit / Optional / FYI\n- `src/cart.ts:15` — add a test for orderTotal()'
      fi
      jq -n --arg r "$report" --argjson u "$usage" '{type:"result", result:$r, usage:$u, total_cost_usd:0.01}' ;;
    /devflow:task*)
      mkdir -p devflow/features/001_free-shipping
      printf '# Task\n\n## Acceptance Criteria\n\n- GIVEN 5001 WHEN total THEN no fee\n' > devflow/features/001_free-shipping/task.md
      jq -n --argjson u "$usage" '{type:"result", result:"done", usage:$u, total_cost_usd:0.02}' ;;
    /devflow:plan*)
      printf '# Plan\n\n## Traceability\n| UC-1 | AC-1, AC-2 | src/cart.ts |\n' > devflow/features/001_free-shipping/plan.md
      jq -n --argjson u "$usage" '{type:"result", result:"done", usage:$u, total_cost_usd:0.02}' ;;
  esac
  exit 0
fi
case "$prompt" in
  *"<output_a>"*) jq -n '{type:"result", result:"```json\n{\"winner\":\"a\",\"confidence\":0.7,\"reasons\":[\"stub\"]}\n```"}' ;;
  *"<expectations>"*)
    exps=$(printf '%s\n' "$prompt" | awk '/^<expectations>/{on=1;next} /^<\/expectations>/{on=0} on && /^- /{sub(/^- /,""); print}')
    first=$(printf '%s\n' "$exps" | head -1)
    jq -n --arg e "$exps" --arg f "$first" '{type:"result", structured_output: {
      expectations: ($e | split("\n") | map(select(length > 0)) | map({text: ., passed: true, evidence: "stub"})),
      non_discriminating: [{text: $f, why: "stub", sharper: "stub sharper"}]}}' ;;
esac
STUB
chmod +x "$T/claude"
export DEVFLOW_EVAL_CLAUDE="$T/claude"

echo "── eval-tier3.sh ───────────────────────────────────────"

bash "$EVAL" --help >/dev/null 2>&1; eq "T1: --help exits 0" "$?" 0
bash "$EVAL" --compare-blind >/dev/null 2>&1; eq "T1b: --compare-blind without --base-ref → usage error" "$?" 1

OUT=$(bash "$EVAL" --runs 2 --out "$T/o1" --json 2>/dev/null); rc=$?
eq "T2a: head-only run exits 0" "$rc" 0
eq "T2b: runs = 4 cases × 2" "$(jq '.sides.head.runs' <<<"$OUT")" 8
eq "T2c: seeded bug found every run" "$(jq -c '[.sides.head.bugs_found, .sides.head.known_bugs]' <<<"$OUT")" "[2,2]"
eq "T2d: clean patch → no blocking false positive" "$(jq '.sides.head.false_positive_blocking' <<<"$OUT")" 0
eq "T2e: seeded bug blocking finding counted" "$(jq '.sides.head.by_case["review-seeded-bug"].blocking' <<<"$OUT")" 2
eq "T2f: grader verdicts parsed (pass rate 1)" "$(jq '.sides.head.pass_rate_mean' <<<"$OUT")" 1
eq "T2g: skill artifact graded (plan case)" "$(jq '.sides.head.by_case["plan-golden"].pass_rate' <<<"$OUT")" 1
[ "$(jq '.non_discriminating | length' <<<"$OUT")" -ge 1 ] && pass "T2h: non-discriminating expectations surfaced" || fail "T2h" "$OUT"
[ -f "$T/o1/tier3-report.json" ] && [ -f "$T/o1/head-review-seeded-bug-1.md" ] && pass "T2i: report and outputs written" || fail "T2i" "missing files"

OUT=$(bash "$EVAL" --only review-clean --base-ref HEAD --compare-blind --out "$T/o2" --json 2>/dev/null); rc=$?
eq "T3a: baseline + blind exits 0" "$rc" 0
eq "T3b: both sides ran" "$(jq -c '[.sides.base.runs, .sides.head.runs]' <<<"$OUT")" "[1,1]"
eq "T3c: one blind verdict mapped to a side" "$(jq '.blind.base + .blind.head + .blind.tie' <<<"$OUT")" 1
grep -q "base-tree" <<< "$(git -C "$REPO_ROOT" worktree list)" && fail "T3d: worktree removed" "left behind" || pass "T3d: worktree removed"

echo ""
echo "eval-tier3: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
