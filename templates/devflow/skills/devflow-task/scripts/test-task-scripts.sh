#!/usr/bin/env bash
# test-task-scripts.sh — Tests for resolve-feature-id.sh and check-task.md.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RES_SH="$SCRIPT_DIR/resolve-feature-id.sh"
CHK_SH="$SCRIPT_DIR/check-task.md.sh"

PASS=0 FAIL=0 ORIG_DIR="$PWD" T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); cd "$T" || exit 1; }
teardown() { cd "$ORIG_DIR"; rm -rf "$T"; T=""; }

echo "── devflow-task scripts ────────────────────────────────"

bash "$RES_SH" --help >/dev/null && bash "$CHK_SH" --help >/dev/null
assert_eq "T1: --help works for both scripts" "$?" "0"

setup
mkdir -p devflow/features/002_old
out=$(bash "$RES_SH" --type fix "User login crash")
assert_eq "T2a: fallback NNN=003" "$(printf '%s\n' "$out" | awk -F= '/^NNN=/{print $2}')" "003"
assert_eq "T2b: branch prefix fix/003_" "$(printf '%s\n' "$out" | awk -F= '/^BRANCH=/{print $2}' | cut -d_ -f1)" "fix/003"

cat > good-task.md <<'EOF'
# Task - Login
## Goal & Value
- **Problem:** Users fail login.
- **Objective:** Reliable login.
## User Story
**As a** customer
**I want to** sign in
**So that** I reach dashboard
## Use Cases & Scenarios
### UC-1: Sign in
### UC-2: Invalid password
## Acceptance Criteria
- [ ] **AC-1 (UC-1) [e2e] — Valid:** GIVEN valid creds WHEN submitted THEN dashboard opens
- [ ] **AC-2 (UC-2) [unit] — Error:** GIVEN bad password WHEN submitted THEN error displays
## Scope Boundaries
**In scope**
- Login
## Assumptions & Risks
- None
EOF
bash "$CHK_SH" good-task.md
assert_eq "T3: valid task.md exits 0" "$?" "0"

sed 's/ \[e2e\]//' good-task.md > untagged-task.md
set +e
out=$(bash "$CHK_SH" untagged-task.md)
rc=$?
set -e
assert_eq "T3b: untagged AC exits 1" "$rc" "1"
assert_eq "T3c: reports missing verification tag" "$(printf '%s' "$out" | grep -c 'missing verification tag' || true)" "1"

cat > bad-task.md <<'EOF'
# Task - Bad
## Goal & Value
## User Story
As someone
## Use Cases & Scenarios
### UC-1: One
### UC-3: Gap
## Acceptance Criteria
- [ ] **AC-1 (UC-1) — Multi When:** GIVEN a WHEN b WHEN c THEN d
## Scope Boundaries
## Assumptions & Risks
EOF
set +e
out=$(bash "$CHK_SH" bad-task.md)
rc=$?
set -e
assert_eq "T4a: bad task.md exits 1" "$rc" "1"
if printf '%s' "$out" | grep -qF "UC numbering gap" && printf '%s' "$out" | grep -qF "exactly one WHEN"; then
  pass "T4b: reports UC gap and double WHEN"
else
  fail "T4b: violations" "$out"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
