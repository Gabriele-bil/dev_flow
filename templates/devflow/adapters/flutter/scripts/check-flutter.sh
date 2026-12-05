#!/usr/bin/env bash
# check-flutter.sh — Wrapper running all Flutter adapter deterministic checks
# Supports --rule <skill> and --warn (exit 0 on findings).
# Exit: 0 = clean (or --warn), 1 = violations found, 2 = usage error
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COMMON_STYLES="$ADAPTER_DIR/../common/scripts/check-hardcoded-styles.sh"

usage() {
  cat <<'EOF'
Usage: check-flutter.sh [--rule <skill-name>] [--warn] [path ...]
Rules: flutter-architecture, flutter-layout, flutter-riverpod, flutter-supabase,
       flutter-supabase-migrations, flutter-theme, all (default)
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
  flutter-architecture)
    run_check "flutter-architecture" "$ADAPTER_DIR/skills/flutter-architecture/scripts/check-layers.sh" "${PATHS[@]}" || FAIL=1 ;;
  flutter-layout)
    run_check "flutter-layout" "$ADAPTER_DIR/skills/flutter-layout/scripts/check-layout.sh" "${PATHS[@]}" || FAIL=1 ;;
  flutter-riverpod)
    run_check "flutter-riverpod" "$ADAPTER_DIR/skills/flutter-riverpod/scripts/check-riverpod.sh" "${PATHS[@]}" || FAIL=1 ;;
  flutter-supabase)
    run_check "flutter-supabase" "$ADAPTER_DIR/skills/flutter-supabase/scripts/check-supabase.sh" "${PATHS[@]}" || FAIL=1 ;;
  flutter-supabase-migrations)
    run_check "flutter-supabase-migrations" "$ADAPTER_DIR/skills/flutter-supabase-migrations/scripts/migration.sh" check "${PATHS[@]}" || FAIL=1 ;;
  flutter-theme)
    run_check "flutter-theme" "$COMMON_STYLES" --stack flutter "${PATHS[@]}" || FAIL=1 ;;
  all)
    run_check "flutter-architecture" "$ADAPTER_DIR/skills/flutter-architecture/scripts/check-layers.sh" "${PATHS[@]}" || FAIL=1
    run_check "flutter-layout" "$ADAPTER_DIR/skills/flutter-layout/scripts/check-layout.sh" "${PATHS[@]}" || FAIL=1
    run_check "flutter-riverpod" "$ADAPTER_DIR/skills/flutter-riverpod/scripts/check-riverpod.sh" "${PATHS[@]}" || FAIL=1
    run_check "flutter-supabase" "$ADAPTER_DIR/skills/flutter-supabase/scripts/check-supabase.sh" "${PATHS[@]}" || FAIL=1
    run_check "flutter-supabase-migrations" "$ADAPTER_DIR/skills/flutter-supabase-migrations/scripts/migration.sh" check "${PATHS[@]}" || FAIL=1
    run_check "flutter-theme" "$COMMON_STYLES" --stack flutter "${PATHS[@]}" || FAIL=1
    ;;
  *) echo "ERROR: unknown rule '$RULE'" >&2; exit 2 ;;
esac

if [ "$FAIL" -ne 0 ] && [ "$WARN_ONLY" -eq 0 ]; then
  exit 1
fi
exit 0
