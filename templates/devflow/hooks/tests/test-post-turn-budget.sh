#!/usr/bin/env bash
# test-post-turn-budget.sh — post-turn-budget.sh warns a DevFlow subagent once
# at 80% of its maxTurns; main-thread and non-DevFlow agents are ignored.
set -uo pipefail
HOOK="$(cd "$(dirname "$0")/.." && pwd)/post-turn-budget.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"
PASS=0; FAIL=0
assert() { if [ "$2" = pass ]; then PASS=$((PASS + 1)); echo "  PASS: $1"; else FAIL=$((FAIL + 1)); echo "  FAIL: $1"; fi; }
WS=$(mktemp -d); df_fixture_project "$WS"
trap 'rm -rf "$WS"' EXIT
call() { # call <agent_type> <agent_id>
  jq -cn --arg c "$WS" --arg t "$1" --arg i "$2" \
    '{hook_event_name:"PostToolUse",session_id:"s1",cwd:$c,tool_name:"Read",tool_input:{file_path:"a"},tool_response:"x"}
     + (if $t == "" then {} else {agent_type:$t} end) + (if $i == "" then {} else {agent_id:$i} end)' \
    | bash "$HOOK" 2>/dev/null
}
echo "=== test-post-turn-budget.sh ==="
# finding-validator has maxTurns 20 → warn at call 16, once
out=""; for _ in $(seq 1 15); do out="$out$(call devflow:finding-validator a1)"; done
[ -z "$out" ] && assert "silent below 80%" pass || assert "spoke early ($out)" fail
out=$(call devflow:finding-validator a1)
jq -e '.hookSpecificOutput.additionalContext | test("about 16 of 20 turns")' <<<"$out" >/dev/null 2>&1 && assert "warns at 80% (16/20)" pass || assert "no warning at 16 ($out)" fail
out=$(call devflow:finding-validator a1)
[ -z "$out" ] && assert "warns only once per agent" pass || assert "warned twice ($out)" fail
out=""; for _ in $(seq 1 16); do out=$(call devflow:finding-validator a2); done
[ -n "$out" ] && assert "separate budget per agent_id" pass || assert "agent a2 not warned" fail
out=""; for _ in $(seq 1 30); do out="$out$(call "" "")"; done
[ -z "$out" ] && assert "main thread ignored" pass || assert "main thread warned" fail
out=""; for _ in $(seq 1 30); do out="$out$(call general-purpose g1)"; done
[ -z "$out" ] && assert "non-DevFlow agent ignored" pass || assert "foreign agent warned" fail
echo ""; echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
