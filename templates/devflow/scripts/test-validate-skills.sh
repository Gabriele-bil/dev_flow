#!/usr/bin/env bash
# test-validate-skills.sh — Agent Skills spec limits in validate-skills.sh:
# name ≤ 64 and equal to its folder, description ≤ 1024 chars without < or >
# (folded blocks included), frontmatter keys limited to the allowlist.
# Usage: bash templates/devflow/scripts/test-validate-skills.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VALIDATOR="$SCRIPT_DIR/validate-skills.sh"

PASS=0
FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/plugin/scripts"
cp "$VALIDATOR" "$T/plugin/scripts/validate-skills.sh"

# skill <folder> <frontmatter...> — a core skill with every required section
skill() {
  local dir="$T/plugin/skills/$1"; shift
  mkdir -p "$dir"
  {
    echo "---"
    printf '%s\n' "$@"
    echo "---"
    printf '\n## Purpose\n\nDoes a thing.\n\n## Core Principles\n\n- **Ethos** — test fixture.\n\n## Workflow\n\n1. Step.\n\n## Anti-Patterns\n\n- None.\n\n## I/O Reference\n\n| Reads | — |\n'
  } > "$dir/SKILL.md"
}

run() { (cd "$T/plugin" && bash scripts/validate-skills.sh 2>&1); }
expect() {
  local label="$1" want="$2" out="$3"
  if grep -qF -- "$want" <<<"$out"; then pass "$label"; else fail "$label" "'$want' not in output"; fi
}
expect_not() {
  local label="$1" unwanted="$2" out="$3"
  if grep -qF -- "$unwanted" <<<"$out"; then fail "$label" "'$unwanted' found"; else pass "$label"; fi
}

echo "── validate-skills.sh (Agent Skills spec limits) ───────"

LONG=$(printf 'x%.0s' $(seq 1 1030))
skill good-skill "name: good-skill" "description: Checks things. Use when a test needs a valid skill."
skill folded "name: folded" "description: >-" "  Checks folded descriptions across" "  lines. Use when testing."
skill wrong-folder "name: other-name" "description: Checks names. Use when testing."
skill too-long "name: too-long" "description: Checks length $LONG. Use when testing."
skill angle "name: angle" "description: Checks <tags> in text. Use when testing."
skill folded-angle "name: folded-angle" "description: >-" "  Checks a <tag> hidden" "  in a folded block. Use when testing."
skill typo "name: typo" "description: Checks keys. Use when testing." "disable-model-invokation: true"
skill claude-keys "name: claude-keys" "description: Checks keys. Use when testing." "argument-hint: '[x]'" "disable-model-invocation: true" "effort: low" "allowed-tools: Read"

OUT=$(run)
expect_not "valid skill passes"                 "✗ skills/good-skill/SKILL.md" "$OUT"
expect_not "folded description accepted"        "✗ skills/folded/SKILL.md" "$OUT"
expect "name must match its folder"             "frontmatter 'name' (other-name) differs from its folder (wrong-folder)" "$OUT"
expect "description over 1024 chars"            "chars (spec max 1024)" "$OUT"
expect "description with < or >"                "contains < or >" "$OUT"
n_angle=$(grep -c "contains < or >" <<<"$OUT")
[ "$n_angle" -eq 2 ] && pass "< > caught in folded block too" || fail "< > caught in folded block too" "got $n_angle"
expect "unknown key (typo) rejected"            "frontmatter key 'disable-model-invokation'" "$OUT"
expect_not "Claude Code keys accepted"          "frontmatter key 'argument-hint'" "$OUT"
expect_not "effort/allowed-tools accepted"      "✗ skills/claude-keys/SKILL.md" "$OUT"

skill long-name "name: $(printf 'a%.0s' $(seq 1 70))" "description: Checks. Use when testing."
OUT=$(run)
expect "name over 64 chars"                     "chars (spec max 64)" "$OUT"

# Connector contract: a ~~category needs Standalone + If-connected lines
skill uses-tracker "name: uses-tracker" "description: Checks connectors. Use when testing."
printf '\nImports from ~~tracker when available.\n' >> "$T/plugin/skills/uses-tracker/SKILL.md"
OUT=$(run)
expect "~~tracker without Standalone line fails"  "has no **Standalone:** line" "$OUT"
expect "~~tracker without If-connected line fails" "has no **If ~~tracker connected:** line" "$OUT"
printf '**Standalone:** asks.\n**If ~~tracker connected:** fetches.\n' >> "$T/plugin/skills/uses-tracker/SKILL.md"
OUT=$(run)
expect_not "contract lines satisfy the check" "✗ skills/uses-tracker/SKILL.md" "$OUT"

# Body size guardrail (T1, --strict): warn > 14 KB, error > 20 KB for core skills
skill big-body "name: big-body" "description: Checks size. Use when testing."
printf '%s\n' "$(head -c 15000 /dev/zero | tr '\0' 'x')" >> "$T/plugin/skills/big-body/SKILL.md"
OUT=$(cd "$T/plugin" && bash scripts/validate-skills.sh --strict 2>&1)
expect "core body > 14 KB warns"                "(>14,000)" "$OUT"
printf '%s\n' "$(head -c 6000 /dev/zero | tr '\0' 'y')" >> "$T/plugin/skills/big-body/SKILL.md"
OUT=$(cd "$T/plugin" && bash scripts/validate-skills.sh --strict 2>&1)
expect "core body > 20 KB fails"                "(>20,000)" "$OUT"

echo ""
echo "validate-skills: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
