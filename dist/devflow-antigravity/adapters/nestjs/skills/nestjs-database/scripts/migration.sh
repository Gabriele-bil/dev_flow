#!/usr/bin/env bash
# migration.sh — Generate or run NestJS ORM migrations (TypeORM or Prisma, auto-detected)
# Exit: 0 = ok, 1 = command error, 2 = undetected ORM or missing args
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: migration.sh <generate|run> [name] [--root <dir>] [--dry-run]
Detects Prisma (prisma/schema.prisma | prisma.config.ts) vs TypeORM (typeorm in package.json)
and executes or prints the matching migration command.
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

ACTION="$1"; shift
NAME=""
ROOT="."
DRY_RUN=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --root) [ $# -ge 2 ] || exit 2; ROOT="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) [ -z "$NAME" ] && NAME="$1"; shift ;;
  esac
done

ORM=""
if [[ -f "$ROOT/prisma/schema.prisma" || -f "$ROOT/prisma.config.ts" ]]; then
  ORM="prisma"
elif [[ -f "$ROOT/package.json" ]] && grep -q '"typeorm"' "$ROOT/package.json"; then
  ORM="typeorm"
else
  echo "ERROR: neither Prisma schema nor TypeORM dependency found under $ROOT" >&2
  exit 2
fi

case "$ORM:$ACTION" in
  prisma:generate)
    [ -n "$NAME" ] || { echo "ERROR: migration name required" >&2; exit 2; }
    CMD=(pnpm exec prisma migrate dev --create-only --name "$NAME")
    ;;
  prisma:run)
    CMD=(pnpm exec prisma migrate deploy)
    ;;
  typeorm:generate)
    [ -n "$NAME" ] || { echo "ERROR: migration name required" >&2; exit 2; }
    CMD=(pnpm exec typeorm-ts-node-commonjs migration:generate "src/migrations/$NAME")
    ;;
  typeorm:run)
    CMD=(pnpm run typeorm migration:run)
    ;;
  *)
    echo "ERROR: unknown action '$ACTION' (use generate|run)" >&2
    exit 2
    ;;
esac

if [[ "$DRY_RUN" -eq 1 ]]; then
  printf '%s\n' "${CMD[*]}"
  exit 0
fi
(cd "$ROOT" && exec "${CMD[@]}")
