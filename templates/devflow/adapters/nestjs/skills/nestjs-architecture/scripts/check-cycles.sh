#!/usr/bin/env bash
# check-cycles.sh — Detect circular NestJS imports via madge (if available) or forwardRef signals
# Exit: 0 = clean, 1 = circular dependency / forwardRef found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-cycles.sh [path ...]
Runs `npx madge --circular` when madge is installed locally, and flags `forwardRef(` signals in .ts files.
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
VIOL=0
if [[ -x "$ROOT/node_modules/.bin/madge" ]]; then
  SRC_TARGET="$ROOT/src"
  [ -d "$SRC_TARGET" ] || SRC_TARGET="$ROOT"
  if ! "$ROOT/node_modules/.bin/madge" --circular --extensions ts "$SRC_TARGET" >/dev/null 2>&1; then
    echo "$SRC_TARGET: circular imports detected by madge"
    VIOL=1
  fi
fi

FILES=$(find "${PATHS[@]}" -type f -name '*.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '\bforwardRef\s*\(' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — forwardRef() indicates circular dependency; extract shared module or use events#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
