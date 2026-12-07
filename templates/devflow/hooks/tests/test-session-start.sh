#!/bin/bash
# test-session-start.sh — Unit tests for session-start.sh orientation injection
# Covers: inactive pointer, state-aware compact branch, full meta-skill branch,
# corrupted/unknown state fallback, config warning in both branches.
# Usage: bash templates/devflow/hooks/tests/test-session-start.sh
# Exit code: 0 = all pass, non-zero = failure

set -euo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/session-start.sh"
PASS=0
FAIL=0
ERRORS=()

# ── helpers ──────────────────────────────────────────────────────────────────

tmpdir() {
  mktemp -d 2>/dev/null || mktemp -d -t devflow-test
}

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1))
    echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1))
    ERRORS+=("FAIL: $label")
    echo "  FAIL: $label"
  fi
}

OUT=/tmp/devflow-test-sessionstart-out

# run_hook <workdir> <config-file>
run_hook() {
  local workdir="$1" config="$2"
  (cd "$workdir" && DEVFLOW_CONFIG_FILE="$config" bash "$HOOK" </dev/null >"$OUT" 2>&1) || true
}

# write a configured (no [TODO) or unconfigured config.md
write_config() {
  local path="$1" state="$2"
  if [ "$state" = "configured" ]; then
    printf '# DevFlow Configuration\n\n**Layout version:** 3\n**Adapter:** flutter\n' > "$path"
  else
    printf '# DevFlow Configuration\n\n**Layout version:** 3\n**Adapter:** [TODO: fill]\n' > "$path"
  fi
}

# ── tests ─────────────────────────────────────────────────────────────────────

echo "=== test-session-start.sh ==="
echo ""

# T1: inactive project → short pointer, no orientation content
echo "--- T1: inactive project ---"
D=$(tmpdir)
write_config "$D/config.md" "unconfigured"
run_hook "$D" "$D/config.md"
jq -e '.hookSpecificOutput.hookEventName == "SessionStart" and (.hookSpecificOutput.additionalContext | test("not set up"))' "$OUT" >/dev/null 2>&1 \
  && assert "SessionStart additionalContext pointer for inactive project" pass \
  || assert "SessionStart additionalContext pointer for inactive project" fail
grep -q "## Decision tree" "$OUT" \
  && assert "no decision tree injected" fail \
  || assert "no decision tree injected" pass
rm -rf "$D"

# T2: active + state with known next_step → compact IMPORTANT message
echo "--- T2: compact branch on known next_step ---"
D=$(tmpdir)
mkdir "$D/devflow"
write_config "$D/config.md" "configured"
printf '{"next_step":"devflow.implement","feature":"001_login"}' > "$D/.devflow-state.json"
run_hook "$D" "$D/config.md"
jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' "$OUT" >/dev/null 2>&1 \
  && assert "SessionStart additionalContext JSON" pass \
  || assert "SessionStart additionalContext JSON" fail
grep -q "devflow.implement" "$OUT" \
  && assert "next step named" pass \
  || assert "next step named" fail
grep -q "run /devflow:implement" "$OUT" \
  && assert "Claude Code slash form suggested" pass \
  || assert "Claude Code slash form suggested" fail
grep -q "001_login" "$OUT" \
  && assert "feature named" pass \
  || assert "feature named" fail
grep -q "contexts/" "$OUT" \
  && assert "no context file hinted (the skill is the context)" fail \
  || assert "no context file hinted (the skill is the context)" pass
grep -q "## Decision tree" "$OUT" \
  && assert "meta-skill NOT injected (compact)" fail \
  || assert "meta-skill NOT injected (compact)" pass
grep -q "devflow not configured" "$OUT" \
  && assert "no config warning when configured" fail \
  || assert "no config warning when configured" pass
rm -rf "$D"

# T3: active without state file → full meta-skill injection
echo "--- T3: full branch without state ---"
D=$(tmpdir)
mkdir "$D/devflow"
write_config "$D/config.md" "configured"
run_hook "$D" "$D/config.md"
jq -e '.hookSpecificOutput.hookEventName == "SessionStart"' "$OUT" >/dev/null 2>&1 \
  && assert "SessionStart additionalContext JSON" pass \
  || assert "SessionStart additionalContext JSON" fail
grep -q "## Decision tree" "$OUT" \
  && assert "full meta-skill injected" pass \
  || assert "full meta-skill injected" fail
rm -rf "$D"

