#!/bin/bash
# benchmark-headless.sh — Reproducible DevFlow pipeline benchmark harness.
# Supports --dry-run (zero-token synthetic telemetry) and --compare <v1> <v2>
# backed by templates/devflow/scripts/metrics.sh.
#
# Usage:
#   bash scripts/benchmark-headless.sh --dry-run [--runs 3] [--compare 3.1.0 3.2.0] [--out <dir>] [--json]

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
    --help|-h) usage; exit 0 ;;
    *) echo "ERROR: Unknown option: $1" >&2; exit 1 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required" >&2; exit 1; }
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
