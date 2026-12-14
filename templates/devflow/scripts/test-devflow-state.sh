#!/bin/bash
# test-devflow-state.sh — Behavioral tests for devflow-state.sh: feature
# resolution, legal transitions, File List markers, checkpoint append, run marker.
# Usage: bash templates/devflow/scripts/test-devflow-state.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
STATE_SH="$SCRIPT_DIR/devflow-state.sh"

PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

assert_equals() {
  local label="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then pass "$label"; else fail "$label" "got='$got' want='$want'"; fi
}

assert_contains() {
  local label="$1" haystack="$2" needle="$3"
  if grep -qF -- "$needle" <<< "$haystack"; then pass "$label"; else fail "$label" "'$needle' not in: $haystack"; fi
}

st() { bash "$STATE_SH" "$@" 2>&1; }

# feature <dir> <task-status> [plan-status] [blockers]
feature() {
  mkdir -p "devflow/features/$1"
  printf '# Task\n\n**Status:** %s\n**Branch:** feat/%s\n**Blockers:** %s\n' "$2" "$1" "${4:-none}" > "devflow/features/$1/task.md"
  if [ -n "${3:-}" ]; then
    printf '# Plan\n\n**Status:** %s\n**Complexity:** 3 (standard)\n\n## File List\n\n### 001. `src/a.ts` - create [done]\n### 002. `src/b.ts` - create [pending]\n### 003. [P] `src/c.ts` - modify [pending] [route: light]\n' "$3" > "devflow/features/$1/plan.md"
  fi
}

setup() {
  T=$(mktemp -d)
  cd "$T" || exit 1
  git init -q
  printf '.devflow-run.json.bak\n' > .gitignore
}

teardown() { cd / && rm -rf "$T"; }

echo "── devflow-state.sh ────────────────────────────────────"

# ── resolve ──────────────────────────────────────────────────────────────────
setup
feature 001_done "done" "" ; feature 002_login clarified implementing ; feature 003_profile draft
assert_equals "resolve: lowest open feature (terminal skipped)" "$(st resolve)" "002_login"
assert_equals "resolve: explicit NNN" "$(st resolve 003)" "003_profile"
assert_equals "resolve: explicit path" "$(st resolve devflow/features/003_profile/task.md)" "003_profile"
printf '{"feature":"003_profile"}' > .devflow-state.json
assert_equals "resolve: state file wins over lowest open" "$(st resolve)" "003_profile"
printf '{"active_feature":"002_login"}' > .devflow-state.json
assert_equals "resolve: legacy active_feature read" "$(st resolve)" "002_login"
rm .devflow-state.json
st resolve 999 >/dev/null; assert_equals "resolve: unknown explicit → exit 1" "$?" "1"
teardown

setup
feature 001_api clarified blocked ; feature 002_ui clarified ready 001 ; feature 003_docs draft
assert_equals "resolve: skips blocked and blocker-gated features" "$(st resolve)" "003_docs"
teardown

setup
st resolve >/dev/null; assert_equals "resolve: nothing → exit 1" "$?" "1"
teardown

