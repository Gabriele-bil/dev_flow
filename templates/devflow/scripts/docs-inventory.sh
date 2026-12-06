#!/usr/bin/env bash
# docs-inventory.sh — regenerate inventory blocks in the docs from the source.
# Counts and tables that drift silently (number of skills, hooks.json rows…)
# are never hand-written: a doc marks a block and this script fills it.
#
#   <!-- generated:inventory-counts -->
#   …generated, do not edit…
#   <!-- /generated:inventory-counts -->
#
# Blocks:
#   inventory-counts  component counts (skills, agents, hooks, references, scripts, evals, ADRs)
#   hooks-table       every hooks.json handler: event, matcher, command, async, timeout
#
# Usage: bash docs-inventory.sh [--check]
#   (default)  rewrite stale blocks in place
#   --check    exit 1 if any block is stale (CI)
# Scans docs/**/*.md, README.md and templates/devflow/README.md.
set -uo pipefail
export LC_ALL=C

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
CHECK=0
case "${1:-}" in
  "") ;;
  --check) CHECK=1 ;;
  -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) echo "docs-inventory: unknown option '$1'" >&2; exit 64 ;;
esac
command -v jq >/dev/null 2>&1 || { echo "docs-inventory: jq required" >&2; exit 64; }

count() { find "$@" 2>/dev/null | wc -l | tr -d ' '; }

gen_inventory_counts() {
  local hooks_json="$PLUGIN_ROOT/hooks/hooks.json"
  local adr_dir="docs/adr"  # legacy-ok — the plugin's own ADRs, not a consumer path
  local adrs; adrs=$(count "$REPO_ROOT/$adr_dir" -maxdepth 1 -name '[0-9][0-9][0-9][0-9]-*.md')
  cat <<EOF
| Component | Count | Source |
| --- | ---: | --- |
| Core skills | $(count "$PLUGIN_ROOT"/skills -mindepth 1 -maxdepth 1 -type d -name 'devflow-*') | \`templates/devflow/skills/devflow-*\` |
| Stack adapters | $(count "$PLUGIN_ROOT"/adapters -mindepth 1 -maxdepth 1 -type d ! -name common) | \`templates/devflow/adapters/<stack>/\` |
| Adapter skills (stack + common) | $(count "$PLUGIN_ROOT"/adapters -path '*/skills/*' -name SKILL.md) | \`templates/devflow/adapters/*/skills/*\` |
| Agents | $(count "$PLUGIN_ROOT"/agents -maxdepth 1 -name '*.md') | \`templates/devflow/agents/\` |
| Hook scripts | $(count "$PLUGIN_ROOT"/hooks -maxdepth 1 -name '*.sh') | \`templates/devflow/hooks/*.sh\` |
| Hook handlers in \`hooks.json\` | $(jq '[.hooks[][] | .hooks[]] | length' "$hooks_json") | \`templates/devflow/hooks/hooks.json\` |
| Hook events in \`hooks.json\` | $(jq '.hooks | keys | length' "$hooks_json") | \`templates/devflow/hooks/hooks.json\` |
| Hook test suites | $(count "$PLUGIN_ROOT"/hooks/tests -maxdepth 1 -name 'test-*.sh') | \`templates/devflow/hooks/tests/\` |
| Shared references | $(count "$PLUGIN_ROOT"/references -maxdepth 1 -type f) | \`templates/devflow/references/\` |
| Shared scripts (excl. tests) | $(count "$PLUGIN_ROOT"/scripts -maxdepth 1 -name '*.sh' ! -name 'test-*') | \`templates/devflow/scripts/\` |
| Eval case files | $(count "$PLUGIN_ROOT"/evals/cases -type f) | \`templates/devflow/evals/cases/\` |
| Plugin ADRs | $adrs | \`$adr_dir/\` |
EOF
}

gen_hooks_table() {
  echo "| Event | Matcher | Command | Async | Timeout (s) |"
  echo "| --- | --- | --- | :---: | ---: |"
  jq -r '
    .hooks | to_entries[] | .key as $ev | .value[] | (.matcher // "—") as $m | .hooks[] |
    [ $ev, $m,
      (.command | sub(".*/hooks/"; "") | gsub("\""; "")),
      (if .async then "yes" else "no" end),
      ((.timeout // "—") | tostring) ]
    | "| \(.[0]) | \(if .[1] == "—" then "—" else "`" + (.[1] | gsub("\\|"; "\\|")) + "`" end) | `\(.[2])` | \(.[3]) | \(.[4]) |"
  ' "$PLUGIN_ROOT/hooks/hooks.json"
}

generate() {
  case "$1" in
    inventory-counts) gen_inventory_counts ;;
    hooks-table) gen_hooks_table ;;
    *) return 1 ;;
  esac
}

STALE=0 UPDATED=0 UNKNOWN=0
TMP_DIR="$(mktemp -d)"; trap 'rm -rf "$TMP_DIR"' EXIT

while IFS= read -r doc; do
  grep -q '<!-- generated:' "$doc" || continue
  rel="${doc#"$REPO_ROOT/"}"
  out="$TMP_DIR/out.md"; : > "$out"
  inside="" ok=1
  while IFS= read -r line || [[ -n "$line" ]]; do
    if [[ -z "$inside" && "$line" =~ ^\<\!--\ generated:([a-z0-9-]+)\ --\>$ ]]; then
      inside="${BASH_REMATCH[1]}"
      printf '%s\n' "$line" >> "$out"
      if ! generate "$inside" >> "$out"; then
        echo "✗ $rel: unknown generated block '$inside'"; UNKNOWN=$((UNKNOWN + 1)); ok=0
      fi
      continue
    fi
    if [[ -n "$inside" ]]; then
      if [[ "$line" == "<!-- /generated:$inside -->" ]]; then
        printf '%s\n' "$line" >> "$out"; inside=""
      fi
      continue
    fi
    printf '%s\n' "$line" >> "$out"
  done < "$doc"
  if [[ -n "$inside" ]]; then
    echo "✗ $rel: block '$inside' has no closing <!-- /generated:$inside -->"; UNKNOWN=$((UNKNOWN + 1)); continue
  fi
  [[ $ok -eq 1 ]] || continue
  if ! cmp -s "$out" "$doc"; then
    if [[ $CHECK -eq 1 ]]; then
      echo "✗ $rel: generated block(s) stale — run: bash templates/devflow/scripts/docs-inventory.sh"
      STALE=$((STALE + 1))
    else
      cp "$out" "$doc"; echo "↻ $rel"; UPDATED=$((UPDATED + 1))
    fi
  fi
done < <(find "$REPO_ROOT/docs" -name '*.md' | sort; echo "$REPO_ROOT/README.md"; echo "$PLUGIN_ROOT/README.md")

[[ $UNKNOWN -gt 0 ]] && exit 1
[[ $STALE -gt 0 ]] && exit 1
if [[ $CHECK -eq 1 ]]; then echo "✓ docs-inventory: all generated blocks up to date"
else echo "✓ docs-inventory: $UPDATED file(s) updated"; fi
exit 0
