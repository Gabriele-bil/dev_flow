#!/usr/bin/env bash
# check-bootstrap.sh — Verify NestJS graceful shutdown hooks in main.ts
# Exit: 0 = clean, 1 = missing enableShutdownHooks or manual SIGTERM handler found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-bootstrap.sh [path ...]
Checks main.ts files for app.enableShutdownHooks() and rejects manual process.on('SIGTERM'/'SIGINT') handlers.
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

MAINS=$(find "${PATHS[@]}" -type f -name 'main.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' 2>/dev/null || true)
VIOL=0
if [[ -n "$MAINS" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if ! grep -qF 'enableShutdownHooks' "$f"; then
      echo "$f:1: main.ts missing app.enableShutdownHooks() for graceful shutdown"
      VIOL=1
    fi
    sm=$(grep -nE "process\.on\(['\"]SIG(TERM|INT)['\"]" "$f" 2>/dev/null || true)
    if [[ -n "$sm" ]]; then
      printf '%s\n' "$sm" | sed "s#^#${f}:#; s#\$# — remove manual SIGTERM/SIGINT handler; use app.enableShutdownHooks()#"
      VIOL=1
    fi
  done <<< "$MAINS"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
