#!/bin/bash
# test-metrics.sh — Unit tests for metrics.sh
# Usage: bash templates/devflow/scripts/test-metrics.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
METRICS_SH="$SCRIPT_DIR/metrics.sh"
PASS=0
FAIL=0
T=""
ORIG_DIR="$PWD"

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

assert_equals() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then pass "$label"; else fail "$label" "got='$got' want='$want'"; fi
}

assert_contains() {
  local label="$1" haystack="$2" needle="$3"
  if grep -q "$needle" <<< "$haystack" 2>/dev/null; then
    pass "$label"
  else
    fail "$label" "'$needle' not in output"
  fi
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

echo "metrics.sh unit tests"
echo "─────────────────────"

# T1: empty dir returns clean output and exit 0
setup
OUT=$(bash "$METRICS_SH")
assert_contains "empty: displays no telemetry notice" "$OUT" "No telemetry recorded yet"
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_contains "empty: json has filter_savings" "$JSON_OUT" '"filter_savings"'
assert_equals "empty: json valid jq" "$(echo "$JSON_OUT" | jq -r '.filter_savings.commands_filtered')" "0"
teardown

# T2: filter stats calculation
setup
cat > .devflow-filter-stats.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","cmd":"git status","raw_chars":1000,"kept_chars":200,"raw_lines":20,"kept_lines":4}
{"ts":"2026-05-01T10:01:00Z","cmd":"flutter test","raw_chars":3000,"kept_chars":600,"raw_lines":50,"kept_lines":10}
JSONL
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_equals "filter: 2 commands filtered" "$(echo "$JSON_OUT" | jq -r '.filter_savings.commands_filtered')" "2"
assert_equals "filter: raw chars sum" "$(echo "$JSON_OUT" | jq -r '.filter_savings.raw_chars')" "4000"
assert_equals "filter: kept chars sum" "$(echo "$JSON_OUT" | jq -r '.filter_savings.kept_chars')" "800"
assert_equals "filter: saved chars" "$(echo "$JSON_OUT" | jq -r '.filter_savings.saved_chars')" "3200"
assert_equals "filter: saved tokens (3200/4)" "$(echo "$JSON_OUT" | jq -r '.filter_savings.saved_tokens')" "800"
assert_equals "filter: reduction pct 80%" "$(echo "$JSON_OUT" | jq -r '.filter_savings.reduction_pct')" "80"
TEXT_OUT=$(bash "$METRICS_SH")
assert_contains "filter text: displays saved tokens" "$TEXT_OUT" "800 tokens"
teardown

# T3: cost & token telemetry calculation
setup
cat > .devflow-metrics.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","session":"s1","step":"task","feature":"auth","model":"claude-3-7-sonnet","input_tokens":1000,"output_tokens":200,"cache_creation_tokens":500,"cache_read_tokens":1500,"estimated_cost_usd":0.015}
{"ts":"2026-05-01T10:05:00Z","session":"s1","step":"plan","feature":"auth","model":"claude-3-7-sonnet","input_tokens":2000,"output_tokens":400,"cache_creation_tokens":0,"cache_read_tokens":2000,"estimated_cost_usd":0.025}
{"ts":"2026-05-01T10:10:00Z","session":"s2","step":"implement","feature":"checkout","model":"claude-3-7-sonnet","input_tokens":5000,"output_tokens":1000,"cache_creation_tokens":1000,"cache_read_tokens":4000,"estimated_cost_usd":0.060}
JSONL
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_equals "metrics: total turns" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.total_turns')" "3"
assert_equals "metrics: unique sessions" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.total_sessions')" "2"
assert_equals "metrics: total tokens" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.total_tokens')" "18600"
assert_equals "metrics: total cost usd" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.total_cost_usd')" "0.1"
assert_equals "metrics: by feature count" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.by_feature | length')" "2"
assert_equals "metrics: top cost feature is checkout" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.by_feature[0].feature')" "checkout"
teardown

# T4: feature filter flag
setup
cat > .devflow-metrics.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","session":"s1","step":"task","feature":"auth","input_tokens":1000,"output_tokens":200,"cache_creation_tokens":0,"cache_read_tokens":0,"estimated_cost_usd":0.01}
{"ts":"2026-05-01T10:05:00Z","session":"s2","step":"implement","feature":"checkout","input_tokens":5000,"output_tokens":1000,"cache_creation_tokens":0,"cache_read_tokens":0,"estimated_cost_usd":0.05}
JSONL
FILTERED_JSON=$(bash "$METRICS_SH" --json --feature auth)
assert_equals "feature filter: only 1 turn" "$(echo "$FILTERED_JSON" | jq -r '.cost_telemetry.total_turns')" "1"
assert_equals "feature filter: cost is 0.01" "$(echo "$FILTERED_JSON" | jq -r '.cost_telemetry.total_cost_usd')" "0.01"
teardown

# T5: quality and pass@1 calculation
setup
cat > .devflow-observe.jsonl <<'JSONL'
{"event":"pre","tool_name":"Read","ts":"2026-05-01T10:00:00Z"}
{"event":"post","tool":"Read","is_error":false,"ts":"2026-05-01T10:00:01Z"}
{"event":"pre","tool_name":"Bash","ts":"2026-05-01T10:00:02Z"}
{"event":"post","tool":"Bash","is_error":true,"ts":"2026-05-01T10:00:03Z"}
{"event":"pre","tool_name":"Bash","ts":"2026-05-01T10:00:04Z"}
{"event":"post","tool":"Bash","is_error":false,"ts":"2026-05-01T10:00:05Z"}
JSONL
cat > .devflow-learnings.jsonl <<'JSONL'
{"type":"retry_loop","tool":"Bash","count":2,"ts":"2026-05-01T10:00:03Z"}
JSONL
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_equals "quality: total calls" "$(echo "$JSON_OUT" | jq -r '.quality.total_tool_calls')" "3"
assert_equals "quality: failed calls" "$(echo "$JSON_OUT" | jq -r '.quality.failed_tool_calls')" "1"
assert_equals "quality: pass@1 rate 66.7%" "$(echo "$JSON_OUT" | jq -r '.quality.pass_at_1_rate')" "66.7"
assert_equals "quality: retry loops" "$(echo "$JSON_OUT" | jq -r '.quality.retry_loops_detected')" "1"
teardown

# T5b: re-reads, unstamped checks, calls per step
setup
cat > .devflow-observe.jsonl <<'JSONL'
{"event":"pre","tool":"Read","kind":"read","session":"s1","step":"devflow.test","read":"src/a.ts","ts":"2026-05-01T10:00:00Z"}
{"event":"pre","tool":"Read","kind":"read","session":"s1","step":"devflow.test","read":"src/a.ts","ts":"2026-05-01T10:00:01Z"}
{"event":"pre","tool":"Read","kind":"read","session":"s2","step":"devflow.ship","read":"src/a.ts","ts":"2026-05-01T10:00:02Z"}
{"event":"pre","tool":"Bash","kind":"shell","session":"s1","step":"devflow.test","cmd":"pnpm --filter web test","ts":"2026-05-01T10:00:03Z"}
{"event":"pre","tool":"Bash","kind":"shell","session":"s1","step":"devflow.test","cmd":"bash verify-stamp.sh run test -- pnpm test","ts":"2026-05-01T10:00:04Z"}
{"event":"pre","tool":"Bash","kind":"shell","session":"s1","step":"devflow.test","cmd":"git status","ts":"2026-05-01T10:00:05Z"}
JSONL
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_equals "quality: duplicate reads (same session only)" "$(echo "$JSON_OUT" | jq -r '.quality.duplicate_reads')" "1"
assert_equals "quality: unstamped checks" "$(echo "$JSON_OUT" | jq -r '.quality.unstamped_checks')" "1"
assert_equals "quality: busiest step" "$(echo "$JSON_OUT" | jq -r '.quality.calls_by_step[0] | "\(.name)=\(.count)"')" "devflow.test=5"
teardown

# T6: .devflow-metrics/ folder — commands, context, tools, subagents, usage, --since
setup
mkdir .devflow-metrics
cat > .devflow-metrics/turns.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","session":"s1","command":"plan","feature":"cards","duration_sec":30,"input_tokens":10,"output_tokens":100,"cache_creation_tokens":0,"cache_read_tokens":900,"context_tokens":40000,"peak_context_tokens":50000,"tool_calls":{"Read":3},"estimated_cost_usd":0.01}
{"ts":"2026-05-02T10:00:00Z","session":"s1","command":"plan","feature":"cards","duration_sec":90,"input_tokens":10,"output_tokens":100,"cache_creation_tokens":0,"cache_read_tokens":900,"context_tokens":60000,"peak_context_tokens":70000,"tool_calls":{"Read":1},"estimated_cost_usd":0.02}
{"ts":"2026-05-03T10:00:00Z","session":"s2","command":"ship","feature":"cards","duration_sec":10,"input_tokens":5,"output_tokens":5,"cache_creation_tokens":0,"cache_read_tokens":0,"context_tokens":10000}
JSONL
cat > .devflow-metrics/tools.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","tool":"Read","kind":"read","is_error":false,"duration_ms":100,"output_tokens_est":500}
{"ts":"2026-05-01T10:00:01Z","tool":"Read","kind":"read","is_error":true,"duration_ms":300,"output_tokens_est":0,"error_category":"not_found"}
{"ts":"2026-05-01T10:00:02Z","tool":"Skill","kind":"other","skill":"devflow:devflow-plan","is_error":false}
{"ts":"2026-05-01T10:00:03Z","tool":"mcp__context7__resolve-library-id","kind":"other","mcp_server":"context7","is_error":false}
JSONL
cat > .devflow-metrics/context.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","hook":"session-start","est_tokens":150}
{"ts":"2026-05-01T10:00:00Z","hook":"session-start-learnings","est_tokens":400}
{"ts":"2026-05-02T10:00:00Z","hook":"session-start","est_tokens":150}
JSONL
cat > .devflow-metrics/sessions.jsonl <<'JSONL'
{"ts":"2026-05-01T09:59:00Z","event":"session_start","session":"s1","host":"claude","source":"startup","plugin_version":"2.0.0"}
{"ts":"2026-05-02T09:00:00Z","event":"compact","session":"s1","trigger":"auto","context_tokens":160000,"tool_calls_in_session":80}
JSONL
cat > .devflow-metrics/subagents.jsonl <<'JSONL'
{"ts":"2026-05-03T10:00:00Z","agent_type":"code-reviewer","command":"ship","input_tokens":100,"output_tokens":100,"duration_ms":20000,"estimated_cost_usd":0.005}
JSONL
cat > .devflow-metrics/prompts.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","est_tokens":10,"slash_command":"devflow:devflow-plan","command":"plan"}
{"ts":"2026-05-02T10:00:00Z","est_tokens":30}
JSONL
cat > .devflow-metrics/features.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","feature":"cards","event":"start","status":"started"}
{"ts":"2026-05-02T10:00:00Z","feature":"cards","event":"complete","status":"pr-opened","planned_files":3,"touched_files":4,"loc_added":50,"loc_deleted":10,"loc_test_added":25}
JSONL
cat > .devflow-metrics/feedback.jsonl <<'JSONL'
{"ts":"2026-05-02T10:05:00Z","feature":"cards","feedback":"Clean experience"}
JSONL
JSON_OUT=$(bash "$METRICS_SH" --json)
assert_equals "folder: turns read from .devflow-metrics/" "$(echo "$JSON_OUT" | jq -r '.cost_telemetry.total_turns')" "3"
assert_equals "commands: plan first by total duration" "$(echo "$JSON_OUT" | jq -r '.commands[0].command')" "plan"
assert_equals "commands: plan avg duration" "$(echo "$JSON_OUT" | jq -r '.commands[0].avg_duration_sec')" "60"
assert_equals "commands: plan avg context" "$(echo "$JSON_OUT" | jq -r '.commands[0].avg_context_tokens')" "50000"
assert_equals "commands: ship subagent runs" "$(echo "$JSON_OUT" | jq -r '.commands[] | select(.command=="ship") | .subagent_runs')" "1"
assert_equals "context: peak" "$(echo "$JSON_OUT" | jq -r '.context.peak_context_tokens')" "70000"
assert_equals "context: auto compactions" "$(echo "$JSON_OUT" | jq -r '.context.auto_compactions')" "1"
assert_equals "context: injected total" "$(echo "$JSON_OUT" | jq -r '.context.injected_total_tokens')" "700"
assert_equals "context: top injector" "$(echo "$JSON_OUT" | jq -r '.context.injected_by_hook[0].hook')" "session-start-learnings"
assert_equals "tools: Read error pct" "$(echo "$JSON_OUT" | jq -r '.tools.by_tool[] | select(.tool=="Read") | .error_pct')" "50"
assert_equals "tools: Read avg ms" "$(echo "$JSON_OUT" | jq -r '.tools.by_tool[] | select(.tool=="Read") | .avg_ms')" "200"
assert_equals "tools: skill counted" "$(echo "$JSON_OUT" | jq -r '.tools.skills[0].name')" "devflow:devflow-plan"
assert_equals "tools: mcp server counted" "$(echo "$JSON_OUT" | jq -r '.tools.mcp_servers[0].name')" "context7"
assert_equals "tools: error category counted" "$(echo "$JSON_OUT" | jq -r '.tools.error_categories[0].category')" "not_found"
assert_equals "features: started" "$(echo "$JSON_OUT" | jq -r '.features.features_started')" "1"
assert_equals "features: completed" "$(echo "$JSON_OUT" | jq -r '.features.features_completed')" "1"
assert_equals "features: completion pct" "$(echo "$JSON_OUT" | jq -r '.features.completion_rate_pct')" "100"
assert_equals "features: feedback count" "$(echo "$JSON_OUT" | jq -r '.features.feedback_count')" "1"
assert_equals "usage: slash command pct" "$(echo "$JSON_OUT" | jq -r '.usage.slash_command_pct')" "50"
assert_equals "usage: plugin version" "$(echo "$JSON_OUT" | jq -r '.usage.plugin_versions[0].name')" "2.0.0"
SINCE_JSON=$(bash "$METRICS_SH" --json --since 2026-05-02)
assert_equals "since: drops older turns" "$(echo "$SINCE_JSON" | jq -r '.cost_telemetry.total_turns')" "2"
TEXT_OUT=$(bash "$METRICS_SH")
assert_contains "text: commands section" "$TEXT_OUT" "Commands (duration"
assert_contains "text: context section" "$TEXT_OUT" "Context Window & Memory"
assert_contains "text: subagents line" "$TEXT_OUT" "code-reviewer: 1 runs"
assert_contains "text: features funnel" "$TEXT_OUT" "Feature Lifecycle & Funnel"
assert_contains "text: feedback section" "$TEXT_OUT" "Workflow Feedback"
teardown

# T7: --retro <feature> deterministic score, detector hits, and candidate instincts
setup
mkdir -p .devflow-metrics devflow/features/012_auth
cat > devflow/features/012_auth/plan.md <<'EOF'
# Plan
**Status:** pr-opened
**Plan reworks:** 1
EOF
cat > devflow/features/012_auth/verification.md <<'EOF'
# Verification
**Result:** PASS
| 1 | ac | PASS |
EOF
cat > .devflow-metrics/turns.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","session":"s1","step":"devflow.implement","feature":"012_auth","duration_sec":10,"input_tokens":100,"cache_read_tokens":400,"context_tokens":50000,"compactions":0}
{"ts":"2026-05-01T10:02:00Z","session":"s2","step":"devflow.implement","feature":"012_auth","duration_sec":50,"input_tokens":100,"cache_read_tokens":400,"context_tokens":50000,"compactions":1}
{"ts":"2026-05-01T10:05:00Z","session":"s2","step":"devflow.test","feature":"012_auth","duration_sec":10,"input_tokens":100,"cache_read_tokens":400,"context_tokens":40000,"compactions":0}
JSONL
cat > .devflow-metrics/tools.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","session":"s1","step":"devflow.implement","feature":"012_auth","tool":"Bash","is_error":true,"error_msg":"tsc fail"}
{"ts":"2026-05-01T10:00:01Z","session":"s1","step":"devflow.implement","feature":"012_auth","tool":"Bash","is_error":true,"error_msg":"tsc fail"}
{"ts":"2026-05-01T10:00:02Z","session":"s1","step":"devflow.implement","feature":"012_auth","tool":"Bash","is_error":false}
{"ts":"2026-05-01T10:00:03Z","session":"s1","step":"devflow.implement","feature":"012_auth","tool":"Bash","is_error":false}
JSONL
cat > .devflow-metrics/features.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","feature":"012_auth","event":"status_change","from":"tested","to":"implementing"}
{"ts":"2026-05-01T10:05:00Z","feature":"012_auth","event":"ship_bump","iteration":1}
{"ts":"2026-05-01T10:10:00Z","feature":"012_auth","event":"complete","status":"pr-opened"}
JSONL
cat > .devflow-observe.jsonl <<'JSONL'
{"event":"pre","tool":"Read","kind":"read","session":"s1","feature":"012_auth","read":"src/a.ts"}
{"event":"pre","tool":"Read","kind":"read","session":"s1","feature":"012_auth","read":"src/a.ts"}
{"event":"pre","tool":"Read","kind":"read","session":"s1","feature":"012_auth","read":"src/a.ts"}
{"event":"pre","tool":"Read","kind":"read","session":"s1","feature":"012_auth","read":"src/a.ts"}
{"event":"pre","tool":"Bash","kind":"shell","session":"s1","feature":"012_auth","cmd":"pnpm test"}
JSONL
cat > .devflow-learnings.jsonl <<'JSONL'
{"type":"retry_loop","tool":"Bash","feature":"012_auth"}
JSONL

RETRO_JSON=$(bash "$METRICS_SH" --retro 012_auth --json)
assert_equals "retro: feature field" "$(echo "$RETRO_JSON" | jq -r '.feature')" "012_auth"
assert_equals "retro: control weight 25" "$(echo "$RETRO_JSON" | jq -r '.dimensions.control.weight')" "25"
assert_equals "retro: delivery full 10 (PASS + pr-opened)" "$(echo "$RETRO_JSON" | jq -r '.dimensions.delivery.score')" "10"
assert_equals "retro: detector hits capped at 5" "$(echo "$RETRO_JSON" | jq -r '(.detector_hits | length) <= 5')" "true"
assert_equals "retro: tool_errors hit captured" "$(echo "$RETRO_JSON" | jq -r '[.detector_hits[] | select(.kind=="tool_errors")] | length > 0')" "true"
assert_equals "retro: candidate instincts non-empty" "$(echo "$RETRO_JSON" | jq -r '(.candidate_instincts | length) > 0')" "true"
RETRO_TEXT=$(bash "$METRICS_SH" --retro 012_auth)
assert_contains "retro text: score header" "$RETRO_TEXT" "Run-Health Score:"
assert_contains "retro text: breakdown" "$RETRO_TEXT" "Dimension Breakdown"
assert_contains "retro text: top 5 hits" "$RETRO_TEXT" "Top 5 Detector Hits"
assert_contains "retro text: candidate instincts" "$RETRO_TEXT" "Candidate instincts"
teardown

# T8: P0 — Velocity, Queries, tool_success_rate (excl. Grep), --feature everywhere
setup
mkdir -p .devflow-metrics
cat > .devflow-metrics/features.jsonl <<'JSONL'
{"ts":"2026-05-01T10:00:00Z","feature":"020_vel","event":"start","status":"started"}
{"ts":"2026-05-01T10:05:00Z","feature":"020_vel","event":"status_change","kind":"plan","from":"ready","to":"implementing"}
{"ts":"2026-05-01T10:25:00Z","feature":"020_vel","event":"complete","status":"pr-opened"}
{"ts":"2026-05-01T11:00:00Z","feature":"021_other","event":"start","status":"started"}
{"ts":"2026-05-01T11:10:00Z","feature":"021_other","event":"complete","status":"pr-opened"}
JSONL
cat > .devflow-metrics/turns.jsonl <<'JSONL'
{"ts":"2026-05-01T10:05:00Z","session":"s_vel","feature":"020_vel","duration_sec":120,"api_calls":4,"web_searches":1,"input_tokens":100,"output_tokens":50}
{"ts":"2026-05-01T11:01:00Z","session":"s_oth","feature":"021_other","duration_sec":60,"api_calls":2,"input_tokens":100,"output_tokens":50}
JSONL
cat > .devflow-metrics/tools.jsonl <<'JSONL'
{"ts":"2026-05-01T10:06:00Z","session":"s_vel","feature":"020_vel","tool":"Grep","kind":"explore","is_error":true,"duration_ms":20}
{"ts":"2026-05-01T10:07:00Z","session":"s_vel","feature":"020_vel","tool":"Read","kind":"read","is_error":false,"duration_ms":10}
{"ts":"2026-05-01T10:08:00Z","session":"s_vel","feature":"020_vel","tool":"Edit","kind":"edit","is_error":false,"duration_ms":15}
{"ts":"2026-05-01T10:09:00Z","session":"s_vel","feature":"020_vel","tool":"AskUserQuestion","kind":"ask","is_error":false,"duration_ms":5}
{"ts":"2026-05-01T10:10:00Z","session":"s_vel","feature":"020_vel","tool":"mcp__context7__query","kind":"other","mcp_server":"context7","is_error":false,"duration_ms":250}
{"ts":"2026-05-01T11:02:00Z","session":"s_oth","feature":"021_other","tool":"Bash","kind":"shell","is_error":true,"duration_ms":100}
JSONL
cat > .devflow-metrics/prompts.jsonl <<'JSONL'
{"ts":"2026-05-01T10:05:00Z","session":"s_vel","feature":"020_vel","est_tokens":20,"slash_command":"devflow:devflow-implement","command":"implement"}
{"ts":"2026-05-01T10:11:00Z","session":"s_vel","feature":"020_vel","est_tokens":15}
JSONL
cat > .devflow-observe.jsonl <<'JSONL'
{"ts":"2026-05-01T10:06:00Z","event":"post","session":"s_vel","feature":"020_vel","tool":"Grep","kind":"explore","is_error":true}
{"ts":"2026-05-01T10:07:00Z","event":"post","session":"s_vel","feature":"020_vel","tool":"Read","kind":"read","is_error":false}
{"ts":"2026-05-01T11:02:00Z","event":"post","session":"s_oth","feature":"021_other","tool":"Bash","kind":"shell","is_error":true}
JSONL
cat > .devflow-learnings.jsonl <<'JSONL'
{"ts":"2026-05-01T10:08:00Z","type":"retry_loop","tool":"Bash","feature":"020_vel"}
{"ts":"2026-05-01T11:03:00Z","type":"retry_loop","tool":"Bash","feature":"021_other"}
JSONL

VEL_JSON=$(bash "$METRICS_SH" --json --feature 020_vel)
assert_equals "velocity: feature filter lead time 1500s" "$(echo "$VEL_JSON" | jq -r '.velocity.by_feature[0].lead_time_sec')" "1500"
assert_equals "velocity: agent time 120s" "$(echo "$VEL_JSON" | jq -r '.velocity.by_feature[0].agent_time_sec')" "120"
assert_equals "velocity: human wait 1380s" "$(echo "$VEL_JSON" | jq -r '.velocity.by_feature[0].human_wait_sec')" "1380"
assert_equals "velocity: status implementing duration 1200s" "$(echo "$VEL_JSON" | jq -r '.velocity.time_by_status[] | select(.status=="implementing") | .total_sec')" "1200"
assert_equals "queries: api_calls 4" "$(echo "$VEL_JSON" | jq -r '.queries.api_calls')" "4"
assert_equals "queries: human_interventions 2 (1 ask + 1 free prompt)" "$(echo "$VEL_JSON" | jq -r '.queries.human_interventions')" "2"
assert_equals "queries: explore_to_edit_ratio 2" "$(echo "$VEL_JSON" | jq -r '.queries.explore_to_edit_ratio')" "2"
assert_equals "queries: mcp p90_ms 250" "$(echo "$VEL_JSON" | jq -r '.queries.mcp_servers[0].p90_ms')" "250"
assert_equals "quality --feature: only 2 calls for 020_vel" "$(echo "$VEL_JSON" | jq -r '.quality.total_tool_calls')" "2"
assert_equals "quality --feature: only 1 retry_loop for 020_vel" "$(echo "$VEL_JSON" | jq -r '.quality.retry_loops_detected')" "1"
assert_equals "quality: Grep error excluded from tool_success_rate (100%)" "$(echo "$VEL_JSON" | jq -r '.quality.tool_success_rate')" "100"
TEXT_VEL=$(bash "$METRICS_SH" --feature 020_vel)
assert_contains "text: Velocity section" "$TEXT_VEL" "Velocity"
assert_contains "text: Queries section" "$TEXT_VEL" "Queries & Interventions"
assert_contains "text: Tool Success Rate" "$TEXT_VEL" "Tool Success Rate"
teardown

# ── T9. Schema v2 mixed v1/v2, outcomes, runs, --compare, --export ───────────
setup
mkdir -p .devflow-metrics
cat > ".devflow-metrics/turns.jsonl" <<'EOF'
{"ts":"2026-12-01T10:00:00Z","session":"sv1","step":"implement","plugin_version":"2.1.0","input_tokens":1000,"output_tokens":500,"context_tokens":20000,"estimated_cost_usd":0.02,"feature":"021_x"}
{"schema":2,"ts":"2026-12-04T10:00:00Z","session":"sv2","host":"claude","plugin_version":"2.2.0","step":"implement","input_tokens":600,"output_tokens":300,"context_tokens":12000,"estimated_cost_usd":0.01,"pricing_version":"2026-12-04","feature":"022_y","feature_source":"branch"}
EOF
cat > ".devflow-metrics/tools.jsonl" <<'EOF'
{"ts":"2026-12-01T10:00:01Z","session":"sv1","plugin_version":"2.1.0","kind":"explore","tool":"Grep","is_error":false,"feature":"021_x"}
{"ts":"2026-12-01T10:00:02Z","session":"sv1","plugin_version":"2.1.0","kind":"read","tool":"Read","is_error":false,"feature":"021_x"}
{"schema":2,"ts":"2026-12-04T10:00:01Z","session":"sv2","plugin_version":"2.2.0","kind":"explore","mcp_server":"serena","tool":"mcp__serena__find","is_error":false,"feature":"022_y"}
EOF
cat > ".devflow-metrics/checks.jsonl" <<'EOF'
{"schema":2,"ts":"2026-12-04T10:01:00Z","plugin_version":"2.2.0","feature":"022_y","check":"lint","name":"lint","status":"pass","exit_code":0,"duration_ms":250,"stalled":false}
{"schema":2,"ts":"2026-12-04T10:02:00Z","plugin_version":"2.2.0","feature":"022_y","check":"test","name":"test","status":"fail","exit_code":1,"duration_ms":1400,"stalled":false,"passed":10,"failed":2,"skipped":1}
EOF
cat > ".devflow-metrics/verifications.jsonl" <<'EOF'
{"schema":2,"ts":"2026-12-04T10:03:00Z","plugin_version":"2.2.0","feature":"022_y","attempt":1,"result":"PASS","pass":4,"partial":0,"fail":0}
EOF
cat > ".devflow-metrics/reviews.jsonl" <<'EOF'
{"schema":2,"ts":"2026-12-04T10:04:00Z","plugin_version":"2.2.0","feature":"022_y","reviewers":["code-reviewer"],"critical":0,"required":1,"optional":2,"discarded_by_validator":1,"rework_turns":2,"iteration":1,"by_reviewer":{"code-reviewer":{"reported":4,"confirmed":3}},"discarded_categories":["readability"]}
{"schema":2,"ts":"2026-12-04T10:04:30Z","plugin_version":"2.2.0","feature":"022_y","reviewers":["code-reviewer"],"critical":0,"required":0,"optional":0,"discarded_by_validator":0,"iteration":2,"by_reviewer":{"code-reviewer":{"reported":2,"confirmed":0},"security-auditor":{"reported":1,"confirmed":1}},"discarded_categories":["readability","readability","scope"],"proven":2,"suspected":1}
EOF
cat > ".devflow-metrics/runs.jsonl" <<'EOF'
{"schema":2,"ts":"2026-12-04T10:05:00Z","plugin_version":"2.2.0","feature":"022_y","run_id":"run-1","event":"arm","mode":"auto"}
{"schema":2,"ts":"2026-12-04T10:08:00Z","plugin_version":"2.2.0","feature":"022_y","run_id":"run-1","event":"disarm","result":"complete","steps_completed":4,"iterations":4}
EOF
cat > ".devflow-metrics/features.jsonl" <<'EOF'
{"schema":2,"ts":"2026-12-04T10:09:00Z","plugin_version":"2.2.0","feature":"022_y","event":"complete","from":"verified","to":"pr-opened"}
{"schema":2,"ts":"2026-12-04T10:10:00Z","plugin_version":"2.2.0","feature":"022_y","event":"backprop","ac_id":"AC-1","gap":"missing_edge"}
{"schema":2,"ts":"2026-12-04T10:11:00Z","plugin_version":"2.2.0","feature":"022_y","event":"gate","gate":"task-review","verdict":"lgtm","findings":0}
EOF
mkdir -p devflow/features/022_y
echo "**Status:** pr-opened" > devflow/features/022_y/plan.md

OUT_P1=$(bash "$METRICS_SH" --json --feature 022_y)
assert_equals "outcomes.checks.total == 2" "$(echo "$OUT_P1" | jq '.quality.outcomes.checks.total')" "2"
assert_equals "outcomes.checks.passed == 1" "$(echo "$OUT_P1" | jq '.quality.outcomes.checks.passed')" "1"
assert_equals "outcomes.verifications.first_pass_yield_pct == 100" "$(echo "$OUT_P1" | jq '.quality.outcomes.verifications.first_pass_yield_pct')" "100"
assert_equals "outcomes.reviews.required == 1" "$(echo "$OUT_P1" | jq '.quality.outcomes.reviews.required')" "1"
assert_equals "outcomes.reviews.discarded == 1" "$(echo "$OUT_P1" | jq '.quality.outcomes.reviews.discarded_by_validator')" "1"
assert_equals "reviewer precision: code-reviewer 3/6 = 50%, lowest first" "$(echo "$OUT_P1" | jq -c '.quality.outcomes.reviews.by_reviewer[0] | [.reviewer, .confirmed, .reported, .precision_pct]')" '["code-reviewer",3,6,50]'
assert_equals "discarded categories counted" "$(echo "$OUT_P1" | jq -c '.quality.outcomes.reviews.discarded_categories')" '[{"category":"readability","count":3},{"category":"scope","count":1}]'
assert_equals "do-NOT-flag candidate at 3 discards" "$(echo "$OUT_P1" | jq -c '.quality.outcomes.reviews.do_not_flag_candidates')" '["readability"]'
assert_equals "proven/suspected summed (ADR 0044)" "$(echo "$OUT_P1" | jq -c '.quality.outcomes.reviews | [.proven, .suspected]')" "[2,1]"
TXT_P1=$(bash "$METRICS_SH" --feature 022_y)
assert_contains "dashboard shows reviewer precision" "$TXT_P1" "Reviewer precision:  code-reviewer 50% (3/6)"
assert_contains "dashboard shows proven findings" "$TXT_P1" "Proven by a test:    2 proven · 1 suspected (ADR 0044)"
assert_contains "dashboard shows do-NOT-flag candidates" "$TXT_P1" "do-NOT-flag candidates (≥3 discards → devflow.learn): readability"
assert_equals "outcomes.backprop_count == 1" "$(echo "$OUT_P1" | jq '.quality.outcomes.backprop_count')" "1"
assert_equals "outcomes.defect_escape_rate_pct == 100" "$(echo "$OUT_P1" | jq '.quality.outcomes.defect_escape_rate_pct')" "100"
assert_equals "outcomes.gates.passed == 1" "$(echo "$OUT_P1" | jq '.quality.outcomes.gates.passed')" "1"
assert_equals "velocity.autonomous_runs.armed == 1" "$(echo "$OUT_P1" | jq '.velocity.autonomous_runs.armed')" "1"
assert_equals "velocity.autonomous_runs.completed == 1" "$(echo "$OUT_P1" | jq '.velocity.autonomous_runs.completed')" "1"

RETRO_P1=$(bash "$METRICS_SH" --retro 022_y --json)
assert_equals "retro v2: verification_pass == 4" "$(echo "$RETRO_P1" | jq '.dimensions.delivery.signals.verification_pass')" "4"
assert_equals "retro v2: backprop_events == 1" "$(echo "$RETRO_P1" | jq '.dimensions.delivery.signals.backprop_events')" "1"

CMP_P1=$(bash "$METRICS_SH" --compare 2.1.0 2.2.0 --json)
assert_equals "compare v1 tokens == 1500" "$(echo "$CMP_P1" | jq '.v1.tokens')" "1500"
assert_equals "compare v2 tokens == 900" "$(echo "$CMP_P1" | jq '.v2.tokens')" "900"
assert_equals "compare delta.tokens == -600" "$(echo "$CMP_P1" | jq '.delta.tokens')" "-600"
assert_equals "compare v2 semantic_calls == 1" "$(echo "$CMP_P1" | jq '.v2.semantic_calls')" "1"

EXP_NDJSON=$(bash "$METRICS_SH" --export ndjson --feature 022_y)
assert_equals "export ndjson mixed schema normalized" "$(printf '%s\n' "$EXP_NDJSON" | head -1 | jq -r '.schema')" "2"
EXP_CSV_MSG=$(bash "$METRICS_SH" --export csv --out "$T/export.csv")
assert_contains "export csv --out writes file" "$EXP_CSV_MSG" "(csv) -> $T/export.csv"
assert_contains "export csv header present" "$(head -1 "$T/export.csv")" "log,schema,ts,host,plugin_version,feature,feature_source,run_id"
teardown

# T_RISK: risk.jsonl calibration (false_lows joined with backprop)
setup
mkdir -p .devflow-metrics
cat > .devflow-metrics/risk.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-01T10:00:00Z","pr":10,"feature":"001_a","score":5,"class":"low","adjusted_by_agent":null,"primary_type":"docs","types":["docs"],"core":false,"automerge":"off","labels_enabled":false,"files":["README.md"]}
{"schema":2,"ts":"2026-12-01T11:00:00Z","pr":11,"feature":"002_b","score":12,"class":"low","adjusted_by_agent":null,"primary_type":"tests","types":["tests"],"core":false,"automerge":"off","labels_enabled":false,"files":["tests/b.spec.ts"]}
{"schema":2,"ts":"2026-12-01T12:00:00Z","pr":12,"feature":"003_c","score":65,"class":"high","adjusted_by_agent":"+high","primary_type":"migration","types":["migration"],"core":true,"automerge":"vetoed","labels_enabled":false,"files":["migrations/1.sql"]}
JSONL
cat > .devflow-metrics/features.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-02T10:00:00Z","feature":"002_b","event":"backprop","ac_id":"AC-1","gap":"edge_case"}
JSONL
RISK_OUT=$(bash "$METRICS_SH" --json)
assert_equals "risk: total == 3" "$(echo "$RISK_OUT" | jq '.risk.total')" "3"
assert_equals "risk: low == 2" "$(echo "$RISK_OUT" | jq '.risk.low')" "2"
assert_equals "risk: high == 1" "$(echo "$RISK_OUT" | jq '.risk.high')" "1"
assert_equals "risk: agent_escalations == 1" "$(echo "$RISK_OUT" | jq '.risk.agent_escalations')" "1"
assert_equals "risk: false_lows == 1" "$(echo "$RISK_OUT" | jq '.risk.false_lows')" "1"
assert_equals "risk: false_low_rate_pct == 50" "$(echo "$RISK_OUT" | jq '.risk.false_low_rate_pct')" "50"
RISK_TEXT=$(bash "$METRICS_SH")
assert_contains "risk text: prints PR Risk Calibration" "$RISK_TEXT" "PR Risk Calibration"
teardown

# T_PLAYBOOK: playbook.jsonl post-injection recurrence rate
setup
mkdir -p .devflow-metrics
cat > .devflow-metrics/playbook.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-01T10:00:00Z","event":"playbook.query","step":"implement","ids":["AP-001","AP-002"],"paths_count":2,"feature":"001_a"}
{"schema":2,"ts":"2026-12-01T11:00:00Z","event":"playbook.query","step":"implement","ids":["AP-001"],"paths_count":1,"feature":"002_b"}
{"schema":2,"ts":"2026-12-01T12:00:00Z","event":"playbook.add","id":"AP-003","source":"ship","status":"candidate","feature":"002_b"}
{"schema":2,"ts":"2026-12-01T13:00:00Z","event":"playbook.seen","id":"AP-001","seen":2,"source":"ship","feature":"002_b"}
{"schema":2,"ts":"2026-12-01T14:00:00Z","event":"playbook.recurrence","id":"AP-001","feature":"002_b"}
JSONL
PB_OUT=$(bash "$METRICS_SH" --json)
assert_equals "playbook: queries == 2" "$(echo "$PB_OUT" | jq '.playbook.queries')" "2"
assert_equals "playbook: additions == 1" "$(echo "$PB_OUT" | jq '.playbook.additions')" "1"
assert_equals "playbook: seen_hits == 1" "$(echo "$PB_OUT" | jq '.playbook.seen_hits')" "1"
assert_equals "playbook: recurrences == 1" "$(echo "$PB_OUT" | jq '.playbook.recurrences')" "1"
assert_equals "playbook: injected_feature_pairs == 3" "$(echo "$PB_OUT" | jq '.playbook.injected_feature_pairs')" "3"
assert_equals "playbook: post_injection_recurrences == 1" "$(echo "$PB_OUT" | jq '.playbook.post_injection_recurrences')" "1"
assert_equals "playbook: overall recurrence_rate_pct == 33.3" "$(echo "$PB_OUT" | jq '.playbook.recurrence_rate_pct')" "33.3"
assert_equals "playbook: AP-001 recurrence_rate_pct == 50" "$(echo "$PB_OUT" | jq '.playbook.by_id[] | select(.id=="AP-001") | .recurrence_rate_pct')" "50"
PB_TEXT=$(bash "$METRICS_SH")
assert_contains "playbook text: prints AI Playbook" "$PB_TEXT" "AI Playbook"
assert_contains "playbook text: prints Post-Inject Rate" "$PB_TEXT" "Post-Inject Rate"
teardown

# T_P2_TELEMETRY: hooks.jsonl, fetch-cache.jsonl, and MCP per-tool latency breakdown
setup
mkdir -p .devflow-metrics
cat > .devflow-metrics/tools.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-06T09:00:00Z","tool":"call_mcp_tool","kind":"other","mcp_server":"context7","mcp_tool":"query-docs","is_error":false,"duration_ms":120}
{"schema":2,"ts":"2026-12-06T09:01:00Z","tool":"call_mcp_tool","kind":"other","mcp_server":"context7","mcp_tool":"query-docs","is_error":true,"duration_ms":240}
{"schema":2,"ts":"2026-12-06T09:02:00Z","tool":"mcp__context7__resolve-library-id","kind":"other","mcp_server":"context7","is_error":false,"duration_ms":60}
JSONL
cat > .devflow-metrics/fetch-cache.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-06T09:00:00Z","hit":false,"status":"miss","age_sec":0}
{"schema":2,"ts":"2026-12-06T09:01:00Z","hit":true,"status":"304","age_sec":15}
{"schema":2,"ts":"2026-12-06T09:02:00Z","hit":true,"status":"304","age_sec":42}
JSONL
cat > .devflow-metrics/hooks.jsonl <<'JSONL'
{"schema":2,"ts":"2026-12-06T09:00:00Z","hook":"pre-config-protect.sh","event":"PreToolUse","duration_ms":8,"sync":true}
{"schema":2,"ts":"2026-12-06T09:01:00Z","hook":"pre-config-protect.sh","event":"PreToolUse","duration_ms":12,"sync":true}
{"schema":2,"ts":"2026-12-06T09:02:00Z","hook":"observe.sh","event":"PostToolUse","duration_ms":25,"sync":false}
JSONL
P2_OUT=$(bash "$METRICS_SH" --json)
assert_equals "p2: mcp_servers[0].avg_ms == 140" "$(echo "$P2_OUT" | jq '.queries.mcp_servers[0].avg_ms')" "140"
assert_equals "p2: mcp_tools context7/query-docs calls == 2" "$(echo "$P2_OUT" | jq '.queries.mcp_tools[] | select(.server=="context7" and .tool=="query-docs") | .calls')" "2"
assert_equals "p2: mcp_tools fallback resolve-library-id parsed" "$(echo "$P2_OUT" | jq '.queries.mcp_tools[] | select(.tool=="resolve-library-id") | .avg_ms')" "60"
assert_equals "p2: fetch_cache requests == 3" "$(echo "$P2_OUT" | jq '.queries.fetch_cache.requests')" "3"
assert_equals "p2: fetch_cache hits == 2" "$(echo "$P2_OUT" | jq '.queries.fetch_cache.hits')" "2"
assert_equals "p2: fetch_cache hit_rate_pct == 66.7" "$(echo "$P2_OUT" | jq '.queries.fetch_cache.hit_rate_pct')" "66.7"
assert_equals "p2: hook_overhead events == 3" "$(echo "$P2_OUT" | jq '.hook_overhead.events')" "3"
assert_equals "p2: hook_overhead total_ms == 45" "$(echo "$P2_OUT" | jq '.hook_overhead.total_ms')" "45"
assert_equals "p2: hook_overhead pre-config-protect avg_ms == 10" "$(echo "$P2_OUT" | jq '.hook_overhead.by_hook[] | select(.hook=="pre-config-protect.sh") | .avg_ms')" "10"
EXP_NDJSON=$(bash "$METRICS_SH" --export ndjson)
assert_contains "p2 export: includes hooks log" "$EXP_NDJSON" '"log":"hooks"'
assert_contains "p2 export: includes fetch-cache log" "$EXP_NDJSON" '"log":"fetch-cache"'
P2_TEXT=$(bash "$METRICS_SH")
assert_contains "p2 text: prints Fetch Cache" "$P2_TEXT" "Fetch Cache:"
assert_contains "p2 text: prints Hook Overhead" "$P2_TEXT" "Hook Overhead"
assert_contains "p2 text: prints context7/query-docs" "$P2_TEXT" "context7/query-docs"
teardown

# envelope: run_id read from $DF_WORKSPACE/.devflow-run.json (regression: the
# default path used to be built from an unset $ws and resolved to /.devflow-run.json)
setup
mkdir -p ws elsewhere
printf '{"run_id":"run-ws-42"}' > ws/.devflow-run.json
ENV_OUT=$(cd elsewhere && unset DEVFLOW_RUN_FILE && DF_WORKSPACE="$T/ws" bash -c \
  '. "$1/../hooks/lib/payload.sh"; df_envelope_json "{\"event\":\"probe\"}"' _ "$SCRIPT_DIR")
assert_equals "envelope: run_id from DF_WORKSPACE run file" "$(jq -r '.run_id' <<< "$ENV_OUT")" "run-ws-42"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
