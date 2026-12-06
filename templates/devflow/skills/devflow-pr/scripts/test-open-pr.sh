#!/usr/bin/env bash
# test-open-pr.sh — Behavioral tests for skills/devflow-pr/scripts/open-pr.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PR_SH="$SCRIPT_DIR/open-pr.sh"

PASS=0
FAIL=0
ORIG_DIR="$PWD"
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/remote.git" "$T/work"
  git init --bare -q -b main "$T/remote.git"
  cd "$T/work" || exit 1
  git init -q -b main && git config user.email t@t && git config user.name t
  echo "base" > a.txt
  git add a.txt && git commit -qm "base"
  git remote add origin "$T/remote.git"
  git push -q -u origin main
  git checkout -qb feat/001_demo
  mkdir -p devflow/features/001_demo src
  cat > devflow/features/001_demo/task.md <<'EOF'
# Task
**Status:** draft
**Branch:** feat/001_demo
EOF
  cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Status:** shipped

## File List
### 001. `src/app.ts` [done]
EOF
  touch devflow/features/001_demo/.checkpoint.json devflow/features/001_demo/handoff.md
  echo "export const x = 1;" > src/app.ts
  echo "secret" > .env.local
}
teardown() {
  local tmp="$T"
  cd "$ORIG_DIR"
  rm -rf "$tmp"
  T=""
}

echo "── open-pr.sh ──────────────────────────────────────────"

# T1: --help exits 0
out=$(bash "$PR_SH" --help)
assert_eq "T1: --help exit 0" "$?" "0"

# T2: commit cleans session files, stages only expected paths (leaves .env.local unstaged), push works
setup
out=$(bash "$PR_SH" commit --feature 001_demo --message "feat: add demo" --no-ship-check)
assert_eq "T2a: commit exit 0" "$?" "0"
assert_eq "T2b: .checkpoint.json deleted" "$([ -f devflow/features/001_demo/.checkpoint.json ] && echo yes || echo no)" "no"
assert_eq "T2c: handoff.md deleted" "$([ -f devflow/features/001_demo/handoff.md ] && echo yes || echo no)" "no"
assert_eq "T2d: .env.local NOT committed" "$(git ls-tree -r --name-only HEAD | grep -c '\.env\.local' || true)" "0"
assert_eq "T2e: src/app.ts committed" "$(git ls-tree -r --name-only HEAD | grep -c 'src/app.ts' || true)" "1"

bash "$PR_SH" push --branch feat/001_demo >/dev/null
assert_eq "T2f: push creates remote branch" "$(git rev-parse --verify origin/feat/001_demo >/dev/null 2>&1 && echo yes || echo no)" "yes"

# T3: clean-tree fails while .env.local present, succeeds once removed
set +e
bash "$PR_SH" clean-tree >/dev/null
rc=$?
set -e
assert_eq "T3a: clean-tree exits 1 when dirty" "$rc" "1"
rm -f .env.local
bash "$PR_SH" clean-tree >/dev/null
assert_eq "T3b: clean-tree exits 0 when clean" "$?" "0"

# T4: finalize updates plan.md to pr-opened, task.md to done, product.md to implemented and commits
mkdir -p devflow/context
cat > devflow/context/product.md <<'EOF'
<!-- devflow-managed:start:feature-status -->
## Feature status

| Feature | Status | Notes |
| --- | --- | --- |
| 001_demo | in-progress | Demo feature |
<!-- devflow-managed:end:feature-status -->
EOF
git add devflow/context/product.md && git commit -qm "add product context"

bash "$PR_SH" finalize 001_demo >/dev/null
assert_eq "T4a: finalize exit 0" "$?" "0"
pstat=$(grep -m1 '^\*\*Status:\*\*' devflow/features/001_demo/plan.md | sed 's/^\*\*Status:\*\*[[:space:]]*//')
tstat=$(grep -m1 '^\*\*Status:\*\*' devflow/features/001_demo/task.md | sed 's/^\*\*Status:\*\*[[:space:]]*//')
assert_eq "T4b: plan status pr-opened" "$pstat" "pr-opened"
assert_eq "T4c: task status done" "$tstat" "done"
assert_eq "T4d: product.md updated to implemented and committed" "$(git show HEAD:devflow/context/product.md | grep -c '| 001_demo | implemented |' || true)" "1"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
