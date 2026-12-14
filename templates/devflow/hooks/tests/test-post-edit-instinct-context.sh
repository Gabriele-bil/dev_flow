#!/bin/bash
# test-post-edit-instinct-context.sh — Unit tests for post-edit-instinct-context.sh
# Usage: bash templates/devflow/hooks/tests/test-post-edit-instinct-context.sh
# Exit code: 0 = all pass, non-zero = failure

set -euo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/post-edit-instinct-context.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
PASS=0
FAIL=0
SKIP=0
ERRORS=()

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $label"); echo "  FAIL: $label"
  fi
}

skip() {
  SKIP=$((SKIP + 1)); echo "  SKIP: $1"
}

TMPDIR="$(mktemp -d)"
df_fixture_project "$TMPDIR"
trap 'rm -rf "$TMPDIR"' EXIT
export CLAUDE_PROJECT_DIR="$TMPDIR"

run_hook() {
  local file_path="$1" session="${2:-s1}"
  local payload
  payload=$(jq -cn --arg fp "$file_path" --arg cwd "$TMPDIR" --arg s "$session" \
    '{hook_event_name: "PostToolUse", session_id: $s, cwd: $cwd, tool_name: "Edit", tool_input: {file_path: $fp}}')
  printf '%s' "$payload" | bash "$HOOK" 2>/dev/null || true
}

echo "=== test-post-edit-instinct-context.sh ==="
echo ""

echo "--- T1: no instincts file -> silent ---"
rm -f "$TMPDIR/.devflow-instincts.yaml"
out=$(run_hook "src/app.ts")
[ -z "$out" ] && assert "no instincts file silent" pass || assert "no instincts file silent" fail

if ! command -v yq >/dev/null 2>&1; then
  skip "yq not installed — remaining cases need yq, matches hook's own graceful degrade"
else
  cat > "$TMPDIR/.devflow-instincts.yaml" <<'EOF'
instincts:
  - id: ts-strict
    trigger: "when working on this project"
    confidence: 0.8
    domain: typescript
    scope: project
    action: "always type function returns explicitly"
    evidence: "test fixture"
    ts: "2026-01-01T00:00:00Z"
  - id: low-conf
    trigger: "when working on this project"
    confidence: 0.1
    domain: typescript
    scope: project
    action: "below threshold, must not surface"
    evidence: "test fixture"
    ts: "2026-01-01T00:00:00Z"
  - id: dart-null-safety
    trigger: "when working on this project"
    confidence: 0.9
    domain: flutter
    scope: project
    action: "always enable null safety"
    evidence: "test fixture"
    ts: "2026-01-01T00:00:00Z"
EOF

  echo "--- T2: matching domain surfaces additionalContext ---"
  out=$(run_hook "src/app.ts")
  grep -qF "always type function returns explicitly" <<< "$out" \
    && assert "typescript file surfaces ts domain instinct" pass \
    || assert "typescript file surfaces ts domain instinct (output: '$out')" fail
  grep -qE '"hookEventName"[[:space:]]*:[[:space:]]*"PostToolUse"' <<< "$out" \
    && assert "output uses PostToolUse hookSpecificOutput schema" pass \
    || assert "output uses PostToolUse hookSpecificOutput schema (output: '$out')" fail

  echo "--- T3: below-confidence instinct excluded ---"
  grep -qF "below threshold, must not surface" <<< "$out" \
    && assert "low-confidence instinct excluded" fail \
    || assert "low-confidence instinct excluded" pass

  echo "--- T4: non-matching domain stays silent ---"
  out=$(run_hook "lib/main.py")
  grep -qF "always enable null safety" <<< "$out" \
    && assert "python file does not surface flutter instinct" fail \
    || assert "python file does not surface flutter instinct" pass

  echo "--- T6: each instinct sent once per session ---"
  out=$(run_hook "src/other.ts")
  [ -z "$out" ] && assert "same instinct, same session: silent" pass || assert "same instinct, same session: silent (output: '$out')" fail
  out=$(run_hook "lib/main.dart")
  grep -qF "always enable null safety" <<< "$out" \
    && assert "new instinct in same session still sent" pass \
    || assert "new instinct in same session still sent (output: '$out')" fail
  out=$(run_hook "src/app.ts" s2)
  grep -qF "always type function returns explicitly" <<< "$out" \
    && assert "new session sends it again" pass \
    || assert "new session sends it again (output: '$out')" fail
  grep -qF "[instinct:ts-strict]" <<< "$out" \
    && assert "post-edit output includes [instinct:<id>] tag" pass \
    || assert "post-edit output includes [instinct:<id>] tag (output: '$out')" fail
  [ -f "$TMPDIR/.devflow-metrics/instincts.jsonl" ] && grep -qF '"ts-strict"' "$TMPDIR/.devflow-metrics/instincts.jsonl" \
    && assert "post-edit appends injected instinct id to .devflow-metrics/instincts.jsonl" pass \
    || assert "post-edit appends injected instinct id to .devflow-metrics/instincts.jsonl" fail

  echo "--- T7: churn stubs on devflow/features artefacts are never surfaced ---"
  cat >> "$TMPDIR/.devflow-instincts.yaml" <<'EOF'
  - id: churn-plan
    trigger: "when editing /p/devflow/features/003_x/plan.md"
    confidence: 0.9
    domain: devflow
    action: "File edited multiple times — review full flow before patching"
