#!/usr/bin/env bash
# test-antigravity-build.sh — Verification tests for ADR 0025 (async wrapper emulation)
# and ADR 0026 (runtime-resolved Antigravity plugin paths across user and workspace scopes).
# Usage: bash templates/devflow/hooks/tests/test-antigravity-build.sh

set -uo pipefail

HOOKS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_SRC="$(cd "$HOOKS_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_SRC/../.." && pwd)"
ASYNC_RUN="$HOOKS_DIR/lib/async-run.sh"
CC_HOOKS_JSON="$HOOKS_DIR/hooks.json"

PASS=0
FAIL=0
TMP=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

setup() { TMP=$(mktemp -d); TMP=$(cd "$TMP" && pwd -P); }
teardown() { [ -n "$TMP" ] && rm -rf "$TMP"; TMP=""; }
trap teardown EXIT

echo "=== test-antigravity-build.sh ==="
echo ""

# 1. async-run.sh returns immediately and delivers stdin payload to background command
echo "--- T1: async-run.sh returns non-blocking and passes stdin ---"
setup
OUT_MARKER="$TMP/marker.txt"
START_S=$(date +%s)
printf '{"hello":"world"}\n' | bash "$ASYNC_RUN" 3 "cat > '$OUT_MARKER'; sleep 1"
ELAPSED=$(( $(date +%s) - START_S ))
if [ "$ELAPSED" -lt 2 ]; then
  pass "async-run.sh returned immediately (${ELAPSED}s < 2s)"
else
  fail "async-run.sh blocked (${ELAPSED}s)" "expected < 2s"
fi
# Wait briefly for background write to land
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [ -s "$OUT_MARKER" ] && break
  sleep 0.1
done
if [ "$(cat "$OUT_MARKER" 2>/dev/null || true)" = '{"hello":"world"}' ]; then
  pass "async-run.sh delivered stdin payload to background child"
else
  fail "async-run.sh stdin payload missing" "got='$(cat "$OUT_MARKER" 2>/dev/null || true)'"
fi
teardown

# 2. Build Antigravity into temp dir and check ADR 0025 + ADR 0026 invariants
echo "--- T2: build-antigravity.sh async wrapping & runtime paths ---"
setup
export ROOT_DIR="$REPO_ROOT"
export TEMPLATE_DIR="$PLUGIN_SRC"
export MANIFEST="$TEMPLATE_DIR/manifest.json"
export DIST_DIR="$TMP/dist-claude"
export AGY_DIST_DIR="$TMP/dist-agy"
NAME=$(jq -er '.name' "$MANIFEST")
DESCRIPTION=$(jq -er '.description' "$MANIFEST")
VERSION=$(jq -er '.version' "$MANIFEST")
AUTHOR=$(jq -er '.author' "$MANIFEST")
LICENSE_ID=$(jq -er '.license' "$MANIFEST")
REPOSITORY=$(jq -r '.repository // empty' "$MANIFEST")
HOMEPAGE=$(jq -r '.homepage // empty' "$MANIFEST")
KEYWORDS_JSON=$(jq -c '.keywords // []' "$MANIFEST")
export NAME DESCRIPTION VERSION AUTHOR LICENSE_ID REPOSITORY HOMEPAGE KEYWORDS_JSON

bash "$REPO_ROOT/scripts/builders/build-claude.sh" >/dev/null
mkdir -p "$DIST_DIR/scripts"
for sh in metrics.sh devflow-state.sh verify-stamp.sh next-adr-number.sh check-dag.sh docs-index.sh; do
  [ -f "$TEMPLATE_DIR/scripts/$sh" ] && cp "$TEMPLATE_DIR/scripts/$sh" "$DIST_DIR/scripts/$sh"
done
if bash "$REPO_ROOT/scripts/builders/build-antigravity.sh" >/dev/null; then
  pass "build-antigravity.sh succeeded cleanly"
else
  fail "build-antigravity.sh failed" ""
fi

