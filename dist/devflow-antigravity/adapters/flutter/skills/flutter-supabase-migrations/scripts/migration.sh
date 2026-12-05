#!/usr/bin/env bash
# migration.sh — Create, lint (RLS enforcement), or dry-run push Supabase migrations
# Exit: 0 = clean/ok, 1 = RLS/check violation, 2 = missing CLI or usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: migration.sh <new|check|push> [args...]
  new <snake_case_name>   Run `supabase migration new <name>`
  check [path ...]        Verify every `create table` migration enables row level security
  push                    Run `supabase db push --dry-run` then `supabase db push`
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

SUB="$1"; shift
case "$SUB" in
  new)
    [ $# -ge 1 ] || { echo "ERROR: migration name required" >&2; exit 2; }
    command -v supabase >/dev/null 2>&1 || { echo "ERROR: supabase CLI not installed" >&2; exit 2; }
    exec supabase migration new "$1"
    ;;
  check)
    TARGETS=("$@")
    [ ${#TARGETS[@]} -gt 0 ] || TARGETS=("supabase/migrations")
    SQLS=$(find "${TARGETS[@]}" -type f -name '*.sql' 2>/dev/null || true)
    VIOL=0
    if [[ -n "$SQLS" ]]; then
      while IFS= read -r f; do
        [ -n "$f" ] || continue
        if grep -qiE 'create[[:space:]]+table' "$f" && ! grep -qiE 'enable[[:space:]]+row[[:space:]]+level[[:space:]]+security' "$f"; then
          echo "$f:1: migration creates table without 'enable row level security'"
          VIOL=1
        fi
      done <<< "$SQLS"
    fi
    [ "$VIOL" -eq 0 ] && exit 0 || exit 1
    ;;
  push)
    command -v supabase >/dev/null 2>&1 || { echo "ERROR: supabase CLI not installed" >&2; exit 2; }
    supabase db push --dry-run
    exec supabase db push
    ;;
  *) echo "ERROR: unknown subcommand '$SUB'" >&2; exit 2 ;;
esac
