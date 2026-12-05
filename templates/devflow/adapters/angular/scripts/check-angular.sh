#!/usr/bin/env bash
# check-angular.sh — Wrapper running all Angular adapter deterministic check scripts
# Supports --rule <skill> and --warn (exit 0 even when findings occur).
# Exit: 0 = clean (or --warn), 1 = violations found, 2 = usage error
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COMMON_STYLES="$ADAPTER_DIR/../common/scripts/check-hardcoded-styles.sh"

usage() {
  cat <<'EOF'
Usage: check-angular.sh [--rule <skill-name>] [--warn] [path ...]
Rules: angular-animations, angular-architecture, angular-aria, angular-component,
       angular-http, angular-routing, angular-state, angular-testing, angular-theme, all (default)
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
  angular-animations)
    run_check "angular-animations" "$ADAPTER_DIR/skills/angular-animations/scripts/check-legacy-animations.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-architecture|angular-state)
    run_check "$RULE" "$SCRIPT_DIR/check-boundaries.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-aria)
    run_check "angular-aria" "$ADAPTER_DIR/skills/angular-aria/scripts/check-aria.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-component)
    run_check "angular-component" "$ADAPTER_DIR/skills/angular-component/scripts/check-components.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-http)
    run_check "angular-http" "$ADAPTER_DIR/skills/angular-http/scripts/check-http.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-routing)
    run_check "angular-routing" "$ADAPTER_DIR/skills/angular-routing/scripts/check-routes.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-testing)
    run_check "angular-testing" "$ADAPTER_DIR/skills/angular-testing/scripts/check-tests.sh" "${PATHS[@]}" || FAIL=1 ;;
  angular-theme)
    run_check "angular-theme" "$COMMON_STYLES" --stack angular "${PATHS[@]}" || FAIL=1 ;;
  all)
    run_check "angular-animations" "$ADAPTER_DIR/skills/angular-animations/scripts/check-legacy-animations.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-architecture" "$SCRIPT_DIR/check-boundaries.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-aria" "$ADAPTER_DIR/skills/angular-aria/scripts/check-aria.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-component" "$ADAPTER_DIR/skills/angular-component/scripts/check-components.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-http" "$ADAPTER_DIR/skills/angular-http/scripts/check-http.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-routing" "$ADAPTER_DIR/skills/angular-routing/scripts/check-routes.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-testing" "$ADAPTER_DIR/skills/angular-testing/scripts/check-tests.sh" "${PATHS[@]}" || FAIL=1
    run_check "angular-theme" "$COMMON_STYLES" --stack angular "${PATHS[@]}" || FAIL=1
    ;;
  *) echo "ERROR: unknown rule '$RULE'" >&2; exit 2 ;;
esac

if [ "$FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