# Verify executable bit preserved on skill scripts in both Claude Code and Antigravity
EXEC_FAIL=""
for skill_sh in \
  skills/devflow-board/scripts/board.sh \
  skills/devflow-doctor/scripts/doctor.sh \
  skills/devflow-ship/scripts/review-packet.sh \
  skills/devflow-status/scripts/status-json.sh \
  skills/devflow-learn/scripts/instincts.sh \
  skills/devflow-worktree/scripts/worktree.sh \
  skills/devflow-pr/scripts/open-pr.sh \
  skills/devflow-setup/scripts/managed-blocks.sh \
  skills/devflow-task/scripts/check-task.md.sh \
  skills/devflow-plan/scripts/check-plan.sh \
  skills/devflow-implement/scripts/check-scope.sh \
  skills/devflow-beautify/scripts/protected-blocks.sh \
  skills/devflow-test/scripts/ac-coverage.sh \
  skills/devflow-backprop/scripts/trace-ac.sh \
  skills/devflow-resume/scripts/resume-position.sh \
  skills/devflow-init/scripts/scaffold.sh; do
  [ -x "$DIST_DIR/$skill_sh" ] || EXEC_FAIL="$EXEC_FAIL cc:$skill_sh"
  [ -x "$AGY_DIST_DIR/$skill_sh" ] || EXEC_FAIL="$EXEC_FAIL agy:$skill_sh"
done
if [ -z "$EXEC_FAIL" ]; then
  pass "executable bit preserved on skill scripts in Claude Code and Antigravity"
else
  fail "missing +x on skill script(s):$EXEC_FAIL" ""
fi

