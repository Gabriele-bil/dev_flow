#!/usr/bin/env bash
# render-makefile.sh — Render templates/Makefile.template into a Flutter project Makefile
# Exit: 0 = written (or printed), 1 = target exists (use --force), 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage: render-makefile.sh --project-name <name> [--with supabase] [--out <path>] [--force] [--dry-run]
Renders the Flutter adapter Makefile template: substitutes {{project-name}}, keeps
optional blocks named by --with (repeatable), drops the others.
  --out      destination (default: ./Makefile)
  --force    overwrite an existing destination
  --dry-run  print to stdout, write nothing
Optional blocks: supabase
USAGE
}

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
TEMPLATE="$SCRIPT_DIR/../templates/Makefile.template"
NAME="" OUT="Makefile" FORCE=0 DRY_RUN=0 WITH=" "
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) usage; exit 0 ;;
    --project-name) NAME="${2:-}"; shift 2 ;;
    --with)
      case "${2:-}" in supabase) WITH="$WITH${2} " ;; *) echo "ERROR: unknown block '${2:-}' (known: supabase)" >&2; exit 2 ;; esac
      shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) echo "ERROR: unknown option '$1'" >&2; usage >&2; exit 2 ;;
  esac
done

[ -n "$NAME" ] || { echo "ERROR: --project-name required" >&2; exit 2; }
[ -f "$TEMPLATE" ] || { echo "ERROR: template not found: $TEMPLATE" >&2; exit 2; }
if [ "$DRY_RUN" -eq 0 ] && [ -e "$OUT" ] && [ "$FORCE" -eq 0 ]; then
  echo "ERROR: $OUT exists — merge by hand or pass --force" >&2
  exit 1
fi

render() {
  awk -v with="$WITH" -v name="$NAME" '
    /^#>>> [a-z]+$/ { blk = $2; keep = index(with, " " blk " ") > 0; inblk = 1; next }
    /^#<<< [a-z]+$/ { inblk = 0; next }
    inblk && !keep { next }
    { gsub(/\{\{project-name\}\}/, name); print }
  ' "$TEMPLATE"
}

if [ "$DRY_RUN" -eq 1 ]; then
  render
  exit 0
fi
tmp=$(mktemp "${OUT}.XXXXXX")
render > "$tmp" && mv -f "$tmp" "$OUT"
echo "Makefile written: $OUT (blocks:${WITH% })"
