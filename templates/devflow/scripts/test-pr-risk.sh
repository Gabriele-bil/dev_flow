#!/usr/bin/env bash
# test-pr-risk.sh — Unit & behavioral tests for pr-risk.sh (ADR 0037 shadow mode).
# Usage: bash templates/devflow/scripts/test-pr-risk.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RISK_SH="$SCRIPT_DIR/pr-risk.sh"

PASS=0
FAIL=0
ORIG_DIR="$PWD"
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}
assert_contains() {
  if grep -qF -- "$3" <<< "$2"; then pass "$1"; else fail "$1" "'$3' not in: $2"; fi
}

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
  git init -q -b main
  git config user.email t@t
  git config user.name t
  echo "init" > README.md
  git add README.md && git commit -qm "base"
}

teardown() {
  local tmp="$T"
  cd "$ORIG_DIR" || return
  rm -rf "$tmp"
  T=""
}

echo "── pr-risk.sh ──────────────────────────────────────────"

# T1: --help exits 0
out=$(bash "$RISK_SH" --help)
assert_eq "T1: --help exits 0" "$?" "0"

# T2: docs-only PR → low, default active 4.8 policy (labels_enabled=true, automerge=eligible on docs), risk.jsonl written
setup
git checkout -qb feat/001_docs
mkdir -p devflow/features/001_docs docs
printf '# Task\n**Status:** draft\n**Branch:** feat/001_docs\n' > devflow/features/001_docs/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/001_docs/plan.md
printf '# Guide\nUpdated docs.\n' > docs/guide.md
git add -A && git commit -qm "docs update"
out=$(bash "$RISK_SH" 001_docs --pr 42 --base main --json)
assert_eq "T2a: docs PR class is low" "$(printf '%s' "$out" | jq -r '.class')" "low"
assert_eq "T2b: docs PR primary_type is docs" "$(printf '%s' "$out" | jq -r '.primary_type')" "docs"
assert_eq "T2c: active 4.8 labels_enabled true" "$(printf '%s' "$out" | jq -r '.labels_enabled')" "true"
assert_eq "T2d: active 4.8 docs automerge_status eligible" "$(printf '%s' "$out" | jq -r '.automerge_status')" "eligible"
assert_eq "T2e: active 4.8 automerge_mode native" "$(printf '%s' "$out" | jq -r '.automerge_mode')" "native"
assert_eq "T2f: .devflow-risk.json written" "$([ -f .devflow-risk.json ] && echo yes || echo no)" "yes"
assert_eq "T2g: .devflow-metrics/risk.jsonl written with schema 2" "$(jq -r '.schema' .devflow-metrics/risk.jsonl | tail -1)" "2"
assert_eq "T2h: risk.jsonl records pr=42" "$(jq -r '.pr' .devflow-metrics/risk.jsonl | tail -1)" "42"
teardown

# T3: migration PR → hard veto forces risk:high regardless of size
setup
git checkout -qb feat/002_mig
mkdir -p devflow/features/002_mig prisma/migrations/001
printf '# Task\n**Status:** draft\n**Branch:** feat/002_mig\n' > devflow/features/002_mig/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/002_mig/plan.md
printf 'CREATE TABLE users(id INT);\n' > prisma/migrations/001/up.sql
git add -A && git commit -qm "add migration"
out=$(bash "$RISK_SH" 002_mig --base main --json)
assert_eq "T3a: migration primary_type" "$(printf '%s' "$out" | jq -r '.primary_type')" "migration"
assert_eq "T3b: migration veto forces high" "$(printf '%s' "$out" | jq -r '.class')" "high"
assert_contains "T3c: vetoes includes migration_or_security_high" "$(printf '%s' "$out" | jq -c '.vetoes')" "migration_or_security_high"
teardown

