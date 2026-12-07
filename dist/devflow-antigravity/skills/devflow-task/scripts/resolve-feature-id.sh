#!/usr/bin/env bash
# resolve-feature-id.sh — Resolve next NNN feature number, slug, and branch name
# Usage: bash resolve-feature-id.sh [--type feat|fix|chore|doc|perf] <description-or-slug>
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: resolve-feature-id.sh [--type <feat|fix|chore|doc|perf>] <slug-or-idea>
Prints three lines: NNN=<nnn>, SLUG=<slug>, BRANCH=<type>/<nnn>_<slug>
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

TYPE="feat"
TEXT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --type) TYPE="$2"; shift 2 ;;
    -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
    *) TEXT="$TEXT $1"; shift ;;
  esac
done
TEXT="$(printf '%s' "$TEXT" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//')"
[ -n "$TEXT" ] || { echo "ERROR: description or slug required" >&2; exit 2; }

NNN=""
if [ -f .devflow-state.json ] && command -v jq >/dev/null 2>&1; then
  NNN=$(jq -r '.next_feature_number // empty' .devflow-state.json 2>/dev/null || true)
fi

if [ -z "$NNN" ]; then
  MAX=0
  if [ -d devflow/features ]; then
    for d in devflow/features/[0-9][0-9][0-9]_*; do
      [ -d "$d" ] || continue
      p=$(basename "$d" | cut -d_ -f1)
      val=$((10#$p))
      [ "$val" -gt "$MAX" ] && MAX="$val"
    done
  fi
  NNN=$(printf '%03d' $((MAX + 1)))
else
  NNN=$(printf '%03d' $((10#$NNN)))
fi

SLUG=$(printf '%s' "$TEXT" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | awk -F- '{out=""; for(i=1;i<=NF && i<=3;i++){out=(out==""?$i:out"-"$i)} print out}')
[ -n "$SLUG" ] || SLUG="feature"

echo "NNN=$NNN"
echo "SLUG=$SLUG"
echo "BRANCH=${TYPE}/${NNN}_${SLUG}"