# T4: corrupted state / unknown next_step → full meta-skill injection
echo "--- T4: fallback on bad state ---"
D=$(tmpdir)
mkdir "$D/devflow"
write_config "$D/config.md" "configured"
printf 'not-json{{{' > "$D/.devflow-state.json"
run_hook "$D" "$D/config.md"
grep -q "## Decision tree" "$OUT" \
  && assert "corrupted state → full injection" pass \
  || assert "corrupted state → full injection" fail

printf '{"next_step":"devflow.bogus"}' > "$D/.devflow-state.json"
run_hook "$D" "$D/config.md"
grep -q "## Decision tree" "$OUT" \
  && assert "unknown next_step → full injection" pass \
  || assert "unknown next_step → full injection" fail
rm -rf "$D"

# T5: unconfigured config.md → warning present in both branches
echo "--- T5: config warning ---"
D=$(tmpdir)
mkdir "$D/devflow"
write_config "$D/config.md" "unconfigured"
printf '{"next_step":"devflow.plan","feature":"002_x"}' > "$D/.devflow-state.json"
run_hook "$D" "$D/config.md"
grep -q "devflow not configured" "$OUT" \
  && assert "warning in compact branch" pass \
  || assert "warning in compact branch" fail

rm "$D/.devflow-state.json"
run_hook "$D" "$D/config.md"
grep -q "devflow not configured" "$OUT" \
  && assert "warning in full branch" pass \
  || assert "warning in full branch" fail
rm -rf "$D"

# T6: project config read from the workspace, never from the plugin dir
echo "--- T6: config.md resolved in the consumer project ---"
D=$(tmpdir)
mkdir -p "$D/devflow"
write_config "$D/devflow/config.md" "configured"
printf '{"next_step":"devflow.plan","feature":"002_x"}' > "$D/.devflow-state.json"
(cd "$D" && bash "$HOOK" </dev/null >"$OUT" 2>&1) || true
grep -q "devflow not configured" "$OUT" \
  && assert "configured project gets no warning (plugin template ignored)" fail \
  || assert "configured project gets no warning (plugin template ignored)" pass
write_config "$D/devflow/config.md" "unconfigured"
(cd "$D" && bash "$HOOK" </dev/null >"$OUT" 2>&1) || true
grep -q "devflow not configured" "$OUT" \
  && assert "unconfigured project config warns" pass \
  || assert "unconfigured project config warns" fail
rm -rf "$D"

# T7: SessionStart compact mode emits post-compaction snapshot reminder
echo "--- T7: SessionStart compact mode restores snapshot ---"
D=$(tmpdir)
mkdir -p "$D/devflow/features/003_auth"
printf '{"next_step":"devflow.implement","feature":"003_auth","plan_status":"implementing","progress":{"done":2,"pending":1,"total":3},"pending_files":["src/c.ts"]}' > "$D/.devflow-state.json"
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"compact"}' | bash "$HOOK" --compact >"$OUT" 2>&1) || true
grep -q "post-compaction restored: status=implementing, progress=2/3, next files: src/c.ts" "$OUT" \
  && assert "compact session-start includes saved snapshot" pass \
  || assert "compact session-start includes saved snapshot" fail
rm -rf "$D"

# T8: obsolete layout warning when Layout version missing/<3 or legacy files present
echo "--- T8: obsolete layout detection ---"
D=$(tmpdir)
mkdir -p "$D/devflow"
printf '# DevFlow Configuration\n\n**Adapter:** flutter\n' > "$D/devflow/config.md"
(cd "$D" && bash "$HOOK" </dev/null >"$OUT" 2>&1) || true
grep -q "Obsolete DevFlow layout" "$OUT" \
  && assert "missing Layout version triggers obsolete warning" pass \
  || assert "missing Layout version triggers obsolete warning" fail
rm -rf "$D"

D=$(tmpdir)
printf '# Constitution\n' > "$D/constitution.md" # legacy-ok
(cd "$D" && bash "$HOOK" </dev/null >"$OUT" 2>&1) || true
grep -q "Obsolete DevFlow layout" "$OUT" \
  && assert "legacy v2 files trigger obsolete warning" pass \
  || assert "legacy v2 files trigger obsolete warning" fail
rm -rf "$D"

# T9: DF_SOURCE=clear with coherent unconsumed handoff.md routes directly to next step
echo "--- T9: direct step routing on coherent handoff.md ---"
D=$(tmpdir)
mkdir -p "$D/devflow/features/004_cart"
write_config "$D/devflow/config.md" "configured"
printf '# Plan\n**Status:** ready\n' > "$D/devflow/features/004_cart/plan.md"
printf '{"next_step":"devflow.implement","feature":"004_cart","plan_status":"ready","saved_at":"2026-12-06T10:00:00Z"}' > "$D/.devflow-state.json"
cat > "$D/devflow/features/004_cart/handoff.md" <<'EOF'
# Handoff — 004_cart
**Written:** 2026-12-06T10:00:05Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** —
## Next action
/devflow.implement — Slice 1 `src/cart.ts`
EOF
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"clear"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "handoff ready · source=clear" "$OUT" \
  && assert "DF_SOURCE=clear and handoff ready surfaced" pass \
  || assert "DF_SOURCE=clear and handoff ready surfaced" fail
