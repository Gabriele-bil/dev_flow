#!/bin/bash
# post-turn-budget.sh — PostToolUse hook (Claude Code): warns a DevFlow
# subagent once, at 80% of its maxTurns, to wrap up and emit its final
# result block, instead of being cut off mid-step ("Missing RESULT").
#
# Counts tool calls per subagent (agent_id, else agent_type + session) in
# .devflow-turn-budget.json — one tool call ≈ one turn. maxTurns comes from
# the plugin's agents/<name>.md frontmatter (DevFlow agents only; others are
# ignored). Main-thread calls (no agent_type in the payload) exit at once.
# Best-effort: hosts or versions that do not send agent_type see no warning.
# DEVFLOW_TURN_BUDGET_PCT overrides the threshold (default 80).
# Antigravity: not registered (its build strips maxTurns).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(dirname "$HOOK_DIR")"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
[ -n "$DF_AGENT_TYPE" ] || exit 0          # main thread: nothing to budget

AGENT="${DF_AGENT_TYPE#devflow:}"
AGENT_FILE="$PLUGIN_ROOT/agents/$AGENT.md"
[ -f "$AGENT_FILE" ] || exit 0             # not a DevFlow agent
MAX=$(awk '/^---$/{c++; next} c==1 && /^maxTurns:/{print $2; exit}' "$AGENT_FILE" | tr -d '\r')
[[ "$MAX" =~ ^[0-9]+$ ]] && [ "$MAX" -gt 0 ] || exit 0
PCT="${DEVFLOW_TURN_BUDGET_PCT:-80}"
[[ "$PCT" =~ ^[0-9]+$ ]] || PCT=80
AT=$(( MAX * PCT / 100 ))
[ "$AT" -ge 1 ] || AT=1

AGENT_ID=$(printf '%s' "$DF_RAW" | jq -r '.agent_id // empty' 2>/dev/null)
KEY="${AGENT_ID:-${DF_SESSION:-nosession}:$AGENT}"
STATE="${DEVFLOW_TURN_BUDGET_FILE:-$DF_WORKSPACE/.devflow-turn-budget.json}"
df_gitignore ".devflow-turn-budget.json"
# Count, keep the 50 most recent agents, remember whether we already warned
df_json_update "$STATE" '
  .[$k] = ((.[$k] // {n: 0, warned: false, ts: 0}) | .n += 1 | .ts = $now)
  | to_entries | sort_by(-.value.ts) | .[:50] | from_entries' \
  --arg k "$KEY" --argjson now "$(date +%s)"
N=$(jq -r --arg k "$KEY" '.[$k].n // 0' "$STATE" 2>/dev/null)
WARNED=$(jq -r --arg k "$KEY" '.[$k].warned // false' "$STATE" 2>/dev/null)
[[ "$N" =~ ^[0-9]+$ ]] || exit 0
[ "$N" -ge "$AT" ] && [ "$WARNED" != "true" ] || exit 0
df_json_update "$STATE" '.[$k].warned = true' --arg k "$KEY"

df_context "Turn budget: about $N of $MAX turns used ($AGENT). Wrap up now — finish the item in progress, do not start new work, and emit your final result block (RESULT: / REPORT: / SLICE: / TESTS: / VALIDATION: as your definition requires). Unfinished work goes in that block, not in more turns."
exit 0
