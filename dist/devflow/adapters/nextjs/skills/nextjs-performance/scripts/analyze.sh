#!/usr/bin/env bash
# analyze.sh — Run Next.js Turbopack bundle analyzer non-interactively
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: analyze.sh [--dry-run] [-- extra args]
Runs `pnpm exec next analyze`.
EOF
}

DRY_RUN=0
EXTRA=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --) shift; EXTRA+=("$@"); break ;;
    *) EXTRA+=("$1"); shift ;;
  esac
done

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "pnpm exec next analyze${EXTRA:+ ${EXTRA[*]}}"
  exit 0
fi
exec pnpm exec next analyze "${EXTRA[@]}"
