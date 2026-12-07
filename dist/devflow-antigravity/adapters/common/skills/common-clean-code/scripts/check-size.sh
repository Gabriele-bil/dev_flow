#!/usr/bin/env bash
# check-size.sh — Check source files for line length, long functions, and excessive parameter counts
# Portable across macOS BSD awk and Linux GNU awk.
# Exit: 0 = within thresholds, 1 = violation found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-size.sh [--max-lines N] [--max-fn-lines N] [--max-params N] <path ...>
Defaults: --max-lines 500 --max-fn-lines 80 --max-params 4
Checks source files (.ts, .tsx, .js, .jsx, .dart) excluding generated/vendor dirs.
EOF
}

MAX_LINES=500
MAX_FN_LINES=80
MAX_PARAMS=4
PATHS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --max-lines) [ $# -ge 2 ] || exit 2; MAX_LINES="$2"; shift 2 ;;
    --max-fn-lines) [ $# -ge 2 ] || exit 2; MAX_FN_LINES="$2"; shift 2 ;;
    --max-params) [ $# -ge 2 ] || exit 2; MAX_PARAMS="$2"; shift 2 ;;
    *) PATHS+=("$1"); shift ;;
  esac
done

if [[ ${#PATHS[@]} -eq 0 ]]; then
  echo "ERROR: at least one file or directory path required" >&2
  exit 2
fi

FILES=$(find "${PATHS[@]}" -type f \( -name '*.ts' -o -name '*.tsx' -o -name '*.js' -o -name '*.jsx' -o -name '*.dart' \) \
  ! -path '*/node_modules/*' ! -path '*/.dart_tool/*' ! -path '*/dist/*' ! -path '*/.next/*' \
  ! -name '*.g.dart' ! -name '*.freezed.dart' 2>/dev/null || true)

VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    out=$(awk -v max_lines="$MAX_LINES" -v max_fn="$MAX_FN_LINES" -v max_p="$MAX_PARAMS" -v fname="$f" '
      function count_char(s, ch,    i, n) {
        n = 0
        for (i = 1; i <= length(s); i++) if (substr(s, i, 1) == ch) n++
        return n
      }
      {
        # Heuristic function signature detection (TS/JS/Dart) with param count check
        line = $0
        if (!in_fn && line ~ /(function[[:space:]]+[A-Za-z0-9_]+|=>[[:space:]]*\{|[A-Za-z0-9_<>]+[[:space:]]+[A-Za-z0-9_]+)\([^)]*\)/ && line ~ /\{/) {
          sig = line
          sub(/^[^(]*\(/, "", sig)
          sub(/\).*$/, "", sig)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", sig)
          if (sig != "") {
            pcnt = split(sig, pparts, ",")
            if (pcnt > max_p) {
              print fname ":" NR ": function has " pcnt " parameters (>" max_p ")"
              viol = 1
            }
          }
          in_fn = 1
          fn_start = NR
          depth = count_char(line, "{") - count_char(line, "}")
          if (depth <= 0) in_fn = 0
          next
        }
        if (in_fn) {
          depth += count_char(line, "{") - count_char(line, "}")
          if (depth <= 0) {
            len = NR - fn_start + 1
            if (len > max_fn) {
              print fname ":" fn_start ": function body is " len " lines (>" max_fn ")"
              viol = 1
            }
            in_fn = 0
          }
        }
      }
      END {
        if (NR > max_lines) {
          print fname ":" NR ": file has " NR " lines (>" max_lines ")"
          viol = 1
        }
        if (viol) exit 1
      }
    ' "$f") || VIOL=1
    if [[ -n "$out" ]]; then
      printf '%s\n' "$out"
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