# ── set ──────────────────────────────────────────────────────────────────────
setup
feature 004_cart clarified ready
out=$(st set plan implementing)
assert_contains "set: legal transition reported" "$out" "plan.md: ready → implementing"
assert_equals "set: plan.md Status rewritten" "$(grep -m1 '^\*\*Status' devflow/features/004_cart/plan.md)" "**Status:** implementing"
assert_equals "set: state cache plan_status" "$(jq -r .plan_status .devflow-state.json)" "implementing"
assert_equals "set: state cache next_step" "$(jq -r .next_step .devflow-state.json)" "devflow.implement"
assert_equals "set: progress counted from markers" "$(jq -c .progress .devflow-state.json)" '{"done":1,"pending":2,"total":3}'
assert_equals "set: branch from task.md" "$(jq -r .branch .devflow-state.json)" "feat/004_cart"
assert_equals "set: next_feature_number" "$(jq -r .next_feature_number .devflow-state.json)" "5"
out=$(st set plan shipped); rc=$?
assert_equals "set: illegal transition refused (exit 2)" "$rc" "2"
assert_contains "set: illegal transition explained" "$out" "not a legal transition"
assert_equals "set: refused transition leaves plan.md" "$(grep -m1 '^\*\*Status' devflow/features/004_cart/plan.md)" "**Status:** implementing"
st set plan implemented >/dev/null
out=$(st set plan tested); rc=$?
assert_equals "set: tested without verification.md refused" "$rc" "2"
printf '# Verification\n\n**Result:** FAIL\n' > devflow/features/004_cart/verification.md
st set plan tested >/dev/null; assert_equals "set: tested with FAIL verification refused" "$?" "2"
printf '# Verification\n\n**Result:** PASS\n' > devflow/features/004_cart/verification.md
out=$(st set plan tested); rc=$?
assert_equals "set: tested with missing Tree refused" "$rc" "2"
assert_contains "set: missing Tree explained" "$out" "missing **Tree:**"
printf '# Verification\n\n**Tree:** deadbeef\n**Result:** PASS\n' > devflow/features/004_cart/verification.md
out=$(st set plan tested); rc=$?
assert_equals "set: tested with mismatching Tree refused" "$rc" "2"
assert_contains "set: mismatching Tree explained" "$out" "was produced on tree deadbeef"
TREE=$(bash "$SCRIPT_DIR/verify-stamp.sh" tree)
printf '# Verification\n\n**Tree:** %s\n**Result:** PASS\n' "$TREE" > devflow/features/004_cart/verification.md
out=$(st set plan tested)
assert_contains "set: hotfix fast-track implemented → tested" "$out" "implemented → tested"
out=$(st set plan shipped)
assert_contains "set: tested → shipped with matching Tree" "$out" "tested → shipped"
assert_equals "set: Shipped tree recorded in plan.md" "$(grep -m1 '^\*\*Shipped tree:\*\*' devflow/features/004_cart/plan.md)" "**Shipped tree:** $TREE"
assert_contains "check-shipped: clean on unchanged tree" "$(st check-shipped)" "shipped tree: clean ($TREE)"
mkdir -p src && printf 'export const x = 1;\n' > src/x.ts
out=$(st check-shipped); rc=$?
assert_equals "check-shipped: code change after ship refused (exit 2)" "$rc" "2"
assert_contains "check-shipped: change explained" "$out" "code changed after the ship gate"
rm -rf src
assert_contains "check-shipped: clean again after revert" "$(st check-shipped)" "shipped tree: clean"
st set plan beautified >/dev/null; assert_equals "set: illegal backward jump refused" "$?" "2"
out=$(st set plan ready)
assert_contains "set: re-plan transition shipped → ready allowed" "$out" "shipped → ready"
st set plan implementing >/dev/null && st set plan implemented >/dev/null
assert_contains "set: re-plan transition implemented → ready allowed" "$(st set plan ready)" "implemented → ready"
st set plan implementing >/dev/null && st set plan implemented >/dev/null && st set plan beautified >/dev/null
assert_contains "set: re-plan transition beautified → ready allowed" "$(st set plan ready)" "beautified → ready"
st set plan implementing >/dev/null && st set plan implemented >/dev/null && st set plan tested >/dev/null
assert_contains "set: re-plan transition tested → ready allowed" "$(st set plan ready)" "tested → ready"
out=$(st set plan beautified --force)
assert_contains "set: --force allows user-confirmed reset" "$out" "ready → beautified"
st set plan ready >/dev/null
st set plan wip >/dev/null; assert_equals "set: unknown status refused" "$?" "2"
feature 016_draft draft
out=$(st set task clarified 016); rc=$?
assert_equals "set: task draft -> clarified refused (read-only)" "$rc" "2"
assert_contains "set: task clarified refusal explained" "$out" "not a legal transition"
assert_contains "set: task draft -> done allowed" "$(st set task 'done' 016)" "task.md: draft → done"
out=$(st set task "done" 004)
assert_contains "set: task status" "$out" "task.md: clarified → done"
assert_equals "set: task_status cached" "$(jq -r .task_status .devflow-state.json)" "done"
ROWS=$(wc -l < .devflow-metrics/features.jsonl 2>/dev/null | tr -d ' ')
st set task "done" >/dev/null
assert_equals "set: same status writes no lifecycle row" "$(wc -l < .devflow-metrics/features.jsonl 2>/dev/null | tr -d ' ')" "$ROWS"
printf '{"feature":"004_cart","custom":"keep","active_feature":"x"}' > .devflow-state.json
st set plan ready >/dev/null
assert_equals "set: unknown keys preserved" "$(jq -r .custom .devflow-state.json)" "keep"
assert_equals "set: legacy active_feature dropped" "$(jq -r '.active_feature // "gone"' .devflow-state.json)" "gone"
teardown

# ── implemented → test (beautify is optional, not a next step) ───────────────
setup
feature 011_q clarified implementing
sed -i.bak 's/^\*\*Complexity:\*\* 3 (standard)/**Complexity:** 2 (quick)/' devflow/features/011_q/plan.md
assert_contains "quick: implemented → next devflow.test" "$(st set plan implemented)" "next: devflow.test"
feature 012_s clarified implementing
assert_contains "standard: implemented → next devflow.test" "$(st set plan implemented 012)" "next: devflow.test"
teardown

# ── mark-done ────────────────────────────────────────────────────────────────
setup
feature 005_feed clarified implementing
out=$(st mark-done src/c.ts)
assert_contains "mark-done: reports progress" "$out" "2/3 files"
assert_equals "mark-done: marker flipped, other markers kept" "$(grep -c '\[route: light\]' devflow/features/005_feed/plan.md)" "1"
assert_equals "mark-done: entry is [done]" "$(grep -c '`src/c.ts`.*\[done\]' devflow/features/005_feed/plan.md)" "1"
assert_contains "mark-done: idempotent" "$(st mark-done src/c.ts)" "already [done]"
st mark-done src/zzz.ts >/dev/null; assert_equals "mark-done: unknown path → exit 1" "$?" "1"
out=$(st mark-done src/b.ts src/zzz.ts); rc=$?
assert_equals "mark-done: one unknown path → nothing written" "$(grep -c '`src/b.ts`.*\[pending\]' devflow/features/005_feed/plan.md)" "1"
assert_contains "mark-done: several paths in one call" "$(st mark-done src/a.ts src/b.ts)" "[done] src/b.ts"
assert_equals "mark-done: progress after slice" "$(jq -c .progress .devflow-state.json)" '{"done":3,"pending":0,"total":3}' 
teardown

# ── checkpoint ───────────────────────────────────────────────────────────────
setup
feature 006_auth clarified implementing
st checkpoint --step devflow.implement --slice "Slice 1" --decision "repo pattern" --error "null mock" >/dev/null
out=$(st checkpoint --slice "Slice 2" --decision "repo pattern" --decision "batch calls")
CP=devflow/features/006_auth/.checkpoint.json
assert_contains "checkpoint: summary line" "$out" "Slice 2 · 2 decisions"
assert_equals "checkpoint: arrays appended, duplicates dropped, order kept" "$(jq -c .decisions $CP)" '["repo pattern","batch calls"]'
assert_equals "checkpoint: earlier errors kept" "$(jq -c .errors_tried $CP)" '["null mock"]'
assert_equals "checkpoint: step kept when not passed" "$(jq -r .step $CP)" "devflow.implement"
teardown

