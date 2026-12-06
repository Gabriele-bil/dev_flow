#!/usr/bin/env bash
# test-test-brief.sh — Behavioral tests for test-brief.sh (ADR 0034).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TB="$SCRIPT_DIR/test-brief.sh"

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
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -qF -- "$needle"; then
    PASS=$((PASS + 1))
  else
    echo "FAIL: $label — expected to contain '$needle'" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -qF -- "$needle"; then
    echo "FAIL: $label — did NOT expect to contain '$needle'" >&2
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
cd "$TMP"
git init -q -b main

mkdir -p devflow/features/002_auth devflow/context src/auth tests
cat > devflow/config.md <<'EOF'
**Layout version:** 3
## Commands
| test | `pnpm test` |
EOF
cat > devflow/context/registry.md <<'EOF'
- `createAuthFixture` in tests/fixtures/auth.ts — reusable mock user factory
EOF
cat > src/auth/service.ts <<'EOF'
export function loginUser(email: string, pass: string): boolean {
  const SECRET_BODY_TOKEN = "never-expose-body";
  return email.length > 0 && pass === SECRET_BODY_TOKEN;
}
EOF
cat > src/auth/contracts.ts <<'EOF'
export interface AuthResult { ok: boolean; }
EOF
cat > devflow/features/002_auth/task.md <<'EOF'
# Task
**Status:** clarified
## Acceptance Criteria
- AC-1 [e2e]: Given valid credentials When user logs in Then sees dashboard
EOF
cat > devflow/features/002_auth/plan.md <<'EOF'
# Plan
**Status:** implemented
**Complexity:** 4 (standard)

## Test plan

| AC | Level | Case | Test file | Notes |
| --- | --- | --- | --- | --- |
| AC-1 | e2e | login happy path | e2e/auth.spec.ts | data-testid="login-submit" |

## File List

#### Slice 1 — Contracts
### 001. `src/auth/contracts.ts` - create [done]
  - Contract: Testability selectors data-testid="login-submit"

#### Slice 2 — Logic
### 002. `src/auth/service.ts` - create [done]

## Deviations
- `src/auth/service.ts`: internal impl deviation should stay hidden from test-author
EOF

# 1. Build brief: verifies AC, Test plan, Slice 1 contract listed, public sig present, body/deviations hidden
out=$(bash "$TB" 002_auth)
assert_contains "summary reports protected_impl=1" "protected_impl=1" "$out"
brief=$(cat .devflow-test-brief.md)
assert_contains "brief includes AC-1 [e2e]" "AC-1 [e2e]" "$brief"
assert_contains "brief includes Test plan table row" "| AC-1 | e2e | login happy path | e2e/auth.spec.ts |" "$brief"
assert_contains "brief lists Slice 1 contract" 'src/auth/contracts.ts' "$brief"
assert_contains "brief exposes exported function signature" "export function loginUser" "$brief"
assert_not_contains "brief NEVER includes impl function body" "SECRET_BODY_TOKEN" "$brief"
assert_not_contains "brief NEVER includes Deviations prose" "internal impl deviation should stay hidden" "$brief"
assert_eq "protected path saved" "src/auth/service.ts" "$(cat devflow/features/002_auth/.test-barrier.paths)"

# 2. register writes .test-owned and syncs .checkpoint.json
printf '{"slice":"final"}\n' > devflow/features/002_auth/.checkpoint.json
reg=$(bash "$TB" register 002_auth "$TMP/e2e/auth.spec.ts" "./tests/auth.test.ts")
assert_contains "register reports 2 paths" "+2 path(s)" "$reg"
assert_contains ".test-owned lists e2e/auth.spec.ts" "e2e/auth.spec.ts" "$(cat devflow/features/002_auth/.test-owned)"
if command -v jq >/dev/null 2>&1; then
  chk_len=$(jq '.test_author_files | length' devflow/features/002_auth/.checkpoint.json)
  assert_eq "checkpoint synced 2 test_author_files" "2" "$chk_len"
fi

# 3. audit detects reads of protected implementation files in .devflow-observe.jsonl
cat > obs.jsonl <<EOF
{"ts":"2020-01-01T00:00:00Z","tool":"Read","file":"src/auth/service.ts"}
{"ts":"2099-01-01T00:00:00Z","tool":"Read","file":"src/auth/contracts.ts"}
{"ts":"2099-01-01T00:00:01Z","tool":"Read","file":"src/auth/service.ts"}
EOF
aud=$(bash "$TB" audit 002_auth --since-ts "2090-01-01T00:00:00Z" --obs-file obs.jsonl)
assert_contains "audit detects 1 violation after since-ts" "barrier_reads=1" "$aud"
assert_contains "audit names src/auth/service.ts" "src/auth/service.ts" "$aud"
assert_not_contains "audit allows Slice 1 contracts.ts" "contracts.ts" "$aud"

# 4. log emits test telemetry to .devflow-metrics/tests.jsonl
bash "$TB" log 002_auth --phase acceptance --written 2 --e2e 1 --barrier-reads 0 >/dev/null
bash "$TB" log 002_auth --phase arbitration --test "e2e/auth.spec.ts" --verdict code --rounds 1 >/dev/null
if command -v jq >/dev/null 2>&1; then
  assert_contains "tests.jsonl has test.author" '"event":"test.author"' "$(cat .devflow-metrics/tests.jsonl)"
  assert_contains "tests.jsonl has test.arbitration" '"event":"test.arbitration"' "$(cat .devflow-metrics/tests.jsonl)"
fi

echo "test-test-brief: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
