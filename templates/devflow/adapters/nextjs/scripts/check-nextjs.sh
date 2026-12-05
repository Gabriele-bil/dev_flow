#!/usr/bin/env bash
# check-nextjs.sh — Wrapper running all Next.js adapter deterministic check scripts
# Supports --rule <skill> and --warn.
# Exit: 0 = clean (or --warn), 1 = violations found, 2 = usage error
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COMMON_STYLES="$ADAPTER_DIR/../common/scripts/check-hardcoded-styles.sh"

usage() {
  cat <<'EOF'
Usage: check-nextjs.sh [--rule <skill-name>] [--warn] [path ...]
Rules: nextjs-architecture, nextjs-components, nextjs-metadata, nextjs-performance,
       nextjs-state, nextjs-ui, all (default)
EOF
}

RULE="all"
WARN_ONLY=0
PATHS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --rule) [ $# -ge 2 ] || exit 2; RULE="$2"; shift 2 ;;
    --warn) WARN_ONLY=1; shift ;;
    *) PATHS+=("$1"); shift ;;
  esac
done
[ ${#PATHS[@]} -gt 0 ] || PATHS=(".")

run_check() {
  local label="$1" script="$2"
  shift 2
  [ -x "$script" ] || return 0
  local out rc=0
  out=$(bash "$script" "$@" 2>&1) || rc=$?
  if [ "$rc" -ne 0 ]; then
    echo "[$label]"
    printf '%s\n' "$out"
    return 1
  fi
  return 0
}

FAIL=0
case "$RULE" in
  nextjs-architecture|nextjs-components)
    run_check "$RULE" "$SCRIPT_DIR/check-boundaries.sh" "${PATHS[@]}" || FAIL=1 ;;
  nextjs-metadata)
    run_check "nextjs-metadata" "$ADAPTER_DIR/skills/nextjs-metadata/scripts/check-metadata.sh" "${PATHS[@]}" || FAIL=1 ;;
  nextjs-performance)
    run_check "nextjs-performance" "$ADAPTER_DIR/skills/nextjs-performance/scripts/check-performance.sh" "${PATHS[@]}" || FAIL=1 ;;
  nextjs-state)
    run_check "nextjs-state" "$ADAPTER_DIR/skills/nextjs-state/scripts/check-stores.sh" "${PATHS[@]}" || FAIL=1 ;;
  nextjs-ui)
    run_check "nextjs-ui" "$COMMON_STYLES" --stack nextjs "${PATHS[@]}" || FAIL=1 ;;
  all)
    run_check "nextjs-architecture" "$SCRIPT_DIR/check-boundaries.sh" "${PATHS[@]}" || FAIL=1
    run_check "nextjs-metadata" "$ADAPTER_DIR/skills/nextjs-metadata/scripts/check-metadata.sh" "${PATHS[@]}" || FAIL=1
    run_check "nextjs-performance" "$ADAPTER_DIR/skills/nextjs-performance/scripts/check-performance.sh" "${PATHS[@]}" || FAIL=1
    run_check "nextjs-state" "$ADAPTER_DIR/skills/nextjs-state/scripts/check-stores.sh" "${PATHS[@]}" || FAIL=1
    run_check "nextjs-ui" "$COMMON_STYLES" --stack nextjs "${PATHS[@]}" || FAIL=1
    ;;
  *) echo "ERROR: unknown rule '$RULE'" >&2; exit 2 ;;
esac

if [ "$FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
