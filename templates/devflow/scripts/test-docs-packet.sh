#!/usr/bin/env bash
# test-docs-packet.sh — Behavioral tests for docs-packet.sh (ADR 0035).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DOCS_PKT="$SCRIPT_DIR/docs-packet.sh"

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
git config user.email t@t
git config user.name Test

cat > README.md <<'EOF'
# App
## Configuration
## Usage
EOF
cat > ARCHITECTURE.md <<'EOF'
# Architecture
EOF
cat > CHANGELOG.md <<'EOF'
# Changelog
## [Unreleased]
EOF
mkdir -p src/cli devflow/context devflow/features/001_cli
cat > devflow/context/product.md <<'EOF'
# Product
EOF
cat > devflow/features/001_cli/task.md <<'EOF'
# Task
## Acceptance Criteria
- [x] AC-1 [unit]: export PORT
EOF
cat > devflow/features/001_cli/plan.md <<'EOF'
# Plan
**Complexity:** 3 (standard)
**Architecture impact:** ARCHITECTURE.md §CLI

## Decision flags
- flag: added CLI flag
EOF
git add . && git commit -qm "init"

# Modify src/cli/cmd.ts (untracked) and simulate feature plan progress
mkdir -p src/cli
printf 'export const PORT = process.env.PORT;\n' > src/cli/cmd.ts
printf '\n### 001. `src/cli/cmd.ts` - create [done]\n' >> devflow/features/001_cli/plan.md

# 1. Implicit P6 defaults when devflow/config.md has no ## Docs
cat > devflow/config.md <<'EOF'
**Layout version:** 3
EOF
out1=$(bash "$DOCS_PKT" 001_cli)
assert_contains "implicit P6 matches README & ARCHITECTURE" "write_targets=" "$out1"
pkt1=$(cat .devflow-docs-packet.md)
assert_contains "packet lists README.md sync" "| README.md | readme | sync |" "$pkt1"
assert_contains "packet lists ARCHITECTURE.md propose" "| ARCHITECTURE.md | architecture | propose |" "$pkt1"
assert_contains "packet extracts README headings" "## Configuration" "$pkt1"

# 2. Explicit ## Docs section overrides defaults & respects Mode: off
cat > devflow/config.md <<'EOF'
**Layout version:** 3

## Docs

| Doc | Covers (glob) | Kind | Mode |
| --- | --- | --- | --- |
| README.md | `src/other/**` | readme | sync |
| CHANGELOG.md | `src/cli/**` | changelog | off |
| devflow/context/product.md | `devflow/features/**` | product-status | managed |
EOF
out2=$(bash "$DOCS_PKT" 001_cli)
pkt2=$(cat .devflow-docs-packet.md)
assert_not_contains "CHANGELOG off excluded from packet" "| CHANGELOG.md |" "$pkt2"
assert_contains "product.md matched on feature changes" "| devflow/context/product.md | product-status | managed |" "$pkt2"

# 3. Release generator auto-disables CHANGELOG in implicit mode
rm -f devflow/config.md
touch release-please-config.json
bash "$DOCS_PKT" 001_cli >/dev/null
assert_not_contains "release-please forces CHANGELOG off" "| CHANGELOG.md |" "$(cat .devflow-docs-packet.md)"
rm -f release-please-config.json

# 4. --delta mode restricts changed files and --json prints structured summary
j4=$(bash "$DOCS_PKT" 001_cli --delta "src/cli/cmd.ts" --mode quick --json)
if command -v jq >/dev/null 2>&1; then
  assert_eq "json write_targets is 2 (README + CHANGELOG implicit)" "2" "$(printf '%s' "$j4" | jq -r '.write_targets')"
  assert_eq "json mode is quick" "quick" "$(printf '%s' "$j4" | jq -r '.mode')"
fi

# 5. log subcommand records .devflow-metrics/docs.jsonl
bash "$DOCS_PKT" log 001_cli --updated 1 --proposed 1 --duration-ms 42 >/dev/null
if command -v jq >/dev/null 2>&1; then
  assert_contains "docs.jsonl records docs.update" '"event":"docs.update"' "$(cat .devflow-metrics/docs.jsonl)"
fi

echo "test-docs-packet: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
