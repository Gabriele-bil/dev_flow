#!/usr/bin/env bash
# test-scaffold.sh — Tests for skills/devflow-init/scripts/scaffold.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SC_SH="$SCRIPT_DIR/scaffold.sh"

PASS=0 FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

echo "── scaffold.sh ─────────────────────────────────────────"

bash "$SC_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

out=$(bash "$SC_SH" --stack angular --name my-app --dry-run)
if grep -qF "@angular/cli@latest" <<< "$out"; then pass "T2: angular dry-run"; else fail "T2" "$out"; fi

out=$(bash "$SC_SH" --stack nextjs --nx --name mono --dry-run)
if grep -qF "create-nx-workspace@latest mono --preset=next" <<< "$out" && grep -qF -- "--skipGit=true --skipGitHubPush=true --interactive=false" <<< "$out"; then pass "T3: nx dry-run (no git, no push, no prompts)"; else fail "T3" "$out"; fi

out=$(bash "$SC_SH" --stack nextjs --name web --dry-run)
if grep -qF -- "--disable-git" <<< "$out" && ! grep -qF -- "--src-dir" <<< "$out" && ! grep -qF -- "--skip-git" <<< "$out"; then pass "T3b: next uses --disable-git, no src/"; else fail "T3b" "$out"; fi

out=$(bash "$SC_SH" --stack nestjs --name api --dry-run)
if grep -qF -- "--skip-skills --no-observe" <<< "$out"; then pass "T3c: nest skips bundled agent skills + observe"; else fail "T3c" "$out"; fi

out=$(bash "$SC_SH" --stack threejs --name scene --dry-run)
if grep -qF "create-vite@latest scene --template vanilla-ts --no-interactive" <<< "$out"; then pass "T3d: threejs defaults to vanilla-ts"; else fail "T3d" "$out"; fi

out=$(bash "$SC_SH" --stack threejs --variant react --name scene --dry-run)
if grep -qF -- "--template react-ts" <<< "$out"; then pass "T3e: threejs react variant uses react-ts"; else fail "T3e" "$out"; fi

set +e
bash "$SC_SH" --stack threejs --variant svelte --name bad --dry-run >/dev/null 2>&1
assert_eq "T3f: unknown threejs variant exits 2" "$?" "2"
bash "$SC_SH" --stack threejs --nx --name bad --dry-run >/dev/null 2>&1
assert_eq "T3g: threejs has no Nx preset (exit 2)" "$?" "2"
bash "$SC_SH" --stack flutter --nx --name bad --dry-run >/dev/null 2>&1
rc=$?
set -e
assert_eq "T4: unsupported nx stack exits 2" "$rc" "2"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
