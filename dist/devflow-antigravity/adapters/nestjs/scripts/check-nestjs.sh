#!/usr/bin/env bash
# check-nestjs.sh — Wrapper running all NestJS adapter deterministic check scripts
# Supports --rule <skill> and --warn.
# Exit: 0 = clean (or --warn), 1 = violations found, 2 = usage error
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

usage() {
  cat <<'EOF'
Usage: check-nestjs.sh [--rule <skill-name>] [--warn] [path ...]
Rules: nestjs-api-design, nestjs-architecture, nestjs-error-handling, nestjs-performance, nestjs-security, all (default)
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
  nestjs-api-design)
    run_check "nestjs-api-design" "$ADAPTER_DIR/skills/nestjs-api-design/scripts/check-api.sh" "${PATHS[@]}" || FAIL=1 ;;
  nestjs-architecture)
    run_check "nestjs-architecture" "$ADAPTER_DIR/skills/nestjs-architecture/scripts/check-cycles.sh" "${PATHS[@]}" || FAIL=1 ;;
  nestjs-error-handling)
    run_check "nestjs-error-handling" "$ADAPTER_DIR/skills/nestjs-error-handling/scripts/check-errors.sh" "${PATHS[@]}" || FAIL=1 ;;
  nestjs-performance)
    run_check "nestjs-performance" "$ADAPTER_DIR/skills/nestjs-performance/scripts/check-bootstrap.sh" "${PATHS[@]}" || FAIL=1 ;;
  nestjs-security)
    run_check "nestjs-security" "$ADAPTER_DIR/skills/nestjs-security/scripts/check-security.sh" "${PATHS[@]}" || FAIL=1 ;;
  all)
    run_check "nestjs-api-design" "$ADAPTER_DIR/skills/nestjs-api-design/scripts/check-api.sh" "${PATHS[@]}" || FAIL=1
    run_check "nestjs-architecture" "$ADAPTER_DIR/skills/nestjs-architecture/scripts/check-cycles.sh" "${PATHS[@]}" || FAIL=1
    run_check "nestjs-error-handling" "$ADAPTER_DIR/skills/nestjs-error-handling/scripts/check-errors.sh" "${PATHS[@]}" || FAIL=1
    run_check "nestjs-performance" "$ADAPTER_DIR/skills/nestjs-performance/scripts/check-bootstrap.sh" "${PATHS[@]}" || FAIL=1
    run_check "nestjs-security" "$ADAPTER_DIR/skills/nestjs-security/scripts/check-security.sh" "${PATHS[@]}" || FAIL=1
    ;;
  *) echo "ERROR: unknown rule '$RULE'" >&2; exit 2 ;;
esac

if [ "$FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
