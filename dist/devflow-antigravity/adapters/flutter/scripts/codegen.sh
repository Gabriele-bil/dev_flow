#!/usr/bin/env bash
# codegen.sh — Run Dart build_runner codegen (build, watch, or --only-check)
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: codegen.sh [--watch|--check] [--dry-run]
Runs `dart run build_runner build` (watch with --watch; --check = `build --only-check`, fails on stale output).
EOF
}

WATCH=0
CHECK=0
DRY_RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --watch) WATCH=1; shift ;;
    --check) CHECK=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "ERROR: unknown argument '$1'" >&2; exit 2 ;;
  esac
done

SUBCMD="build"
[ "$WATCH" -eq 1 ] && SUBCMD="watch"
EXTRA=()
[ "$CHECK" -eq 1 ] && EXTRA=(--only-check)

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "dart run build_runner $SUBCMD${EXTRA[*]:+ ${EXTRA[*]}}"
  exit 0
fi

command -v dart >/dev/null 2>&1 || { echo "ERROR: dart not installed" >&2; exit 2; }
exec dart run build_runner "$SUBCMD" ${EXTRA[@]+"${EXTRA[@]}"}
