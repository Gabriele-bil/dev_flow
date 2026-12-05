#!/usr/bin/env bash
# check-aria.sh — Verify @angular/aria dependency and ARIA state/focus styling in CSS/templates
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-aria.sh [path ...]
When @angular/aria directives (ngListbox, ngCombobox, ngTabs, ngMenu, ngTree, ngGrid, ngAccordionGroup)
are used, checks that @angular/aria is declared (if package.json exists) and ARIA state selectors are styled.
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

ROOT="${PATHS[0]}"
UI_FILES=$(find "${PATHS[@]}" -type f \( -name '*.ts' -o -name '*.html' \) ! -path '*/node_modules/*' ! -path '*/dist/*' 2>/dev/null || true)
ARIA_USED=""
if [[ -n "$UI_FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    grep -qE '\bng(Listbox|Combobox|Tabs|Menu|Tree|Grid|AccordionGroup)\b' "$f" 2>/dev/null && ARIA_USED="$ARIA_USED"$'\n'"$f"
  done <<< "$UI_FILES"
fi
ARIA_USED=$(printf '%s' "$ARIA_USED" | sed '/^$/d')
[ -n "$ARIA_USED" ] || exit 0

VIOL=0
if [[ -f "$ROOT/package.json" ]] && ! grep -qF '"@angular/aria"' "$ROOT/package.json"; then
  echo "$ROOT/package.json:1: @angular/aria directives used without @angular/aria in package.json"
  VIOL=1
fi

CSS_FILES=$(find "${PATHS[@]}" -type f \( -name '*.css' -o -name '*.scss' -o -name '*.html' -o -name '*.ts' \) ! -path '*/node_modules/*' ! -path '*/dist/*' 2>/dev/null || true)
HAS_STATE_STYLE=0
if [[ -n "$CSS_FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if grep -qE 'aria-(selected|expanded|disabled)|:focus-visible' "$f" 2>/dev/null; then
      HAS_STATE_STYLE=1
      break
    fi
  done <<< "$CSS_FILES"
fi

if [[ "$HAS_STATE_STYLE" -eq 0 ]]; then
  FIRST=$(printf '%s\n' "$ARIA_USED" | head -1)
  echo "${FIRST}:1: headless @angular/aria widget lacks [aria-selected]/[aria-expanded] or :focus-visible styling"
  VIOL=1
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
