#!/bin/bash
# benchmark-headless.sh — Reproducible DevFlow pipeline benchmark harness.
# Supports --dry-run (zero-token synthetic telemetry) and --compare <v1> <v2>
# backed by templates/devflow/scripts/metrics.sh.
#
# Usage:
#   bash scripts/benchmark-headless.sh --dry-run [--runs 3] [--compare 3.1.0 3.2.0] [--out <dir>] [--json]
#   bash scripts/benchmark-headless.sh --compare-ref <git-ref> --runner '<cmd with {plugin_dir}>' [--runs 3]
#        [--max-regression 15] [--update-baselines] [--out <dir>] [--json]
#   bash scripts/benchmark-headless.sh --compare-dirs <base-metrics-dir> <head-metrics-dir> [--max-regression 15] [--json]
#
# --compare-ref builds dist/devflow at <ref> in a throwaway git worktree, runs
# every task N times against that build (base) and against the current
# dist/devflow (head), each run in a fresh DevFlow fixture project, and gates:
# exit 3 when head's mean tokens per run exceed base by more than
# --max-regression percent (default 15) without a higher pass rate.
# --compare-dirs applies the same statistics and gate to two existing
# .devflow-metrics folders (offline; used by the tests).

set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
METRICS_SH="$REPO_ROOT/templates/devflow/scripts/metrics.sh"
DEFAULT_TASKS="$SCRIPT_DIR/benchmarks/tasks.json"

DRY_RUN=0
RUNS=1
V1="3.1.0"
V2="3.2.0"
TASKS_FILE="$DEFAULT_TASKS"
OUT_DIR=""
RUNNER="${DEVFLOW_BENCHMARK_RUNNER:-}"
JSON_MODE=0
COMPARE_REF=""
BASE_MDIR=""
HEAD_MDIR=""
MAX_REGRESSION=15
UPDATE_BASELINES=0

usage() {
  cat <<'EOF'
Usage: bash scripts/benchmark-headless.sh [options]

Options:
  --dry-run             Generate synthetic offline benchmark metrics (0 tokens)
  --runs <N>            Iterations per task/version (default: 1)
  --compare <v1> <v2>   Versions to compare via metrics.sh (default: 3.1.0 3.2.0)
  --tasks <path>        Task fixture JSON (default: scripts/benchmarks/tasks.json)
  --out <dir>           Output workspace for .devflow-metrics and comparison.json
  --runner <cmd>        Headless agent command for live runs (e.g. "claude -p")
  --json                Print JSON comparison output
  --compare-ref <ref>   Live A/B: dist/devflow built at <ref> (base) vs current dist/devflow (head)
  --compare-dirs <b> <h>  Statistics + regression gate over two .devflow-metrics folders (offline)
  --max-regression <N>  Token regression allowed in percent before exit 3 (default: 15)
  --update-baselines    With --compare-ref: write head means into tasks.json baseline_tokens/_cost_usd
  --help, -h            Show this help message
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --dry-run) DRY_RUN=1; shift ;;
    --runs)
      RUNS="${2:-}"
      case "$RUNS" in
        ''|*[!0-9]*|0) echo "ERROR: --runs requires a positive integer" >&2; exit 1 ;;
      esac
      shift 2
      ;;
    --compare)
      if [ "$#" -lt 3 ]; then
        echo "ERROR: --compare requires <v1> <v2>" >&2; exit 1
      fi
      V1="$2"; V2="$3"; shift 3
      ;;
    --tasks)
      TASKS_FILE="${2:-}"
      [ -f "$TASKS_FILE" ] || { echo "ERROR: tasks file not found: $TASKS_FILE" >&2; exit 1; }
      shift 2
      ;;
    --out)
      OUT_DIR="${2:-}"
      [ -n "$OUT_DIR" ] || { echo "ERROR: --out requires a directory" >&2; exit 1; }
      shift 2
      ;;
    --runner)
      RUNNER="${2:-}"
      [ -n "$RUNNER" ] || { echo "ERROR: --runner requires a command" >&2; exit 1; }
      shift 2
      ;;
    --json) JSON_MODE=1; shift ;;
    --compare-ref)
      COMPARE_REF="${2:-}"
      [ -n "$COMPARE_REF" ] || { echo "ERROR: --compare-ref requires a git ref" >&2; exit 1; }
      shift 2
      ;;
    --compare-dirs)
      if [ "$#" -lt 3 ]; then echo "ERROR: --compare-dirs requires <base-dir> <head-dir>" >&2; exit 1; fi
      BASE_MDIR="$2"; HEAD_MDIR="$3"; shift 3
      ;;
    --max-regression)
      MAX_REGRESSION="${2:-}"
      case "$MAX_REGRESSION" in ''|*[!0-9]*) echo "ERROR: --max-regression requires a non-negative integer" >&2; exit 1 ;; esac
      shift 2
      ;;
    --update-baselines) UPDATE_BASELINES=1; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "ERROR: Unknown option: $1" >&2; exit 1 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required" >&2; exit 1; }