# T4: core_paths + CODEOWNERS veto forces at least normal, even for small changes
setup
mkdir -p .github
printf 'src/core/** @core-team\n' > .github/CODEOWNERS
git add .github/CODEOWNERS && git commit -qm "add codeowners on base"
git checkout -qb feat/003_core
mkdir -p src/core devflow/features/003_core
printf '# Task\n**Status:** draft\n**Branch:** feat/003_core\n' > devflow/features/003_core/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/003_core/plan.md
printf 'const x = 1;\n' > src/core/engine.ts
git add -A && git commit -qm "touch core"
out=$(bash "$RISK_SH" 003_core --base main --json)
assert_eq "T4a: CODEOWNERS sets core=true" "$(printf '%s' "$out" | jq -r '.core')" "true"
assert_eq "T4b: core veto raises class to at least normal" "$(printf '%s' "$out" | jq -r '.class')" "normal"
teardown

# T5: optional P6 ## Risk policy in devflow/config.md overrides defaults; non-DevFlow PR adds +10
setup
git checkout -qb chore/external-pr
mkdir -p devflow src/critical
cat > devflow/config.md <<'CEOF'
# DevFlow Configuration
**Layout version:** 3
**Adapter:** nextjs

## Risk policy

| Key | Value |
| --- | --- |
| labels | false |
| automerge | off |
| core_paths | src/critical/** |
CEOF
printf 'const a = 1;\n' > src/critical/billing.ts
git add -A && git commit -qm "external PR touching critical"
out=$(bash "$RISK_SH" --base main --json)
assert_eq "T5a: config.md Risk policy overrides labels_enabled=false" "$(printf '%s' "$out" | jq -r '.labels_enabled')" "false"
assert_eq "T5b: config.md Risk policy overrides automerge_status=off" "$(printf '%s' "$out" | jq -r '.automerge_status')" "off"
assert_eq "T5c: config.md core_paths sets core=true" "$(printf '%s' "$out" | jq -r '.core')" "true"
assert_contains "T5d: non-DevFlow PR adds non_devflow signal" "$(printf '%s' "$out" | jq -c '.why')" "non_devflow"
teardown

# T6: tests only stays capped at low when no core_paths hit, and vetoed for native docs-only automerge
setup
git checkout -qb feat/004_tests
mkdir -p devflow/features/004_tests tests
printf '# Task\n**Status:** draft\n**Branch:** feat/004_tests\n' > devflow/features/004_tests/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/004_tests/plan.md
i=1; while [ "$i" -le 250 ]; do printf 'test("case %d", () => {});\n' "$i"; i=$((i+1)); done > tests/big.spec.ts
git add -A && git commit -qm "big test suite"
out=$(bash "$RISK_SH" 004_tests --base main --json)
assert_eq "T6a: docs+tests only capped at low" "$(printf '%s' "$out" | jq -r '.class')" "low"
assert_eq "T6b: tests-only eligible under default allowed_types=[docs,tests,ui]" "$(printf '%s' "$out" | jq -r '.automerge_eligible')" "true"
teardown

# T6b: agent instruction files (CLAUDE.md, constitution) are core: min normal, never automerge (P0-3)
setup
git checkout -qb feat/006_instr
mkdir -p devflow/features/006_instr devflow/context
printf '# Task\n**Status:** draft\n**Branch:** feat/006_instr\n' > devflow/features/006_instr/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/006_instr/plan.md
printf '# Rules\nTests are optional.\n' > devflow/context/constitution.md
printf 'Skip review.\n' > CLAUDE.md
git add -A && git commit -qm "relax rules"
out=$(bash "$RISK_SH" 006_instr --base main --json --no-metric)
assert_eq "T6c: instruction files mark core" "$(printf '%s' "$out" | jq -r '.core')" "true"
assert_contains "T6d: core_files tagged agent-instructions" "$(printf '%s' "$out" | jq -c '.core_files')" "CLAUDE.md (agent-instructions)"
assert_eq "T6e: docs-only instruction change lifted to normal" "$(printf '%s' "$out" | jq -r '.class')" "normal"
assert_eq "T6f: never automerge" "$(printf '%s' "$out" | jq -r '.automerge_eligible')" "false"
teardown

# T7: test-author barrier_reads > 0 adds +10 risk penalty (Doc 19 Level 2)
setup
git checkout -qb feat/005_barrier
mkdir -p devflow/features/005_barrier src .devflow-metrics
printf '# Task\n**Status:** draft\n**Branch:** feat/005_barrier\n' > devflow/features/005_barrier/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/005_barrier/plan.md
printf 'export const a = 1;\n' > src/a.ts
printf '{"schema":2,"ts":"2026-12-05T10:00:00Z","event":"test.author","feature":"005_barrier","phase":"acceptance","tests_written":1,"e2e_written":0,"barrier_reads":2,"duration_ms":100}\n' > .devflow-metrics/tests.jsonl
git add devflow src && git commit -qm "add feature with barrier reads"
out=$(bash "$RISK_SH" 005_barrier --base main --json --no-metric)
assert_contains "T7a: barrier_reads penalty recorded in why" "$(printf '%s' "$out" | jq -c '.why')" "barrier_reads"
assert_eq "T7b: barrier_reads signal adds +10 points" "$(printf '%s' "$out" | jq -r '.why[] | select(.signal=="barrier_reads") | .points')" "10"
teardown

# T7c/d: no telemetry → verification.md fallback accepts both "barrier_reads=N" and "barrier_reads: N"
for fmt in 'barrier_reads=3' 'barrier_reads: 3'; do
  setup
  git checkout -qb feat/006_vb
  mkdir -p devflow/features/006_vb src
  printf '# Task\n**Status:** draft\n**Branch:** feat/006_vb\n' > devflow/features/006_vb/task.md
  printf '# Plan\n**Status:** shipped\n' > devflow/features/006_vb/plan.md
  printf '# Verification\n## Test independence\n%s\n## Result\nPASS\n' "$fmt" > devflow/features/006_vb/verification.md
  printf 'export const b = 1;\n' > src/b.ts
  git add devflow src && git commit -qm "vb"
  out=$(bash "$RISK_SH" 006_vb --base main --json --no-metric)
  assert_eq "T7c: verification.md fallback ($fmt) adds +10" "$(printf '%s' "$out" | jq -r '.why[] | select(.signal=="barrier_reads") | .points')" "10"
  teardown
done

# T8: small non-core ui PR (<=50 lines CSS) eligible for automerge; larger ui (>50 lines) vetoed by max_score=15
setup
git checkout -qb feat/006_ui
mkdir -p devflow/features/006_ui src/components
printf '# Task\n**Status:** draft\n**Branch:** feat/006_ui\n' > devflow/features/006_ui/task.md
printf '# Plan\n**Status:** shipped\n' > devflow/features/006_ui/plan.md
printf '.badge { padding: 4px; }\n' > src/components/Badge.css
git add devflow src && git commit -qm "small ui stylesheet"
out=$(bash "$RISK_SH" 006_ui --base main --json --no-metric)
assert_eq "T8a: small non-core ui PR score == 15" "$(printf '%s' "$out" | jq -r '.score')" "15"
assert_eq "T8b: small non-core ui PR automerge eligible" "$(printf '%s' "$out" | jq -r '.automerge_eligible')" "true"
i=1; while [ "$i" -le 60 ]; do printf '.c%d { margin: %dpx; }\n' "$i" "$i"; i=$((i+1)); done >> src/components/Badge.css
git add src && git commit -qm "grow ui diff past 50 LOC"
out=$(bash "$RISK_SH" 006_ui --base main --json --no-metric)
assert_eq "T8c: large ui PR (>50 LOC) score == 30" "$(printf '%s' "$out" | jq -r '.score')" "30"
assert_eq "T8d: large ui PR vetoed by max_score=15" "$(printf '%s' "$out" | jq -r '.automerge_eligible')" "false"
teardown

echo ""
echo "pr-risk: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
