#!/bin/bash
# metrics.sh — DevFlow Telemetry & Metrics Dashboard.
# Aggregates the local telemetry folder (.devflow-metrics/, gitignored) into one
# report: bash-filter token savings, tokens/cost per feature and step, command
# durations, context-window use and compactions, context injected by devflow
# hooks, tool/skill/MCP/subagent usage, sessions, pass@1 and retry loops.
# Schema of every file: skills/devflow-metrics/references/telemetry-schema.md
#
# Usage:
#   bash metrics.sh [--json] [--feature <name>] [--since <YYYY-MM-DD>] [--retro <feature>]
#
# Reads DEVFLOW_METRICS_DIR (default .devflow-metrics); pre-2.1 root-level logs
# (.devflow-metrics.jsonl, .devflow-filter-stats.jsonl) are read when the folder
# has no counterpart yet.
#
# Exit codes:
#   0: Success (metrics displayed or empty state reported)
#   1: Invalid argument or fatal error

set -euo pipefail

FORMAT="text"
FEATURE_FILTER=""
SINCE=""
RETRO_MODE=0
RETRO_FEATURE=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --json)
      FORMAT="json"
      shift
      ;;
    --feature)
      if [[ -z "${2:-}" ]]; then
        echo "ERROR: --feature requires a name" >&2
        exit 1
      fi
      FEATURE_FILTER="$2"
      shift 2
      ;;
    --retro)
      RETRO_MODE=1
      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        RETRO_FEATURE="$2"
        shift 2
      else
        shift
      fi
      ;;
    --since)
      if [[ -z "${2:-}" ]]; then
        echo "ERROR: --since requires a date (YYYY-MM-DD)" >&2
        exit 1
      fi
      SINCE="$2"
      shift 2
      ;;
    --help|-h)
      echo "Usage: bash metrics.sh [--json] [--feature <name>] [--since <YYYY-MM-DD>] [--retro <feature>]"
      exit 0
      ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      exit 1
      ;;
  esac
done

if [ "$RETRO_MODE" -eq 1 ]; then
  [ -n "$RETRO_FEATURE" ] || RETRO_FEATURE="$FEATURE_FILTER"
  if [ -z "$RETRO_FEATURE" ]; then
    echo "ERROR: --retro requires a feature name" >&2
    exit 1
  fi
  FEATURE_FILTER="$RETRO_FEATURE"
fi

command -v jq >/dev/null 2>&1 || { echo "ERROR: jq is required" >&2; exit 1; }

METRICS_DIR="${DEVFLOW_METRICS_DIR:-.devflow-metrics}"
OBSERVE_LOG_FILE=".devflow-observe.jsonl"
LEARNINGS_FILE=".devflow-learnings.jsonl"
TEST_SUMMARY_FILE=".devflow-test-summary.json"

# log_path <name> <legacy-root-file> [override] — folder file, else legacy root file
log_path() {
  local name="$1" legacy="$2" override="${3:-}"
  if [ -n "$override" ]; then printf '%s' "$override"; return 0; fi
  if [ -f "$METRICS_DIR/$name.jsonl" ] || [ -f "$METRICS_DIR/$name.jsonl.1" ] || [ -z "$legacy" ] || [ ! -f "$legacy" ]; then
    printf '%s' "$METRICS_DIR/$name.jsonl"
  else
    printf '%s' "$legacy"
  fi
}

