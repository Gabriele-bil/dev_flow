#!/usr/bin/env bash
# check-riverpod.sh — Check Riverpod 3 conventions (no legacy providers, no valueOrNull, no ref.read in build)
# Exit: 0 = clean, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-riverpod.sh [path ...]
Flags legacy Riverpod APIs (StateProvider, StateNotifierProvider, ChangeNotifierProvider, valueOrNull)
and ref.read( inside Widget build( blocks.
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

FILES=$(find "${PATHS[@]}" -type f -name '*.dart' ! -path '*/.dart_tool/*' ! -name '*.g.dart' ! -name '*.freezed.dart' ! -path '*/test/*' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '\b(StateProvider|StateNotifierProvider|ChangeNotifierProvider|valueOrNull)\b' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — legacy Riverpod API (use @riverpod Notifier/AsyncNotifier and AsyncValue.value)#"
      VIOL=1
    fi
    rm_out=$(awk -v fname="$f" '
      function count_ch(s, ch,    i, n) {
        n=0; for(i=1;i<=length(s);i++) if(substr(s,i,1)==ch) n++; return n
      }
      /Widget build[[:space:]]*\(/ { in_b=1; depth=0 }
      in_b {
        depth += count_ch($0, "{") - count_ch($0, "}")
        # Allow ref.read inside inline callbacks onPressed/onTap/() => lines cautiously; flag direct build reads
        if ($0 ~ /ref\.read\(/ && $0 !~ /=>|onPressed|onTap|onChanged|onSubmitted|VoidCallback/) {
          print fname ":" NR ": ref.read() inside build() — use ref.watch()"
          viol=1
        }
        if (depth <= 0 && $0 ~ /\{|\}/) in_b=0
      }
      END { if (viol) exit 1 }
    ' "$f") || VIOL=1
    [ -n "$rm_out" ] && printf '%s\n' "$rm_out"
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
