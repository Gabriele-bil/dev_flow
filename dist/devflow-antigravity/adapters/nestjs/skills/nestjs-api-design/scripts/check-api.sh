#!/usr/bin/env bash
# check-api.sh — Check NestJS controllers for Swagger docs and raw entity leaks
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-api.sh [path ...]
Checks *.controller.ts files for Swagger decorators (@ApiOperation / @ApiResponse) and raw ORM Entity return types.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.controller.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    [[ "$f" == *health.controller.ts ]] && continue
    if grep -qE '@Controller\(' "$f" && ! grep -qE '@Api(Operation|Response|Tags)\(' "$f"; then
      echo "$f:1: controller missing Swagger OpenAPI decorators (@ApiTags/@ApiOperation/@ApiResponse)"
      VIOL=1
    fi
    rm=$(grep -nE 'Promise<[A-Za-z0-9_]*Entity(\[\])?>' "$f" 2>/dev/null || true)
    if [[ -n "$rm" ]]; then
      printf '%s\n' "$rm" | sed "s#^#${f}:#; s#\$# — controller must return Response DTO, not raw Entity#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
