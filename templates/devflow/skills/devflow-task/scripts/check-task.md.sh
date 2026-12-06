#!/usr/bin/env bash
# check-task.md.sh — Deterministic structural lint for task.md
# Exit: 0 = ok, 1 = violations found, 2 = usage/file error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-task.md.sh <path/to/task.md>
Checks required sections, Connextra user story, UC numbering, single-When BDD ACs, and ID continuity.
Exit: 0 = clean, 1 = violations, 2 = usage error
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

FILE="$1"
[ -f "$FILE" ] || { echo "ERROR: file not found: $FILE" >&2; exit 2; }

VIOLATIONS=0
fail_msg() {
  echo "$FILE:1: $1"
  VIOLATIONS=$((VIOLATIONS + 1))
}

# Required sections
for sec in "## Goal & Value" "## User Story" "## Use Cases & Scenarios" "## Acceptance Criteria" "## Scope Boundaries" "## Assumptions & Risks"; do
  grep -qF "$sec" "$FILE" || fail_msg "missing required section '$sec'"
done

# Connextra User Story check
STORY_SEC=$(awk '/^## User Story/{on=1; next} on && /^## /{exit} on{print}' "$FILE")
for token in "As a" "I want to" "So that"; do
  grep -qE "\*\*${token}\*\*|^${token} " <<< "$STORY_SEC" || fail_msg "User Story missing Connextra clause '$token'"
done

# UC numbering continuity (UC-1, UC-2, ...)
UC_NUMS=$(grep -oE '^### UC-[0-9]+' "$FILE" | sed 's/^### UC-//' || true)
if [ -z "$UC_NUMS" ]; then
  fail_msg "no numbered '### UC-N' headings found"
else
  EXPECTED=1
  for n in $UC_NUMS; do
    if [ "$n" -ne "$EXPECTED" ]; then
      fail_msg "UC numbering gap/order: expected UC-$EXPECTED, got UC-$n"
      break
    fi
    EXPECTED=$((EXPECTED + 1))
  done
fi

# AC lines: check continuity + single WHEN per AC scenario
AC_LINES=$(grep -nE '^- \[[ x~]\] \*\*AC-[0-9]+' "$FILE" || true)
if [ -z "$AC_LINES" ]; then
  fail_msg "no BDD acceptance criteria lines (- [ ] **AC-N...) found"
else
  EXPECTED=1
  while IFS= read -r line; do
    lnum=${line%%:*}
    rest=${line#*:}
    acn=$(printf '%s' "$rest" | sed -E 's/^- \[[ x~]\] \*\*AC-([0-9]+).*/\1/')
    if [ "$acn" -ne "$EXPECTED" ]; then
      echo "$FILE:$lnum: AC numbering gap/order: expected AC-$EXPECTED, got AC-$acn"
      VIOLATIONS=$((VIOLATIONS + 1))
    fi
    EXPECTED=$((EXPECTED + 1))
    if ! grep -qE '\[wont\]|\[retired\]' <<< "$rest"; then
      WHEN_CNT=$(grep -oE '\bWHEN\b' <<< "$rest" | wc -l | tr -d ' ')
      if [ "$WHEN_CNT" -ne 1 ]; then
        echo "$FILE:$lnum: AC-$acn must have exactly one WHEN (found $WHEN_CNT)"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
      if ! grep -qE '\bGIVEN\b' <<< "$rest" || ! grep -qE '\bTHEN\b' <<< "$rest"; then
        echo "$FILE:$lnum: AC-$acn missing GIVEN or THEN"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
      if ! grep -qE '\[(e2e|api|unit)\]' <<< "$rest"; then
        echo "$FILE:$lnum: AC-$acn missing verification tag ([e2e], [api], or [unit])"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
    fi
  done <<< "$AC_LINES"
fi

[ "$VIOLATIONS" -eq 0 ] && exit 0 || exit 1
