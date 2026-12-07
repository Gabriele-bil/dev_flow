#!/usr/bin/env bash
# check-components.sh — Check Angular v22+ component conventions (signals, standalone, OnPush, @if/@for)
# Exit: 0 = clean, 1 = legacy pattern found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-components.sh [path ...]
Flags @Input/@Output decorators, standalone: false, ChangeDetectionStrategy.Default,
@HostBinding/@HostListener, and structural directives (*ngIf, *ngFor, *ngSwitch).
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.ts' -o -name '*.html' \) ! -path '*/node_modules/*' ! -path '*/dist/*' ! -name '*.spec.ts' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '@Input\(|@Output\(|@HostBinding\(|@HostListener\(|standalone:[[:space:]]*false|ChangeDetectionStrategy\.Default|\*ng(If|For|Switch)\b' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — legacy Angular component pattern (use v22 signal APIs, host:{}, @if/@for, OnPush default)#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
