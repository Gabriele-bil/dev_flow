#!/usr/bin/env bash
# validate-doc-coverage.sh — reverse documentation coverage check.
# validate-doc-links.sh proves every path a doc cites exists (doc → source).
# This script proves the opposite (source → doc): every plugin component
# (core skill, agent, hook script, reference, shared script, adapter skill,
# repo script) is named in the docs that inventory it. It also rejects
# hardcoded test-result snapshots in docs ("660 PASS", "Results: 42 passed").
#
# Usage: bash validate-doc-coverage.sh [-v|--verbose]
# Exit 0: every component is covered, no snapshots
# Exit 1: one or more components missing from a doc, or a snapshot found
# Exit 64: usage error
#
# A component is "named" when its identifier appears anywhere in the doc
# (plain text, inline code, table cell or link). Intentional omissions go in
# IGNORE below with a reason.
set -uo pipefail
export LC_ALL=C

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
VERBOSE=0

case "${1:-}" in
  "") ;;
  -v|--verbose) VERBOSE=1 ;;
  -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "validate-doc-coverage: unknown option '$1'" >&2; exit 64 ;;
esac

# "<category>:<identifier>" entries deliberately not required in docs.
IGNORE=(
)

ERRORS=0
CHECKED=0

is_ignored() {
  local key="$1" i
  for i in "${IGNORE[@]+"${IGNORE[@]}"}"; do [[ "$i" == "$key" ]] && return 0; done
  return 1
}

# require <category> <doc-relative-to-repo> <identifier> [alternative identifiers...]
require() {
  local cat="$1" doc="$2" id="$3"; shift 3
  local alt
  is_ignored "$cat:$id" && return 0
  CHECKED=$((CHECKED + 1))
  if [[ ! -f "$REPO_ROOT/$doc" ]]; then
    echo "✗ $doc: file not found (needed for $cat '$id')"
    ERRORS=$((ERRORS + 1)); return 0
  fi
  grep -qF -- "$id" "$REPO_ROOT/$doc" && return 0
  for alt in "$@"; do grep -qF -- "$alt" "$REPO_ROOT/$doc" && return 0; done
  echo "✗ $doc: missing $cat '$id'"
  ERRORS=$((ERRORS + 1))
}

# require_any <category> <identifier> <doc>... — named in at least one of the docs
require_any() {
  local cat="$1" id="$2"; shift 2
  local doc
  is_ignored "$cat:$id" && return 0
  CHECKED=$((CHECKED + 1))
  for doc in "$@"; do
    [[ -f "$REPO_ROOT/$doc" ]] && grep -qF -- "$id" "$REPO_ROOT/$doc" && return 0
  done
  echo "✗ missing $cat '$id' in any of: $*"
  ERRORS=$((ERRORS + 1))
}

FLOWS=()
while IFS= read -r f; do FLOWS+=("${f#"$REPO_ROOT/"}"); done < <(find "$REPO_ROOT/docs/flows" -name '*.md' | sort)

# ── Core skills: devflow-<x> → devflow.<x> ────────────────────────────────────
for d in "$PLUGIN_ROOT"/skills/devflow-*/; do
  name="$(basename "$d")"; step="devflow.${name#devflow-}"
  require skill README.md "$step" "$name"
  require skill templates/devflow/README.md "$step" "$name"
  require_any skill "$step" "${FLOWS[@]}"
done

# ── Agents ────────────────────────────────────────────────────────────────────
for f in "$PLUGIN_ROOT"/agents/*.md; do
  name="$(basename "$f" .md)"
  require agent README.md "$name"
  require agent docs/flows/06-agenti.md "$name"
done

# ── Hook scripts: every script registered in hooks.json + Antigravity-only ────
HOOKS=()
while IFS= read -r h; do HOOKS+=("$h"); done < <(
  jq -r '.hooks[][] | .hooks[] | .command' "$PLUGIN_ROOT/hooks/hooks.json" \
    | grep -oE 'hooks/[A-Za-z0-9_.-]+\.sh' | sed 's#hooks/##' | sort -u)
HOOKS+=("pre-invocation.sh")
for h in "${HOOKS[@]}"; do
  require hook docs/architecture.md "$h"
  require hook templates/devflow/README.md "$h"
  require hook docs/flows/07-hooks.md "$h"
done
for f in "$PLUGIN_ROOT"/hooks/lib/*.sh; do
  require hook-lib docs/flows/07-hooks.md "$(basename "$f")"
done

# ── Shared references ─────────────────────────────────────────────────────────
for f in "$PLUGIN_ROOT"/references/*; do
  name="$(basename "$f")"
  require reference README.md "$name"
  require reference templates/devflow/README.md "$name"
done

# ── Shared scripts (test suites excluded) ─────────────────────────────────────
for f in "$PLUGIN_ROOT"/scripts/*.sh; do
  name="$(basename "$f")"
  [[ "$name" == test-* ]] && continue
  require script README.md "$name"
  require script docs/flows/09-build-distribuzione-qualita.md "$name"
done

# ── Adapter technology skills ─────────────────────────────────────────────────
for d in "$PLUGIN_ROOT"/adapters/*/skills/*/; do
  name="$(basename "$d")"
  require adapter-skill README.md "$name"
done

# ── Repo-level scripts ────────────────────────────────────────────────────────
for f in "$REPO_ROOT"/scripts/*.sh "$REPO_ROOT"/scripts/builders/*.sh; do
  name="$(basename "$f")"
  require repo-script README.md "$name"
done

# ── No hardcoded test-result snapshots in docs ────────────────────────────────
SNAPSHOT_RE='\b[0-9]+ (PASS|passed)\b|Results: [0-9]+ passed'
while IFS= read -r doc; do
  rel="${doc#"$REPO_ROOT/"}"
  CHECKED=$((CHECKED + 1))
  if hits="$(grep -nE "$SNAPSHOT_RE" "$doc")"; then
    while IFS= read -r line; do
      echo "✗ $rel:${line%%:*}: hardcoded test-result snapshot — tell readers which command to run instead"
      ERRORS=$((ERRORS + 1))
    done <<< "$hits"
  fi
done < <(find "$REPO_ROOT/docs" -name '*.md' | sort; echo "$REPO_ROOT/README.md"; echo "$PLUGIN_ROOT/README.md")

[[ $VERBOSE -eq 1 ]] && echo "checked $CHECKED requirement(s)"
if [[ $ERRORS -gt 0 ]]; then
  echo ""
  echo "Results: $ERRORS coverage error(s) across $CHECKED requirement(s)"
  exit 1
fi
echo "✓ validate-doc-coverage: $CHECKED requirement(s), every component documented"
exit 0