EOF
  out=$(run_hook "devflow/features/007_y/plan.md" s3)
  grep -qF "003_x/plan.md" <<< "$out" \
    && assert "pipeline-artefact churn stub filtered (output: '$out')" fail \
    || assert "pipeline-artefact churn stub filtered" pass
fi

echo "--- T5: degenerate input allowed silently ---"
out=$(printf '' | bash "$HOOK" 2>/dev/null || true)
[ -z "$out" ] && assert "empty stdin silent" pass || assert "empty stdin silent" fail

echo "--- T8: playbook.md rules surface without .devflow-instincts.yaml and once per session ---"
PB_TMP=$(mktemp -d)
df_fixture_project "$PB_TMP"
mkdir -p "$PB_TMP/devflow"
cat > "$PB_TMP/devflow/playbook.md" <<'EOF'
---
summary: Playbook test
read_when: test
updated: 2026-12-06
owner: devflow
---
## Entries

### AP-001 — Validate token expiry before refresh
- **Status:** active
- **Scope:** `src/auth/*.ts` · steps: implement · domain: typescript
- **Seen:** 1 — 001_auth (ship)
- **Anti-pattern:** Refreshing blindly without expiry check
- **Fix:** Call `assertNotExpired()` in src/auth/jwt.ts
EOF
out_pb=$(printf '{"tool_input":{"file_path":"src/auth/login.ts"},"session_id":"pb1","cwd":"%s"}' "$PB_TMP" \
  | DEVFLOW_PLAYBOOK_FILE="$PB_TMP/devflow/playbook.md" DEVFLOW_INSTINCTS_FILE="$PB_TMP/missing.yaml" DEVFLOW_OBSERVE_STATE_FILE="$PB_TMP/.obs.json" DEVFLOW_METRICS_DIR="$PB_TMP/.metrics" bash "$HOOK" 2>/dev/null || true)
grep -qF "[playbook:AP-001]" <<< "$out_pb" \
  && assert "playbook entry surfaces without instincts file" pass \
  || assert "playbook entry surfaces without instincts file (output: '$out_pb')" fail
out_pb2=$(printf '{"tool_input":{"file_path":"src/auth/logout.ts"},"session_id":"pb1","cwd":"%s"}' "$PB_TMP" \
  | DEVFLOW_PLAYBOOK_FILE="$PB_TMP/devflow/playbook.md" DEVFLOW_INSTINCTS_FILE="$PB_TMP/missing.yaml" DEVFLOW_OBSERVE_STATE_FILE="$PB_TMP/.obs.json" DEVFLOW_METRICS_DIR="$PB_TMP/.metrics" bash "$HOOK" 2>/dev/null || true)
[ -z "$out_pb2" ] && assert "playbook entry sent once per session" pass || assert "playbook entry sent once per session (output: '$out_pb2')" fail
rm -rf "$PB_TMP"

echo "--- T9: team store .devflow-instincts.shared.yaml merged, team wins on same id ---"
if ! command -v yq >/dev/null 2>&1; then
  skip "yq not installed — shared-store merge needs yq"
else
  SH_TMP=$(mktemp -d)
  df_fixture_project "$SH_TMP"
  cat > "$SH_TMP/.devflow-instincts.shared.yaml" <<'EOF'
instincts:
  - id: team-only
    trigger: "when working on this project"
    confidence: 0.7
    domain: typescript
    scope: team
    action: "team rule: prefer named exports"
  - id: both-stores
    trigger: "when working on this project"
    confidence: 0.9
    domain: typescript
    scope: team
    action: "team version of the shared rule"
EOF
  cat > "$SH_TMP/.devflow-instincts.yaml" <<'EOF'
instincts:
  - id: both-stores
    trigger: "when working on this project"
    confidence: 0.6
    domain: typescript
    scope: local
    action: "local version of the shared rule"
EOF
  out_sh=$(printf '{"hook_event_name":"PostToolUse","tool_name":"Edit","tool_input":{"file_path":"src/x.ts"},"session_id":"sh1","cwd":"%s"}' "$SH_TMP" \
    | DEVFLOW_PLAYBOOK_FILE="$SH_TMP/missing.md" bash "$HOOK" 2>/dev/null || true)
  grep -qF "team rule: prefer named exports" <<< "$out_sh" \
    && assert "team-only instinct surfaced from shared store" pass \
    || assert "team-only instinct surfaced from shared store (output: '$out_sh')" fail
  grep -qF "team version of the shared rule" <<< "$out_sh" \
    && assert "same id: team entry wins" pass \
    || assert "same id: team entry wins (output: '$out_sh')" fail
  grep -qF "local version of the shared rule" <<< "$out_sh" \
    && assert "same id: local entry dropped" fail \
    || assert "same id: local entry dropped" pass
  rm -f "$SH_TMP/.devflow-instincts.yaml"
  out_sh2=$(printf '{"hook_event_name":"PostToolUse","tool_name":"Edit","tool_input":{"file_path":"src/y.ts"},"session_id":"sh2","cwd":"%s"}' "$SH_TMP" \
    | DEVFLOW_PLAYBOOK_FILE="$SH_TMP/missing.md" bash "$HOOK" 2>/dev/null || true)
  grep -qF "team version of the shared rule" <<< "$out_sh2" \
    && assert "shared store alone (no local file) is read" pass \
    || assert "shared store alone (no local file) is read (output: '$out_sh2')" fail
  rm -rf "$SH_TMP"
fi

echo ""
echo "Results: $PASS passed, $FAIL failed, $SKIP skipped"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
