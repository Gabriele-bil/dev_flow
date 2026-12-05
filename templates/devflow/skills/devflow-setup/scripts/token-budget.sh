#!/usr/bin/env bash
# token-budget.sh — Check word-count budgets for setup context files
# Exit: 0 = all within budget, 1 = one or more files over budget
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: token-budget.sh [project-root]
Checks word budgets: AGENTS.md <= 225, REGISTRY.md <= 450, docs/product.md <= 525, constitution.md <= 400.
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

ROOT="${1:-.}"
OVER=0

check_file() {
  local rel="$1" limit="$2"
  local path="$ROOT/$rel"
  if [ ! -f "$path" ]; then
    printf '%-18s  MISSING\n' "$rel"
    return 0
  fi
  local words
  words=$(wc -w < "$path" | tr -d ' ')
  if [ "$words" -gt "$limit" ]; then
    printf '%-18s  OVER   %s / %s words\n' "$rel" "$words" "$limit"
    OVER=$((OVER + 1))
  else
    printf '%-18s  OK     %s / %s words\n' "$rel" "$words" "$limit"
  fi
}

check_file "AGENTS.md" 225
check_file "REGISTRY.md" 450
check_file "docs/product.md" 525
check_file "constitution.md" 400

[ "$OVER" -eq 0 ] && exit 0 || exit 1
