#!/usr/bin/env bash
# check-scope.sh — Compare git diff against plan.md File List
# Exit: 0 = aligned, 1 = out-of-scope edits found, 2 = usage/plan error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-scope.sh [path/to/plan.md] [--base <branch>]
Compares committed + uncommitted changes (excluding devflow/ and docs/adr/) against plan.md File List.
Exit: 0 = no out-of-scope files, 1 = out-of-scope files present, 2 = usage error
EOF
}

PLAN="" BASE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --base) BASE="$2"; shift 2 ;;
    -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
    *) PLAN="$1"; shift ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"

if [ -z "$PLAN" ] && [ -f "$DEVFLOW_STATE" ]; then
  FEAT=$(bash "$DEVFLOW_STATE" resolve 2>/dev/null || true)
  [ -n "$FEAT" ] && PLAN="devflow/features/$FEAT/plan.md"
fi
[ -n "$PLAN" ] && [ -f "$PLAN" ] || { echo "ERROR: plan.md not found" >&2; exit 2; }

if [ -z "$BASE" ] && [ -f "$DEVFLOW_STATE" ]; then
  BASE=$(bash "$DEVFLOW_STATE" base 2>/dev/null || echo "main")
fi
BASE=${BASE:-main}

BASE_REF=""
for r in "origin/$BASE" "$BASE"; do
  if git rev-parse --verify --quiet "$r^{commit}" >/dev/null 2>&1; then
    BASE_REF="$r"
    break
  fi
done

PLANNED_TMP=$(mktemp)
TOUCHED_TMP=$(mktemp)
trap 'rm -f "$PLANNED_TMP" "$TOUCHED_TMP"' EXIT

grep -E '^### [0-9]+\.' "$PLAN" | grep -oE '`[^`]+`' | tr -d '`' | sort -u > "$PLANNED_TMP" || true

{
  if [ -n "$BASE_REF" ]; then
    MB=$(git merge-base HEAD "$BASE_REF" 2>/dev/null || true)
    [ -n "$MB" ] && git diff --name-only "$MB"...HEAD 2>/dev/null || true
  fi
  git diff --name-only 2>/dev/null || true
  git diff --cached --name-only 2>/dev/null || true
  git ls-files --others --exclude-standard 2>/dev/null || true
} | grep -vE '^(devflow/|docs/adr/|\.)' | sort -u > "$TOUCHED_TMP" || true

OUT_OF_SCOPE=$(comm -13 "$PLANNED_TMP" "$TOUCHED_TMP" || true)
NOT_TOUCHED=$(comm -23 "$PLANNED_TMP" "$TOUCHED_TMP" || true)

if [ -n "$NOT_TOUCHED" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] && echo "PENDING_IN_PLAN: $f"
  done <<< "$NOT_TOUCHED"
fi

if [ -n "$OUT_OF_SCOPE" ]; then
  while IFS= read -r f; do
    [ -n "$f" ] && echo "OUT_OF_SCOPE: $f"
  done <<< "$OUT_OF_SCOPE"
  exit 1
fi

exit 0
