#!/usr/bin/env bash
# test-docs-drift.sh — Behavioral tests for docs-drift.sh (ADR 0035).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DRIFT="$SCRIPT_DIR/docs-drift.sh"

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
    echo "FAIL: $label — expected to contain '$needle' in: $haystack" >&2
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
git config user.email t@t
git config user.name Test

mkdir -p src/cli devflow/context devflow/docs devflow/features/001_init

cat > package.json <<'EOF'
{
  "name": "demo",
  "scripts": {
    "build": "tsc",
    "test": "vitest"
  }
}
EOF

cat > Makefile <<'EOF'
lint:
	echo lint
EOF

cat > .env.example <<'EOF'
PORT=3000
API_URL=http://localhost
EOF

cat > src/cli/main.ts <<'EOF'
export const port = process.env.PORT;
export const apiUrl = process.env.API_URL;
EOF

cat > README.md <<'EOF'
# Demo

See [CLI Guide](devflow/docs/cli.md) and `src/cli/main.ts`.

## Commands

Run `npm run build`, `pnpm test`, and `make lint`.

## Configuration

Set `PORT` and `API_URL` in `.env`.
EOF

cat > devflow/docs/cli.md <<'EOF'
# CLI
Uses `src/cli/main.ts`.
EOF

cat > devflow/features/001_init/task.md <<'EOF'
# Task - Init
**Status:** draft
EOF

cat > devflow/features/001_init/plan.md <<'EOF'
# Plan - Init
**Status:** ready
EOF

cat > devflow/context/product.md <<'EOF'
# Product

<!-- devflow-managed:start:feature-status -->
| Feature | Status | Notes |
| --- | --- | --- |
| 001_init | planned | initial |
<!-- devflow-managed:end:feature-status -->
EOF

cat > devflow/config.md <<'EOF'
**Layout version:** 3

## Docs

| Doc | Covers (glob) | Kind | Mode |
| --- | --- | --- | --- |
| README.md | `package.json, .env.example, src/**` | readme | sync |
| devflow/context/product.md | `devflow/features/**` | product-status | managed |
EOF

git add . && git commit -qm "init"

# 1. Clean baseline
set +e
out_clean=$(bash "$DRIFT")
rc_clean=$?
set -e
assert_eq "clean repo exits 0" "0" "$rc_clean"
assert_contains "clean repo freshness 100" "freshness=100/100" "$out_clean"

# 2. Introduce all 5 drift categories
cat > README.md <<'EOF'
# Demo

See [Missing](devflow/docs/missing.md) and `src/cli/deleted.ts`.

## Commands

Run `npm run nonexistent`, `pnpm missing-script`, and `make missing-target`.

## Configuration

Set `PORT`, `API_URL`, and `OLD_REMOVED_VAR` in `.env`.
EOF

printf '\nEXTRA_UNDOCUMENTED=1\n' >> .env.example
printf 'export const secret = process.env.CODE_ONLY_ENV;\n' >> src/cli/main.ts

# Change plan status to implementing while product.md still says planned, plus phantom row
sed -i.bak 's/\*\*Status:\*\* ready/**Status:** implementing/' devflow/features/001_init/plan.md && rm -f devflow/features/001_init/plan.md.bak
cat > devflow/context/product.md <<'EOF'
# Product

<!-- devflow-managed:start:feature-status -->
| Feature | Status | Notes |
| --- | --- | --- |
| 001_init | planned | initial |
| 999_ghost | planned | orphan |
<!-- devflow-managed:end:feature-status -->
EOF

# Commit README first, then make 2 commits touching src/cli/main.ts so stale-commits=2 triggers
git add README.md && git commit -qm "update readme"
echo "// c1" >> src/cli/main.ts && git add src/cli/main.ts && git commit -qm "code 1"
echo "// c2" >> src/cli/main.ts && git add src/cli/main.ts && git commit -qm "code 2"

set +e
out_drift=$(bash "$DRIFT" --stale-commits 2 --json --log)
rc_drift=$?
set -e
assert_eq "drifted repo exits 1" "1" "$rc_drift"

if command -v jq >/dev/null 2>&1; then
  assert_eq "broken_refs count == 2" "2" "$(printf '%s' "$out_drift" | jq -r '.broken_refs')"
  assert_eq "broken_cmds count == 3" "3" "$(printf '%s' "$out_drift" | jq -r '.broken_cmds')"
  assert_eq "stale_docs count == 1" "1" "$(printf '%s' "$out_drift" | jq -r '.stale_docs')"
  assert_eq "product_drift count == 2" "2" "$(printf '%s' "$out_drift" | jq -r '.product_drift')"
  # env_drift should include: EXTRA_UNDOCUMENTED undocumented, CODE_ONLY_ENV missing from .env.example, OLD_REMOVED_VAR missing
  env_cnt=$(printf '%s' "$out_drift" | jq -r '.env_drift')
  [ "$env_cnt" -ge 3 ] && PASS=$((PASS + 1)) || { echo "FAIL: env_drift >= 3, got $env_cnt" >&2; FAIL=$((FAIL + 1)); }
  assert_contains "env_drift flags EXTRA_UNDOCUMENTED" "EXTRA_UNDOCUMENTED" "$out_drift"
  assert_contains "env_drift flags CODE_ONLY_ENV" "CODE_ONLY_ENV" "$out_drift"
  assert_contains "env_drift flags OLD_REMOVED_VAR" "OLD_REMOVED_VAR" "$out_drift"
  assert_contains "docs.jsonl records docs.audit" '"event":"docs.audit"' "$(cat .devflow-metrics/docs.jsonl)"
fi

echo "test-docs-drift: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