# ── report ───────────────────────────────────────────────────────────────────
setup
feature 008_rep clarified tested
F=devflow/features/008_rep
printf '\n## Deviations\n\n- `src/b.ts`: sync → async — API is async\n\n## Decision flags\n\n- picked cursor paging\n- kept REST\n' >> $F/plan.md
printf '**Result:** PARTIAL\n\n| # | AC | Verdict |\n|---|---|---|\n| 1 | a | PASS |\n| 2 | b | PARTIAL |\n| 3 | c | FAIL |\n' > $F/verification.md
out=$(st report)
assert_contains "report: feature line" "$out" "Feature:       008_rep · task: clarified · plan: tested"
assert_contains "report: create/modify counted" "$out" "2 create · 1 modify"
assert_contains "report: verification counted from verdicts" "$out" "PARTIAL — 2/3 ACs verified"
assert_contains "report: flags and deviations counted" "$out" "decision flags: 2 · deviations: 1"
assert_contains "report: no stamps yet" "$out" "Checks:        no stamps"
teardown

# ── base / branch ────────────────────────────────────────────────────────────
setup
git config user.email t@t && git config user.name t && git commit -q --allow-empty -m base
assert_equals "base: no remote → main" "$(st base)" "main"
R=$(mktemp -d); git init -q --bare -b develop "$R" && git remote add origin "$R" && git push -q origin HEAD:develop 2>/dev/null
git remote set-head origin develop >/dev/null 2>&1 || git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/develop
git fetch -q origin
assert_equals "base: origin/HEAD wins" "$(st base)" "develop"
assert_contains "branch: created from origin/<base>" "$(st branch feat/009_x)" "created feat/009_x from origin/develop"
assert_contains "branch: already on it" "$(st branch feat/009_x)" "on feat/009_x"
git switch -q -c other
assert_contains "branch: switches to existing" "$(st branch feat/009_x)" "switched to existing feat/009_x"
git remote remove origin
assert_contains "branch: offline falls back to HEAD and says so" "$(st branch fix/010_y)" "from HEAD"
rm -rf "$R"
teardown

# ── run marker ───────────────────────────────────────────────────────────────
setup
out=$(st run arm --orchestrator devflow.auto --from task --until pr)
assert_contains "run arm: announced" "$out" "run armed: devflow.auto task → pr"
assert_equals "run arm: feature null until task.md" "$(jq -r .feature .devflow-run.json)" "null"
assert_equals "run arm: added to .gitignore" "$(grep -cx '.devflow-run.json' .gitignore)" "1"
st run arm --orchestrator devflow.run --from implement --until test >/dev/null
assert_equals "run arm: stale marker refused" "$?" "2"
st run feature 007_x >/dev/null
assert_equals "run feature: set" "$(jq -r .feature .devflow-run.json)" "007_x"
assert_contains "run bump: 1/2" "$(st run bump)" "grader iteration 1/2"
assert_contains "run bump: 2/2" "$(st run bump)" "grader iteration 2/2"
out=$(st run bump); rc=$?
assert_equals "run bump: cap reached → exit 3" "$rc" "3"
assert_contains "run status" "$(st run status)" "grader 2/2"
st run disarm >/dev/null
assert_equals "run disarm: marker removed" "$([ -e .devflow-run.json ] && echo present || echo gone)" "gone"
assert_equals "run status: inactive" "$(st run status)" "run: inactive"
teardown

# ── lifecycle metrics & feedback ─────────────────────────────────────────────
setup
feature 001_funnel draft implementing
st set plan implemented 001_funnel >/dev/null
assert_equals "lifecycle: features.jsonl written" "$([ -f .devflow-metrics/features.jsonl ] && echo yes || echo no)" "yes"
assert_equals "lifecycle: event status_change recorded" "$(jq -r .event .devflow-metrics/features.jsonl | head -1)" "status_change"
st feedback 001_funnel "Smooth run!" >/dev/null
assert_equals "feedback: feedback.jsonl written" "$([ -f .devflow-metrics/feedback.jsonl ] && echo yes || echo no)" "yes"
assert_equals "feedback: note recorded" "$(jq -r .feedback .devflow-metrics/feedback.jsonl | head -1)" "Smooth run!"
teardown

# ── drift ────────────────────────────────────────────────────────────────────
setup
git config user.email t@t && git config user.name t
mkdir -p src && printf 'export const a = 1;\n' > src/a.ts && printf 'export const b = 1;\n' > src/b.ts
git add -A && git commit -q -m init
SHA=$(git rev-parse --short HEAD)
feature 013_drift clarified ready
assert_contains "drift: no pinned commit" "$(st drift 013)" "drift: no pinned commit"
awk -v s="**Verified at:** $SHA (2026-11-17)" '/^\*\*Status:\*\*/{print s} {print}' devflow/features/013_drift/plan.md > tmp && mv tmp devflow/features/013_drift/plan.md
printf 'unrelated\n' > README.md && git add README.md && git commit -q -m docs
assert_contains "drift: clean when only unrelated files change" "$(st drift 013)" "drift: clean ($SHA..HEAD)"
printf 'export const b = 2;\n' > src/b.ts && git add src/b.ts && git commit -q -m edit_b
assert_contains "drift: reports changed planned file" "$(st drift 013)" "drift: 1 planned file(s) changed since $SHA: src/b.ts"
teardown

# ── tree-bound verification outside git ──────────────────────────────────────
T=$(mktemp -d)
cd "$T" || exit 1
feature 014_nongit clarified implemented
printf '# Verification\n\n**Tree:** n/a\n**Result:** PASS\n' > devflow/features/014_nongit/verification.md
assert_contains "nongit: tested succeeds with Tree n/a" "$(st set plan tested)" "implemented → tested"
assert_contains "nongit: shipped succeeds with Tree n/a" "$(st set plan shipped)" "tested → shipped"
assert_equals "nongit: Shipped tree is n/a" "$(grep -m1 '^\*\*Shipped tree:\*\*' devflow/features/014_nongit/plan.md)" "**Shipped tree:** n/a"
assert_contains "nongit: check-shipped skips check" "$(st check-shipped)" "n/a (non-git)"
teardown

