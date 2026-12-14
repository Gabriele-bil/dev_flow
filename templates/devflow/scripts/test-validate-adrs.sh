#!/usr/bin/env bash
# test-validate-adrs.sh — section rules of validate-adrs.sh: template order,
# unknown sections, optional "## Alternatives tried" accepted but never empty.
# Usage: bash templates/devflow/scripts/test-validate-adrs.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VALIDATOR="$SCRIPT_DIR/validate-adrs.sh"

PASS=0
FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

# adr <num> <sections...> — a valid header plus the given "## " sections
adr() {
  local num="$1"; shift
  {
    printf '# %s — Test\n\n- **Status:** Proposed\n- **Date:** 2026-12-14\n- **Area:** quality\n- **Deciders:** maintainers\n- **Supersedes:** —\n- **Evidence:** test\n- **Enforced by:** pending: test\n' "$num"
    for s in "$@"; do
      printf '\n## %s\n\n' "$s"
      [ "$s" = "Alternatives tried (empty)" ] || printf 'Body.\n'
    done
  } | sed 's/^## Alternatives tried (empty)$/## Alternatives tried/' > "$T/$num-test.md"
  printf '| [%s](%s-test.md) | Test | Proposed | 2026-12-14 | quality |\n' "$num" "$num" >> "$T/README.md"
}
run() { DEVFLOW_ADR_DIR="$T" bash "$VALIDATOR" 2>&1; }

echo "── validate-adrs.sh (sections) ─────────────────────────"

: > "$T/README.md"
adr 0001 "Context" "Options considered" "Alternatives tried" "Decision" "Consequences"
adr 0002 "Context" "Decision" "Options considered" "Consequences"
adr 0003 "Context" "Options considered" "Decision" "Consequences" "Notes"
adr 0004 "Context" "Options considered" "Alternatives tried (empty)" "Decision" "Consequences"
OUT=$(run)

grep -qF "✓ docs/adr/0001-test.md" <<<"$OUT" && pass "optional Alternatives tried in place is accepted" || fail "0001 accepted" "$OUT"
grep -qF "section '## Options considered' out of template order" <<<"$OUT" && pass "out-of-order section rejected" || fail "0002 order" "$OUT"
grep -qF "unknown section '## Notes'" <<<"$OUT" && pass "unknown section rejected" || fail "0003 unknown" "$OUT"
grep -qF "'## Alternatives tried' is empty" <<<"$OUT" && pass "empty Alternatives tried rejected" || fail "0004 empty" "$OUT"

echo ""
echo "validate-adrs: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
