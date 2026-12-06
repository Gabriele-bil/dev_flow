#!/usr/bin/env bash
# test-run-mode.sh — Coordinated run-mode integration & contract tests (Block 4.7).
# Tests runtime state lifecycle (arm/feature/handoff/waves/docs-packet/test-brief/guard/disarm)
# and cross-file contract alignment across run-mode.md, model-selection.md, step-runner.md,
# devflow-run/SKILL.md, and devflow-auto/SKILL.md.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
STATE_SH="$SCRIPT_DIR/devflow-state.sh"
DOCS_PKT="$SCRIPT_DIR/docs-packet.sh"
TEST_BRIEF="$SCRIPT_DIR/test-brief.sh"
PLAYBOOK_SH="$SCRIPT_DIR/playbook.sh"
SCOPE_GUARD="$PLUGIN_ROOT/hooks/pre-scope-guard.sh"

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — expected '$expected', got '$actual'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local label="$1" needle="$2" file_or_text="$3"
  if [ -f "$file_or_text" ]; then
    if grep -qF -- "$needle" "$file_or_text"; then
      PASS=$((PASS + 1))
      return
    fi
  elif printf '%s' "$file_or_text" | grep -qF -- "$needle"; then
    PASS=$((PASS + 1))
    return
  fi
  echo "FAIL: $label — missing '$needle'" >&2
  FAIL=$((FAIL + 1))
}

# 1. Contract checks across the 5 coordinated 4.7 files
for tok in "slice-implementer" "doc-keeper" "test-author" "Handoff:" "planned-boundary" "candidate"; do
  assert_contains "run-mode.md includes '$tok'" "$tok" "$PLUGIN_ROOT/references/run-mode.md"
done
for tok in "slice-implementer" "doc-keeper" "test-author" "pr-risk-assessor"; do
  assert_contains "model-selection.md includes '$tok'" "$tok" "$PLUGIN_ROOT/references/model-selection.md"
done
assert_contains "step-runner.md supports Handoff: prompt" "Handoff:" "$PLUGIN_ROOT/agents/step-runner.md"
assert_contains "step-runner.md consumes handoff" "handoff consume" "$PLUGIN_ROOT/agents/step-runner.md"
for tok in "slice-implementer" "doc-keeper" "test-author" "Handoff:"; do
  assert_contains "devflow-run includes '$tok'" "$tok" "$PLUGIN_ROOT/skills/devflow-run/SKILL.md"
  assert_contains "devflow-auto includes '$tok'" "$tok" "$PLUGIN_ROOT/skills/devflow-auto/SKILL.md"
done
assert_contains "devflow-auto mentions playbook candidate" "devflow/playbook.md" "$PLUGIN_ROOT/skills/devflow-auto/SKILL.md"

