#!/usr/bin/env bash
# test-resolve-entry.sh — Tests for skills/devflow-auto/scripts/resolve-entry.sh
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RE="$SCRIPT_DIR/resolve-entry.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }
kv() { sed -n "s/^$1=//p" <<< "$2"; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
cd "$T" || exit 1
git init -q -b main
F=devflow/features/003_pet-list
mkdir -p "$F"
task() { printf '# Task\n\n**ID:** TASK-003\n**Status:** %s\n**Branch:** feat/003_pet-list\n%s\n' "$1" "${2:-}" > "$F/task.md"; }
plan() { printf '# Plan\n\n**Status:** %s\n**Branch:** feat/003_pet-list\n**App:** mobile\n' "$1" > "$F/plan.md"; }

echo "── resolve-entry.sh ────────────────────────────────────"

bash "$RE" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

bash "$RE" "add a pet list screen" >/dev/null
assert_eq "T2: raw idea → exit 1 (idea mode)" "$?" "1"

task draft
out=$(bash "$RE" "$F/task.md"); rc=$?
assert_eq "T3: task.md entry exits 0" "$rc" "0"
assert_eq "T3b: mode task" "$(kv mode "$out")" "task"
assert_eq "T3c: from plan" "$(kv from "$out")" "plan"
assert_eq "T3d: branch from header" "$(kv branch "$out")" "feat/003_pet-list"
assert_eq "T3e: feature" "$(kv feature "$out")" "003_pet-list"

out=$(bash "$RE" "file://$T/$F/task.md")
assert_eq "T4: file:// link resolves" "$(kv feature "$out")" "003_pet-list"
out=$(bash "$RE" "https://github.com/acme/app/blob/main/$F/task.md?plain=1")
assert_eq "T4b: web blob link resolves to local file" "$(kv mode "$out")" "task"

task draft '[NEEDS CLARIFICATION: guest access?]'
out=$(bash "$RE" "$F/task.md")
assert_eq "T5: counts clarification markers" "$(kv markers "$out")" "1"

task draft; plan ready
out=$(bash "$RE" "$F/task.md")
assert_eq "T6: task entry with existing plan → plan mode" "$(kv mode "$out")" "plan"
assert_eq "T6b: ready → implement" "$(kv from "$out")" "implement"
assert_eq "T6c: app from plan.md" "$(kv app "$out")" "mobile"

for pair in implementing:implement implemented:test beautified:test tested:ship shipped:pr; do
  plan "${pair%%:*}"
  assert_eq "T7 (${pair%%:*}): from ${pair#*:}" "$(kv from "$(bash "$RE" "$F/plan.md")")" "${pair#*:}"
done
plan implemented
assert_eq "T7b: implemented + --beautify → beautify" "$(kv from "$(bash "$RE" "$F/plan.md" --beautify)")" "beautify"

for st in pr-opened blocked; do
  plan "$st"
  bash "$RE" "$F/plan.md" >/dev/null; rc=$?
  assert_eq "T8 ($st): refuses (2)" "$rc" "2"
done
rm -f "$F/plan.md"

task "done"
bash "$RE" "$F/task.md" >/dev/null; rc=$?
assert_eq "T9: delivered task refuses (2)" "$rc" "2"

bash "$RE" "devflow/features/009_missing/task.md" >/dev/null; rc=$?
assert_eq "T10: missing file refuses (2)" "$rc" "2"
bash "$RE" "docs/task.md" >/dev/null; rc=$?
assert_eq "T11: task.md outside devflow/features refuses (2)" "$rc" "2"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