# side_stats <metrics-dir> — per-run statistics as JSON. A run is a session in
# turns.jsonl; tokens = input + output + cache creation + cache read.
side_stats() {
  local d="$1"
  local turns="$d/turns.jsonl" ver="$d/verifications.jsonl"
  [ -s "$turns" ] || { jq -n '{runs:0, tokens_mean:0, tokens_sd:0, cost_mean:0, turns_mean:0, turns_by_step:{}, pass_rate:null}'; return 0; }
  jq -s --slurpfile v <( [ -s "$ver" ] && cat "$ver" || true ) '
    def mean: if length == 0 then 0 else (add / length) end;
    def sd: if length < 2 then 0 else (mean as $m | (map((. - $m) * (. - $m)) | add / (length - 1)) | sqrt) end;
    def tok: ((.input_tokens // 0) + (.output_tokens // 0) + (.cache_creation_tokens // 0) + (.cache_read_tokens // 0));
    group_by(.session) as $runs
    | ($runs | map(map(tok) | add)) as $t
    | ($runs | map(map(.estimated_cost_usd // 0) | add)) as $c
    | {
        runs: ($runs | length),
        tokens_mean: ($t | mean | floor),
        tokens_sd: ($t | sd | floor),
        cost_mean: (($c | mean) * 10000 | round / 10000),
        turns_mean: (($runs | map(length)) | mean * 10 | round / 10),
        turns_by_step: (map(.step // "unknown") | group_by(.) | map({key: .[0], value: ((length / ($runs | length)) * 10 | round / 10)}) | from_entries),
        pass_rate: (if ($v | length) == 0 then null else (($v | map(select(.result == "PASS")) | length) / ($v | length) * 100 | round / 100) end)
      }' "$turns"
}

# gate_report <base-dir> <head-dir> — comparison JSON; exit status of the gate
# is in .gate.status ("pass" | "fail").
gate_report() {
  local b h
  b=$(side_stats "$1"); h=$(side_stats "$2")
  jq -n --argjson b "$b" --argjson h "$h" --argjson max "$MAX_REGRESSION" '
    def pct($x; $y): if $y == 0 then 0 else ((($x - $y) / $y) * 1000 | round / 10) end;
    (pct($h.tokens_mean; $b.tokens_mean)) as $dt
    | (pct($h.cost_mean; $b.cost_mean)) as $dc
    | (($h.pass_rate // 0) > ($b.pass_rate // 0)) as $better
    | {base: $b, head: $h,
       delta_pct: {tokens: $dt, cost: $dc},
       gate: (if $b.runs == 0 or $h.runs == 0 then {status: "fail", max_regression_pct: $max, reason: "no runs recorded on one side"}
              elif $dt > $max and ($better | not) then {status: "fail", max_regression_pct: $max, reason: "tokens +\($dt)% > +\($max)% without a higher pass rate"}
              elif $dt > $max then {status: "pass", max_regression_pct: $max, reason: "tokens +\($dt)%, accepted: pass rate \($b.pass_rate) → \($h.pass_rate)"}
              else {status: "pass", max_regression_pct: $max, reason: "tokens \($dt)% within +\($max)%"} end)}'
}

print_gate() {
  local report="$1"
  if [ "$JSON_MODE" -eq 1 ]; then
    printf '%s\n' "$report"
  else
    printf '%s' "$report" | jq -r '
      "Benchmark A/B — base vs head (\(.base.runs) / \(.head.runs) runs)",
      "  tokens/run   \(.base.tokens_mean) ±\(.base.tokens_sd) → \(.head.tokens_mean) ±\(.head.tokens_sd)  (\(.delta_pct.tokens)%)",
      "  cost/run     $\(.base.cost_mean) → $\(.head.cost_mean)  (\(.delta_pct.cost)%)",
      "  turns/run    \(.base.turns_mean) → \(.head.turns_mean)",
      "  pass rate    \(.base.pass_rate // "n/a") → \(.head.pass_rate // "n/a")",
      "  turns/step   " + ([.head.turns_by_step | to_entries[] | "\(.key)=\(.value)"] | join(" ")),
      "Gate: \(.gate.status | ascii_upcase) — \(.gate.reason)"'
  fi
  [ "$(printf '%s' "$report" | jq -r '.gate.status')" = "pass" ]
}

if [ -n "$BASE_MDIR" ]; then
  [ -d "$BASE_MDIR" ] && [ -d "$HEAD_MDIR" ] || { echo "ERROR: --compare-dirs needs two existing folders" >&2; exit 1; }
  print_gate "$(gate_report "$BASE_MDIR" "$HEAD_MDIR")" || exit 3
  exit 0
fi

if [ -n "$COMPARE_REF" ]; then
  [ -n "$RUNNER" ] || { echo "ERROR: --compare-ref requires --runner '<cmd with {plugin_dir}>' (e.g. \"claude -p --plugin-dir {plugin_dir} --permission-mode acceptEdits\")" >&2; exit 1; }
  case "$RUNNER" in *"{plugin_dir}"*) ;; *) echo "ERROR: --runner must contain {plugin_dir}" >&2; exit 1 ;; esac
  git -C "$REPO_ROOT" rev-parse --verify --quiet "$COMPARE_REF^{commit}" >/dev/null || { echo "ERROR: unknown ref $COMPARE_REF" >&2; exit 1; }
  [ -d "$REPO_ROOT/dist/devflow" ] || { echo "ERROR: dist/devflow missing — run scripts/build-plugin.sh" >&2; exit 1; }
  WORK=$(mktemp -d)
  [ -n "$OUT_DIR" ] || OUT_DIR="$WORK/out"
  mkdir -p "$OUT_DIR/base/.devflow-metrics" "$OUT_DIR/head/.devflow-metrics"
  BASE_TREE="$WORK/base-tree"
  trap 'git -C "$REPO_ROOT" worktree remove --force "$BASE_TREE" >/dev/null 2>&1; rm -rf "$WORK"' EXIT
  git -C "$REPO_ROOT" worktree add --detach --quiet "$BASE_TREE" "$COMPARE_REF" || { echo "ERROR: worktree for $COMPARE_REF failed" >&2; exit 1; }
  (cd "$BASE_TREE" && bash scripts/build-plugin.sh >/dev/null 2>&1) || { echo "ERROR: build at $COMPARE_REF failed" >&2; exit 1; }
  TASK_COUNT=$(jq 'length' "$TASKS_FILE")
  for side in base head; do
    if [ "$side" = base ]; then pdir="$BASE_TREE/dist/devflow"; else pdir="$REPO_ROOT/dist/devflow"; fi
    cmd="${RUNNER//\{plugin_dir\}/$pdir}"
    read -r -a runner_cmd <<<"$cmd"
    idx=0
    while [ "$idx" -lt "$TASK_COUNT" ]; do
      prompt=$(jq -r ".[$idx].prompt" "$TASKS_FILE"); id=$(jq -r ".[$idx].id" "$TASKS_FILE")
      r=1
      while [ "$r" -le "$RUNS" ]; do
        # Fresh DevFlow project per run: hooks act only where devflow/config.md exists (ADR 0043)
        ws="$WORK/ws-$side-$id-$r"; mkdir -p "$ws/devflow"
        (cd "$ws" && git init -q && printf '# DevFlow Configuration\n\n**Layout version:** 3\n' > devflow/config.md \
          && git add -A && git -c user.name=bench -c user.email=bench@localhost commit -qm init) >/dev/null 2>&1
        echo "[$side] $id run $r/$RUNS" >&2
        mkdir -p "$OUT_DIR/$side/tasks/$id"
        (cd "$ws" && DEVFLOW_METRICS_DIR="$OUT_DIR/$side/tasks/$id" DEVFLOW_NOTIFY=off \
          "${runner_cmd[@]}" "$prompt" </dev/null >/dev/null 2>&1) || true
        r=$(( r + 1 ))
      done
      idx=$(( idx + 1 ))
    done
  done
  # Per-task folders → one folder per side for the overall statistics
  for side in base head; do
    for f in turns verifications; do
      cat "$OUT_DIR/$side"/tasks/*/"$f".jsonl > "$OUT_DIR/$side/.devflow-metrics/$f.jsonl" 2>/dev/null || true
    done
  done
  REPORT=$(gate_report "$OUT_DIR/base/.devflow-metrics" "$OUT_DIR/head/.devflow-metrics")
  printf '%s\n' "$REPORT" > "$OUT_DIR/ab-comparison.json"
  if [ "$UPDATE_BASELINES" -eq 1 ]; then
    # Per-task head means replace the hand-written baselines
    measured="{}"
    idx=0
    while [ "$idx" -lt "$TASK_COUNT" ]; do
      id=$(jq -r ".[$idx].id" "$TASKS_FILE")
      st=$(side_stats "$OUT_DIR/head/tasks/$id")
      [ "$(printf '%s' "$st" | jq '.runs')" -gt 0 ] && measured=$(jq -n --argjson m "$measured" --arg id "$id" --argjson s "$st" '$m + {($id): $s}')
      idx=$(( idx + 1 ))
    done
    tmp=$(mktemp)
    jq --argjson m "$measured" 'map(if $m[.id] then .baseline_tokens = $m[.id].tokens_mean | .baseline_cost_usd = $m[.id].cost_mean | .baseline_source = "measured" else . end)' \
      "$TASKS_FILE" > "$tmp" && mv "$tmp" "$TASKS_FILE"
    echo "baselines updated in $TASKS_FILE for $(printf '%s' "$measured" | jq 'length') task(s)" >&2
  fi
  print_gate "$REPORT" || exit 3
  exit 0
fi
[ -f "$TASKS_FILE" ] || { echo "ERROR: tasks file not found: $TASKS_FILE" >&2; exit 1; }
[ -f "$METRICS_SH" ] || { echo "ERROR: metrics.sh not found: $METRICS_SH" >&2; exit 1; }

CLEANUP_TMP=0
if [ -z "$OUT_DIR" ]; then
  OUT_DIR=$(mktemp -d)
  CLEANUP_TMP=1
fi
trap '[ "$CLEANUP_TMP" -eq 1 ] && rm -rf "$OUT_DIR"' EXIT

MDIR="$OUT_DIR/.devflow-metrics"
mkdir -p "$MDIR"

if [ "$DRY_RUN" -eq 1 ]; then
  rm -f "$MDIR/turns.jsonl" "$MDIR/tools.jsonl" "$MDIR/sessions.jsonl" "$MDIR/features.jsonl" "$MDIR/verifications.jsonl"
  TASK_COUNT=$(jq 'length' "$TASKS_FILE")
  idx=0
  while [ "$idx" -lt "$TASK_COUNT" ]; do
    feat=$(jq -r ".[$idx].feature" "$TASKS_FILE")
    base_tok=$(jq -r ".[$idx].baseline_tokens // 2000" "$TASKS_FILE")
    base_cost=$(jq -r ".[$idx].baseline_cost_usd // 0.015" "$TASKS_FILE")
    r=1
    while [ "$r" -le "$RUNS" ]; do
      for ver in "$V1" "$V2"; do
        sid="bench-${ver}-${idx}-${r}"
        if [ "$ver" = "$V1" ]; then
          in_tok="$base_tok"
          out_tok=$(( base_tok / 4 ))
          cost="$base_cost"
          lead=180
          mcp_calls=1
          exp_calls=3
        else
          # Simulate reduced context/tokens and higher semantic precision on candidate version
          in_tok=$(( (base_tok * 4) / 5 ))
          out_tok=$(( in_tok / 4 ))
          cost=$(awk -v c="$base_cost" 'BEGIN { printf "%.4f", c * 0.8 }')
          lead=140
          mcp_calls=2
          exp_calls=2
        fi
        jq -cn --arg v "$ver" --arg s "$sid" \
          '{schema:2,ts:"2026-12-06T09:00:00Z",event:"session_start",session:$s,plugin_version:$v,source:"startup"}' >> "$MDIR/sessions.jsonl"
        jq -cn --arg v "$ver" --arg s "$sid" --arg f "$feat" \
          --argjson in "$in_tok" --argjson out "$out_tok" --argjson cost "$cost" \
          '{schema:2,ts:"2026-12-06T09:01:00Z",session:$s,plugin_version:$v,feature:$f,input_tokens:$in,output_tokens:$out,context_tokens:$in,estimated_cost_usd:$cost,command:"implement",step:"devflow.implement"}' >> "$MDIR/turns.jsonl"
        ec=0
        while [ "$ec" -lt "$exp_calls" ]; do
          jq -cn --arg v "$ver" --arg s "$sid" --arg f "$feat" \
            '{schema:2,ts:"2026-12-06T09:01:10Z",session:$s,plugin_version:$v,feature:$f,tool:"Read",kind:"read",is_error:false,duration_ms:20}' >> "$MDIR/tools.jsonl"
          ec=$(( ec + 1 ))
        done
        mc=0
        while [ "$mc" -lt "$mcp_calls" ]; do
          jq -cn --arg v "$ver" --arg s "$sid" --arg f "$feat" \
            '{schema:2,ts:"2026-12-06T09:01:20Z",session:$s,plugin_version:$v,feature:$f,tool:"call_mcp_tool",kind:"other",mcp_server:"context7",mcp_tool:"query-docs",is_error:false,duration_ms:90}' >> "$MDIR/tools.jsonl"
          mc=$(( mc + 1 ))
        done
        end_iso=$(printf '2026-12-06T09:%02d:%02dZ' $(( lead / 60 )) $(( lead % 60 )))
        jq -cn --arg v "$ver" --arg s "$sid" --arg f "${feat}-${r}" \
          '{schema:2,ts:"2026-12-06T09:00:00Z",event:"start",session:$s,plugin_version:$v,feature:$f}' >> "$MDIR/features.jsonl"
        jq -cn --arg v "$ver" --arg s "$sid" --arg f "${feat}-${r}" --arg ts "$end_iso" \
          '{schema:2,ts:$ts,event:"complete",to:"pr-opened",session:$s,plugin_version:$v,feature:$f}' >> "$MDIR/features.jsonl"
        jq -cn --arg v "$ver" --arg s "$sid" --arg f "$feat" \
          '{schema:2,ts:$ts,attempt:1,result:"PASS",fail:0,session:$s,plugin_version:$v,feature:$f}' --arg ts "$end_iso" >> "$MDIR/verifications.jsonl"
      done
      r=$(( r + 1 ))
    done
    idx=$(( idx + 1 ))
  done
else
  if [ -z "$RUNNER" ]; then
    echo "ERROR: live benchmark requires --runner <cmd> or DEVFLOW_BENCHMARK_RUNNER (use --dry-run for offline smoke benchmark)" >&2
    exit 1
  fi
  echo "Running live headless benchmark against $TASKS_FILE (runs=$RUNS, runner=$RUNNER)..." >&2
  TASK_COUNT=$(jq 'length' "$TASKS_FILE")
  read -r -a runner_cmd <<<"$RUNNER"
  idx=0
  while [ "$idx" -lt "$TASK_COUNT" ]; do
    prompt=$(jq -r ".[$idx].prompt" "$TASKS_FILE")
    id=$(jq -r ".[$idx].id" "$TASKS_FILE")
    r=1
    while [ "$r" -le "$RUNS" ]; do
      run_ws="$OUT_DIR/work-${id}-${r}"
      mkdir -p "$run_ws"
      DEVFLOW_METRICS_DIR="$MDIR" "${runner_cmd[@]}" "$prompt" </dev/null >/dev/null 2>&1 || true
      r=$(( r + 1 ))
    done
    idx=$(( idx + 1 ))
  done
fi

CMP_JSON=$(DEVFLOW_METRICS_DIR="$MDIR" bash "$METRICS_SH" --compare "$V1" "$V2" --json)
printf '%s\n' "$CMP_JSON" > "$OUT_DIR/comparison.json"

if [ "$JSON_MODE" -eq 1 ]; then
  printf '%s\n' "$CMP_JSON"
else
  DEVFLOW_METRICS_DIR="$MDIR" bash "$METRICS_SH" --compare "$V1" "$V2"
  echo "Benchmark output saved to: $OUT_DIR/comparison.json"
fi
