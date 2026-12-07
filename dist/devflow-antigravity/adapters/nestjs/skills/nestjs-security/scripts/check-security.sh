#!/usr/bin/env bash
# check-security.sh — Verify NestJS 12 security headers, ValidationPipe(whitelist), and throttling
# Exit: 0 = clean, 1 = missing baseline hardening or legacy package usage, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-security.sh [path ...]
Checks main.ts (and helper bootstrap files) for useSecurityHeaders and ValidationPipe with whitelist: true,
app.module.ts for ThrottlerModule/ThrottlerGuard when present, and flags legacy helmet/csurf calls.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
MAIN_FILE=""
APP_MOD=""
ALL_SRC=""
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    [[ "$(basename "$f")" == "main.ts" ]] && MAIN_FILE="$f"
    [[ "$(basename "$f")" == "app.module.ts" ]] && APP_MOD="$f"
    ALL_SRC="$ALL_SRC"$'\n'"$f"
    lm=$(grep -nE '\bhelmet\s*\(|\bcsurf\b' "$f" 2>/dev/null || true)
    if [[ -n "$lm" ]]; then
      printf '%s\n' "$lm" | sed "s#^#${f}:#; s#\$# — legacy helmet/csurf; use app.useSecurityHeaders() / app.enableCsrfProtection()#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

if [[ -n "$MAIN_FILE" ]]; then
  if ! grep -rqF 'useSecurityHeaders' "${PATHS[@]}" --include='*.ts' 2>/dev/null; then
    echo "$MAIN_FILE:1: bootstrap missing app.useSecurityHeaders()"
    VIOL=1
  fi
  if ! grep -rqE 'whitelist:[[:space:]]*true' "${PATHS[@]}" --include='*.ts' 2>/dev/null; then
    echo "$MAIN_FILE:1: ValidationPipe missing whitelist: true"
    VIOL=1
  fi
fi

if [[ -n "$APP_MOD" ]] && ! grep -rqE 'ThrottlerModule|ThrottlerGuard' "${PATHS[@]}" --include='*.ts' 2>/dev/null; then
  echo "$APP_MOD:1: app.module.ts missing @nestjs/throttler rate limiting"
  VIOL=1
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
