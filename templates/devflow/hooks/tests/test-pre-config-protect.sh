#!/bin/bash
# test-pre-config-protect.sh — Unit tests for pre-config-protect.sh (ADR 0024)
# Usage: bash templates/devflow/hooks/tests/test-pre-config-protect.sh
# Exit code: 0 = all pass, non-zero = failure

set -euo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/pre-config-protect.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
PASS=0
FAIL=0
ERRORS=()

WS=$(mktemp -d); WS=$(cd "$WS" && pwd -P); df_fixture_project "$WS"
trap 'rm -rf "$WS"' EXIT

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $label"); echo "  FAIL: $label"
  fi
}

run_hook() {
  local file_path="$1"
  local payload
  payload=$(jq -cn --arg cwd "$WS" --arg fp "$file_path" '{hook_event_name: "PreToolUse", session_id: "s1", cwd: $cwd, tool_name: "Edit", tool_input: {file_path: $fp}}')
  printf '%s' "$payload" | bash "$HOOK" 2>/dev/null || true
}

expect_block() {
  local label="$1" file_path="$2"
  local out
  out=$(run_hook "$file_path")
  grep -qE '"permissionDecision"[[:space:]]*:[[:space:]]*"deny"' <<< "$out" \
    && assert "$label blocked" pass \
    || assert "$label blocked (output: '$out')" fail
}

expect_allow() {
  local label="$1" file_path="$2"
  local out
  out=$(run_hook "$file_path")
  [ -z "$out" ] \
    && assert "$label allowed" pass \
    || assert "$label allowed (unexpected output: '$out')" fail
}

echo "=== test-pre-config-protect.sh ==="
echo ""

echo "--- T1: common protected configs blocked with a config.md without ## Commands ---"
expect_block ".editorconfig"           ".editorconfig"
expect_block "biome.json"              "biome.json"
expect_block ".prettierrc"             ".prettierrc"
expect_block ".prettierrc.json"        ".prettierrc.json"
expect_block "prettier.config.js"      "prettier.config.js"

echo "--- T2: stack configs skipped when ## Commands / protected-configs absent (ADR 0024) ---"
expect_allow "tsconfig.json without protected-configs"         "tsconfig.json"
expect_allow "analysis_options.yaml without protected-configs" "analysis_options.yaml"

echo "--- T3: Flutter config.md protects analysis_options.yaml ---"
mkdir -p "$WS/devflow"
cat > "$WS/devflow/config.md" <<'EOF'
**Adapter:** flutter

## Commands

| Key | Value |
| --- | --- |
| protected-configs | `analysis_options.yaml` |
EOF
expect_block "analysis_options.yaml"   "/app/analysis_options.yaml"
expect_allow "pubspec.yaml"            "pubspec.yaml"
expect_allow "tsconfig.json under flutter" "tsconfig.json"

echo "--- T4: NestJS / Next.js config.md protects eslint + tsconfig ---"
cat > "$WS/devflow/config.md" <<'EOF'
**Adapter:** nestjs

## Commands

| Key | Value |
| --- | --- |
| protected-configs | `eslint.config.*, .eslintrc*, tsconfig*.json` |
EOF
expect_block "eslint.config.js"        "eslint.config.js"
expect_block "eslint.config.mjs"       "src/eslint.config.mjs"
expect_block ".eslintrc"               ".eslintrc"
expect_block ".eslintrc.json"          "web/.eslintrc.json"
expect_block "tsconfig.json"           "tsconfig.json"
expect_block "tsconfig.app.json"       "apps/web/tsconfig.app.json"
expect_allow "main.dart"               "lib/main.dart"
expect_allow "component.ts"            "src/app/app.component.ts"
expect_allow "package.json"            "package.json"
expect_allow "tsconfig lookalike"      "src/not-tsconfig.md"

echo "--- T5: degenerate input allowed silently ---"
out=$(printf '' | bash "$HOOK" 2>/dev/null || true)
[ -z "$out" ] && assert "empty stdin allowed" pass || assert "empty stdin allowed" fail
out=$(printf '{"tool_use":{"input":{}}}' | bash "$HOOK" 2>/dev/null || true)
[ -z "$out" ] && assert "missing file_path allowed" pass || assert "missing file_path allowed" fail

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
