#!/usr/bin/env bash
# eval-tier3.sh — Tier 3 behavioral evals: run DevFlow skills/agents on fixture
# projects, grade the output against expectations, compare against a baseline.
#
# Usage:
#   bash scripts/eval-tier3.sh [--cases FILE] [--only ID] [--runs N] [--base-ref REF]
#        [--compare-blind] [--out DIR] [--json] [--grader-model M]
#
# Each case (scripts/benchmarks/tier3-cases.json):
#   kind "review": copy the fixture, apply the patch uncommitted, run the prompt
#     (a code-reviewer dispatch); deterministic checks on the report:
#     known_bugs found (file + any_of keyword), Critical/Required count when
#     expect_no_blocking (false positives on a clean patch).
#   kind "skill": run the prompt (a /devflow:<step> command) in the fixture and
#     grade the produced artifact (glob) against expectations and a golden file.
# Every case is graded by scripts/benchmarks/grader.md → {text, passed, evidence}
# per expectation, plus the expectations that do not discriminate.
# --base-ref builds dist/devflow at REF in a git worktree and runs the same
# cases on it (baseline = previous version); --compare-blind adds a blind A/B
# verdict per case (scripts/benchmarks/comparator.md).
# Aggregates: pass rate mean ± sd, known bugs found, blocking false positives,
# tokens, cost and time per side. Writes <out>/tier3-report.json.
#
# Env: DEVFLOW_EVAL_CLAUDE (default "claude") — the CLI to call (tests stub it).
# Exit: 0 report written · 1 usage error · 2 a side produced no output at all.

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BENCH="$REPO_ROOT/scripts/benchmarks"
CASES="$BENCH/tier3-cases.json"
ONLY=""
RUNS=1
BASE_REF=""
BLIND=0
OUT=""
JSON=0
GRADER_MODEL=""
CLAUDE_BIN="${DEVFLOW_EVAL_CLAUDE:-claude}"

while [ $# -gt 0 ]; do
  case "$1" in
    --cases) CASES="$2"; shift 2 ;;
    --only) ONLY="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --base-ref) BASE_REF="$2"; shift 2 ;;
    --compare-blind) BLIND=1; shift ;;
    --out) OUT="$2"; shift 2 ;;
    --json) JSON=1; shift ;;
    --grader-model) GRADER_MODEL="$2"; shift 2 ;;
    -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) echo "eval-tier3: unknown option $1" >&2; exit 1 ;;
  esac
done
case "$RUNS" in ''|*[!0-9]*|0) echo "eval-tier3: --runs needs a positive integer" >&2; exit 1 ;; esac
command -v jq >/dev/null 2>&1 || { echo "eval-tier3: jq required" >&2; exit 1; }
[ -f "$CASES" ] || { echo "eval-tier3: cases file not found: $CASES" >&2; exit 1; }
[ -n "$BASE_REF" ] || [ "$BLIND" -eq 0 ] || { echo "eval-tier3: --compare-blind needs --base-ref" >&2; exit 1; }
[ -d "$REPO_ROOT/dist/devflow" ] || { echo "eval-tier3: dist/devflow missing — run scripts/build-plugin.sh" >&2; exit 1; }

WORK=$(mktemp -d)
[ -n "$OUT" ] || OUT="$WORK/out"
mkdir -p "$OUT"
BASE_TREE="$WORK/base-tree"
cleanup() { [ -d "$BASE_TREE" ] && git -C "$REPO_ROOT" worktree remove --force "$BASE_TREE" >/dev/null 2>&1; rm -rf "$WORK"; }
trap cleanup EXIT

SIDES="head"
if [ -n "$BASE_REF" ]; then
  git -C "$REPO_ROOT" rev-parse --verify --quiet "$BASE_REF^{commit}" >/dev/null || { echo "eval-tier3: unknown ref $BASE_REF" >&2; exit 1; }
  git -C "$REPO_ROOT" worktree add --detach --quiet "$BASE_TREE" "$BASE_REF" || exit 1
  (cd "$BASE_TREE" && bash scripts/build-plugin.sh >/dev/null 2>&1) || { echo "eval-tier3: build at $BASE_REF failed" >&2; exit 1; }
  SIDES="base head"
fi
plugin_dir() { if [ "$1" = base ]; then echo "$BASE_TREE/dist/devflow"; else echo "$REPO_ROOT/dist/devflow"; fi; }

# blocking_count <report> — bullets under "### Critical Issues" and "### Required"
blocking_count() {
  awk '/^### (Critical Issues|Critical|Required)[[:space:]]*$/{on=1; next} /^#/{on=0}
       on && /^[[:space:]]*- / && !/^[[:space:]]*- *(none|None|—|-)[[:space:]]*\.?$/ {n++} END{print n+0}' "$1"
}

