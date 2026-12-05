#!/usr/bin/env bash
# check-errors.sh — Flag swallowed catch blocks and raw console.* calls in NestJS source
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-errors.sh [path ...]
Flags empty catch {} blocks and console.log/warn/error calls inside non-test .ts files.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.ts' ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' ! -name '*.e2e-spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    cm=$(grep -nE '\bconsole\.(log|warn|error|debug|info)\s*\(' "$f" 2>/dev/null || true)
    if [[ -n "$cm" ]]; then
      printf '%s\n' "$cm" | sed "s#^#${f}:#; s#\$# — use NestJS Logger instead of console.*#"
      VIOL=1
    fi
    ec=$(grep -nE 'catch[[:space:]]*(\([^)]*\))?[[:space:]]*\{[[:space:]]*\}' "$f" 2>/dev/null || true)
    if [[ -n "$ec" ]]; then
      printf '%s\n' "$ec" | sed "s#^#${f}:#; s#\$# — empty catch block swallows errors silently#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
