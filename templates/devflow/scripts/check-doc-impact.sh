#!/usr/bin/env bash
# check-doc-impact.sh — flag source changes whose covering doc was not updated.
# Each doc under docs/ may declare the source paths it describes in YAML
# frontmatter:
#
#   ---
#   covers:
#     - templates/devflow/hooks/**
#     - templates/devflow/skills/devflow-test/**
#   ---
#
# A change set that touches a covered path without touching the doc is a
# finding. "**" and "*" both match across directories; an entry starting with
# "!" excludes matching paths (e.g. "!templates/devflow/hooks/tests/**").
#
# Usage: bash check-doc-impact.sh [--base <git-ref>] [--strict]
#   --base <ref>  compare <ref>...HEAD (default: working tree + index vs HEAD)
#   --strict      exit 1 on findings (default: print warnings, exit 0)
# Opt-out: a commit in the range whose message contains "Docs-Impact: none"
# (for refactors that do not change documented behavior).
# Exit 0: no findings (or non-strict), 1: findings in strict mode, 64: usage
set -uo pipefail
export LC_ALL=C

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
BASE="" STRICT=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --base) [[ -n "${2:-}" ]] || { echo "check-doc-impact: --base requires a ref" >&2; exit 64; }
            BASE="$2"; shift 2 ;;
    --strict) STRICT=1; shift ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "check-doc-impact: unknown option '$1'" >&2; exit 64 ;;
  esac
done

cd "$REPO_ROOT" || exit 64
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || { echo "check-doc-impact: not a git repository" >&2; exit 64; }

if [[ -n "$BASE" ]]; then
  git rev-parse --verify --quiet "$BASE" >/dev/null || { echo "check-doc-impact: unknown ref '$BASE'" >&2; exit 64; }
  if git log --format=%B "$BASE"...HEAD | grep -c 'Docs-Impact: none' >/dev/null; then
    echo "✓ check-doc-impact: skipped (Docs-Impact: none in range)"; exit 0
  fi
  CHANGED="$(git diff --name-only "$BASE"...HEAD)"
else
  CHANGED="$( { git diff --name-only HEAD; git ls-files --others --exclude-standard; } | sort -u)"
fi
[[ -n "$CHANGED" ]] || { echo "✓ check-doc-impact: no changes"; exit 0; }

# covers_of <doc> — print the frontmatter covers: globs, one per line
covers_of() {
  awk 'NR==1 && $0!="---" {exit} NR>1 && $0=="---" {exit}
       /^covers:/ {c=1; next}
       c && /^[[:space:]]+-[[:space:]]+/ {sub(/^[[:space:]]+-[[:space:]]+/, ""); gsub(/["'\'']/, ""); print; next}
       c && /^[^[:space:]]/ {c=0}' "$1"
}

FINDINGS=0
while IFS= read -r doc; do
  rel="${doc#"$REPO_ROOT/"}"
  globs="$(covers_of "$doc")"
  [[ -n "$globs" ]] || continue
  grep -qxF "$rel" <<< "$CHANGED" && continue
  hits=()
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    matched=0
    while IFS= read -r g; do
      pat="${g#!}"; pat="${pat//\*\*/*}"
      # shellcheck disable=SC2053  # glob match is intended
      [[ "$f" == $pat ]] || continue
      if [[ "$g" == '!'* ]]; then matched=0; break; fi
      matched=1
    done <<< "$globs"
    [[ $matched -eq 1 ]] && hits+=("$f")
  done <<< "$CHANGED"
  if [[ ${#hits[@]} -gt 0 ]]; then
    FINDINGS=$((FINDINGS + 1))
    if [[ -n "${GITHUB_ACTIONS:-}" ]]; then
      echo "::warning file=$rel::covered sources changed but $rel was not updated: ${hits[*]}"
    fi
    echo "⚠ $rel not updated, but it covers changed file(s):"
    printf '    %s\n' "${hits[@]}"
  fi
done < <(find "$REPO_ROOT/docs" -name '*.md' | sort)

if [[ $FINDINGS -eq 0 ]]; then
  echo "✓ check-doc-impact: every covering doc was updated"; exit 0
fi
echo ""
echo "$FINDINGS doc(s) may be stale. Update them, or add 'Docs-Impact: none' to a commit message if documented behavior did not change."
[[ $STRICT -eq 1 ]] && exit 1
exit 0
