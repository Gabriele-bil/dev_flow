#!/usr/bin/env bash
# check-layers.sh — three.js adapter layer direction check (threejs-architecture)
# Rules (paths relative to each given root, default ./src):
#   state/  never imports three, three/*, @react-three/*   (plain data, testable in Node)
#   ui/     never imports three, three/*                    (overlay talks to the store only)
#   scene/  never imports from ui/                          (direction: ui → state ← systems → scene)
#   state/  never imports from scene/, systems/ or ui/
# Exit: 0 = clean, 1 = violations, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage: check-layers.sh [src-dir ...]
Checks import direction between src/state, src/ui, src/scene, src/systems.
Exit: 0 clean, 1 violations, 2 usage error.
USAGE
}

ROOTS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    -*) echo "check-layers.sh: unknown option $1" >&2; exit 2 ;;
    *) ROOTS+=("$1"); shift ;;
  esac
done
[[ ${#ROOTS[@]} -gt 0 ]] || ROOTS=("src")

VIOL=0
# scan <dir> <ERE on import lines> <message>
scan() {
  local dir="$1" re="$2" msg="$3" hits
  [[ -d "$dir" ]] || return 0
  hits=$(grep -rnE --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' \
    "^[[:space:]]*(import|export)[^;]*from[[:space:]]+['\"]($re)['\"]|import\([[:space:]]*['\"]($re)['\"]" "$dir" 2>/dev/null \
    | grep -vE '^[^:]+:[0-9]+:[[:space:]]*import[[:space:]]+type[[:space:]]' || true)
  [[ -n "$hits" ]] || return 0
  printf '%s\n' "$hits" | while IFS= read -r h; do printf '%s — %s\n' "$h" "$msg"; done
  VIOL=1
}

for root in "${ROOTS[@]}"; do
  [[ -d "$root" ]] || { echo "check-layers.sh: no such directory: $root" >&2; exit 2; }
  scan "$root/state" 'three|three/[^'"'"'"]+|@react-three/[^'"'"'"]+' "state/ imports three.js — keep store plain data (testable in Node)"
  scan "$root/state" '[^'"'"'"]*/(scene|systems|ui)(/[^'"'"'"]*)?' "state/ imports scene/systems/ui — dependency points the wrong way"
  scan "$root/ui" 'three|three/[^'"'"'"]+' "ui/ imports three.js — overlay talks to the store only"
  scan "$root/scene" '[^'"'"'"]*/ui(/[^'"'"'"]*)?' "scene/ imports ui/ — dependency points the wrong way (ui → state ← systems → scene)"
done

exit "$VIOL"