# grade <output-file> <expectations-json> <golden-file|""> — grader JSON on stdout
grade() {
  local outf="$1" exps="$2" golden="$3" prompt
  prompt="$(cat "$BENCH/grader.md")

<expectations>
$(printf '%s' "$exps" | jq -r '.[] | "- " + .')
</expectations>
$( [ -n "$golden" ] && printf '\n<golden>\n%s\n</golden>\n' "$(cat "$golden")" )
<output>
$(sed 's#</output>#\&lt;/output>#g' "$outf")
</output>

Grade the output in <output> against <expectations>. Return only the JSON."
  local args=(-p "$prompt" --output-format json --no-session-persistence --disallowedTools Bash Write Edit MultiEdit NotebookEdit WebFetch WebSearch)
  [ -n "$GRADER_MODEL" ] && args+=(--model "$GRADER_MODEL")
  "$CLAUDE_BIN" "${args[@]}" 2>/dev/null \
    | jq -c '(.structured_output // (.result | fromjson? // (capture("(?s)```(?:json)?\\s*(?<j>\\{.*\\})\\s*```").j | fromjson?))) // {expectations: [], error: "grader returned no JSON"}' 2>/dev/null \
    || echo '{"expectations":[],"error":"grader failed"}'
}

RESULTS="$OUT/results.jsonl"
: > "$RESULTS"
NCASES=$(jq 'length' "$CASES")
for side in $SIDES; do
  pdir=$(plugin_dir "$side")
  i=0
  while [ "$i" -lt "$NCASES" ]; do
    case_json=$(jq -c ".[$i]" "$CASES"); i=$((i + 1))
    id=$(printf '%s' "$case_json" | jq -r '.id')
    [ -z "$ONLY" ] || [ "$ONLY" = "$id" ] || continue
    kind=$(printf '%s' "$case_json" | jq -r '.kind')
    r=1
    while [ "$r" -le "$RUNS" ]; do
      ws="$WORK/ws-$side-$id-$r"
      cp -R "$BENCH/$(printf '%s' "$case_json" | jq -r '.fixture')" "$ws"
      (cd "$ws" && git init -q && git add -A && git -c user.name=eval -c user.email=eval@localhost commit -qm fixture) >/dev/null 2>&1
      patch=$(printf '%s' "$case_json" | jq -r '.patch // empty')
      [ -n "$patch" ] && (cd "$ws" && git apply "$BENCH/$patch") 2>/dev/null
      echo "[$side] $id run $r/$RUNS" >&2
      raw="$WORK/raw-$side-$id-$r.json"
      start=$(date +%s)
      (cd "$ws" && DEVFLOW_NOTIFY=off DEVFLOW_METRICS_DIR=off "$CLAUDE_BIN" -p "$(printf '%s' "$case_json" | jq -r '.prompt')" \
        --plugin-dir "$pdir" --output-format json --permission-mode acceptEdits --no-session-persistence) > "$raw" 2>/dev/null || true
      secs=$(( $(date +%s) - start ))
      outf="$WORK/out-$side-$id-$r.md"
      if [ "$kind" = skill ]; then
        art=$(cd "$ws" && compgen -G "$(printf '%s' "$case_json" | jq -r '.artifact')" | head -1 || true)
        if [ -n "$art" ]; then cp "$ws/$art" "$outf"; else : > "$outf"; fi
      else
        jq -r '.result // empty' "$raw" > "$outf" 2>/dev/null || : > "$outf"
      fi
      cp "$outf" "$OUT/$side-$id-$r.md"
      # Deterministic checks
      bugs=$(printf '%s' "$case_json" | jq -c '.known_bugs // []')
      found=$(jq -c --rawfile o "$outf" '[.[] | . as $b | select(($o | ascii_downcase | contains($b.file | ascii_downcase)) and any($b.any_of[]; . as $k | $o | ascii_downcase | contains($k | ascii_downcase))) | .id]' <<<"$bugs")
      blocking=$(blocking_count "$outf")
      golden=$(printf '%s' "$case_json" | jq -r '.golden // empty'); [ -n "$golden" ] && golden="$BENCH/$golden"
      if [ -s "$outf" ]; then
        graded=$(grade "$outf" "$(printf '%s' "$case_json" | jq -c '.expectations')" "$golden")
      else
        graded='{"expectations":[],"error":"no output"}'
      fi
      jq -cn --arg side "$side" --arg id "$id" --argjson run "$r" --argjson c "$case_json" \
        --argjson found "$found" --argjson blocking "$blocking" --argjson secs "$secs" \
        --argjson g "$graded" --slurpfile raw <(jq -c '.' "$raw" 2>/dev/null || echo '{}') '
        ($raw[0] // {}) as $r
        | ($g.expectations // []) as $e
        | {side: $side, id: $id, run: $run, kind: $c.kind,
           expectations: $e,
           pass_rate: (if ($e | length) == 0 then 0 else (($e | map(select(.passed)) | length) / ($e | length)) end),
           non_discriminating: ($g.non_discriminating // []),
           known_bugs: (($c.known_bugs // []) | length), bugs_found: $found,
           blocking: $blocking,
           false_positive_blocking: (if $c.expect_no_blocking then $blocking else 0 end),
           grader_error: ($g.error // null),
           tokens: (($r.usage.input_tokens // 0) + ($r.usage.output_tokens // 0) + ($r.usage.cache_creation_input_tokens // 0) + ($r.usage.cache_read_input_tokens // 0)),
           cost_usd: ($r.total_cost_usd // 0), seconds: $secs}' >> "$RESULTS"
      r=$((r + 1))
    done
  done
done

# Blind A/B per case and run: order randomised, verdict mapped back to base/head
if [ "$BLIND" -eq 1 ]; then
  while IFS= read -r id; do
    r=1
    while [ "$r" -le "$RUNS" ]; do
      b="$OUT/base-$id-$r.md" h="$OUT/head-$id-$r.md"
      [ -f "$b" ] && [ -f "$h" ] || { r=$((r + 1)); continue; }
      if [ $((RANDOM % 2)) -eq 0 ]; then A="$b" B="$h" AMAP=base; else A="$h" B="$b" AMAP=head; fi
      prompt="$(cat "$BENCH/comparator.md")

<task>$(jq -r --arg id "$id" '.[] | select(.id == $id) | .prompt' "$CASES")</task>
<expectations>
$(jq -r --arg id "$id" '.[] | select(.id == $id) | .expectations[] | "- " + .' "$CASES")
</expectations>
<output_a>
$(cat "$A")
</output_a>
<output_b>
$(cat "$B")
</output_b>

Return only the JSON."
      v=$("$CLAUDE_BIN" -p "$prompt" --output-format json --no-session-persistence --disallowedTools Bash Write Edit MultiEdit NotebookEdit WebFetch WebSearch 2>/dev/null \
          | jq -c '(.structured_output // (.result | fromjson? // (capture("(?s)```(?:json)?\\s*(?<j>\\{.*\\})\\s*```").j | fromjson?))) // {winner:"tie", reasons:["comparator returned no JSON"]}' 2>/dev/null || echo '{"winner":"tie"}')
      jq -cn --arg id "$id" --argjson run "$r" --arg amap "$AMAP" --argjson v "$v" '
        {side: "blind", id: $id, run: $run,
         winner: (if $v.winner == "tie" then "tie" elif ($v.winner == "a") == ($amap == "base") then "base" else "head" end),
         reasons: ($v.reasons // [])}' >> "$RESULTS"
      r=$((r + 1))
    done
  done < <(jq -r '.[].id' "$CASES" | { [ -n "$ONLY" ] && grep -xF "$ONLY" || cat; })
fi

REPORT=$(jq -s '
  def mean: if length == 0 then 0 else add / length end;
  def sd: if length < 2 then 0 else (mean as $m | (map((. - $m) * (. - $m)) | add / (length - 1)) | sqrt) end;
  def r2: . * 100 | round / 100;
  (map(select(.side != "blind")) | group_by(.side) | map({key: .[0].side, value: {
      runs: length,
      pass_rate_mean: (map(.pass_rate) | mean | r2), pass_rate_sd: (map(.pass_rate) | sd | r2),
      known_bugs: (map(.known_bugs) | add), bugs_found: (map(.bugs_found | length) | add),
      false_positive_blocking: (map(.false_positive_blocking) | add),
      tokens_mean: (map(.tokens) | mean | floor), cost_mean: (map(.cost_usd) | mean | . * 10000 | round / 10000),
      seconds_mean: (map(.seconds) | mean | floor),
      grader_errors: (map(select(.grader_error != null)) | length),
      by_case: (group_by(.id) | map({key: .[0].id, value: {pass_rate: (map(.pass_rate) | mean | r2), bugs_found: (map(.bugs_found | length) | add), blocking: (map(.blocking) | add)}}) | from_entries)
    }}) | from_entries) as $sides
  | (map(select(.side == "blind")) | {base: map(select(.winner == "base")) | length, head: map(select(.winner == "head")) | length, tie: map(select(.winner == "tie")) | length}) as $blind
  | (map(.non_discriminating // [] | .[]) | unique_by(.text)) as $nd
  | {sides: $sides, blind: (if ($blind.base + $blind.head + $blind.tie) > 0 then $blind else null end), non_discriminating: $nd}
' "$RESULTS")
printf '%s\n' "$REPORT" > "$OUT/tier3-report.json"

if [ "$JSON" -eq 1 ]; then
  printf '%s\n' "$REPORT"
else
  printf '%s' "$REPORT" | jq -r '
    (.sides | to_entries[] | "\(.key): pass rate \(.value.pass_rate_mean) ±\(.value.pass_rate_sd) · bugs \(.value.bugs_found)/\(.value.known_bugs) · blocking false positives \(.value.false_positive_blocking) · \(.value.tokens_mean) tok · $\(.value.cost_mean) · \(.value.seconds_mean)s/run (\(.value.runs) runs)"),
    (if .blind then "blind A/B: head \(.blind.head) · base \(.blind.base) · tie \(.blind.tie)" else empty end),
    (if (.non_discriminating | length) > 0 then "non-discriminating expectations:", (.non_discriminating[] | "  - \(.text) → \(.sharper // .why)") else empty end)'
  echo "report: $OUT/tier3-report.json"
fi
# A side with no output at all means the run itself broke, not the skill
jq -e '[.sides[] | select(.tokens_mean == 0 and .pass_rate_mean == 0)] | length == 0' "$OUT/tier3-report.json" >/dev/null || exit 2
exit 0
