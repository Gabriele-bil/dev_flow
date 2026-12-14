#!/usr/bin/env bash
# test-check-plan.sh — Tests for skills/devflow-plan/scripts/check-plan.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK_SH="$SCRIPT_DIR/check-plan.sh"

PASS=0 FAIL=0 ORIG_DIR="$PWD" T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); cd "$T" || exit 1; mkdir -p devflow/features/001_demo src; }
teardown() { cd "$ORIG_DIR"; rm -rf "$T"; T=""; }

echo "── check-plan.sh ───────────────────────────────────────"

bash "$CHK_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
touch src/existing.ts
cat > devflow/features/001_demo/task.md <<'EOF'
# Task
## Acceptance Criteria
- [ ] **AC-1 (UC-1) — A:** GIVEN x WHEN y THEN z
- [ ] **AC-2 (UC-1) — B:** GIVEN x WHEN y THEN z
EOF
cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Complexity:** 5 (quick)
## Architecture impact
none
## Traceability
| UC-1 | AC-1, AC-2 | src/existing.ts |
## File List
### 001. `src/existing.ts` - modify [pending]
### 002. `src/created.ts` - create [pending]
EOF
bash "$CHK_SH" devflow/features/001_demo/plan.md
assert_eq "T2: valid plan passes" "$?" "0"

cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
## Traceability
| UC-1 | AC-1 | src/existing.ts |
## File List
### 001. `src/missing.ts` - modify [pending]
EOF
set +e
out=$(bash "$CHK_SH" devflow/features/001_demo/plan.md)
rc=$?
set -e
assert_eq "T3a: invalid plan exits 1" "$rc" "1"
if grep -qF "missing '**Complexity:**" <<< "$out" && grep -qF "missing '## Architecture impact'" <<< "$out" && grep -qF "missing AC-2" <<< "$out" && grep -qF "src/missing.ts" <<< "$out"; then
  pass "T3b: catches missing Complexity, Architecture impact, missing AC-2, missing file"
else
  fail "T3b: output" "$out"
fi

# T4: standard profile or tagged ACs enforce ## Test plan + [e2e] mapping
cat > devflow/features/001_demo/task.md <<'EOF'
# Task
## Acceptance Criteria
- [ ] **AC-1 (UC-1) [e2e] — Flow:** GIVEN u WHEN submit THEN saved
- [ ] **AC-2 (UC-1) [unit] — Rule:** GIVEN v WHEN check THEN ok
EOF
cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Complexity:** 8 (standard)
## Architecture impact
none
## Traceability
| UC-1 | AC-1, AC-2 | src/existing.ts |
## Test plan
| AC | Level | Case | Test file | Selectors / Contract |
| --- | --- | --- | --- | --- |
| AC-1 | e2e | submit flow | e2e/demo.spec.ts | data-testid: submit-btn |
| AC-2 | unit | rule check | src/existing.spec.ts | — |
## File List
### 001. `src/existing.ts` - modify [pending]
EOF
bash "$CHK_SH" devflow/features/001_demo/plan.md
assert_eq "T4a: valid ## Test plan with [e2e] row passes" "$?" "0"

cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Complexity:** 8 (standard)
## Architecture impact
none
## Traceability
| UC-1 | AC-1, AC-2 | src/existing.ts |
## Test plan
| AC | Level | Case | Test file | Selectors / Contract |
| --- | --- | --- | --- | --- |
| AC-1 | unit | unit only | src/existing.spec.ts | — |
## File List
### 001. `src/existing.ts` - modify [pending]
EOF
set +e
out=$(bash "$CHK_SH" devflow/features/001_demo/plan.md)
rc=$?
set -e
assert_eq "T4b: missing e2e row and missing AC-2 exit 1" "$rc" "1"
if grep -qF "no e2e-level row" <<< "$out" && grep -qF "missing AC-2 in ## Test plan" <<< "$out"; then
  pass "T4c: catches missing e2e mapping and uncovered AC in ## Test plan"
else
  fail "T4c: output" "$out"
fi
teardown

# T5: [route: light] needs the 4-part brief with an exact test (Q4)
setup
touch src/a.ts src/b.ts src/c.ts
printf '# Task\n## Acceptance Criteria\n- [ ] **AC-1 (UC-1) — A:** GIVEN x WHEN y THEN z\n' > devflow/features/001_demo/task.md
cat > devflow/features/001_demo/plan.md <<'EOF'
# Plan
**Complexity:** 5 (quick)
## Architecture impact
none
## Traceability
| UC-1 | AC-1 | src/a.ts |
## File List
**Slice 1 — wiring** (deps: none) [route: light]
### 001. `src/a.ts` - modify [pending]
- **Change:** add the field
- **Contract:** `User.nickname: string`
- **Test:** `src/a.spec.ts` — nickname is saved
- **Out of scope:** every other file
### 002. `src/b.ts` - modify [pending]
- **Change:** pass it through
- **Test:** the usual tests
### 003. `src/c.ts` - modify [pending] [route: strong]
- **Change:** judgment call
EOF
set +e
out=$(bash "$CHK_SH" devflow/features/001_demo/plan.md); rc=$?
set -e
assert_eq "T5a: incomplete light brief exits 1" "$rc" "1"
grep -qF ":14: [route: light] entry lacks 4-part brief (missing: Contract Test(exact file/command) Out-of-scope)" <<< "$out" \
  && pass "T5b: slice-level light entry with gaps reported" || fail "T5b: output" "$out"
grep -qF ":9:" <<< "$out" && fail "T5c: complete light entry not reported" "$out" || pass "T5c: complete light entry not reported"
grep -qF ":17:" <<< "$out" && fail "T5d: own [route: strong] overrides the slice" "$out" || pass "T5d: own [route: strong] overrides the slice"
set +e
out=$(bash "$CHK_SH" --fix devflow/features/001_demo/plan.md); rc=$?
set -e
assert_eq "T5e: --fix promotes and exits 0" "$rc" "0"
assert_eq "T5f: entry now routed mid" "$(sed -n 14p devflow/features/001_demo/plan.md)" '### 002. `src/b.ts` - modify [pending] [route: mid]'
grep -qF "promoted to [route: mid]" <<< "$out" && pass "T5g: promotion printed" || fail "T5g: promotion printed" "$out"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
