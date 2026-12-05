#!/usr/bin/env bash
# check-legacy-animations.sh — Flag deprecated @angular/animations imports and legacy trigger APIs
# Exit: 0 = clean, 1 = deprecated animation usage found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-legacy-animations.sh [path ...]
Checks .ts files for deprecated @angular/animations imports, BrowserAnimationsModule, provideAnimations*, and trigger(.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE "from '@angular/animations|from \"@angular/animations|\bBrowserAnimationsModule\b|\bprovideAnimations(Async)?\(|\btrigger\(" "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — deprecated @angular/animations API (use native CSS + animate.enter/animate.leave)#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
