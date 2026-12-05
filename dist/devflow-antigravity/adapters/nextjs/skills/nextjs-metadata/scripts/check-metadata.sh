#!/usr/bin/env bash
# check-metadata.sh — Check Next.js App Router pages for Metadata API and robots/sitemap
# Exit: 0 = clean, 1 = missing metadata/robots/sitemap, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-metadata.sh [path ...]
Checks non-private app/**/page.tsx routes for metadata/generateMetadata exports
and flags missing app/robots.ts or app/sitemap.ts when app/layout.tsx exists.
EOF
}

PATHS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) PATHS+=("$1"); shift ;;
  esac
done
[ ${#PATHS[@]} -gt 0 ] || PATHS=(".")

ROOT="${PATHS[0]}"
APP_DIR=""
if [[ -d "$ROOT/app" ]]; then
  APP_DIR="$ROOT/app"
elif [[ "$(basename "$ROOT")" == "app" ]]; then
  APP_DIR="$ROOT"
fi
[ -n "$APP_DIR" ] || exit 0

VIOL=0
if [[ -f "$APP_DIR/layout.tsx" || -f "$APP_DIR/layout.ts" ]]; then
  [ -f "$APP_DIR/robots.ts" ] || [ -f "$APP_DIR/robots.tsx" ] || { echo "$APP_DIR:1: missing robots.ts at app/ root"; VIOL=1; }
  [ -f "$APP_DIR/sitemap.ts" ] || [ -f "$APP_DIR/sitemap.tsx" ] || { echo "$APP_DIR:1: missing sitemap.ts at app/ root"; VIOL=1; }
fi

PAGES=$(find "$APP_DIR" -type f -name 'page.tsx' ! -path '*/(app)/*' ! -path '*/api/*' 2>/dev/null || true)
if [[ -n "$PAGES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if ! grep -qE 'export[[:space:]]+(const[[:space:]]+metadata|async[[:space:]]+function[[:space:]]+generateMetadata|function[[:space:]]+generateMetadata)\b' "$f"; then
      echo "$f:1: page.tsx missing metadata or generateMetadata export"
      VIOL=1
    fi
  done <<< "$PAGES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
