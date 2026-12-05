#!/usr/bin/env bash
# ac-coverage.sh — Check that every active AC-N in task.md appears in test files
# Exit: 0 = all ACs covered, 1 = uncovered ACs found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: ac-coverage.sh <path/to/task.md> [search-root]
Extracts active AC-N from task.md and checks test/spec files under search-root (default: .).
Prints uncovered AC-N lines and exits 1 if any remain uncovered.
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

TASK="$1"
ROOT="${2:-.}"
[ -f "$TASK" ] || { echo "ERROR: task.md not found: $TASK" >&2; exit 2; }
[ -d "$ROOT" ] || { echo "ERROR: directory not found: $ROOT" >&2; exit 2; }

TEST_FILES=$(find "$ROOT" -type f \( -name '*test*' -o -name '*spec*' \) ! -path '*/node_modules/*' ! -path '*/.git/*' ! -path '*/devflow/*' 2>/dev/null || true)

UNCOVERED=0
while IFS= read -r ac; do
  [ -n "$ac" ] || continue
  FOUND=0
  if [ -n "$TEST_FILES" ]; then
    while IFS= read -r tf; do
      if grep -qE "\b${ac}\b" "$tf" 2>/dev/null; then
        FOUND=1
        break
      fi
    done <<< "$TEST_FILES"
  fi
  if [ "$FOUND" -eq 0 ]; then
    echo "UNCOVERED: $ac"
    UNCOVERED=$((UNCOVERED + 1))
  fi
done < <(grep -E '^- \[[ x~]\] \*\*AC-[0-9]+' "$TASK" | grep -vE '\[(wont|retired)\]' | grep -oE 'AC-[0-9]+' | sort -u || true)

[ "$UNCOVERED" -eq 0 ] && exit 0 || exit 1
