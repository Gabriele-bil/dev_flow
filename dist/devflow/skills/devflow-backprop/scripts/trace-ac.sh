#!/usr/bin/env bash
# trace-ac.sh — Trace a failing test/file back to AC-N and UC-N in plan.md
# Usage: bash trace-ac.sh <test-name-or-file> [plan.md]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: trace-ac.sh <test-name-or-file> [path/to/plan.md]
Searches plan.md ## Traceability and ## File List for matching entries and prints linked UC/AC rows.
Exit: 0 = match found, 1 = no match, 2 = usage error
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

QUERY="$1"
PLAN="${2:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"

if [ -z "$PLAN" ] && [ -f "$DEVFLOW_STATE" ]; then
  FEAT=$(bash "$DEVFLOW_STATE" resolve 2>/dev/null || true)
  [ -n "$FEAT" ] && PLAN="devflow/features/$FEAT/plan.md"
fi
[ -n "$PLAN" ] && [ -f "$PLAN" ] || { echo "ERROR: plan.md not found" >&2; exit 2; }

TRACE=$(awk '/^## Traceability/{on=1; next} on && /^## /{exit} on{print}' "$PLAN")
HITS=$(printf '%s\n' "$TRACE" | grep -iF "$QUERY" || true)

# Also check if query appears in a File List entry's Test/heading and map its contract/file
if [ -z "$HITS" ]; then
  MATCH_FILES=$(awk -v q="$QUERY" '
    /^### [0-9]+\./ { cur=$0 }
    index(tolower($0), tolower(q)) && cur != "" { print cur }
  ' "$PLAN" | grep -oE '`[^`]+`' | tr -d '`' | sort -u || true)
  if [ -n "$MATCH_FILES" ]; then
    while IFS= read -r mf; do
      [ -n "$mf" ] || continue
      HITS="${HITS}$(printf '%s\n' "$TRACE" | grep -F "$mf" || true)"$'\n'
    done <<< "$MATCH_FILES"
  fi
fi

HITS=$(printf '%s' "$HITS" | sed '/^[[:space:]]*$/d' | sort -u)
if [ -z "$HITS" ]; then
  echo "No Traceability match for '$QUERY' in $PLAN"
  exit 1
fi
printf '%s\n' "$HITS"
exit 0
