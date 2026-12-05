#!/usr/bin/env bash
# test-worktree.sh — Behavioral tests for skills/devflow-worktree/scripts/worktree.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WT_SH="$SCRIPT_DIR/worktree.sh"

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
  mkdir -p "$T/repo"
  cd "$T/repo" || exit 1
  git init -q -b main && git config user.email t@t && git config user.name t
  echo "init" > README.md
  git add README.md && git commit -qm "init"
  mkdir -p devflow/features/001_auth devflow/features/002_cart
  printf '# Config\n**Adapter:** angular\n' > devflow/config.md
  printf '# Task\n**Branch:** feat/001_auth\n' > devflow/features/001_auth/task.md
  printf '# Plan\n### 001. `src/shared.ts` [pending]\n' > devflow/features/001_auth/plan.md
  printf '# Task\n**Branch:** feat/002_cart\n' > devflow/features/002_cart/task.md
  printf '# Plan\n### 001. `src/shared.ts` [pending]\n' > devflow/features/002_cart/plan.md
}
teardown() {
  local tmp="$T"
  cd "$ORIG_DIR"
  rm -rf "$tmp"
  T=""
}

echo "── worktree.sh ─────────────────────────────────────────"

# T1: --help exits 0
out=$(bash "$WT_SH" --help)
assert_eq "T1: --help exit 0" "$?" "0"

# T2: list empty -> "No active worktrees."
setup
out=$(bash "$WT_SH" list)
assert_eq "T2: empty list message" "$out" "No active worktrees."

# T3: create first worktree (angular base 4200 + offset 0 = 4200)
out=$(bash "$WT_SH" create 001_auth)
assert_eq "T3a: create exit 0" "$?" "0"
if printf '%s' "$out" | grep -qF "4200"; then pass "T3b: port 4200 assigned"; else fail "T3b: port" "$out"; fi
assert_eq "T3c: worktree dir exists" "$([ -d ../repo-worktrees/001_auth ] && echo yes || echo no)" "yes"

# T4: duplicate create rejected
set +e
bash "$WT_SH" create 001_auth >/dev/null 2>&1
rc=$?
set -e
if [ "$rc" -ne 0 ]; then pass "T4: duplicate create fails"; else fail "T4: duplicate create" "expected non-zero"; fi

# T5: second worktree gets offset 10 (4210) and warns on file overlap
err_out=$(bash "$WT_SH" create 002_cart 2>&1)
if printf '%s' "$err_out" | grep -qF "4210"; then pass "T5a: second port 4210"; else fail "T5a: second port" "$err_out"; fi
if printf '%s' "$err_out" | grep -qF "WARN: file overlap"; then pass "T5b: warns on File List overlap"; else fail "T5b: overlap warning" "$err_out"; fi

# T6: list shows both, remove removes cleanly
list_out=$(bash "$WT_SH" list)
if printf '%s' "$list_out" | grep -qF "001_auth" && printf '%s' "$list_out" | grep -qF "002_cart"; then
  pass "T6a: list shows both worktrees"
else
  fail "T6a: list" "$list_out"
fi

bash "$WT_SH" remove 001_auth --force >/dev/null
cnt=$(jq '.worktrees | length' .devflow-worktrees.json)
assert_eq "T6b: remove updates .devflow-worktrees.json" "$cnt" "1"
assert_eq "T6c: worktree dir removed" "$([ -d ../repo-worktrees/001_auth ] && echo yes || echo no)" "no"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
