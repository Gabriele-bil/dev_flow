#!/usr/bin/env bash
# scan-ui.sh — Grep-based audit for high-confidence Web Interface Guidelines violations
# Flags: <img> without alt, outline: none / outline-none, click handler on <div>/<span>, user-scalable=no
# Portable across macOS BSD and Linux GNU.
# Exit: 0 = clean, 1 = findings reported, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: scan-ui.sh <path ...>
Audits .html/.tsx/.jsx/.css/.scss files for high-confidence a11y/focus regressions.
EOF
}

PATHS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    *) PATHS+=("$1"); shift ;;
  esac
done

if [[ ${#PATHS[@]} -eq 0 ]]; then
  PATHS=(".")
fi

FILES=$(find "${PATHS[@]}" -type f \( -name '*.html' -o -name '*.tsx' -o -name '*.jsx' -o -name '*.css' -o -name '*.scss' \) \
  ! -path '*/node_modules/*' ! -path '*/.next/*' ! -path '*/dist/*' 2>/dev/null || true)

VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    # 1. user-scalable=no disables zoom
    m=$(grep -nF 'user-scalable=no' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — never disable zoom (user-scalable=no)#"
      VIOL=1
    fi
    # 2. outline: none or outline-none (without visible replacement check, warn conservatively on exact matches)
    m=$(grep -nE 'outline:[[:space:]]*(none|0)\b|\boutline-none\b' "$f" 2>/dev/null | grep -v 'focus-visible' || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — outline removed without focus-visible replacement#"
      VIOL=1
    fi
    # 3. onClick / (click) on <div> or <span>
    m=$(grep -nE '<(div|span)\b[^>]*(onClick|\(click\))=' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — click handler on non-interactive div/span; use <button> or <a>#"
      VIOL=1
    fi
    # 4. <img> without alt= on the opening tag line
    m=$(grep -nE '<img\b' "$f" 2>/dev/null | grep -vE '\balt[[:space:]]*=' || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — <img> missing alt attribute#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
