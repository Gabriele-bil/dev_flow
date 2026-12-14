#!/usr/bin/env bash
# validate-consumer-paths.sh — Fail if legacy v2 consumer paths appear outside explicit allowlist (ADR 0029)
# Usage: bash validate-consumer-paths.sh [--root DIR]
# Exit 0: zero unallowlisted legacy path occurrences
# Exit 1: one or more unallowlisted legacy paths found
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCAN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

usage() {
  cat <<'EOF'
Usage: validate-consumer-paths.sh [--root DIR]

Checks plugin sources for forbidden legacy v2 consumer paths:
  docs/product.md, constitution.md, REGISTRY.md, docs/adr, docs/design.md,
  CLAUDE.md, GEMINI.md, .devflow/config.md

Allowlisted exceptions:
  - references/project-layout.md (v2 -> v3 migration mapping table)
  - skills/devflow-setup/* (legacy detection & atomic migration instructions/tests)
  - skills/devflow-doctor/scripts/doctor.sh & SKILL.md (legacy clutter detection)
  - references/risk-policy.default.json (agent_instruction_paths: consumer agent files)
  - CONTRIBUTING.md / scripts/validate-* / scripts/inventory-* / scripts/test-consumer-paths.sh
  - lines carrying explicit '# legacy-ok' or '<!-- legacy-ok -->' marker (for migration fixtures)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ -n "${2:-}" ]] || { echo "validate-consumer-paths: --root requires DIR" >&2; exit 64; }
      SCAN_ROOT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "validate-consumer-paths: unknown option '$1'" >&2; exit 64 ;;
  esac
done

[[ -d "$SCAN_ROOT" ]] || { echo "validate-consumer-paths: directory not found: $SCAN_ROOT" >&2; exit 1; }
SCAN_ROOT="$(cd "$SCAN_ROOT" && pwd)"

LEGACY_RE='((^|[^A-Za-z0-9_/-])(\./|@)?docs/product\.md|(^|[^A-Za-z0-9_/-])(\./|@)?constitution\.md|(^|[^A-Za-z0-9_/-])(\./|@)?REGISTRY\.md|(^|[^A-Za-z0-9_/-])(\./|@)?docs/adr(/|$|[^A-Za-z0-9_-])|(^|[^A-Za-z0-9_/-])(\./|@)?docs/design\.md|(^|[^A-Za-z0-9_/-])(\./|@)?(CLAUDE|GEMINI)\.md|(^|[^A-Za-z0-9_/-])\.devflow/config\.md)'

is_allowlisted_file() {
  local rel="$1"
  case "$rel" in
    references/project-layout.md) return 0 ;;
    scripts/inventory-consumer-paths.sh) return 0 ;;
    scripts/validate-consumer-paths.sh) return 0 ;;
    scripts/test-consumer-paths.sh) return 0 ;;
    scripts/validate-doc-links.sh) return 0 ;;
    scripts/validate-adrs.sh) return 0 ;;
    skills/devflow-setup/SKILL.md) return 0 ;;
    skills/devflow-setup/references/*) return 0 ;;
    skills/devflow-setup/scripts/*) return 0 ;;
    skills/devflow-doctor/SKILL.md) return 0 ;;
    skills/devflow-doctor/scripts/doctor.sh) return 0 ;;
    # agent_instruction_paths lists the consumer's own agent files (CLAUDE.md,
    # GEMINI.md) as critical review areas, not legacy DevFlow paths; JSON has
    # no comment syntax for a per-line marker
    references/risk-policy.default.json) return 0 ;;
    *) return 1 ;;
  esac
}

is_allowlisted_line() {
  local rel="$1" line="$2"
  case "$line" in
    *"# legacy-ok"*|*"<!-- legacy-ok -->"*) return 0 ;;
  esac
  # Plugin's own ADRs in dev_flow/docs/adr/ cited in CONTRIBUTING.md
  if [[ "$rel" == "CONTRIBUTING.md" ]]; then
    case "$line" in
      *"../../docs/adr/"*|*"in \`docs/adr/\`"*|*"Read \`constitution.md\`"*) return 0 ;;
    esac
  fi
  return 1
}

VIOLATIONS=0
while IFS= read -r file; do
  [[ -f "$file" ]] || continue
  rel="${file#"$SCAN_ROOT/"}"
  is_allowlisted_file "$rel" && continue

  while IFS=: read -r lineno line; do
    [[ -n "$lineno" ]] || continue
    cleaned=$(printf '%s' "$line" | sed -E 's#devflow/context/(constitution|product)\.md##g; s#devflow/context/registry\.md##g; s#devflow/adr/##g; s#\.\./\.\./docs/adr/##g')
    if ! grep -qE "$LEGACY_RE" <<< "$cleaned"; then
      continue
    fi
    is_allowlisted_line "$rel" "$line" && continue
    echo "✗ ${rel}:${lineno}: legacy consumer path: ${line}" >&2
    VIOLATIONS=$((VIOLATIONS + 1))
  done < <(grep -nE "$LEGACY_RE" "$file" 2>/dev/null || true)
done < <(find "$SCAN_ROOT" -type f \( -name '*.md' -o -name '*.sh' -o -name '*.json' -o -name '*.yaml' -o -name '*.yml' -o -name '*.txt' -o -name '*.html' \) | sort)

if [[ $VIOLATIONS -gt 0 ]]; then
  echo "" >&2
  echo "validate-consumer-paths: $VIOLATIONS legacy consumer path violation(s) found" >&2
  exit 1
fi

echo "✓ validate-consumer-paths: 0 unallowlisted legacy path occurrences"
exit 0
