#!/usr/bin/env bash
# check-routes.sh — Flag class-based Angular guards/resolvers and eager feature routes
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-routes.sh [path ...]
Flags class-based guards/resolvers (implements CanActivate/CanMatch/Resolve) and direct component: routes in *.routes.ts.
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.routes.ts' -o -name '*.guard.ts' -o -name '*.resolver.ts' \) ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE 'implements[[:space:]]+(CanActivate|CanDeactivate|CanMatch|Resolve)\b' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — use functional guards/resolvers (CanActivateFn, CanMatchFn, ResolveFn)#"
      VIOL=1
    fi
    if [[ "$f" == *.routes.ts ]]; then
      em=$(grep -nE '\bcomponent:[[:space:]]*[A-Z]' "$f" 2>/dev/null || true)
      if [[ -n "$em" ]]; then
        printf '%s\n' "$em" | sed "s#^#${f}:#; s#\$# — prefer lazy loadComponent/loadChildren on feature routes#"
        VIOL=1
      fi
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
