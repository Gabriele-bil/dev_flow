#!/usr/bin/env bash
# check-tests.sh — Flag Karma/Jasmine APIs and legacy fakeAsync in Angular Vitest specs
# Exit: 0 = clean, 1 = legacy test pattern found, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-tests.sh [path ...]
Flags jasmine.*, spyOn(, fakeAsync(, and waitForAsync( inside *.spec.ts / *.test.ts files.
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

FILES=$(find "${PATHS[@]}" -type f \( -name '*.spec.ts' -o -name '*.test.ts' \) ! -path '*/node_modules/*' ! -path '*/dist/*' 2>/dev/null || true)
VIOL=0
if [[ -n "$FILES" ]]; then
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    m=$(grep -nE '\bjasmine\.|\bspyOn\s*\(|\bfakeAsync\s*\(|\bwaitForAsync\s*\(' "$f" 2>/dev/null || true)
    if [[ -n "$m" ]]; then
      printf '%s\n' "$m" | sed "s#^#${f}:#; s#\$# — use Vitest vi.fn()/vi.useFakeTimers() and await fixture.whenStable()#"
      VIOL=1
    fi
  done <<< "$FILES"
fi

[ "$VIOL" -eq 0 ] && exit 0 || exit 1