# ── lint plan ────────────────────────────────────────────────────────────────
setup
mkdir -p devflow
printf '**Adapter:** nextjs\n' > devflow/config.md
mkdir -p devflow/features/015_lint
cat > devflow/features/015_lint/task.md <<'EOF'
# Task
**Status:** draft
**Branch:** feat/015_lint
EOF
cat > devflow/features/015_lint/plan.md <<'EOF'
# Plan
**Status:** ready

## Overview
Adds login form.

## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/login.tsx` |

## File List
**Slice 1 — Login** (deps: none)
### 001. `src/login.tsx` - create [pending]
- **Test:** `src/login.test.tsx` — pnpm test src/login.test.tsx
EOF
assert_contains "lint: valid plan passes" "$(st lint plan 015)" "lint: ok"

cat > devflow/features/015_lint/plan.md <<'EOF'
# Plan
## Overview
TBD details with {{slot}}.
## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/missing.tsx` |
## File List
**Slice 1 — Broken** (deps: none)
### 001. no_backticks - create
- **Test:** manual check only
EOF
out=$(st lint plan 015); rc=$?
assert_equals "lint: invalid plan exits 2" "$rc" "2"
assert_contains "lint: catches missing Status" "$out" "missing required **Status:**"
assert_contains "lint: catches placeholder" "$out" "placeholder or unresolved template marker"
assert_contains "lint: catches missing backticks" "$out" "missing backticked path"
assert_contains "lint: catches missing marker" "$out" "missing [pending] or [done] marker"
assert_contains "lint: catches unmapped Traceability row" "$out" "Traceability row maps to no File List path"
assert_contains "lint: catches missing slice verification target" "$out" "Slice 1 names no verification target"
teardown

# ── handoff write|show|consume|lint ──────────────────────────────────────────
setup
feature 017_hoff draft implementing
st checkpoint 017 --step devflow.implement --slice "Slice 1" --decision "repo pattern" >/dev/null
out=$(st handoff write 017 --step devflow.implement --next devflow.implement --reason context-pressure --body - <<'EOF'
## Done this session
- Implemented `src/a.ts`
## Next action
/devflow.implement — Slice 1 `src/b.ts`
## Read first
- `devflow/features/017_hoff/plan.md`
## Carry forward
- Keep API sync
## Open questions
- [ ] Confirm timeout threshold
- [x] Resolved question
## Dead ends
- Avoided polling loop — CPU spike
EOF
)
assert_contains "handoff write: reports line count and reason" "$out" "reason: context-pressure"
HOFF="devflow/features/017_hoff/handoff.md"
assert_contains "handoff write: generated State includes plan status" "$(cat "$HOFF")" "Plan status: implementing → next: /devflow.implement"
assert_contains "handoff write: generated State includes checkpoint decision" "$(cat "$HOFF")" "Checkpoint decisions: repo pattern"
assert_contains "handoff write: Consumed initialized to —" "$(grep -m1 '^\*\*Consumed:\*\*' "$HOFF")" "**Consumed:** —"
assert_contains "handoff show --section next" "$(st handoff show 017 --section next)" "/devflow.implement — Slice 1"
assert_contains "handoff show --section carry" "$(st handoff show 017 --section carry)" "Keep API sync"
assert_contains "handoff lint: valid handoff passes" "$(st handoff lint 017)" "handoff lint: ok"

# Rewriting carries forward unresolved Open questions & Dead ends, drops resolved [x]
st handoff write 017 --step devflow.implement --next devflow.test --reason planned-boundary --body - >/dev/null <<'EOF'
## Done this session
- Finished Slice 1
## Next action
/devflow.test
## Read first
- `devflow/features/017_hoff/plan.md`
## Open questions
- [ ] New question
EOF
assert_contains "handoff rewrite: carries forward unresolved Open questions" "$(cat "$HOFF")" "Confirm timeout threshold"
assert_contains "handoff rewrite: carries forward Dead ends" "$(cat "$HOFF")" "Avoided polling loop"
if grep -qF "Resolved question" "$HOFF"; then
  fail "handoff rewrite: resolved [x] should not be carried forward" "still present"
else
  pass "handoff rewrite: resolved [x] dropped"
fi

# Consume marks timestamp without deleting file
out=$(st handoff consume 017)
assert_contains "handoff consume: reports consumed" "$out" "handoff consumed:"
[ -f "$HOFF" ] && pass "handoff consume: file preserved" || fail "handoff consume: file preserved" "file deleted"
assert_contains "handoff consume: Consumed timestamp set" "$(grep -m1 '^\*\*Consumed:\*\*' "$HOFF")" "20"

# Invalid reason refused (exit 2)
st handoff write 017 --reason bogus >/dev/null; assert_equals "handoff write: invalid reason exits 2" "$?" "2"

# Level 5 blocked stuck-report persisted in handoff.md
st handoff write 017 --step devflow.implement --next devflow.resume --reason blocked --body - >/dev/null <<'EOF'
## Done this session
- 🛑 BLOCKED: devflow.implement on 017_hoff — missing auth fixture
## Next action
/devflow.resume 017_hoff
## Read first
- `devflow/features/017_hoff/plan.md`
EOF
assert_contains "handoff blocked: stuck-report stored" "$(st handoff show 017)" "🛑 BLOCKED: devflow.implement on 017_hoff"
assert_contains "handoff blocked: lint passes" "$(st handoff lint 017)" "handoff lint: ok"

