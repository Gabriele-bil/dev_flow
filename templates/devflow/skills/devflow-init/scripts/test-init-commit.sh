#!/usr/bin/env bash
# test-init-commit.sh — Tests for skills/devflow-init/scripts/init-commit.sh
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IC="$SCRIPT_DIR/init-commit.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
cd "$T" || exit 1
git init -q -b main
git config user.email test@example.com
git config user.name Test
git config commit.gpgsign false

echo "── init-commit.sh ──────────────────────────────────────"

bash "$IC" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

echo "user notes" > notes.txt                       # pre-existing, must never be committed
bash "$IC" snapshot >/dev/null
printf '.devflow-state.json\n*.tmp\n' > .gitignore
mkdir -p lib/core devflow/context devflow/features/001_auth devflow/plans
echo "name: app" > pubspec.yaml
echo "// core" > lib/core/_core.dart
echo "all:" > Makefile
echo "{}" > .devflow-state.json
echo "# Agents" > AGENTS.md
echo "# App" > README.md
echo "# Constitution" > devflow/context/constitution.md
echo "# Index" > devflow/context/README.md
echo "# Task" > devflow/features/001_auth/task.md
echo "# Blueprint" > devflow/plans/project-blueprint.md
echo "# Features" > devflow/features/README.md

out=$(bash "$IC" scaffold --project demo --stack flutter)
assert_eq "T2: scaffold exits 0" "$?" "0"
files=$(git show --name-only --format= HEAD | sort | tr '\n' ' ')
assert_eq "T2b: scaffold commit = CLI files + .gitignore" "$files" ".gitignore lib/core/_core.dart pubspec.yaml "
assert_eq "T2c: default message" "$(git log -1 --format=%s)" "chore(init): scaffold demo workspace (flutter)"

bash "$IC" tooling >/dev/null
assert_eq "T3: tooling commit = Makefile" "$(git show --name-only --format= HEAD | tr '\n' ' ')" "Makefile "

bash "$IC" context >/dev/null
files=$(git show --name-only --format= HEAD | sort | tr '\n' ' ')
assert_eq "T4: context commit = docs + context + its index" "$files" "AGENTS.md README.md devflow/context/README.md devflow/context/constitution.md "

bash "$IC" roadmap >/dev/null
files=$(git show --name-only --format= HEAD | sort | tr '\n' ' ')
assert_eq "T5: roadmap commit = plans + features" "$files" "devflow/features/001_auth/task.md devflow/features/README.md devflow/plans/project-blueprint.md "

git ls-files --error-unmatch .devflow-state.json >/dev/null 2>&1 && fail "T6: runtime state never committed" "tracked" || pass "T6: runtime state never committed"
git ls-files --error-unmatch notes.txt >/dev/null 2>&1 && fail "T7: snapshot path never committed" "tracked" || pass "T7: snapshot path never committed"

out=$(bash "$IC" roadmap)
assert_eq "T8: nothing left → no empty commit" "$out" "nothing to commit (roadmap)"

bash "$IC" leftovers >/dev/null
assert_eq "T9: leftovers clean exits 0" "$?" "0"
echo "x" > stray.cfg
bash "$IC" leftovers >/dev/null
assert_eq "T9b: stray file reported (1)" "$?" "1"
rm -f stray.cfg

git switch -q -c feat/x
bash "$IC" scaffold >/dev/null 2>&1
assert_eq "T10: refuses off main (2)" "$?" "2"
git switch -q main

echo "y" > extra.txt; git add extra.txt
bash "$IC" scaffold >/dev/null 2>&1
assert_eq "T11: refuses pre-staged index (2)" "$?" "2"
git reset -q extra.txt

grep -q "extra.txt" <<< "$(bash "$IC" scaffold --dry-run)"
assert_eq "T12: --dry-run lists without committing" "$?" "0"
git ls-files --error-unmatch extra.txt >/dev/null 2>&1 && fail "T12b: dry-run wrote nothing" "committed" || pass "T12b: dry-run wrote nothing"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
