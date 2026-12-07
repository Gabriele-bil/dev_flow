#!/usr/bin/env bash
# next-adr-number.sh — Compute next zero-padded ADR-NNN (and optional file path)
# Usage: bash next-adr-number.sh [adr-dir] [title-slug]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: next-adr-number.sh [adr-dir] [title-slug]
Scans <adr-dir> (default: devflow/adr) for ADR-NNN-*.md and prints next NNN (or full path if slug passed).
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

DIR="${1:-devflow/adr}"
SLUG="${2:-}"
MAX=0

if [ -d "$DIR" ]; then
  for f in "$DIR"/ADR-[0-9][0-9][0-9]-*.md "$DIR"/[0-9][0-9][0-9][0-9]-*.md; do
    [ -f "$f" ] || continue
    base=$(basename "$f")
    num=$(printf '%s' "$base" | grep -oE '[0-9]{3,4}' | head -1 || true)
    [ -n "$num" ] || continue
    val=$((10#$num))
    [ "$val" -gt "$MAX" ] && MAX="$val"
  done
fi

NEXT=$(printf '%03d' $((MAX + 1)))
if [ -n "$SLUG" ]; then
  CLEAN_SLUG=$(printf '%s' "$SLUG" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//')
  echo "$DIR/ADR-${NEXT}-${CLEAN_SLUG}.md"
else
  echo "$NEXT"
fi
