#!/usr/bin/env bash
# run-live-trigger-evals.sh — Tier 2b: trigger evals on the real model.
# Reuses evals/cases/*.json. For every NL-invocable skill (no
# disable-model-invocation), each prompt runs N times through
#   claude -p --plugin-dir <dist> --output-format stream-json --verbose
# and the run counts as "triggered" when the model's FIRST action is a Skill
# tool_use naming that skill (devflow:<name>). The stream is cut right there,
# so each run costs one turn. Positive prompts must trigger in ≥ threshold of
# runs; negative prompts must not. "split": "holdout" prompts are reported
# apart (never tune a description against them).
#
# Usage: bash templates/devflow/scripts/run-live-trigger-evals.sh
#          [--plugin-dir DIR] [--runs 3] [--threshold 0.5] [--skill NAME]
#          [--split train|holdout|all] [--budget-usd 0.10] [--json]
# Not in CI (spends tokens). Env DEVFLOW_EVAL_CLAUDE overrides the CLI (tests).
# Exit: 0 all pass · 1 a prompt missed its threshold · 2 usage / no CLI.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_SRC="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_SRC/../.." && pwd)"
CASES_DIR="$PLUGIN_SRC/evals/cases"
PLUGIN_DIR="$REPO_ROOT/dist/devflow"
RUNS=3
THRESHOLD=0.5
ONLY=""
SPLIT="all"
BUDGET=0.10
JSON=0
CLAUDE_BIN="${DEVFLOW_EVAL_CLAUDE:-claude}"

while [ $# -gt 0 ]; do
  case "$1" in
    --plugin-dir) PLUGIN_DIR="$2"; shift 2 ;;
    --runs) RUNS="$2"; shift 2 ;;
    --threshold) THRESHOLD="$2"; shift 2 ;;
    --skill) ONLY="$2"; shift 2 ;;
    --split) SPLIT="$2"; shift 2 ;;
    --budget-usd) BUDGET="$2"; shift 2 ;;
    --json) JSON=1; shift ;;
    -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) echo "live-trigger-evals: unknown option $1" >&2; exit 2 ;;
  esac
done
case "$RUNS" in ''|*[!0-9]*|0) echo "live-trigger-evals: --runs needs a positive integer" >&2; exit 2 ;; esac
case "$SPLIT" in train|holdout|all) ;; *) echo "live-trigger-evals: --split train|holdout|all" >&2; exit 2 ;; esac
command -v jq >/dev/null 2>&1 || { echo "live-trigger-evals: jq required" >&2; exit 2; }
command -v "$CLAUDE_BIN" >/dev/null 2>&1 || { echo "live-trigger-evals: $CLAUDE_BIN not found" >&2; exit 2; }
[ -d "$PLUGIN_DIR/skills" ] || { echo "live-trigger-evals: $PLUGIN_DIR is not a built plugin (run scripts/build-plugin.sh)" >&2; exit 2; }

WS=$(mktemp -d)
trap 'rm -rf "$WS"' EXIT
# A DevFlow project, so the plugin behaves as it would for a user (ADR 0043)
(cd "$WS" && git init -q && mkdir -p devflow && printf '# DevFlow Configuration\n\n**Layout version:** 3\n' > devflow/config.md) >/dev/null 2>&1

# first_action <prompt> — prints the skill the first action invoked, "other", or "none"
first_action() {
  local prompt="$1"
  (cd "$WS" && DEVFLOW_NOTIFY=off DEVFLOW_METRICS_DIR=off "$CLAUDE_BIN" -p "$prompt" \
      --plugin-dir "$PLUGIN_DIR" --output-format stream-json --verbose \
      --max-budget-usd "$BUDGET" --no-session-persistence \
      --disallowedTools Bash Write Edit MultiEdit NotebookEdit WebFetch WebSearch 2>/dev/null) \
  | while IFS= read -r line; do
      verdict=$(jq -r 'select(.type == "assistant") | .message.content // [] |
        (map(select(.type == "tool_use")) | first) as $t
        | if $t == null then (if any(.type == "text") then "other" else empty end)
          elif $t.name == "Skill" then ($t.input.skill // $t.input.command // "other")
          else "other" end' <<<"$line" 2>/dev/null)
      if [ -n "$verdict" ]; then printf '%s\n' "$verdict"; break; fi
    done | head -1
}

# matches <invoked> <skill-folder> — devflow:task, task or devflow-task all name devflow-task
matches() {
  local inv="${1#/}" short="${2#devflow-}"
  case "$inv" in "devflow:$short"|"$short"|"$2"|"devflow:$2") return 0 ;; esac
  return 1
}

RESULTS=$(mktemp)
for case_file in "$CASES_DIR"/*.json; do
  skill=$(jq -r '.skill_name' "$case_file")
  [ -z "$ONLY" ] || [ "$ONLY" = "$skill" ] || continue
  fm=$(awk '/^---/{c++; if(c==2) exit; next} c==1' "$PLUGIN_SRC/skills/$skill/SKILL.md")
  grep -qE '^disable-model-invocation:[[:space:]]*true' <<<"$fm" && continue
  for kind in positive negative; do
    n=$(jq ".trigger.${kind} | length" "$case_file")
    k=0
    while [ "$k" -lt "$n" ]; do
      entry=$(jq -c ".trigger.${kind}[$k]" "$case_file"); k=$((k + 1))
      split=$(jq -r '.split // "train"' <<<"$entry")
      [ "$SPLIT" = all ] || [ "$SPLIT" = "$split" ] || continue
      prompt=$(jq -r '.prompt' <<<"$entry")
      hits=0 r=1 seen=""
      while [ "$r" -le "$RUNS" ]; do
        inv=$(first_action "$prompt")
        matches "${inv:-none}" "$skill" && hits=$((hits + 1))
        seen="$seen${seen:+,}${inv:-none}"
        r=$((r + 1))
      done
      jq -cn --arg skill "$skill" --arg kind "$kind" --arg split "$split" --arg prompt "$prompt" \
        --argjson hits "$hits" --argjson runs "$RUNS" --argjson th "$THRESHOLD" --arg seen "$seen" '
        ($hits / $runs) as $rate
        | {skill: $skill, kind: $kind, split: $split, prompt: $prompt, rate: ($rate * 100 | round / 100),
           first_actions: ($seen | split(",")),
           pass: (if $kind == "positive" then $rate >= $th else $rate < $th end)}' >> "$RESULTS"
      [ "$JSON" -eq 1 ] || echo "  $( [ "$(tail -1 "$RESULTS" | jq -r .pass)" = true ] && echo PASS || echo FAIL ): [$skill] $kind${split:+/$split} $hits/$RUNS \"$prompt\"" >&2
    done
  done
done

REPORT=$(jq -s '{
  prompts: length,
  passed: (map(select(.pass)) | length),
  train: (map(select(.split != "holdout")) | {total: length, passed: (map(select(.pass)) | length)}),
  holdout: (map(select(.split == "holdout")) | {total: length, passed: (map(select(.pass)) | length)}),
  failures: map(select(.pass | not))
}' "$RESULTS")
rm -f "$RESULTS"
if [ "$JSON" -eq 1 ]; then
  printf '%s\n' "$REPORT"
else
  printf '%s' "$REPORT" | jq -r '"Live trigger evals: \(.passed)/\(.prompts) pass · train \(.train.passed)/\(.train.total) · held-out \(.holdout.passed)/\(.holdout.total)"'
fi
[ "$(jq '.failures | length' <<<"$REPORT")" -eq 0 ]
