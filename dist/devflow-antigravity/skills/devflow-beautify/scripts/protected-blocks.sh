#!/usr/bin/env bash
# protected-blocks.sh — Locate and verify devflow-beautify-ignore-start/end blocks
# Usage: bash protected-blocks.sh <list|snapshot|verify> [args]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: protected-blocks.sh <subcommand> [args]
Subcommands:
  list <file...>                 Print file:start-end lines for protected blocks
  snapshot <out-dir> <file...>   Save protected block contents for later verification
  verify <snap-dir> <file...>    Exit 1 if any protected block changed vs snapshot
  -h, --help                     Show this help
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

SUBCMD="$1"
shift

extract_blocks() {
  local file="$1"
  awk '
    /devflow-beautify-ignore-start/ { in_blk=1; start=NR }
    in_blk { buf = buf $0 "\n" }
    /devflow-beautify-ignore-end/ && in_blk {
      printf "RANGE:%d-%d\n%sEND_BLOCK\n", start, NR, buf
      in_blk=0; buf=""
    }
  ' "$file"
}

case "$SUBCMD" in
  list)
    [ $# -gt 0 ] || { echo "ERROR: list requires <file...>" >&2; exit 2; }
    for f in "$@"; do
      [ -f "$f" ] || continue
      awk -v fname="$f" '
        /devflow-beautify-ignore-start/ { start=NR; in_blk=1 }
        /devflow-beautify-ignore-end/ && in_blk { printf "%s:%d-%d\n", fname, start, NR; in_blk=0 }
      ' "$f"
    done
    ;;

  snapshot)
    SNAP_DIR="${1:-}"
    [ -n "$SNAP_DIR" ] || { echo "ERROR: snapshot requires <out-dir> <file...>" >&2; exit 2; }
    shift
    mkdir -p "$SNAP_DIR"
    for f in "$@"; do
      [ -f "$f" ] || continue
      KEY=$(printf '%s' "$f" | tr '/ ' '__')
      extract_blocks "$f" | sed '/^RANGE:/d' > "$SNAP_DIR/${KEY}.blk"
    done
    ;;

  verify)
    SNAP_DIR="${1:-}"
    [ -n "$SNAP_DIR" ] || { echo "ERROR: verify requires <snap-dir> <file...>" >&2; exit 2; }
    shift
    FAILED=0
    for f in "$@"; do
      [ -f "$f" ] || continue
      KEY=$(printf '%s' "$f" | tr '/ ' '__')
      SNAP_FILE="$SNAP_DIR/${KEY}.blk"
      [ -f "$SNAP_FILE" ] || continue
      CUR=$(mktemp)
      extract_blocks "$f" | sed '/^RANGE:/d' > "$CUR"
      if ! cmp -s "$SNAP_FILE" "$CUR"; then
        echo "$f:1: protected devflow-beautify-ignore block modified"
        FAILED=1
      fi
      rm -f "$CUR"
    done
    exit "$FAILED"
    ;;

  *)
    echo "ERROR: unknown subcommand '$SUBCMD'" >&2
    exit 2
    ;;
esac