# 2. End-to-end runtime simulation under .devflow-run.json
TMP=$(mktemp -d)
TMP=$(cd "$TMP" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
git init -q -b main
git config user.email t@t && git config user.name Test

mkdir -p devflow/features/001_cart src/contracts src/api tests
cat > devflow/config.md <<'EOF'
**Layout version:** 3
EOF
cat > devflow/features/001_cart/task.md <<'EOF'
# Task
**Status:** clarified
**Branch:** feat/001_cart
## Acceptance Criteria
- AC-1 [unit]: cart computes total
EOF
cat > devflow/features/001_cart/plan.md <<'EOF'
# Plan
**Status:** ready
**Complexity:** 4 (standard)
**Parallel waves:** 1 -> {2,3}

## Test plan

| AC | Level | Case | Test file | Notes |
| --- | --- | --- | --- | --- |
| AC-1 | unit | cart total | tests/cart.test.ts | |

## File List

**Slice 1 — Contracts** (deps: none)
### 001. `src/contracts/cart.ts` - create [pending]

**Slice 2 — Logic** (deps: 1)
### 002. `src/api/cart.ts` - create [pending] [route: mid]

**Slice 3 — Summary** (deps: 1)
### 003. `src/api/summary.ts` - create [pending] [route: light]
EOF
cat > src/contracts/cart.ts <<'EOF'
export interface CartItem { price: number; }
EOF
git add . && git commit -qm "init"

if command -v jq >/dev/null 2>&1; then
  # Arm run mode as devflow.auto, set feature, check waves JSON, write/consume boundary handoff
  bash "$STATE_SH" run arm --orchestrator devflow.auto --from task --until pr >/dev/null
  bash "$STATE_SH" run feature 001_cart >/dev/null
  assert_eq ".devflow-run.json exists when armed" "yes" "$([ -f .devflow-run.json ] && echo yes || echo no)"

  w_init=$(bash "$STATE_SH" waves 001_cart --json)
  waves_cnt=$(printf '%s' "$w_init" | jq '.waves | length')
  assert_eq "waves detects 2 parallel waves" "2" "$waves_cnt"
  assert_eq "waves scheduling defaults to availability" "availability" "$(printf '%s' "$w_init" | jq -r '.scheduling')"
  assert_eq "initial ready_slices is [1]" "[1]" "$(printf '%s' "$w_init" | jq -c '.ready_slices')"
  bash "$STATE_SH" mark-done src/contracts/cart.ts --feature 001_cart >/dev/null
  assert_eq "after Slice 1 done ready_slices becomes [2,3]" "[2,3]" "$(bash "$STATE_SH" waves 001_cart --json | jq -c '.ready_slices')"

  printf 'Slice 1 contracts ready.\n' | bash "$STATE_SH" handoff write 001_cart \
    --step devflow.plan --next devflow.implement --reason planned-boundary --body - >/dev/null
  assert_eq "boundary handoff written" "yes" "$([ -f devflow/features/001_cart/handoff.md ] && echo yes || echo no)"

  bash "$STATE_SH" handoff consume 001_cart --via step >/dev/null
  assert_contains "handoff marked consumed timestamp" "20" "$(grep -m1 '^\*\*Consumed:\*\*' devflow/features/001_cart/handoff.md)"
  assert_contains "handoffs.jsonl records via=step" '"via":"step"' ".devflow-metrics/handoffs.jsonl"

  # Set implementing, build test-brief, register .test-owned, verify pre-scope-guard denies edits while armed
  bash "$STATE_SH" set plan implementing 001_cart >/dev/null
  bash "$TEST_BRIEF" 001_cart >/dev/null
  bash "$TEST_BRIEF" register 001_cart tests/cart.test.ts >/dev/null

  guard_out=$(jq -cn --arg f "$TMP/tests/cart.test.ts" --arg cwd "$TMP" \
    '{hook_event_name:"PreToolUse", cwd:$cwd, tool_name:"Edit", tool_input:{file_path:$f}}' \
    | bash "$SCOPE_GUARD" 2>/dev/null)
  assert_contains "run mode denies editing test-author file during implement --fix" "permissionDecision\":\"deny\"" "$guard_out"

  # Verify playbook candidate works under run mode rules (cap 3)
  mkdir -p devflow
  sed 's/{{DATE}}/2026-12-06/g' "$PLUGIN_ROOT/assets/PLAYBOOK.template.md" > devflow/playbook.md
  pb_res=$(bash "$PLAYBOOK_SH" add --title "Check empty cart" --scope "src/api/*.ts" \
    --status candidate --anti-pattern "crash" --fix "See \`src/contracts/cart.ts\`" \
    --source ship --feature 001_cart)
  assert_contains "candidate playbook entry recorded" "candidate" "$pb_res"

  # Verify docs-packet runs inside run-mode orchestration
  dp_res=$(bash "$DOCS_PKT" 001_cart)
  assert_contains "docs-packet produces .devflow-docs-packet.md" "docs-packet:" "$dp_res"

  # Disarm cleanly
  bash "$STATE_SH" run disarm >/dev/null
  assert_eq ".devflow-run.json deleted on disarm" "no" "$([ -f .devflow-run.json ] && echo yes || echo no)"
fi

echo "test-run-mode: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
