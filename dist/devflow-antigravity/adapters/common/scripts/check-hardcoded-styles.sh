#!/usr/bin/env bash
# check-hardcoded-styles.sh — Detect hardcoded colors/typography outside theme tokens
# Supports angular, flutter, and nextjs stacks. Portable across macOS BSD and Linux GNU.
# Exit: 0 = clean, 1 = hardcoded styles found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-hardcoded-styles.sh --stack <angular|flutter|nextjs> [path ...]
Checks UI source files for hardcoded colors or typography outside theme tokens.
Exit: 0 = clean, 1 = hardcoded styles detected, 2 = invalid usage
EOF
}

STACK=""
TARGETS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --stack)
      [ $# -ge 2 ] || { echo "ERROR: --stack requires a value" >&2; exit 2; }
      STACK="$2"; shift 2 ;;
    *) TARGETS+=("$1"); shift ;;
  esac
done

case "$STACK" in
  angular|flutter|nextjs) ;;
  *) echo "ERROR: --stack must be one of angular, flutter, nextjs (got '${STACK:-empty}')" >&2; exit 2 ;;
esac

if [[ ${#TARGETS[@]} -eq 0 ]]; then
  TARGETS=(".")
fi

HITS=""
if [[ "$STACK" == "flutter" ]]; then
  # Match hardcoded Color(0x...) or TextStyle( in .dart files outside theme/ and *.g.dart / *.freezed.dart
  FILES=$(find "${TARGETS[@]}" -type f -name '*.dart' \
    ! -path '*/theme/*' ! -path '*/.dart_tool/*' \
    ! -name '*.g.dart' ! -name '*.freezed.dart' 2>/dev/null || true)
  if [[ -n "$FILES" ]]; then
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      m=$(grep -nE '\bColor\(0x[0-9A-Fa-f]+\)|\bTextStyle\(' "$f" 2>/dev/null || true)
      [ -n "$m" ] && HITS="${HITS}$(printf '%s\n' "$m" | sed "s#^#${f}:#")"$'\n'
    done <<< "$FILES"
  fi
else
  # Angular / Next.js: hardcoded hex (#rgb/#rrggbb) or rgb()/rgba()/hsl() outside tokens/globals/@theme
  FILES=$(find "${TARGETS[@]}" -type f \( -name '*.css' -o -name '*.scss' -o -name '*.html' -o -name '*.tsx' -o -name '*.jsx' \) \
    ! -path '*/node_modules/*' ! -path '*/.next/*' ! -path '*/dist/*' \
    ! -name '*tokens*.css' ! -name '*globals.css' 2>/dev/null || true)
  if [[ -n "$FILES" ]]; then
    while IFS= read -r f; do
      [ -n "$f" ] || continue
      m=$(grep -niE '(#[0-9a-f]{3,8}\b|\brgba?\(|\bhsla?\()' "$f" 2>/dev/null \
        | grep -vE 'var\(--|@theme|/\*|//|#[0-9]+\b|&#' || true)
      [ -n "$m" ] && HITS="${HITS}$(printf '%s\n' "$m" | sed "s#^#${f}:#")"$'\n'
    done <<< "$FILES"
  fi
fi

HITS=$(printf '%s' "$HITS" | sed '/^$/d')
if [[ -n "$HITS" ]]; then
  printf '%s\n' "$HITS"
  exit 1
fi
exit 0