# Budget >60 lines fails lint (exit 2)
{
  printf '## Done this session\n- line\n## Next action\n/devflow.test\n## Read first\n- plan.md\n## Dead ends\n'
  i=1; while [ "$i" -le 55 ]; do printf -- '- dead end %d\n' "$i"; i=$((i + 1)); done
} | st handoff write 017 --step devflow.implement --next devflow.test --reason blocked --body - >/dev/null
out=$(st handoff lint 017); rc=$?
assert_equals "handoff lint: >60 lines exits 2" "$rc" "2"
assert_contains "handoff lint: explains budget violation" "$out" "exceeds 60-line budget"
teardown

# ── config-cmd (ADR 0024) ────────────────────────────────────────────────────
setup
mkdir -p devflow
cat > devflow/config.md <<'EOF'
**Mode:** monorepo

## Apps

| App | Path | Adapter | Adapter root |
| --- | --- | --- | --- |
| api | apps/api | nestjs | apps/api |
| web | apps/web | nextjs | apps/web |

## Commands

### api

| Key | Value |
| --- | --- |
| format | — |
| lint | `npm run lint` |
| dev-port | `3000` |

### web

| Key | Value |
| --- | --- |
| lint | `pnpm lint` |
| dev-port | `3001` |
EOF
assert_equals "config-cmd: reads app key" "$(st config-cmd lint api)" "npm run lint"
assert_equals "config-cmd: reads second app dev-port" "$(st config-cmd dev-port web)" "3001"
st config-cmd format api >/dev/null; assert_equals "config-cmd: dash treated as skip (exit 1)" "$?" "1"
st config-cmd nonexistent api >/dev/null; assert_equals "config-cmd: missing key exits 1" "$?" "1"
teardown

# ── waves, disjointness lint, concurrent mark-done (16 fase 1) ────────────────
setup
mkdir -p devflow
printf '**Adapter:** nextjs\n' > devflow/config.md
mkdir -p devflow/features/018_dag
cat > devflow/features/018_dag/task.md <<'EOF'
# Task
**Status:** draft
**Branch:** feat/018_dag
EOF
cat > devflow/features/018_dag/plan.md <<'EOF'
# Plan
**Status:** ready

## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/types.ts`, `src/api.ts`, `src/ui.tsx`, `src/app.tsx` |

## File List
**Slice 1 — Contracts** (deps: none)
### 001. `src/types.ts` - create [pending]
- **Test:** `src/types.test.ts` — pnpm test src/types.test.ts
**Slice 2 — API** (deps: 1)
### 002. `src/api.ts` - create [pending]
- **Test:** `src/api.test.ts` — pnpm test src/api.test.ts
**Slice 3 — UI** (deps: 1)
### 003. `src/ui.tsx` - create [pending]
- **Test:** `src/ui.test.tsx` — pnpm test src/ui.test.tsx
**Slice 4 — Integration** (deps: 2, 3)
### 004. `src/app.tsx` - modify [pending]
### 005. `src/types.ts` - modify [pending]
- **Test:** `src/app.test.tsx` — pnpm test src/app.test.tsx
EOF
assert_equals "waves: prints topological wave summary" "$(st waves 018)" "Parallel waves: 1 → {2, 3} → 4"
assert_equals "waves --json: wave arrays" "$(st waves 018 --json | jq -c .waves)" "[[1],[2,3],[4]]"
assert_contains "lint: ancestor + descendant sharing file allowed" "$(st lint plan 018)" "lint: ok"

# Overlapping files in parallel slices (2 and 3) -> lint exits 2
cat > devflow/features/018_dag/plan.md <<'EOF'
# Plan
**Status:** ready

## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/types.ts`, `src/router.ts` |

## File List
**Slice 1 — Contracts** (deps: none)
### 001. `src/types.ts` - create [pending]
- **Test:** pnpm test
**Slice 2 — API** (deps: 1)
### 002. `src/router.ts` - modify [pending]
- **Test:** pnpm test
**Slice 3 — UI** (deps: 1)
### 003. `src/router.ts` - modify [pending]
- **Test:** pnpm test
EOF
out=$(st lint plan 018); rc=$?
assert_equals "lint: parallel slices sharing file exits 2" "$rc" "2"
assert_contains "lint: names overlapping slices and file" "$out" "parallel slices 2 and 3 share file \`src/router.ts\`"

# Cyclic deps -> waves and lint exit 2
cat > devflow/features/018_dag/plan.md <<'EOF'
# Plan
**Status:** ready
## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/a.ts` |
## File List
**Slice 1 — A** (deps: 2)
### 001. `src/a.ts` - create [pending]
- **Test:** pnpm test
**Slice 2 — B** (deps: 1)
### 002. `src/b.ts` - create [pending]
- **Test:** pnpm test
EOF
st waves 018 >/dev/null; assert_equals "waves: cycle exits 2" "$?" "2"
out=$(st lint plan 018); rc=$?
assert_equals "lint: cycle exits 2" "$rc" "2"
assert_contains "lint: explains cycle" "$out" "cyclic slice dependency"
teardown

# Concurrent mark-done writes protected by lock -> both become [done]
setup
feature 019_conc draft implementing
(st mark-done src/b.ts --feature 019 >/dev/null) & p1=$!
(st mark-done src/c.ts --feature 019 >/dev/null) & p2=$!
wait "$p1" "$p2"
assert_equals "concurrent mark-done: src/b.ts is [done]" "$(grep -c '`src/b.ts`.*\[done\]' devflow/features/019_conc/plan.md)" "1"
assert_equals "concurrent mark-done: src/c.ts is [done]" "$(grep -c '`src/c.ts`.*\[done\]' devflow/features/019_conc/plan.md)" "1"
assert_equals "concurrent mark-done: progress 3/3" "$(jq -c .progress .devflow-state.json)" '{"done":3,"pending":0,"total":3}'
teardown