AGY_HOOKS="$AGY_DIST_DIR/hooks.json"
# Verify async hooks in Claude hooks.json (within translated events) are wrapped in async-run.sh
MISSING_ASYNC=""
while IFS= read -r script_cmd; do
  [ -n "$script_cmd" ] || continue
  base=$(printf '%s' "$script_cmd" | sed -nE 's#.*/hooks/([^" ]+\.sh)(.*)#'\''\1'\''#p' | tr -d "'")
  if ! jq -r '.devflow[][] | (if has("hooks") then .hooks[] else . end) | .command' "$AGY_HOOKS" \
    | grep -F "$base" | grep -cF "hooks/lib/async-run.sh" >/dev/null; then
    MISSING_ASYNC="$MISSING_ASYNC $base"
  fi
done < <(jq -r '
  .hooks | to_entries[] | select(.key | IN("SessionStart","PreToolUse","PostToolUse","Stop"))
  | .value[] | .hooks[] | select(.async == true) | .command
  | select(test("hooks/(post-bash-output-filter|pre-fetch-cache|post-fetch-cache)\\.sh") | not)
' "$CC_HOOKS_JSON")
if [ -z "$MISSING_ASYNC" ]; then
  pass "every async:true hook wrapped in hooks/lib/async-run.sh"
else
  fail "async hook(s) missing wrapper:$MISSING_ASYNC" ""
fi

# Verify hooks inert on agy are not registered
INERT_FOUND=$(jq -r '.devflow[][] | (if has("hooks") then .hooks[] else . end) | .command' "$AGY_HOOKS" \
  | grep -E 'hooks/(post-bash-output-filter|pre-fetch-cache|post-fetch-cache)\.sh' || true)
if [ -z "$INERT_FOUND" ]; then
  pass "agy-inert hooks (output filter, fetch cache) not registered"
else
  fail "agy-inert hook(s) registered" "$INERT_FOUND"
fi

# Verify NO guard / synchronous hook uses async-run.sh
SYNC_WRAPPED=""
for guard in pre-config-protect.sh pre-scope-guard.sh pre-bash-destructive-guard.sh pre-bash-stamp-guard.sh pre-agent-fanout-cap.sh stop-format-typecheck.sh stop-debug-check.sh pre-invocation.sh; do
  if jq -r '.devflow[][] | (if has("hooks") then .hooks[] else . end) | .command' "$AGY_HOOKS" \
    | grep -F "$guard" | grep -cF "async-run.sh" >/dev/null; then
    SYNC_WRAPPED="$SYNC_WRAPPED $guard"
  fi
done
if [ -z "$SYNC_WRAPPED" ]; then
  pass "no synchronous guard hook wrapped in async-run.sh"
else
  fail "sync guard(s) wrongly wrapped:$SYNC_WRAPPED" ""
fi

# Verify SessionStart compact matcher is excluded on Antigravity (ADR F5 + agy)
COMPACT_CNT=$(jq -r '.devflow.SessionStart[] | select(.command | test("--compact")) | .command' "$AGY_HOOKS" | wc -l | tr -d ' ')
if [ "$COMPACT_CNT" -eq 0 ]; then
  pass "SessionStart compact-only matcher excluded on Antigravity"
else
  fail "SessionStart compact matcher leaked to agy" "count=$COMPACT_CNT"
fi

# ADR 0026: zero hardcoded $HOME/.gemini/config/plugins in distributed skills, refs, agents, adapters, hooks
ABS_LEAK=$(grep -rlE '(\$HOME|~/)\.gemini/config/plugins' \
  "$AGY_DIST_DIR/skills" "$AGY_DIST_DIR/references" "$AGY_DIST_DIR/agents" \
  "$AGY_DIST_DIR/adapters" "$AGY_DIST_DIR/hooks" "$AGY_HOOKS" 2>/dev/null || true)
if [ -z "$ABS_LEAK" ]; then
  pass "ADR 0026: zero hardcoded ~/.gemini/config/plugins paths in agy build"
else
  fail "ADR 0026: hardcoded ~/.gemini path found" "$ABS_LEAK"
fi

# ADR 0026: simulated workspace-scope install resolves DEVFLOW_PLUGIN_ROOT at runtime
WS_TEST="$TMP/consumer-ws"
mkdir -p "$WS_TEST/.agents/plugins/devflow" "$WS_TEST/devflow"
cp -R "$AGY_DIST_DIR/hooks" "$WS_TEST/.agents/plugins/devflow/hooks"
cp -R "$AGY_DIST_DIR/references" "$WS_TEST/.agents/plugins/devflow/references"
printf '{"next_step":"devflow.task","feature":"001_demo"}' > "$WS_TEST/.devflow-state.json"
chmod +x "$WS_TEST/.agents/plugins/devflow/hooks"/*.sh "$WS_TEST/.agents/plugins/devflow/hooks/lib"/*.sh 2>/dev/null || true
HINT_OUT=$(cd "$WS_TEST" && DEVFLOW_HOST=antigravity DEVFLOW_EVENT=SessionStart \
  bash "$WS_TEST/.agents/plugins/devflow/hooks/session-start.sh" <<< '{"conversationId":"c1","workspacePaths":["'"$WS_TEST"'"]}' 2>/dev/null)
if grep -qF "$WS_TEST/.agents/plugins/devflow" <<< "$HINT_OUT"; then
  pass "session-start.sh injects workspace-scope DEVFLOW_PLUGIN_ROOT at runtime"
else
  fail "session-start.sh missing workspace DEVFLOW_PLUGIN_ROOT" "got='$HINT_OUT'"
fi

# Install script smoke test for workspace scope & global scope dry-run
INST_OUT_WS=$(bash "$REPO_ROOT/scripts/install-plugin.sh" --target antigravity --scope workspace --workspace-dir "$WS_TEST" --mode copy --dry-run 2>&1)
INST_OUT_US=$(bash "$REPO_ROOT/scripts/install-plugin.sh" --target antigravity --scope global --mode copy --dry-run 2>&1)
if grep -qF ".agents/plugins/devflow" <<< "$INST_OUT_WS" && grep -qE 'plugins/devflow|agy plugin install' <<< "$INST_OUT_US"; then
  pass "install-plugin.sh supports both workspace and user scopes"
else
  fail "install-plugin.sh scope check failed" "ws='$INST_OUT_WS'"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
