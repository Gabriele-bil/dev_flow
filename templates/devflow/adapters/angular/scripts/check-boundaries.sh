#!/usr/bin/env bash
# check-boundaries.sh — Check Angular architectural boundaries & forbidden @ngrx/store usage
# Exit: 0 = clean, 1 = boundary or @ngrx/store violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-boundaries.sh [path ...]
Checks TypeScript files for forbidden @ngrx/store imports and cross-page imports under src/app/pages/<page>/.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE "@ngrx/(store|effects|component-store)\b" "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — forbidden @ngrx/store/effects import (use @ngrx/signals signalStore)#"
      VIOL=1
    fi
    # Cross-feature import inside src/app/pages/<feature>/ -> importing ../<other-page>
    if [[ "$f" =~ /pages/([^/]+)/ ]]; then
      PAGE="${BASH_REMATCH[1]}"
      cm=$(grep -nE "from ['\"].*/pages/[^/'\"]+" "$f" 2>/dev/null | grep -vE "/pages/${PAGE}/" || true)
      if [[ -n "$cm" ]]; then
        printf '%s\n' "$cm" | sed "s#^#${f}:#; s#\$# — cross-page import from page '$PAGE' (promote shared code to shared/ or core/)#"
        VIOL=1
      fi
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
