#!/usr/bin/env bash
# check-stores.sh — Flag multi-property Zustand selectors returning plain objects without useShallow
# Exit: 0 = clean, 1 = selector re-render risk found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-stores.sh [path ...]
Flags use*Store((s) => ({ ... })) object selectors that omit useShallow.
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
    m=$(grep -nE 'use[A-Z][A-Za-z0-9]*Store[[:space:]]*\(.*=>[[:space:]]*\(\{' "$f" 2>/dev/null | grep -vF 'useShallow' || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — wrap object selector in useShallow() to prevent re-render loops#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
