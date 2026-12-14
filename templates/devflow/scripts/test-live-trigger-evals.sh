#!/usr/bin/env bash
# test-live-trigger-evals.sh — offline tests for run-live-trigger-evals.sh with
# a stub claude that streams one assistant event (Skill tool_use or text).
# Usage: bash templates/devflow/scripts/test-live-trigger-evals.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LIVE="$SCRIPT_DIR/run-live-trigger-evals.sh"

PASS=0
FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got '$2' want '$3'"; fi; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/plugin/skills"
# Stub: Skill(devflow:task) when the prompt matches $STUB_TRIGGER_RE, plain text otherwise
cat > "$T/claude" <<'STUB'
#!/usr/bin/env bash
prompt=""
while [ $# -gt 0 ]; do case "$1" in -p) prompt="$2"; shift 2 ;; *) shift ;; esac; done
echo '{"type":"system","subtype":"init"}'
if grep -qiE "$STUB_TRIGGER_RE" <<<"$prompt"; then
  echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"devflow:task"}}]}}'
else
  echo '{"type":"assistant","message":{"content":[{"type":"text","text":"Sure."}]}}'
fi
echo '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"devflow:task"}}]}}'
STUB
chmod +x "$T/claude"
export DEVFLOW_EVAL_CLAUDE="$T/claude"

echo "── run-live-trigger-evals.sh ───────────────────────────"

OUT=$(STUB_TRIGGER_RE='idea|checkout|scope' bash "$LIVE" --plugin-dir "$T/plugin" --skill devflow-task --runs 2 --json); rc=$?
eq "T1a: positives trigger, negatives do not → exit 0" "$rc" 0
eq "T1b: 6 prompts, all pass" "$(jq -c '[.prompts, .passed]' <<<"$OUT")" "[6,6]"
eq "T1c: held-out reported apart" "$(jq -c '[.holdout.total, .train.total]' <<<"$OUT")" "[1,5]"
eq "T1d: only the first action counts (stream cut)" "$(jq -r '.failures | length' <<<"$OUT")" 0

OUT=$(STUB_TRIGGER_RE='.' bash "$LIVE" --plugin-dir "$T/plugin" --skill devflow-task --runs 1 --json); rc=$?
eq "T2a: negatives that trigger fail → exit 1" "$rc" 1
eq "T2b: the 3 negatives are the failures" "$(jq -c '[.failures[].kind] | unique' <<<"$OUT")" '["negative"]'

OUT=$(STUB_TRIGGER_RE='idea|checkout|scope' bash "$LIVE" --plugin-dir "$T/plugin" --skill devflow-task --split holdout --json)
eq "T3: --split holdout runs only held-out prompts" "$(jq '.prompts' <<<"$OUT")" 1

OUT=$(bash "$LIVE" --plugin-dir "$T/plugin" --skill devflow-ship --json)
eq "T4: disable-model-invocation skills are skipped" "$(jq '.prompts' <<<"$OUT")" 0

bash "$LIVE" --plugin-dir "$T/nope" >/dev/null 2>&1; eq "T5: missing plugin dir → exit 2" "$?" 2

echo ""
echo "live-trigger-evals: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