# read_log <path> [feature-filtered] — rotated + current rows as one JSON array,
# filtered by --since (and by --feature when the second arg is "feature").
read_log() {
  local path="$1" by_feature="${2:-}" feat=""
  [ "$by_feature" = "feature" ] && feat="$FEATURE_FILTER"
  { [ -f "$path.1" ] && cat "$path.1"; [ -f "$path" ] && cat "$path"; true; } 2>/dev/null \
    | jq -R 'fromjson? // empty' 2>/dev/null \
    | jq -s --arg since "$SINCE" --arg feat "$feat" '
        map(select(type == "object")
            | select($since == "" or (.ts // "") >= $since)
            | select($feat == "" or .feature == $feat))' 2>/dev/null || echo '[]'
}

# Rows go through temp files (--slurpfile): logs reach MBs, past ARG_MAX for --argjson
ROWS=$(mktemp -d 2>/dev/null || mktemp -d -t devflow-metrics)
trap 'rm -rf "$ROWS"' EXIT
read_log "$(log_path filter-stats .devflow-filter-stats.jsonl "${DEVFLOW_FILTER_STATS:-}")" > "$ROWS/filter.json"
read_log "$(log_path turns .devflow-metrics.jsonl "${DEVFLOW_METRICS_LOG:-}")" feature > "$ROWS/turns.json"
read_log "$METRICS_DIR/tools.jsonl" feature > "$ROWS/tools.json"
read_log "$METRICS_DIR/context.jsonl" > "$ROWS/context.json"
read_log "$METRICS_DIR/sessions.jsonl" > "$ROWS/sessions.json"
read_log "$METRICS_DIR/prompts.jsonl" feature > "$ROWS/prompts.json"
read_log "$METRICS_DIR/subagents.jsonl" feature > "$ROWS/subagents.json"
read_log "$METRICS_DIR/features.jsonl" feature > "$ROWS/features.json"
read_log "$METRICS_DIR/feedback.jsonl" feature > "$ROWS/feedback.json"

# ── 1b. Per-feature Retro (--retro <feature>) ────────────────────────────────
if [ "$RETRO_MODE" -eq 1 ]; then
  read_log "$OBSERVE_LOG_FILE" feature > "$ROWS/observe.json"
  read_log "$LEARNINGS_FILE" feature > "$ROWS/learnings.json"

  FEAT_DIR=""
  if [ -d "devflow/features/$RETRO_FEATURE" ]; then
    FEAT_DIR="devflow/features/$RETRO_FEATURE"
  elif [ -d "devflow/features" ]; then
    FEAT_DIR=$(find "devflow/features" -maxdepth 1 -type d -name "${RETRO_FEATURE}_*" 2>/dev/null | sort | head -1 || true)
  fi

  PLAN_STATUS=""
  PLAN_REWORKS=0
  VER_PASS=0
  VER_PARTIAL=0
  VER_FAIL=0
  VER_RESULT=""
  HAS_VER=0
  ERR_TRIED=0
  RUN_BUMPS=0

  if [ -n "$FEAT_DIR" ] && [ -f "$FEAT_DIR/plan.md" ]; then
    PLAN_STATUS=$(grep -m1 '^\*\*Status:\*\*' "$FEAT_DIR/plan.md" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//; s/[[:space:]]*$//' | tr -d '\r' || true)
    PLAN_REWORKS=$(grep -m1 '^\*\*Plan reworks:\*\*' "$FEAT_DIR/plan.md" 2>/dev/null | grep -oE '[0-9]+' | head -1 || true)
    PLAN_REWORKS="${PLAN_REWORKS:-0}"
  fi
  if [ -n "$FEAT_DIR" ] && [ -f "$FEAT_DIR/verification.md" ]; then
    HAS_VER=1
    VER_RESULT=$(grep -m1 '^\*\*Result:\*\*' "$FEAT_DIR/verification.md" 2>/dev/null | sed 's/^\*\*Result:\*\*[[:space:]]*//; s/[[:space:]]*$//' | awk '{print $1}' | tr -d '\r' || true)
    VER_PASS=$(grep -cE '\|[[:space:]]*PASS[[:space:]]*\|[[:space:]]*$' "$FEAT_DIR/verification.md" 2>/dev/null || true)
    VER_PARTIAL=$(grep -cE '\|[[:space:]]*PARTIAL[[:space:]]*\|[[:space:]]*$' "$FEAT_DIR/verification.md" 2>/dev/null || true)
    VER_FAIL=$(grep -cE '\|[[:space:]]*FAIL[[:space:]]*\|[[:space:]]*$' "$FEAT_DIR/verification.md" 2>/dev/null || true)
  fi
  if [ -n "$FEAT_DIR" ] && [ -f "$FEAT_DIR/.checkpoint.json" ]; then
    ERR_TRIED=$(jq -r '(.errors_tried // []) | length' "$FEAT_DIR/.checkpoint.json" 2>/dev/null || echo 0)
  fi
  if [ -f ".devflow-run.json" ]; then
    RUN_BUMPS=$(jq -r --arg f "$RETRO_FEATURE" 'if .feature == $f then (.ship_grader_iteration_count // 0) else 0 end' ".devflow-run.json" 2>/dev/null || echo 0)
  fi

  RETRO_JSON=$(jq -n \
    --arg feature "$RETRO_FEATURE" \
    --arg plan_status "$PLAN_STATUS" \
    --argjson plan_reworks "${PLAN_REWORKS:-0}" \
    --argjson has_ver "${HAS_VER:-0}" \
    --arg ver_result "$VER_RESULT" \
    --argjson ver_pass "${VER_PASS:-0}" \
    --argjson ver_partial "${VER_PARTIAL:-0}" \
    --argjson ver_fail "${VER_FAIL:-0}" \
    --argjson err_tried "${ERR_TRIED:-0}" \
    --argjson run_bumps "${RUN_BUMPS:-0}" \
    --slurpfile turns "$ROWS/turns.json" \
    --slurpfile tools "$ROWS/tools.json" \
    --slurpfile features "$ROWS/features.json" \
    --slurpfile sessions "$ROWS/sessions.json" \
    --slurpfile observe "$ROWS/observe.json" \
    --slurpfile learnings "$ROWS/learnings.json" '
    def clamp($lo; $hi): if . < $lo then $lo elif . > $hi then $hi else . end;
    def r1: (. * 10 | round) / 10;
    ($turns[0]) as $turns | ($tools[0]) as $tools | ($features[0]) as $feats |
    ($sessions[0]) as $sess | ($observe[0]) as $obs | ($learnings[0]) as $learn |

    ([$feats[] | select(.event == "ship_bump")] | length) as $bump_evts |
    ([$bump_evts, $run_bumps] | max) as $ship_bumps |
    ([$feats[] | select(.to == "blocked" or .status == "blocked")] | length) as $blocked |
    ([$feats[] | select(.event == "status_change" and ((.from == "implemented" or .from == "beautified" or .from == "tested" or .from == "shipped") and (.to == "implementing" or .to == "ready")))] | length) as $backward |

    ([$turns[] | .session // empty] + [$tools[] | .session // empty] | unique) as $feat_sessions |

    # Repeated steps (step appearing in >1 distinct session in turns/tools)
    ((if ($turns | length) > 0 then $turns else $tools end)
      | map(select((.step // .command // "") != "") | {step: (.step // ("devflow." + .command)), session: (.session // "s0")})
      | group_by(.step)
      | map({kind: "repeated_step", step: .[0].step, tool: "—", count: (map(.session) | unique | length)})
      | map(select(.count > 1))) as $rep_steps |

    # Tool failures + bursts per (step, tool)
    (if ($tools | length) > 0 then $tools
     else [$obs[] | select(.event == "post") | {step: (.step // "unknown"), tool: (.tool // "unknown"), is_error: (.is_error // false), error_msg: (.error_msg // "")}]
     end) as $t_events |

    ([$t_events[] | select(.is_error == true)]
      | group_by([(.step // (if (.command // "") != "" then "devflow." + .command else "unknown" end)), (.tool // "unknown")])
      | map({kind: "tool_errors", step: (.[0].step // (if (.[0].command // "") != "" then "devflow." + .[0].command else "unknown" end)), tool: (.[0].tool // "unknown"), count: length})) as $err_hits |

    ($t_events
      | group_by([(.step // (if (.command // "") != "" then "devflow." + .command else "unknown" end)), (.tool // "unknown")])
      | map({kind: "tool_burst", step: (.[0].step // (if (.[0].command // "") != "" then "devflow." + .[0].command else "unknown" end)), tool: (.[0].tool // "unknown"), count: length})
      | map(select(.count >= 3))) as $burst_hits |

    ($err_hits + $rep_steps + $burst_hits | sort_by(-.count, .kind) | .[0:5]) as $top_hits |

    # Tools signals
    ([$learn[] | select(.type == "retry_loop")] | length) as $retry_loops |
    ([$obs[] | select(.event == "pre" and (.read // "") != "")]) as $reads |
    (($reads | length) - ($reads | map([.session, .read]) | unique | length)) as $dup_reads |
    ($t_events | length) as $t_total |
    ([$t_events[] | select(.is_error == true)] | length) as $t_err |
    (if $t_total > 0 then (($t_err * 100 / $t_total) | r1) else 0 end) as $err_pct |

    # Latency signals (per-step total duration p90 vs median)
    ($turns | map(select((.duration_sec // 0) > 0))
      | group_by(.step // (if (.command // "") != "" then "devflow." + .command else "unknown" end))
      | map(map(.duration_sec // 0) | add) | sort) as $step_durs |
    (if ($step_durs | length) >= 2 then
       ($step_durs[($step_durs | length / 2 | floor)]) as $med |
       ($step_durs[((($step_durs | length) - 1) * 0.9 | floor)]) as $p90 |
       (if $med > 0 then (($p90 / $med) | r1) else 1 end)
     else 1 end) as $lat_ratio |

    # Tokens signals
    ([$turns[] | .compactions // 0] | add // 0) as $turn_comp |
    ([$sess[] | select(.event == "compact" and (.session as $s | ($feat_sessions | index($s)) != null))] | length) as $sess_comp |
    ([$turn_comp, $sess_comp] | max) as $compactions |
    ([$turns[] | .context_tokens // empty]) as $ctx_list |
    (if ($ctx_list | length) > 0 then (($ctx_list | add) / ($ctx_list | length) | floor) else 0 end) as $avg_ctx |
    ([$turns[] | .input_tokens // 0] | add // 0) as $in_t |
    ([$turns[] | .cache_creation_tokens // 0] | add // 0) as $cc_t |
    ([$turns[] | .cache_read_tokens // 0] | add // 0) as $cr_t |
    ($in_t + $cc_t + $cr_t) as $prompt_t |
    (if $prompt_t > 0 then (($cr_t * 100 / $prompt_t) | r1) else 0 end) as $cache_pct |

    # Recovery signals
    ([$t_events[] | select(.is_error == true and (.error_msg // "") != "")] | group_by(.error_msg) | map(select(length >= 2)) | length) as $ident_err |
    ($ident_err + $err_tried) as $recovery_rounds |
    ([$obs[] | select(.event == "pre" and .kind == "shell" and ((.cmd // "") | test("verify-stamp") | not)
      and ((.cmd // "") | test("(^|[;&|[:space:]])((pnpm|npm|yarn|bun)( [^;&|]*)? (run )?(test|t|lint|typecheck|build|format|e2e)([:[:space:]]|$)|(npx|bunx) (tsc|eslint|prettier|jest|vitest|playwright test)|flutter (test|analyze)|dart analyze)")))] | length) as $unstamped |

    # Delivery signals
    ([$feats[] | select(.event == "complete" or .to == "pr-opened")] | length) as $pr_events |
    (if $has_ver == 1 then
       (if $ver_fail > 0 or $ver_result == "FAIL" then 0
        elif $ver_partial > 0 and $ver_pass == 0 then 3
        elif $ver_partial > 0 then 4
        else 5 end)
     elif $pr_events > 0 then 5
     else 2 end) as $ver_pts |
    (if $plan_status == "pr-opened" or $pr_events > 0 then 5
     elif $plan_status == "shipped" or $plan_status == "tested" then 3
     else 0 end) as $pr_pts |

    # Dimension scores
    ((25 - ($blocked * 5 + $backward * 4 + ($ship_bumps + $plan_reworks) * 3 + ($rep_steps | length) * 2)) | clamp(0; 25)) as $s_control |
    ((20 - ($retry_loops * 4 + (($dup_reads / 3) | floor | clamp(0; 6)) + (($err_pct * 0.4) | round | clamp(0; 10)))) | clamp(0; 20)) as $s_tools |
    ((20 - (if $lat_ratio > 2.0 then ((($lat_ratio - 2.0) * 4) | floor) else 0 end)) | clamp(0; 20)) as $s_latency |
    ((15 - ($compactions * 4 + (if $avg_ctx > 120000 then 3 elif $avg_ctx > 80000 then 1 else 0 end) + (if $prompt_t > 0 and $cache_pct < 30 then 3 else 0 end))) | clamp(0; 15)) as $s_tokens |
    ((10 - ($recovery_rounds * 3 + (($unstamped * 2) | clamp(0; 6)))) | clamp(0; 10)) as $s_recovery |
    (($ver_pts + $pr_pts) | clamp(0; 10)) as $s_delivery |
    ($s_control + $s_tools + $s_latency + $s_tokens + $s_recovery + $s_delivery) as $total |

    # Candidate instincts
    ([
      (if ($err_hits | length) > 0 then "At \($err_hits[0].step), \($err_hits[0].tool) failed \($err_hits[0].count)x — add pre-check or guard before invoking" else empty end),
      (if $retry_loops > 0 then "\($retry_loops) retry loop(s) detected — inspect root cause before retrying same tool" else empty end),
      (if $dup_reads >= 3 then "Re-read same file \($dup_reads)x — rely on index/checkpoint instead of repeated reads" else empty end),
      (if $unstamped > 0 then "\($unstamped) check(s) run outside verify-stamp.sh — route lint/analyze/test/build through verify-stamp.sh" else empty end),
      (if ($backward + $plan_reworks + $ship_bumps) > 0 then "\($backward + $plan_reworks + $ship_bumps) rework/backward event(s) — tighten plan/verification contract before implement" else empty end),
      (if $compactions > 0 then "\($compactions) compaction(s) — split slices or hand off earlier" else empty end)
    ]) as $candidates |

    {
      feature: $feature,
      score: $total,
      dimensions: {
        control:  {score: $s_control,  weight: 25, signals: {ship_bumps: $ship_bumps, plan_reworks: $plan_reworks, blocked: $blocked, backward_transitions: $backward, repeated_steps: ($rep_steps | length)}},
        tools:    {score: $s_tools,    weight: 20, signals: {retry_loops: $retry_loops, duplicate_reads: $dup_reads, error_pct: $err_pct, total_calls: $t_total, failed_calls: $t_err}},
        latency:  {score: $s_latency,  weight: 20, signals: {p90_to_median_ratio: $lat_ratio}},
        tokens:   {score: $s_tokens,   weight: 15, signals: {avg_context_tokens: $avg_ctx, compactions: $compactions, cache_hit_pct: $cache_pct}},
        recovery: {score: $s_recovery, weight: 10, signals: {identical_error_rounds: $recovery_rounds, unstamped_checks: $unstamped}},
        delivery: {score: $s_delivery, weight: 10, signals: {plan_status: (if $plan_status != "" then $plan_status else null end), verification_pass: $ver_pass, verification_partial: $ver_partial, verification_fail: $ver_fail, pr_opened: ($pr_events > 0 or $plan_status == "pr-opened")}}
      },
      detector_hits: $top_hits,
      candidate_instincts: $candidates
    }')

  if [ "$FORMAT" = "json" ]; then
    printf '%s\n' "$RETRO_JSON"
    exit 0
  fi

  rq() { printf '%s' "$RETRO_JSON" | jq -r "$1"; }
  echo "========================================================================"
  echo "                 🔍 DevFlow Feature Retro: $RETRO_FEATURE"
  echo "========================================================================"
  printf '  Run-Health Score:    %s / 100\n\n' "$(rq '.score')"
  echo "📊 Dimension Breakdown"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  control   %2s/25  · bumps:%s reworks:%s blocked:%s backward:%s\n' \
    "$(rq '.dimensions.control.score')" "$(rq '.dimensions.control.signals.ship_bumps')" \
    "$(rq '.dimensions.control.signals.plan_reworks')" "$(rq '.dimensions.control.signals.blocked')" \
    "$(rq '.dimensions.control.signals.backward_transitions')"
  printf '  tools     %2s/20  · retries:%s dup_reads:%s err:%s%%\n' \
    "$(rq '.dimensions.tools.score')" "$(rq '.dimensions.tools.signals.retry_loops')" \
    "$(rq '.dimensions.tools.signals.duplicate_reads')" "$(rq '.dimensions.tools.signals.error_pct')"
  printf '  latency   %2s/20  · p90/median:%sx\n' \
    "$(rq '.dimensions.latency.score')" "$(rq '.dimensions.latency.signals.p90_to_median_ratio')"
  printf '  tokens    %2s/15  · avg_ctx:%s compactions:%s cache:%s%%\n' \
    "$(rq '.dimensions.tokens.score')" "$(rq '.dimensions.tokens.signals.avg_context_tokens')" \
    "$(rq '.dimensions.tokens.signals.compactions')" "$(rq '.dimensions.tokens.signals.cache_hit_pct')"
  printf '  recovery  %2s/10  · identical_err_rounds:%s unstamped:%s\n' \
    "$(rq '.dimensions.recovery.score')" "$(rq '.dimensions.recovery.signals.identical_error_rounds')" \
    "$(rq '.dimensions.recovery.signals.unstamped_checks')"
  printf '  delivery  %2s/10  · status:%s pass:%s partial:%s fail:%s\n' \
    "$(rq '.dimensions.delivery.score')" "$(rq '.dimensions.delivery.signals.plan_status // "unknown"')" \
    "$(rq '.dimensions.delivery.signals.verification_pass')" "$(rq '.dimensions.delivery.signals.verification_partial')" \
    "$(rq '.dimensions.delivery.signals.verification_fail')"

  echo ""
  echo "🔎 Top 5 Detector Hits"
  echo "────────────────────────────────────────────────────────────────────────"
  if [ "$(rq '.detector_hits | length')" -eq 0 ]; then
    echo "  none"
  else
    rq '.detector_hits[] | "  • [" + .kind + "] " + .step + " · " + .tool + " (" + (.count | tostring) + ")"'
  fi

  echo ""
  echo "💡 Candidate instincts"
  echo "────────────────────────────────────────────────────────────────────────"
  if [ "$(rq '.candidate_instincts | length')" -eq 0 ]; then
    echo "  none — clean run"
  else
    rq '.candidate_instincts[] | "  - " + .'
  fi
  echo "========================================================================"
  exit 0
fi


# ── 1. Filter Savings Telemetry (filter-stats.jsonl) ─────────────────────────
FILTER_JSON=$(jq '
  (map(.raw_chars // 0) | add // 0) as $raw
  | (map(.kept_chars // 0) | add // 0) as $kept
  | ($raw - $kept) as $saved
  | {
      commands_filtered: length,
      raw_chars: $raw,
      kept_chars: $kept,
      saved_chars: (if $saved > 0 then $saved else 0 end),
      saved_tokens: (if $saved > 0 then (($saved / 4) | floor) else 0 end),
      reduction_pct: (if $raw > 0 then (((($raw - $kept) / $raw) * 1000 | round) / 10) else 0 end)
    }' "$ROWS/filter.json")

# ── 2. Costs & Token Telemetry (turns.jsonl) ─────────────────────────────────
METRICS_JSON=$(jq '
  def r4: (. * 10000 | round) / 10000;
  def tok: (.input_tokens // 0) + (.output_tokens // 0) + (.cache_creation_tokens // 0) + (.cache_read_tokens // 0);
  . as $entries
  | ($entries | length) as $turns
  | ($entries | map(.session // empty) | unique | length) as $sessions_raw
  | (if $sessions_raw > 0 then $sessions_raw else 1 end) as $sessions
  | ($entries | map(.input_tokens // 0) | add // 0) as $in_tok
  | ($entries | map(.output_tokens // 0) | add // 0) as $out_tok
  | ($entries | map(.cache_creation_tokens // 0) | add // 0) as $cache_create
  | ($entries | map(.cache_read_tokens // 0) | add // 0) as $cache_read
  | ($in_tok + $cache_create + $cache_read) as $total_prompt_tok
  | ($entries | map(.estimated_cost_usd // 0) | add // 0) as $cost
  | {
      total_turns: $turns,
      total_sessions: (if $turns > 0 then $sessions else 0 end),
      input_tokens: $in_tok,
      output_tokens: $out_tok,
      cache_creation_tokens: $cache_create,
      cache_read_tokens: $cache_read,
      thinking_tokens: ($entries | map(.thinking_tokens // 0) | add // 0),
      total_tokens: ($in_tok + $out_tok + $cache_create + $cache_read),
      cache_hit_pct: (if $total_prompt_tok > 0 then (((($cache_read / $total_prompt_tok) * 1000) | round) / 10) else 0 end),
      total_cost_usd: ($cost | r4),
      avg_cost_per_session: (if $turns > 0 then (($cost / $sessions) | r4) else 0 end),
      by_feature: (
        $entries | group_by(.feature // "unassigned")
        | map({feature: (.[0].feature // "unassigned"), turns: length,
               tokens: (map(tok) | add // 0),
               cost_usd: ((map(.estimated_cost_usd // 0) | add // 0) | r4)})
        | sort_by(.cost_usd) | reverse),
      by_step: (
        $entries | group_by(.step // "unknown")
        | map({step: (.[0].step // "unknown"), turns: length,
               tokens: (map(tok) | add // 0),
               cost_usd: ((map(.estimated_cost_usd // 0) | add // 0) | r4)})
        | sort_by(.turns) | reverse),
      by_model: (
        $entries | group_by(.model // "unknown")
        | map({model: (.[0].model // "unknown"), turns: length,
               tokens: (map(tok) | add // 0),
               cost_usd: ((map(.estimated_cost_usd // 0) | add // 0) | r4)})
        | sort_by(.cost_usd) | reverse)
    }' "$ROWS/turns.json")

# ── 3. Commands: duration, tokens, cost, context per devflow command ────────
COMMANDS_JSON=$(jq -n --slurpfile turns "$ROWS/turns.json" --slurpfile subs "$ROWS/subagents.json" '
  def r4: (. * 10000 | round) / 10000;
  def r1: (. * 10 | round) / 10;
  def tok: (.input_tokens // 0) + (.output_tokens // 0) + (.cache_creation_tokens // 0) + (.cache_read_tokens // 0);
  def pct($p): sort | if length == 0 then 0 else .[((length - 1) * $p | floor)] end;
  ($turns[0]) as $turns | ($subs[0]) as $subs |
  ($subs | group_by(.command // "none") | map({key: (.[0].command // "none"),
     value: {runs: length, tokens: (map(tok) | add // 0), cost: (map(.estimated_cost_usd // 0) | add // 0)}}) | from_entries) as $sub
  | $turns | group_by(.command // "none")
  | map((.[0].command // "none") as $c
      | (map(.duration_sec // 0)) as $d
      | {
          command: $c,
          turns: length,
          sessions: (map(.session // empty) | unique | length),
          total_duration_sec: ($d | add // 0),
          avg_duration_sec: (($d | add // 0) / length | r1),
          p50_duration_sec: ($d | pct(0.5)),
          p90_duration_sec: ($d | pct(0.9)),
          avg_tokens: ((map(tok) | add // 0) / length | floor),
          avg_output_tokens: ((map(.output_tokens // 0) | add // 0) / length | floor),
          avg_context_tokens: ((map(.context_tokens // 0) | add // 0) / length | floor),
          peak_context_tokens: (map(.peak_context_tokens // .context_tokens // 0) | max // 0),
          avg_tool_calls: ((map((.tool_calls // {}) | add // 0) | add // 0) / length | r1),
          compactions: (map(.compactions // 0) | add // 0),
          cost_usd: ((map(.estimated_cost_usd // 0) | add // 0) | r4),
          subagent_runs: ($sub[$c].runs // 0),
          subagent_tokens: ($sub[$c].tokens // 0),
          subagent_cost_usd: (($sub[$c].cost // 0) | r4)
        })
  | sort_by(.total_duration_sec) | reverse')

# ── 4. Context window & memory ───────────────────────────────────────────────
CONTEXT_JSON=$(jq -n --slurpfile turns "$ROWS/turns.json" --slurpfile ctx "$ROWS/context.json" --slurpfile sess "$ROWS/sessions.json" '
  ($turns[0]) as $turns | ($ctx[0]) as $ctx | ($sess[0]) as $sess |
  ([ $turns[] | .context_tokens // empty ]) as $c
  | ([ $sess[] | select(.event == "compact") ]) as $comp
  | {
      avg_context_tokens: (if ($c | length) > 0 then (($c | add) / ($c | length) | floor) else 0 end),
      peak_context_tokens: ([ $turns[] | .peak_context_tokens // .context_tokens // 0 ] | max // 0),
      cache_read_tokens: ([ $turns[] | .cache_read_tokens // 0 ] | add // 0),
      compactions: ($comp | length),
      auto_compactions: ($comp | map(select(.trigger == "auto")) | length),
      avg_context_at_compact: (if ($comp | length) > 0 then (($comp | map(.context_tokens // 0) | add) / ($comp | length) | floor) else 0 end),
      avg_tool_calls_before_compact: (if ($comp | length) > 0 then (($comp | map(.tool_calls_in_session // 0) | add) / ($comp | length) | floor) else 0 end),
      injected_total_tokens: ($ctx | map(.est_tokens // 0) | add // 0),
      injected_by_hook: ($ctx | group_by(.hook // "unknown")
        | map({hook: (.[0].hook // "unknown"), injections: length,
               total_tokens: (map(.est_tokens // 0) | add // 0),
               avg_tokens: ((map(.est_tokens // 0) | add // 0) / length | floor)})
        | sort_by(.total_tokens) | reverse)
    }')

# ── 5. Tools, skills, MCP, subagents ─────────────────────────────────────────
TOOLS_JSON=$(jq -n --slurpfile tools "$ROWS/tools.json" --slurpfile subs "$ROWS/subagents.json" '
  def r1: (. * 10 | round) / 10;
  def counts(f): map(f // empty) | group_by(.) | map({name: .[0], calls: length}) | sort_by(.calls) | reverse;
  ($tools[0]) as $tools | ($subs[0]) as $subs |
  {
    total_calls: ($tools | length),
    failed_calls: ($tools | map(select(.is_error == true)) | length),
    error_categories: ($tools | map(select(.is_error == true and (.error_category // "") != ""))
      | group_by(.error_category)
      | map({category: .[0].error_category, count: length})
      | sort_by(.count) | reverse),
    output_tokens_est: ($tools | map(.output_tokens_est // 0) | add // 0),
    by_tool: ($tools | group_by(.tool // "unknown")
      | map(([ .[] | .duration_ms // empty ]) as $d
          | {tool: (.[0].tool // "unknown"), calls: length,
             errors: (map(select(.is_error == true)) | length),
             error_pct: ((map(select(.is_error == true)) | length) * 100 / length | r1),
             avg_ms: (if ($d | length) > 0 then (($d | add) / ($d | length) | floor) else null end),
             total_ms: ($d | add // 0),
             output_tokens_est: (map(.output_tokens_est // 0) | add // 0)})
      | sort_by(.calls) | reverse),
    skills: ($tools | counts(.skill)),
    mcp_servers: ($tools | counts(.mcp_server)),
    subagent_calls: ($tools | counts(.subagent_type)),
    calls_from_subagents: ($tools | map(select((.agent_type // "") != "")) | length),
    subagents: {
      runs: ($subs | length),
      tokens: ($subs | map((.input_tokens // 0) + (.output_tokens // 0) + (.cache_creation_tokens // 0) + (.cache_read_tokens // 0)) | add // 0),
      cost_usd: ((($subs | map(.estimated_cost_usd // 0) | add // 0) * 10000 | round) / 10000),
      by_type: ($subs | group_by(.agent_type // "unknown")
        | map({agent_type: (.[0].agent_type // "unknown"), runs: length,
               avg_tokens: ((map((.input_tokens // 0) + (.output_tokens // 0) + (.cache_creation_tokens // 0) + (.cache_read_tokens // 0)) | add // 0) / length | floor),
               avg_duration_sec: ((map(.duration_ms // 0) | add // 0) / length / 1000 | r1)})
        | sort_by(.runs) | reverse)
    }
  }')

# ── 6. Usage: sessions, prompts, plugin versions ─────────────────────────────
USAGE_JSON=$(jq -n --slurpfile sess "$ROWS/sessions.json" --slurpfile prompts "$ROWS/prompts.json" '
  def counts(f): map(f // empty) | group_by(.) | map({name: .[0], count: length}) | sort_by(.count) | reverse;
  ($sess[0]) as $sess | ($prompts[0]) as $prompts |
  ([ $sess[] | select(.event == "session_start") ]) as $starts
  | {
      sessions_started: ($starts | length),
      by_source: ($starts | counts(.source)),
      by_host: ($starts | counts(.host)),
      plugin_versions: ($starts | counts(.plugin_version)),
      models: ($starts | counts(.model)),
      adapters: ($starts | counts(.adapter)),
      session_end_reasons: ([ $sess[] | select(.event == "session_end") ] | counts(.reason)),
      prompts: ($prompts | length),
      avg_prompt_tokens: (if ($prompts | length) > 0 then (($prompts | map(.est_tokens // 0) | add) / ($prompts | length) | floor) else 0 end),
      slash_command_pct: (if ($prompts | length) > 0 then ((($prompts | map(select((.slash_command // "") != "")) | length) * 1000 / ($prompts | length) | round) / 10) else 0 end),
      devflow_commands: ($prompts | counts(.command))
    }')

# ── 7. Quality & Stability (.devflow-observe.jsonl & .devflow-learnings.jsonl) ──
QUALITY_JSON=$(
  TOTAL_CALLS=0
  FAILED_CALLS=0
  RETRY_LOOPS=0
  OBS_STATS='{"total":0,"failed":0,"duplicate_reads":0,"unstamped_checks":0,"calls_by_step":[]}'

  if [ -f "$OBSERVE_LOG_FILE" ] && [ -s "$OBSERVE_LOG_FILE" ]; then
    OBS_STATS=$(jq -s '
      [ .[] | select(.event == "post") ] as $posts |
      [ .[] | select(.event == "pre") ] as $pres |
      [ $pres[] | select((.read // "") != "") ] as $reads |
      {
        total: ($posts | length),
        failed: ($posts | map(select(.is_error == true)) | length),
        duplicate_reads: (($reads | length) - ($reads | map([.session, .read]) | unique | length)),
        unstamped_checks: ($pres | map(select(.kind == "shell" and ((.cmd // "") | test("verify-stamp") | not)
          and ((.cmd // "") | test("(^|[;&|[:space:]])((pnpm|npm|yarn|bun)( [^;&|]*)? (run )?(test|t|lint|typecheck|build|format|e2e)([:[:space:]]|$)|(npx|bunx) (tsc|eslint|prettier|jest|vitest|playwright test)|flutter (test|analyze)|dart analyze)")))) | length),
        calls_by_step: ($pres | map(select((.step // "") != "")) | group_by(.step)
          | map({name: .[0].step, count: length}) | sort_by(-.count))
      }
    ' "$OBSERVE_LOG_FILE" 2>/dev/null || echo "$OBS_STATS")
    TOTAL_CALLS=$(printf '%s' "$OBS_STATS" | jq -r '.total // 0')
    FAILED_CALLS=$(printf '%s' "$OBS_STATS" | jq -r '.failed // 0')
  fi

  if [ -f "$LEARNINGS_FILE" ] && [ -s "$LEARNINGS_FILE" ]; then
    RETRY_LOOPS=$(jq -s 'map(select(.type == "retry_loop")) | length' "$LEARNINGS_FILE" 2>/dev/null || echo 0)
  fi

  TEST_RATE=null
  if [ -f "$TEST_SUMMARY_FILE" ] && [ -s "$TEST_SUMMARY_FILE" ]; then
    TEST_RATE=$(jq 'if (.total // 0) > 0 then ((((.passed // 0) / .total) * 1000 | round) / 10) else null end' "$TEST_SUMMARY_FILE" 2>/dev/null || echo null)
  fi

  jq -n \
    --argjson total "$TOTAL_CALLS" \
    --argjson failed "$FAILED_CALLS" \
    --argjson retries "$RETRY_LOOPS" \
    --argjson test_rate "$TEST_RATE" \
    --argjson obs "$OBS_STATS" \
    '{
      total_tool_calls: $total,
      failed_tool_calls: $failed,
      pass_at_1_rate: (if $total > 0 then ((((($total - $failed) / $total) * 1000) | round) / 10) else 100.0 end),
      retry_loops_detected: $retries,
      test_suite_pass_pct: $test_rate,
      duplicate_reads: ($obs.duplicate_reads // 0),
      unstamped_checks: ($obs.unstamped_checks // 0),
      calls_by_step: ($obs.calls_by_step // [])
    }'
)

# ── 8. Feature Lifecycle & Funnel (.devflow-metrics/features.jsonl) ───────────
FEATURES_JSON=$(jq -n --slurpfile feats "$ROWS/features.json" --slurpfile feed "$ROWS/feedback.json" '
  ($feats[0]) as $f | ($feed[0]) as $fb |
  ($f | map(select(.event == "start")) | map(.feature // empty) | unique | length) as $started |
  ($f | map(select(.event == "complete")) | map(.feature // empty) | unique | length) as $completed |
  ([ $f[] | .planned_files // empty ]) as $planned |
  ([ $f[] | .touched_files // empty ]) as $touched |
  ([ $f[] | .loc_added // empty ]) as $added |
  ([ $f[] | .loc_deleted // empty ]) as $deleted |
  ([ $f[] | .loc_test_added // empty ]) as $test_added |
  {
    features_started: $started,
    features_completed: $completed,
    completion_rate_pct: (if $started > 0 then ((($completed * 1000 / $started) | round) / 10) else 0 end),
    avg_planned_files: (if ($planned | length) > 0 then (($planned | add) / ($planned | length) | floor) else 0 end),
    avg_touched_files: (if ($touched | length) > 0 then (($touched | add) / ($touched | length) | floor) else 0 end),
    total_loc_added: ($added | add // 0),
    total_loc_deleted: ($deleted | add // 0),
    total_loc_test_added: ($test_added | add // 0),
    feedback_count: ($fb | length),
    recent_feedback: ($fb | reverse | .[0:5])
  }')

# ── 9. Unified Payload ────────────────────────────────────────────────────────
PAYLOAD=$(
  jq -n \
    --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --arg feature "$FEATURE_FILTER" \
    --arg since "$SINCE" \
    --arg dir "$METRICS_DIR" \
    --argjson filter "$FILTER_JSON" \
    --argjson metrics "$METRICS_JSON" \
    --argjson commands "$COMMANDS_JSON" \
    --argjson context "$CONTEXT_JSON" \
    --argjson tools "$TOOLS_JSON" \
    --argjson usage "$USAGE_JSON" \
    --argjson quality "$QUALITY_JSON" \
    --argjson features "$FEATURES_JSON" \
    '{
      ts: $ts,
      filter: (if $feature != "" then $feature else null end),
      since: (if $since != "" then $since else null end),
      metrics_dir: $dir,
      filter_savings: $filter,
      cost_telemetry: $metrics,
      commands: $commands,
      context: $context,
      tools: $tools,
      usage: $usage,
      quality: $quality,
      features: $features
    }'
)

if [ "$FORMAT" = "json" ]; then
  printf '%s\n' "$PAYLOAD"
  exit 0
fi

# ── 9. Human-Readable Terminal Dashboard ──────────────────────────────────────
q() { printf '%s' "$PAYLOAD" | jq -r "$1"; }

echo "========================================================================"
echo "                 🚀 DevFlow Telemetry & Metrics Dashboard"
echo "========================================================================"

HAS_ANY=0

CMD_COUNT=$(q '.filter_savings.commands_filtered // 0')
if [ "$CMD_COUNT" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "🛡️  Token Savings (post-bash-output-filter)"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Commands Filtered:   %s\n' "$CMD_COUNT"
  printf '  Raw Context Output:  %s chars\n' "$(q '.filter_savings.raw_chars')"
  printf '  Retained Context:    %s chars\n' "$(q '.filter_savings.kept_chars')"
  printf '  Saved Context:       %s chars (~%s tokens)\n' "$(q '.filter_savings.saved_chars')" "$(q '.filter_savings.saved_tokens')"
  printf '  Context Reduction:   %s%%\n' "$(q '.filter_savings.reduction_pct')"
fi

TURNS=$(q '.cost_telemetry.total_turns // 0')
if [ "$TURNS" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "💰 Token & Cost Telemetry (stop-metrics.sh est.)"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Sessions Tracked:    %s (Total Turns: %s)\n' "$(q '.cost_telemetry.total_sessions')" "$TURNS"
  printf '  Total Tokens:        %s (In: %s | Out: %s | CacheRead: %s | Thinking: %s)\n' \
    "$(q '.cost_telemetry.total_tokens')" "$(q '.cost_telemetry.input_tokens')" "$(q '.cost_telemetry.output_tokens')" \
    "$(q '.cost_telemetry.cache_read_tokens')" "$(q '.cost_telemetry.thinking_tokens')"
  printf '  Prompt Cache Ratio:  %s%%\n' "$(q '.cost_telemetry.cache_hit_pct')"
  printf '  Total Estimated:     $%s USD (~$%s / session)\n' "$(q '.cost_telemetry.total_cost_usd')" "$(q '.cost_telemetry.avg_cost_per_session')"

  if [ "$(q '.cost_telemetry.by_feature | length')" -gt 0 ]; then
    echo ""
    echo "  Breakdown by Feature:"
    q '.cost_telemetry.by_feature[] | "    • " + (.feature) + ": $" + (.cost_usd | tostring) + " USD (" + (.turns | tostring) + " turns, " + (.tokens | tostring) + " tokens)"'
  fi

  if [ "$(q '.cost_telemetry.by_step | length')" -gt 0 ]; then
    echo ""
    echo "  Breakdown by Step:"
    q '.cost_telemetry.by_step[] | "    • " + (.step) + ": " + (.turns | tostring) + " turns (~" + (.tokens | tostring) + " tokens)"'
  fi

  echo ""
  echo "⏱️  Commands (duration · tokens · context per turn)"
  echo "────────────────────────────────────────────────────────────────────────"
  q '.commands[] | "    • " + .command + ": " + (.turns | tostring) + " turns, avg " + (.avg_duration_sec | tostring)
     + "s (p90 " + (.p90_duration_sec | tostring) + "s), ~" + (.avg_tokens | tostring) + " tok/turn, ctx ~"
     + (.avg_context_tokens | tostring) + ", $" + (.cost_usd | tostring)
     + (if .subagent_runs > 0 then " + subagents $" + (.subagent_cost_usd | tostring) + " (" + (.subagent_runs | tostring) + " runs)" else "" end)'
fi

if [ "$TURNS" -gt 0 ] || [ "$(q '.context.injected_by_hook | length')" -gt 0 ] || [ "$(q '.context.compactions')" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "🧠 Context Window & Memory"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Context per Turn:    avg %s tokens (peak %s)\n' "$(q '.context.avg_context_tokens')" "$(q '.context.peak_context_tokens')"
  printf '  Read from Cache:     %s tokens\n' "$(q '.context.cache_read_tokens')"
  printf '  Compactions:         %s (auto: %s, avg ctx at compact: %s, avg tool calls before: %s)\n' \
    "$(q '.context.compactions')" "$(q '.context.auto_compactions')" "$(q '.context.avg_context_at_compact')" "$(q '.context.avg_tool_calls_before_compact')"
  printf '  Injected by Hooks:   ~%s tokens\n' "$(q '.context.injected_total_tokens')"
  q '.context.injected_by_hook[] | "    • " + .hook + ": " + (.injections | tostring) + "× (~" + (.avg_tokens | tostring) + " tok each, ~" + (.total_tokens | tostring) + " total)"'
fi

if [ "$(q '.tools.total_calls')" -gt 0 ] || [ "$(q '.tools.subagents.runs')" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "🔧 Tools, Skills & Subagents"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Tool Calls:          %s (errors: %s, output fed back: ~%s tokens)\n' \
    "$(q '.tools.total_calls')" "$(q '.tools.failed_calls')" "$(q '.tools.output_tokens_est')"
  q '.tools.by_tool[:10][] | "    • " + .tool + ": " + (.calls | tostring) + " calls, " + (.error_pct | tostring) + "% err"
     + (if .avg_ms != null then ", avg " + (.avg_ms | tostring) + "ms" else "" end) + ", ~" + (.output_tokens_est | tostring) + " tok out"'
  if [ "$(q '.tools.error_categories | length')" -gt 0 ]; then
    echo "  Tool error categories:"
    q '.tools.error_categories[] | "    • " + .category + ": " + (.count | tostring) + " errors"'
  fi
  if [ "$(q '.tools.skills | length')" -gt 0 ]; then
    echo "  Skills loaded:"
    q '.tools.skills[] | "    • " + .name + ": " + (.calls | tostring)'
  fi
  if [ "$(q '.tools.mcp_servers | length')" -gt 0 ]; then
    echo "  MCP servers:"
    q '.tools.mcp_servers[] | "    • " + .name + ": " + (.calls | tostring)'
  fi
  if [ "$(q '.tools.subagents.runs')" -gt 0 ]; then
    printf '  Subagents:           %s runs, %s tokens, $%s USD\n' \
      "$(q '.tools.subagents.runs')" "$(q '.tools.subagents.tokens')" "$(q '.tools.subagents.cost_usd')"
    q '.tools.subagents.by_type[] | "    • " + .agent_type + ": " + (.runs | tostring) + " runs, ~" + (.avg_tokens | tostring) + " tok, ~" + (.avg_duration_sec | tostring) + "s"'
  fi
fi

if [ "$(q '.usage.sessions_started')" -gt 0 ] || [ "$(q '.usage.prompts')" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "📈 Usage"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Sessions Started:    %s (%s)\n' "$(q '.usage.sessions_started')" "$(q '[.usage.by_source[] | .name + " " + (.count | tostring)] | join(", ")')"
  printf '  Hosts / Versions:    %s · %s\n' "$(q '[.usage.by_host[] | .name] | join(", ")')" "$(q '[.usage.plugin_versions[] | .name] | join(", ")')"
  printf '  Prompts:             %s (avg ~%s tok, %s%% slash commands)\n' "$(q '.usage.prompts')" "$(q '.usage.avg_prompt_tokens')" "$(q '.usage.slash_command_pct')"
  q '.usage.devflow_commands[] | "    • /devflow." + .name + ": " + (.count | tostring)'
fi

TOOL_CALLS=$(q '.quality.total_tool_calls // 0')
RETRY_COUNT=$(q '.quality.retry_loops_detected // 0')
if [ "$TOOL_CALLS" -gt 0 ] || [ "$RETRY_COUNT" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "🎯 Quality & Stability (pass@1 / stability)"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Tool Invocations:    %s (Errors: %s)\n' "$TOOL_CALLS" "$(q '.quality.failed_tool_calls // 0')"
  printf '  First-Pass Success:  %s%% pass@1\n' "$(q '.quality.pass_at_1_rate // 100')"
  printf '  Detected Retry Loops: %s\n' "$RETRY_COUNT"
  printf '  Re-reads (same file, same session): %s · Checks run outside verify-stamp: %s\n' \
    "$(q '.quality.duplicate_reads // 0')" "$(q '.quality.unstamped_checks // 0')"
  q '.quality.calls_by_step[]? | "    • " + .name + ": " + (.count | tostring) + " tool calls"'

  TEST_PCT=$(q '.quality.test_suite_pass_pct // empty')
  if [ -n "$TEST_PCT" ]; then
    printf '  Test Suite Success:  %s%%\n' "$TEST_PCT"
  fi
fi

FEAT_STARTED=$(q '.features.features_started // 0')
FEAT_COMPLETED=$(q '.features.features_completed // 0')
if [ "$FEAT_STARTED" -gt 0 ] || [ "$FEAT_COMPLETED" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "🚀 Feature Lifecycle & Funnel"
  echo "────────────────────────────────────────────────────────────────────────"
  printf '  Features Started:    %s · Completed: %s (%s%% completion rate)\n' \
    "$FEAT_STARTED" "$FEAT_COMPLETED" "$(q '.features.completion_rate_pct')"
  if [ "$(q '.features.avg_planned_files')" -gt 0 ] || [ "$(q '.features.avg_touched_files')" -gt 0 ]; then
    printf '  Files per Feature:   planned avg %s · touched avg %s\n' \
      "$(q '.features.avg_planned_files')" "$(q '.features.avg_touched_files')"
  fi
  if [ "$(q '.features.total_loc_added')" -gt 0 ] || [ "$(q '.features.total_loc_deleted')" -gt 0 ]; then
    printf '  Code Delta:          +%s / -%s LOC (test code: +%s LOC)\n' \
      "$(q '.features.total_loc_added')" "$(q '.features.total_loc_deleted')" "$(q '.features.total_loc_test_added')"
  fi
fi

FEEDBACK_COUNT=$(q '.features.feedback_count // 0')
if [ "$FEEDBACK_COUNT" -gt 0 ]; then
  HAS_ANY=1
  echo ""
  echo "💬 Workflow Feedback ($FEEDBACK_COUNT notes)"
  echo "────────────────────────────────────────────────────────────────────────"
  q '.features.recent_feedback[] | "    • " + (.feature // "general") + ": " + .feedback'
fi

if [ "$HAS_ANY" -eq 0 ]; then
  echo ""
  echo "ℹ️  No telemetry recorded yet in this workspace."
  echo "Telemetry is generated automatically during DevFlow runs into $METRICS_DIR/ (gitignored):"
  echo "  • stop-metrics.sh            (turns.jsonl, timings.jsonl)"
  echo "  • observe.sh                 (tools.jsonl)"
  echo "  • metrics-collect.sh         (sessions.jsonl, prompts.jsonl, subagents.jsonl)"
  echo "  • post-bash-output-filter.sh (filter-stats.jsonl)"
  echo "  • lib/emit.sh                (context.jsonl)"
  echo "  • devflow-state.sh           (features.jsonl, feedback.jsonl)"
fi

echo "========================================================================"
exit 0
