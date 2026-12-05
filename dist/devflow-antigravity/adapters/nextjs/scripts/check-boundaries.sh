#!/usr/bin/env bash
# check-boundaries.sh — Enforce Next.js App Router server/client boundary placement
# Exit: 0 = clean, 1 = boundary violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-boundaries.sh [path ...]
Checks that root/segment layout.tsx and page.tsx do not put 'use client' at top level,
and 'use client' files do not import server-only modules (server-only, next/headers, fs, prisma).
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.tsx' -o -name '*.ts' \) \
  ! -path '*/node_modules/*' ! -path '*/.next/*' ! -path '*/dist/*' ! -name '*.test.*' 2>/dev/null || true)

VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    bn=$(basename "$f")
    has_uc=0
    head -n 5 "$f" 2>/dev/null | grep -qE "^['\"]use client['\"]" && has_uc=1
    if [[ "$has_uc" -eq 1 && ( "$bn" == "layout.tsx" || "$bn" == "page.tsx" ) ]]; then
      echo "$f:1: '$bn' must remain a Server Component — push 'use client' down to interactive leaf children"
      VIOL=1
    fi
    if [[ "$has_uc" -eq 1 ]]; then
      sm=$(grep -nE "from[[:space:]]+['\"](server-only|next/headers|node:fs|fs|@/lib/prisma)['\"]" "$f" 2>/dev/null || true)
      if [[ -n "$sm" ]]; then
        printf '%s\n' "$sm" | sed "s#^#${f}:#; s#\$# — server-only import forbidden inside 'use client' file#"
        VIOL=1
      fi
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
