#!/usr/bin/env bash
# run-tests.sh — Execute Angular Vitest suite non-interactively
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: run-tests.sh [--coverage] [-- extra args]
Runs pnpm run test -- --watch=false (adding --coverage if requested).
EOF
}

COV=""
EXTRA=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --coverage) COV="--coverage"; shift ;;
    --) shift; EXTRA+=("$@"); break ;;
    *) EXTRA+=("$1"); shift ;;
  esac
done

exec pnpm run test -- --watch=false ${COV:+$COV} "${EXTRA[@]}"
