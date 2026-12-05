#!/usr/bin/env bash
# check-layout.sh — Detect likely unbounded ListView/GridView inside Column/Row in Dart UI files
# Exit: 0 = clean, 1 = layout issue found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-layout.sh [path ...]
Checks .dart files for ListView/GridView directly inside Column/Row children without Expanded/Flexible/shrinkWrap.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.dart' ! -path '*/.dart_tool/*' ! -name '*.g.dart' ! -name '*.freezed.dart' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    out=$(awk -v fname="$f" '
      function count_ch(s, ch,    i, n) {
        n=0; for(i=1;i<=length(s);i++) if(substr(s,i,1)==ch) n++; return n
      }
      /Column\(|Row\(/ {
        in_flex=1; flex_depth=0; has_expanded=0
      }
      in_flex {
        flex_depth += count_ch($0, "(") - count_ch($0, ")")
        if ($0 ~ /Expanded\(|Flexible\(/) has_expanded=1
        if ($0 ~ /(ListView|GridView)\(/ && !has_expanded && $0 !~ /shrinkWrap:[[:space:]]*true/) {
          # look ahead handled conservatively on single-line/next-lines not shrinkWrapped
          print fname ":" NR ": ListView/GridView inside Column/Row without Expanded or shrinkWrap"
          viol=1
        }
        if ($0 ~ /Expanded\(/ && flex_depth <= 1) has_expanded=0
        if (flex_depth <= 0) in_flex=0
      }
      END { if (viol) exit 1 }
    ' "$f") || VIOL=1
    [ -n "$out" ] && printf '%s\n' "$out"
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