# Telemetry v2 emissions: verifications, review-log, backprop, gate, runs, branch attribution
setup
feature 020_tel clarified implemented
TREE=$(bash "$SCRIPT_DIR/verify-stamp.sh" tree)
cat > devflow/features/020_tel/verification.md <<VEOF
# Verification
**Tree:** $TREE
**Result:** PASS

| AC | Check | Verdict |
|---|---|---|
| AC-1 | test | PASS |
| AC-2 | lint | PARTIAL |
VEOF
st set plan tested 020 >/dev/null
vrow=$(tail -1 .devflow-metrics/verifications.jsonl)
assert_equals "verifications.jsonl schema 2" "$(printf '%s' "$vrow" | jq -r '.schema')" "2"
assert_equals "verifications.jsonl pass=1" "$(printf '%s' "$vrow" | jq -r '.pass')" "1"
assert_equals "verifications.jsonl feature_source=artifact" "$(printf '%s' "$vrow" | jq -r '.feature_source')" "artifact"

st review-log 020 --reviewers code-reviewer,security-auditor --critical 1 --required 2 --optional 3 --discarded 1 --rework 2 --iteration 1 >/dev/null
rrow=$(tail -1 .devflow-metrics/reviews.jsonl)
assert_equals "reviews.jsonl required=2" "$(printf '%s' "$rrow" | jq -r '.required')" "2"
assert_equals "reviews.jsonl discarded=1" "$(printf '%s' "$rrow" | jq -r '.discarded_by_validator')" "1"
st review-log 020 --reviewers code-reviewer --critical 0 --required 2 --optional 0 --discarded 1 \
  --by-reviewer "code-reviewer=3/2,security-auditor=1/1,bogus" --discarded-categories "readability, scope" >/dev/null
rrow=$(tail -1 .devflow-metrics/reviews.jsonl)
assert_equals "reviews.jsonl by_reviewer parsed (malformed entry dropped)" "$(printf '%s' "$rrow" | jq -c '.by_reviewer')" '{"code-reviewer":{"reported":3,"confirmed":2},"security-auditor":{"reported":1,"confirmed":1}}'
assert_equals "reviews.jsonl discarded_categories trimmed" "$(printf '%s' "$rrow" | jq -c '.discarded_categories')" '["readability","scope"]'
st review-log 020 --reviewers code-reviewer --critical 0 --required 2 --optional 0 --proven 1 --suspected 1 >/dev/null
rrow=$(tail -1 .devflow-metrics/reviews.jsonl)
assert_equals "reviews.jsonl proven/suspected (ADR 0044)" "$(printf '%s' "$rrow" | jq -c '[.proven, .suspected]')" "[1,1]"

st backprop 020 --ac AC-2 --gap edge_case >/dev/null
assert_equals "backprop event in features.jsonl" "$(grep '"event":"backprop"' .devflow-metrics/features.jsonl | tail -1 | jq -r '.ac_id')" "AC-2"

st gate 020 --gate plan-review --verdict issues --findings 3 >/dev/null
assert_equals "gate event in features.jsonl" "$(grep '"event":"gate"' .devflow-metrics/features.jsonl | tail -1 | jq -r '.findings')" "3"

st run arm --orchestrator devflow.auto --feature 020_tel --from draft --until pr >/dev/null
assert_contains "run arm created run_id" "$(jq -r '.run_id // empty' .devflow-run.json)" "run_"
st run bump >/dev/null
st run disarm --result complete --steps 5 >/dev/null
assert_equals "runs.jsonl recorded arm + bump + disarm" "$(wc -l < .devflow-metrics/runs.jsonl | tr -d ' ')" "3"

# Git branch attribution sets feature_source=branch for non-artifact events
git checkout -qb feat/020_tel
bash "$SCRIPT_DIR/verify-stamp.sh" run lint --force -- true >/dev/null
crow=$(tail -1 .devflow-metrics/checks.jsonl)
assert_equals "branch attribution sets feature=020_tel" "$(printf '%s' "$crow" | jq -r '.feature')" "020_tel"
assert_equals "branch attribution sets feature_source=branch" "$(printf '%s' "$crow" | jq -r '.feature_source')" "branch"
teardown

# Consumer ADR lint checks (ADR 0028)
setup
feature 021_adr draft ready
cat >> devflow/features/021_adr/plan.md <<'PEOF'

## Traceability
| Use Case | AC | File(s) |
| --- | --- | --- |
| UC-1 | AC-1 | `src/a.ts` |
PEOF
mkdir -p devflow/adr
cat > devflow/adr/ADR-001-auth-jwt.md <<'AEOF'
# ADR-001: Auth JWT
- **Status:** Accepted
AEOF
cat > devflow/adr/ADR-002-old-session.md <<'AEOF'
# ADR-002: Old Session
- **Status:** Superseded by ADR-001
AEOF
sed -i.bak 's/^\*\*Status:\*\* draft/**ADRs:** ADR-001\n**Status:** draft/' devflow/features/021_adr/task.md
assert_contains "lint task: valid Accepted ADR passes" "$(st lint task 021)" "lint: ok"
assert_contains "lint plan: with valid ADR in task passes" "$(st lint plan 021)" "lint: ok"

sed -i.bak 's/\*\*ADRs:\*\* ADR-001/**ADRs:** ADR-999/' devflow/features/021_adr/task.md
out=$(st lint task 021); rc=$?
assert_equals "lint task: unknown ADR fails exit 2" "$rc" "2"
assert_contains "lint task: names missing ADR-999" "$out" "ADR-999"

sed -i.bak 's/\*\*ADRs:\*\* ADR-999/**ADRs:** ADR-002/' devflow/features/021_adr/task.md
out=$(st lint plan 021); rc=$?
assert_equals "lint plan: Superseded ADR in task fails exit 2" "$rc" "2"
assert_contains "lint plan: reports Superseded status" "$out" "Superseded"
teardown