grep -q "reads & consumes handoff.md directly" "$OUT" \
  && assert "direct step entry indicated without mandatory resume" pass \
  || assert "direct step entry indicated without mandatory resume" fail
grep -q "Next action: /devflow.implement — Slice 1" "$OUT" \
  && assert "Next action line injected from handoff.md" pass \
  || assert "Next action line injected from handoff.md" fail

# T10: incoherent handoff (target != next_step) routes to /devflow:resume
cat > "$D/devflow/features/004_cart/handoff.md" <<'EOF'
# Handoff — 004_cart
**Written:** 2026-12-06T10:00:05Z · **Step:** devflow.task → devflow.plan · **Reason:** planned-boundary
**Consumed:** —
## Next action
/devflow.plan
EOF
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"clear"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "handoff.md incoherent" "$OUT" \
  && assert "incoherent handoff target routes to resume" pass \
  || assert "incoherent handoff target routes to resume" fail

# T11: blocked plan routes to /devflow:resume
printf '# Plan\n**Status:** blocked\n' > "$D/devflow/features/004_cart/plan.md"
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "plan Status is blocked" "$OUT" \
  && assert "blocked plan flagged as incoherent → resume" pass \
  || assert "blocked plan flagged as incoherent → resume" fail

# T13: live devflow.auto run + compaction → continue, not resume (D9); startup → stale → resume
printf '# Plan\n**Status:** ready\n' > "$D/devflow/features/004_cart/plan.md"
cat > "$D/devflow/features/004_cart/handoff.md" <<'EOF'
# Handoff — 004_cart
**Written:** 2026-12-06T10:00:05Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** —
## Next action
/devflow.implement
EOF
printf '{"orchestrator":"devflow.auto"}' > "$D/.devflow-run.json"
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"compact"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "stale .devflow-run.json" "$OUT" \
  && assert "compact with live run marker is not flagged stale" fail \
  || assert "compact with live run marker is not flagged stale" pass
grep -q "run in progress" "$OUT" \
  && assert "compact with run marker tells orchestrator to continue" pass \
  || assert "compact with run marker tells orchestrator to continue" fail
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "stale .devflow-run.json" "$OUT" \
  && assert "startup with run marker still routes to resume" pass \
  || assert "startup with run marker still routes to resume" fail
rm -f "$D/.devflow-run.json"

# T14: Refreshed newer than state saved_at keeps the handoff coherent
printf '{"next_step":"devflow.implement","feature":"004_cart","plan_status":"implementing","saved_at":"2026-12-06T11:00:00Z"}' > "$D/.devflow-state.json"
printf '# Plan\n**Status:** implementing\n' > "$D/devflow/features/004_cart/plan.md"
cat > "$D/devflow/features/004_cart/handoff.md" <<'EOF'
# Handoff — 004_cart
**Written:** 2026-12-06T10:00:05Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** —
**Refreshed:** 2026-12-06T11:00:10Z
## Next action
/devflow.implement
EOF
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"clear"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "handoff ready" "$OUT" \
  && assert "Refreshed timestamp counts for coherence" pass \
  || assert "Refreshed timestamp counts for coherence" fail
printf '{"next_step":"devflow.implement","feature":"004_cart","plan_status":"ready","saved_at":"2026-12-06T10:00:00Z"}' > "$D/.devflow-state.json"

# T12: playbook candidate summary appears when Status: candidate entries exist
printf '# Plan\n**Status:** ready\n' > "$D/devflow/features/004_cart/plan.md"
rm -f "$D/devflow/features/004_cart/handoff.md"
cat > "$D/devflow/playbook.md" <<'EOF'
<!--
- **Status:** candidate
-->
## Entries
### AP-001 — Test candidate
- **Status:** candidate
EOF
(cd "$D" && printf '{"hook_event_name":"SessionStart","source":"startup"}' | bash "$HOOK" >"$OUT" 2>&1) || true
grep -q "Playbook: 1 candidate rule(s) pending review" "$OUT" \
  && assert "session-start reports non-comment candidate count" pass \
  || assert "session-start reports non-comment candidate count" fail
rm -rf "$D"

# ── summary ───────────────────────────────────────────────────────────────────

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""
  echo "Failures:"
  for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
