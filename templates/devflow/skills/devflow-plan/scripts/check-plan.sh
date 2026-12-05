#!/usr/bin/env bash
# check-plan.sh — Deterministic structural lint for plan.md
# Exit: 0 = ok, 1 = violations found, 2 = usage/file error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-plan.sh <path/to/plan.md>
Checks: Complexity in frontmatter, every active AC from sibling task.md in ## Traceability,
every File List path exists or is marked new/create, and slices declared when File List > 5 files.
Exit: 0 = clean, 1 = violations, 2 = usage error
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

PLAN="$1"
[ -f "$PLAN" ] || { echo "ERROR: file not found: $PLAN" >&2; exit 2; }
PLAN_DIR=$(dirname "$PLAN")
TASK="$PLAN_DIR/task.md"

VIOLATIONS=0
report() {
  echo "$PLAN:$1: $2"
  VIOLATIONS=$((VIOLATIONS + 1))
}

# 1. **Complexity:** in header
if ! grep -qE '^\*\*Complexity:\*\*[[:space:]]*[0-9]+.*\((quick|standard|thorough)\)' "$PLAN"; then
  report 1 "missing '**Complexity:** N (quick|standard|thorough)' in header"
fi

# 1b. **Architecture impact** declared (none or affected ARCHITECTURE.md sections)
if ! grep -qiE '^## Architecture impact|\*\*Architecture impact:\*\*' "$PLAN"; then
  report 1 "missing '## Architecture impact' section (declare 'none' or affected ARCHITECTURE.md sections)"
fi

# 2. Check all active AC-N from task.md appear in ## Traceability
if [ -f "$TASK" ]; then
  TRACE=$(awk '/^## Traceability/{on=1; next} on && /^## /{exit} on{print}' "$PLAN")
  while IFS= read -r ac; do
    [ -n "$ac" ] || continue
    if ! grep -qE "\b${ac}\b" <<< "$TRACE"; then
      report 1 "missing $ac from task.md in ## Traceability"
    fi
  done < <(grep -E '^- \[[ x~]\] \*\*AC-[0-9]+' "$TASK" | grep -vE '\[(wont|retired)\]' | grep -oE 'AC-[0-9]+' | sort -u || true)
fi

# 3. File List entries: path exists or marked new/create; slices declared when >5 entries
FILE_COUNT=0
SLICE_COUNT=$(grep -cE '^\*\*Slice [0-9]+' "$PLAN" 2>/dev/null || true)
SLICE_COUNT=$(printf '%s' "$SLICE_COUNT" | tr -d '[:space:]')
while IFS= read -r entry; do
  [ -n "$entry" ] || continue
  FILE_COUNT=$((FILE_COUNT + 1))
  lnum=${entry%%:*}
  rest=${entry#*:}
  fpath=$(printf '%s' "$rest" | grep -oE '`[^`]+`' | head -1 | tr -d '`' || true)
  if [ -n "$fpath" ] && [ ! -e "$fpath" ]; then
    if ! grep -qiE '\b(new|create)\b' <<< "$rest"; then
      report "$lnum" "File List path '$fpath' does not exist and is not marked new/create"
    fi
  fi
done < <(grep -nE '^### [0-9]+\.' "$PLAN" || true)

if [ "$FILE_COUNT" -eq 0 ]; then
  report 1 "File List has 0 numbered entries (### 001. ...)"
elif [ "$FILE_COUNT" -gt 5 ] && [ "${SLICE_COUNT:-0}" -eq 0 ]; then
  report 1 "File List has $FILE_COUNT files (>5) without vertical '**Slice N — ...**' headings"
fi

[ "$VIOLATIONS" -eq 0 ] && exit 0 || exit 1