setup
out=$(st check-layout); rc=$?
assert_equals "check-layout: missing config fails exit 2" "$rc" "2"
mkdir -p devflow
printf '# Config\n**Adapter:** nextjs\n' > devflow/config.md
out=$(st check-layout); rc=$?
assert_equals "check-layout: missing Layout version fails exit 2" "$rc" "2"
assert_contains "check-layout: advises /devflow.setup" "$out" "/devflow.setup"
printf '# Config\n**Layout version:** 3\n**Adapter:** nextjs\n' > devflow/config.md
out=$(st check-layout); rc=$?
assert_equals "check-layout: Layout version 3 passes exit 0" "$rc" "0"
assert_contains "check-layout: prints v3" "$out" "layout: v3"
teardown

# ── product-status (17 fase 1) ───────────────────────────────────────────────
setup
feature 022_pet-profile draft implementing
out=$(st product-status 022 in-progress)
assert_contains "product-status: missing product.md skips cleanly" "$out" "not found (skipped)"

mkdir -p devflow/context
cat > devflow/context/product.md <<'PEOF'
---
summary: Product spec
read_when: Before task
updated: 2026-01-01
---
<!-- devflow-managed:start:feature-status -->
## Feature status

| Feature | Status | Notes |
| --- | --- | --- |
| Pet profile | planned | Pet CRUD |
| Auth login | implemented | OAuth2 |
<!-- devflow-managed:end:feature-status -->

## Custom User Notes
Keep this untouched.
PEOF

out=$(st product-status 022 in-progress)
assert_contains "product-status: matches slug and updates to in-progress" "$out" "updated: devflow/context/product.md"
assert_contains "product-status: row status updated" "$(grep 'Pet profile' devflow/context/product.md)" "| Pet profile | in-progress | Pet CRUD |"
assert_contains "product-status: unrelated row preserved" "$(grep 'Auth login' devflow/context/product.md)" "| Auth login | implemented | OAuth2 |"
assert_contains "product-status: custom user notes preserved" "$(cat devflow/context/product.md)" "Keep this untouched."

out=$(st product-status shipped 022)
assert_contains "product-status: shipped normalizes to implemented" "$out" "022_pet-profile → implemented"
assert_contains "product-status: row updated to implemented" "$(grep 'Pet profile' devflow/context/product.md)" "| Pet profile | implemented | Pet CRUD |"

# Appends row when feature is missing; monorepo App column supported
feature 023_billing draft implementing
sed -i.bak 's/^\*\*Status:\*\* draft/**App:** api\n**Status:** draft/' devflow/features/023_billing/task.md
cat > devflow/context/product.md <<'PEOF'
<!-- devflow-managed:start:feature-status -->
## Feature status

| Feature | App | Status | Notes |
| --- | --- | --- | --- |
| Auth login | web | implemented | OAuth2 |
<!-- devflow-managed:end:feature-status -->
PEOF
out=$(st product-status 023 in-progress --notes "Stripe checkout")
assert_contains "product-status: appends missing row with App column" "$out" "added: devflow/context/product.md"
assert_contains "product-status: appended row has App and Notes" "$(grep '023_billing' devflow/context/product.md)" "| 023_billing | api | in-progress | Stripe checkout |"

out=$(st product-status 023 bogus); rc=$?
assert_equals "product-status: invalid status exits 2" "$rc" "2"

# Missing managed markers skips cleanly without corrupting file
printf '## Feature status\n\n| Feature | Status | Notes |\n| --- | --- | --- |\n| X | planned | Y |\n' > devflow/context/product.md
out=$(st product-status 023 implemented)
assert_contains "product-status: missing markers skips cleanly" "$out" "managed block missing"
teardown

# ── session-cfg, handoff archive & handoffs.jsonl telemetry (21 f2-3) ────────
setup
feature 024_sess draft implementing
mkdir -p devflow
cat > devflow/config.md <<'CEOF'
# DevFlow Config
**Layout version:** 3
**Adapter:** nextjs

## Sessions

| Key | Value |
| --- | --- |
| handoff | step |
| suggest_clear | always |
| slice_break_files | 6 |
| archive | on |
CEOF
assert_equals "session-cfg: reads suggest_clear" "$(st session-cfg suggest_clear heavy)" "always"
assert_equals "session-cfg: reads slice_break_files" "$(st session-cfg slice_break_files 8)" "6"
assert_equals "session-cfg: missing key returns default" "$(st session-cfg unknown_key fallback)" "fallback"

st handoff write 024 --step devflow.plan --next devflow.implement --reason planned-boundary --body - >/dev/null <<'HEOF'
## Done this session
- First handoff
## Next action
/devflow.implement
## Read first
- plan.md
HEOF
st handoff write 024 --step devflow.implement --next devflow.test --reason planned-boundary --body - >/dev/null <<'HEOF'
## Done this session
- Second handoff
## Next action
/devflow.test
## Read first
- plan.md
HEOF
ARCH_CNT=$(ls devflow/features/024_sess/.handoffs/handoff-*.md 2>/dev/null | wc -l | tr -d ' ')
assert_equals "handoff archive: previous handoff archived when archive=on" "$ARCH_CNT" "1"
st handoff consume 024 --via step >/dev/null
assert_contains "handoffs.jsonl: records handoff.write" "$(cat .devflow-metrics/handoffs.jsonl)" '"event":"handoff.write"'
assert_contains "handoffs.jsonl: records handoff.consume" "$(cat .devflow-metrics/handoffs.jsonl)" '"event":"handoff.consume"'

