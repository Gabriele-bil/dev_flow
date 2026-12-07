#!/usr/bin/env bash
# check-performance.sh — Check Next.js UI for raw <img>, raw <script>, CDN font links, deprecated Image priority
# Exit: 0 = clean, 1 = performance anti-pattern found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-performance.sh [path ...]
Flags raw <img>, raw <script>, CDN font <link>, and deprecated priority prop on next/image <Image>.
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.tsx' -o -name '*.jsx' \) \
  ! -path '*/node_modules/*' ! -path '*/.next/*' ! -path '*/dist/*' ! -name '*.test.*' 2>/dev/null || true)

VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '<img\b|<script\b|<link[^>]+fonts\.(googleapis|gstatic)' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — use next/image, next/script, or next/font instead#"
      VIOL=1
    fi
    pm=$(grep -nE '<Image\b[^>]*\bpriority\b' "$f" 2>/dev/null || true)
    if [[ -n "$pm" ]]; then
      printf '%s\n' "$pm" | sed "s#^#${f}:#; s#\$# — next/image priority deprecated; use preload prop#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
