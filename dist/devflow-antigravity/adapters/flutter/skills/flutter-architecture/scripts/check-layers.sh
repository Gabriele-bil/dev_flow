#!/usr/bin/env bash
# check-layers.sh — Enforce Flutter Clean layer dependencies (domain must stay pure)
# Exit: 0 = clean, 1 = layer violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-layers.sh [path ...]
Flags files under */domain/** importing data/, providers/, pages/, widgets/, package:flutter, material_ui, cupertino_ui, or supabase_flutter.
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

FILES=$(find "${PATHS[@]}" -type f -path '*/domain/*' -name '*.dart' \
  ! -path '*/.dart_tool/*' ! -name '*.g.dart' ! -name '*.freezed.dart' 2>/dev/null || true)

VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE "^[[:space:]]*import[[:space:]]+['\"].*(/data/|/providers/|/pages/|/widgets/|package:flutter/|package:material_ui|package:cupertino_ui|supabase_flutter)" "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — domain/ must not import data/providers/UI/Flutter/Supabase#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
