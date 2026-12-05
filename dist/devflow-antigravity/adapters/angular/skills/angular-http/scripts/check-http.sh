#!/usr/bin/env bash
# check-http.sh — Flag HttpClient / httpResource / .subscribe() inside components or pages
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-http.sh [path ...]
Flags HttpClient injection, httpResource(), or unmanaged .subscribe() inside *.component.ts or page.ts files.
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.component.ts' -o -name 'page.ts' -o -name '*.page.ts' \) ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '\bHttpClient\b|\bhttpResource\s*\(|\.subscribe\s*\(' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — keep HttpClient/httpResource/.subscribe() in service.ts or store, not in components#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