# slice-log telemetry (16 fase 2)
st slice-log 024 --event wave --wave 2 --slices 2,3 --duration-ms 1200 >/dev/null
st slice-log 024 --event slice --slice 2 --route mid --model sonnet --result ok --files 3 --escalations 0 --duration-ms 800 >/dev/null
st slice-log 024 --event wave_fix --wave 2 --attributed 1 --unattributed 0 >/dev/null
assert_equals "slices.jsonl: 3 rows recorded" "$(wc -l < .devflow-metrics/slices.jsonl | tr -d ' ')" "3"
assert_contains "slices.jsonl: implement.wave recorded" "$(cat .devflow-metrics/slices.jsonl)" '"event":"implement.wave"'
assert_contains "slices.jsonl: implement.slice recorded" "$(cat .devflow-metrics/slices.jsonl)" '"event":"implement.slice"'
teardown

# ── availability-queue DAG scheduling (16 fase 5) ────────────────────────────
setup
feature 025_dag draft implementing
cat > devflow/features/025_dag/plan.md <<'PEOF'
# Plan
**Status:** implementing

## File List

**Slice 1 — Contracts** (deps: none) [route: mid]
### 001. `src/contracts.ts` - create [pending]

**Slice 2 — Fast branch** (deps: 1) [route: light]
### 002. `src/fast.ts` - create [pending]

**Slice 3 — Slow branch** (deps: 1) [route: mid]
### 003. `src/slow.ts` - create [pending]

**Slice 4 — Depends only on Slice 2** (deps: 2) [route: light]
### 004. `src/after_fast.ts` - create [pending]

**Slice 5 — Join 2 and 3** (deps: 2, 3) [route: strong]
### 005. `src/join.ts` - create [pending]
PEOF

assert_equals "parallel-cfg default scheduling == availability" "$(st parallel-cfg scheduling availability)" "availability"
w0=$(st waves 025 --json)
assert_equals "dag init: scheduling == availability" "$(printf '%s' "$w0" | jq -r '.scheduling')" "availability"
assert_equals "dag init: ready_slices == [1]" "$(printf '%s' "$w0" | jq -c '.ready_slices')" "[1]"

st mark-done src/contracts.ts --feature 025 >/dev/null
w1=$(st waves 025 --json)
assert_equals "after slice 1: ready_slices == [2,3]" "$(printf '%s' "$w1" | jq -c '.ready_slices')" "[2,3]"

st mark-done src/fast.ts --feature 025 >/dev/null
w2=$(st waves 025 --json)
assert_equals "after slice 2 (while 3 pending): ready_slices == [3,4]" "$(printf '%s' "$w2" | jq -c '.ready_slices')" "[3,4]"
assert_equals "slice 4 unlocked before slice 3 finishes" "$(printf '%s' "$w2" | jq '.slices[] | select(.id==4) | .ready')" "true"
assert_equals "slice 5 still blocked waiting on slice 3" "$(printf '%s' "$w2" | jq '.slices[] | select(.id==5) | .ready')" "false"

st mark-done src/slow.ts --feature 025 >/dev/null
w3=$(st waves 025 --json)
assert_equals "after slice 3: ready_slices == [4,5]" "$(printf '%s' "$w3" | jq -c '.ready_slices')" "[4,5]"

cat > devflow/config.md <<'CEOF'
# DevFlow Config
**Layout version:** 3
**Adapter:** nextjs

## Parallelism

| Key | Value |
| --- | --- |
| scheduling | wave |
| max_slices | 2 |
CEOF
w_ov=$(st waves 025 --json)
assert_equals "parallel-cfg override: scheduling == wave" "$(printf '%s' "$w_ov" | jq -r '.scheduling')" "wave"
assert_equals "parallel-cfg override: max_slices == 2" "$(printf '%s' "$w_ov" | jq -r '.max_slices')" "2"
teardown

# red on/off: RED-phase marker for expected fail-first runs (ADR 0027)
setup
assert_contains "red on: announces marker" "$(st red on --test test/reg.test.ts)" "red: on (test/reg.test.ts)"
assert_equals "red on: marker carries epoch" "$(jq -r '.epoch | type' .devflow-red)" "number"
assert_contains "red status: on" "$(st red status)" "red: on"
st red off >/dev/null
assert_equals "red off: marker removed" "$([ -f .devflow-red ] && echo yes || echo no)" "no"
teardown

# ── AC fingerprint (ADR 0045) ────────────────────────────────────────────────
setup
feature 030_ac "done" implemented
printf '\n## Acceptance Criteria\n\n- [ ] **AC-1:** GIVEN a WHEN b THEN c\n' >> devflow/features/030_ac/task.md
st set plan ready 030_ac >/dev/null
FP=$(grep -m1 '^\*\*AC fingerprint:\*\*' devflow/features/030_ac/plan.md | awk '{print $3}')
[ -n "$FP" ] && pass "ac: plan ready records **AC fingerprint:**" || fail "ac: fingerprint recorded" "$(cat devflow/features/030_ac/plan.md)"
assert_contains "ac-check: ok right after plan ready" "$(st ac-check 030_ac)" "ac-check: ok"
sed -i.bak 's/- \[ \] \*\*AC-1/- [x] **AC-1/' devflow/features/030_ac/task.md && rm -f devflow/features/030_ac/task.md.bak
assert_contains "ac-check: ticking a checkbox is not a change" "$(st ac-check 030_ac)" "ac-check: ok"
sed -i.bak 's/THEN c/THEN d/' devflow/features/030_ac/task.md && rm -f devflow/features/030_ac/task.md.bak
st ac-check 030_ac >/dev/null; assert_equals "ac-check: changed AC → exit 2" "$?" "2"
st set plan implementing 030_ac >/dev/null; st set plan implemented 030_ac >/dev/null
out=$(st set plan tested 030_ac); rc=$?
assert_contains "set tested refused on changed ACs" "$out" "acceptance criteria changed since plan ready"
st backprop 030_ac --ac AC-1 --gap wording >/dev/null
assert_contains "backprop re-records the fingerprint" "$(st ac-check 030_ac)" "ac-check: ok"
teardown

echo ""
echo "devflow-state: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
