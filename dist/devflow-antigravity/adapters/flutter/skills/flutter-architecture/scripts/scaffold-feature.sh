#!/usr/bin/env bash
# scaffold-feature.sh — Create DevFlow Flutter feature layer tree and barrel files
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: scaffold-feature.sh <feature_snake_case> [project-root] [--dry-run]
Creates lib/features/<name>/{domain,data,providers,pages,widgets} with _<folder>.dart barrels.
EOF
}

DRY_RUN=0
FEATURE=""
ROOT="."
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *)
      if [[ -z "$FEATURE" ]]; then FEATURE="$1"
      else ROOT="$1"; fi
      shift ;;
  esac
done

if [[ -z "$FEATURE" ]] || ! [[ "$FEATURE" =~ ^[a-z][a-z0-9_]*$ ]]; then
  echo "ERROR: snake_case feature name required (got '${FEATURE:-empty}')" >&2
  exit 2
fi

BASE="$ROOT/lib/features/$FEATURE"
DIRS=("domain" "data" "providers" "pages" "widgets")

if [[ "$DRY_RUN" -eq 1 ]]; then
  for d in "${DIRS[@]}"; do
    echo "mkdir -p $BASE/$d && touch $BASE/$d/_${d}.dart"
  done
  echo "touch $BASE/_${FEATURE}.dart"
  exit 0
fi

for d in "${DIRS[@]}"; do
  mkdir -p "$BASE/$d"
  [ -f "$BASE/$d/_${d}.dart" ] || printf '// %s barrel for %s\n' "$d" "$FEATURE" > "$BASE/$d/_${d}.dart"
done
[ -f "$BASE/_${FEATURE}.dart" ] || printf "export 'domain/_domain.dart';\nexport 'providers/_providers.dart';\nexport 'pages/_pages.dart';\n" > "$BASE/_${FEATURE}.dart"
echo "Scaffolded $BASE"
