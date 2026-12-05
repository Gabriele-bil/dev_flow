#!/usr/bin/env bash
# inventory-consumer-paths.sh — Per-occurrence inventory of legacy v2 consumer paths (doc 13 §2.6)
# Usage: bash inventory-consumer-paths.sh [--root DIR] [--tsv]
# Scans templates/devflow (or --root DIR) and prints every occurrence of legacy consumer paths.
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SCAN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
TSV_MODE=false

usage() {
  cat <<'EOF'
Usage: inventory-consumer-paths.sh [--root DIR] [--tsv]

Scans plugin sources for legacy v2 consumer doc paths:
  docs/product.md, constitution.md, REGISTRY.md, docs/adr, docs/design.md,
  CLAUDE.md, GEMINI.md, .devflow/config.md

Options:
  --root DIR    Directory to scan (default: templates/devflow)
  --tsv         Emit tab-separated rows (file<TAB>line<TAB>pattern<TAB>text)
  -h, --help    Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ -n "${2:-}" ]] || { echo "inventory-consumer-paths: --root requires DIR" >&2; exit 64; }
      SCAN_ROOT="$2"; shift 2 ;;
    --tsv) TSV_MODE=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "inventory-consumer-paths: unknown option '$1'" >&2; exit 64 ;;
  esac
done

[[ -d "$SCAN_ROOT" ]] || { echo "inventory-consumer-paths: directory not found: $SCAN_ROOT" >&2; exit 1; }
SCAN_ROOT="$(cd "$SCAN_ROOT" && pwd)"

LEGACY_RE='((^|[^A-Za-z0-9_/-])(\./|@)?docs/product\.md|(^|[^A-Za-z0-9_/-])(\./|@)?constitution\.md|(^|[^A-Za-z0-9_/-])(\./|@)?REGISTRY\.md|(^|[^A-Za-z0-9_/-])(\./|@)?docs/adr(/|$|[^A-Za-z0-9_-])|(^|[^A-Za-z0-9_/-])(\./|@)?docs/design\.md|(^|[^A-Za-z0-9_/-])(\./|@)?(CLAUDE|GEMINI)\.md|(^|[^A-Za-z0-9_/-])\.devflow/config\.md)'

TOTAL=0
while IFS= read -r file; do
  [[ -f "$file" ]] || continue
  rel="${file#"$SCAN_ROOT/"}"
  while IFS=: read -r lineno line; do
    [[ -n "$lineno" ]] || continue
    # Skip v3 paths already qualified with devflow/context/ or devflow/adr/
    cleaned=$(printf '%s' "$line" | sed -E 's#devflow/context/(constitution|product)\.md##g; s#devflow/context/registry\.md##g; s#devflow/adr/##g')
    if ! printf '%s\n' "$cleaned" | grep -qE "$LEGACY_RE"; then
      continue
    fi
    pat=$(printf '%s\n' "$cleaned" | grep -oE '((\./|@)?docs/product\.md|(\./|@)?constitution\.md|(\./|@)?REGISTRY\.md|(\./|@)?docs/adr|(\./|@)?docs/design\.md|(\./|@)?(CLAUDE|GEMINI)\.md|\.devflow/config\.md)' | head -1)
    TOTAL=$((TOTAL + 1))
    if [[ "$TSV_MODE" == true ]]; then
      printf '%s\t%s\t%s\t%s\n' "$rel" "$lineno" "$pat" "$line"
    else
      printf '%s:%s [%s] %s\n' "$rel" "$lineno" "$pat" "$line"
    fi
  done < <(grep -nE "$LEGACY_RE" "$file" 2>/dev/null || true)
done < <(find "$SCAN_ROOT" -type f \( -name '*.md' -o -name '*.sh' -o -name '*.json' -o -name '*.yaml' -o -name '*.yml' -o -name '*.txt' -o -name '*.html' \) | sort)

if [[ "$TSV_MODE" == false ]]; then
  echo ""
  echo "Total occurrences: $TOTAL"
fi
exit 0
