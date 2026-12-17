#!/usr/bin/env bash
# check-threejs.sh — Wrapper running all three.js adapter deterministic check scripts
# Supports --rule <skill> and --warn.
# Exit: 0 = clean (or --warn), 1 = violations found, 2 = usage error
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COMMON_SCAN="$ADAPTER_DIR/../common/skills/common-threejs/scripts/scan-threejs.sh"

usage() {
  cat <<'USAGE'
Usage: check-threejs.sh [--rule <skill-name>] [--warn] [path ...]
Rules: common-threejs (removed/deprecated APIs, scan-threejs.sh),
       threejs-architecture (layer direction, check-layers.sh), all (default)
Path defaults to ./src.
USAGE
}

RULE="all"
WARN_ONLY=0
PATHS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --rule) [ $# -ge 2 ] || { usage >&2; exit 2; }; RULE="$2"; shift 2 ;;
    --warn) WARN_ONLY=1; shift ;;
    -*) echo "check-threejs.sh: unknown option $1" >&2; exit 2 ;;
    *) PATHS+=("$1"); shift ;;
  esac
done
[ ${#PATHS[@]} -gt 0 ] || PATHS=("src")

run_check() {
  local label="$1" script="$2"
  shift 2
  [ -f "$script" ] || return 0
  local out rc=0
  out=$(bash "$script" "$@" 2>&1) || rc=$?
  if [ "$rc" -eq 2 ]; then
    printf '%s\n' "$out" >&2
    exit 2
  fi
  if [ "$rc" -ne 0 ]; then
    echo "[$label]"
    printf '%s\n' "$out"
    return 1
  fi
  return 0
}

FAIL=0
case "$RULE" in
  common-threejs)
    run_check "common-threejs" "$COMMON_SCAN" "${PATHS[@]}" || FAIL=1 ;;
  threejs-architecture)
    run_check "threejs-architecture" "$SCRIPT_DIR/check-layers.sh" "${PATHS[@]}" || FAIL=1 ;;
  all)
    run_check "common-threejs" "$COMMON_SCAN" "${PATHS[@]}" || FAIL=1
    run_check "threejs-architecture" "$SCRIPT_DIR/check-layers.sh" "${PATHS[@]}" || FAIL=1
    ;;
  *) echo "ERROR: unknown rule '$RULE'" >&2; exit 2 ;;
esac

if [ "$FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
