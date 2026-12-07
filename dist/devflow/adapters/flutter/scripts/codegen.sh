#!/usr/bin/env bash
# codegen.sh — Run Dart build_runner codegen (--delete-conflicting-outputs)
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: codegen.sh [--watch] [--dry-run]
Runs `dart run build_runner build --delete-conflicting-outputs` (or watch with --watch).
EOF
}

WATCH=0
DRY_RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --watch) WATCH=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "ERROR: unknown argument '$1'" >&2; exit 2 ;;
  esac
done

SUBCMD="build"
[ "$WATCH" -eq 1 ] && SUBCMD="watch"

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "dart run build_runner $SUBCMD --delete-conflicting-outputs"
  exit 0
fi

command -v dart >/dev/null 2>&1 || { echo "ERROR: dart not installed" >&2; exit 2; }
exec dart run build_runner "$SUBCMD" --delete-conflicting-outputs
