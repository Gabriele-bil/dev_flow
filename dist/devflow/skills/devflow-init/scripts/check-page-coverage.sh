#!/usr/bin/env bash
# check-page-coverage.sh — Verify devflow/design/pages.md ↔ tasks ↔ project-blueprint.md page coverage (ADR 0050)
# Exit: 0 = every page owned by ≥1 task and listed in Page Coverage, 1 = coverage gaps, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage: check-page-coverage.sh [pages.md] [project-blueprint.md]
Defaults: devflow/design/pages.md devflow/plans/project-blueprint.md
Checks, one line per gap:
  - every `## P-NN` section has an index-table row, and every row has a section
  - every index row has ≥1 TASK-NNN in its last (Tasks) column
  - every page appears in the blueprint `## Page Coverage` table with ≥1 TASK-NNN
USAGE
}

case "${1:-}" in -h|--help) usage; exit 0 ;; esac
PAGES="${1:-devflow/design/pages.md}"
BLUEPRINT="${2:-devflow/plans/project-blueprint.md}"
[ -f "$PAGES" ] || { echo "ERROR: $PAGES not found" >&2; exit 2; }
[ -f "$BLUEPRINT" ] || { echo "ERROR: $BLUEPRINT not found" >&2; exit 2; }

# Index rows: | P-NN | ... | Tasks |
rows=$(awk -F'|' '$2 ~ /^[[:space:]]*P-[0-9]+[[:space:]]*$/ { id=$2; gsub(/[[:space:]]/, "", id); print id "\t" $(NF-1) }' "$PAGES")
sections=$(grep -oE '^## P-[0-9]+' "$PAGES" | sed 's/^## //' | sort -u || true)
row_ids=$(printf '%s\n' "$rows" | cut -f1 | sed '/^$/d' | sort -u)
coverage=$(awk '/^## Page Coverage/ { on = 1; next } /^## / { on = 0 } on' "$BLUEPRINT")

GAPS=0
gap() { echo "$1"; GAPS=$((GAPS + 1)); }

[ -n "$row_ids$sections" ] || { echo "ERROR: no P-NN pages in $PAGES" >&2; exit 2; }
[ -n "$coverage" ] || gap "$BLUEPRINT: missing '## Page Coverage' section"

for id in $sections; do
  grep -qx "$id" <<< "$row_ids" || gap "$PAGES: $id has a section but no index row"
done
for id in $row_ids; do
  grep -qx "$id" <<< "$sections" || gap "$PAGES: $id has an index row but no '## $id' section"
  tasks=$(printf '%s\n' "$rows" | awk -F'\t' -v id="$id" '$1 == id { print $2 }')
  grep -qE 'TASK-[0-9]+' <<< "$tasks" || gap "$PAGES: $id has no owning TASK-NNN"
  if [ -n "$coverage" ]; then
    line=$(grep -E "^\|[[:space:]]*$id([^0-9]|$)" <<< "$coverage" || true)
    grep -qE 'TASK-[0-9]+' <<< "$line" \
      || gap "$BLUEPRINT: $id missing from Page Coverage (or no TASK-NNN)"
  fi
done

if [ "$GAPS" -eq 0 ]; then
  echo "page coverage: $(printf '%s\n' "$row_ids" | wc -l | tr -d ' ') page(s) covered"
  exit 0
fi
echo "page coverage: $GAPS gap(s)"
exit 1
