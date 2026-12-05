#!/usr/bin/env bash
# managed-blocks.sh — Safe manipulation of <!-- devflow-managed:start/end:<id> --> blocks
# Usage: bash managed-blocks.sh <replace|remove|check|list> <file> [args]
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: managed-blocks.sh <subcommand> <file> [args]

Subcommands:
  replace <file> <section-id> [content-file|-] [--append] [--conflict-headings H1,H2]
      Replace fenced block if markers exist; otherwise append (unless heading conflict).
      Reads content from [content-file] or stdin when omitted/'-'.
  remove <file> <section-id>
      Delete fenced block; delete file if empty afterward.
  check <file>
      Verify all managed markers in <file> are properly paired (exit 0/1).
  list <file>
      Print managed section IDs found in <file>.
  frontmatter <file> <summary> <read_when> <updated> [owner] [--backlink <index-rel>]
      Ensure YAML frontmatter (and optional > Index: backlink) at top of <file>.
  -h, --help
      Show this help.
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

SUBCMD="$1"
shift

check_markers() {
  local file="$1"
  [ -f "$file" ] || return 0
  awk '
    /<!-- devflow-managed:start:[A-Za-z0-9_.-]+ -->/ {
      line = $0
      sub(/.*<!-- devflow-managed:start:/, "", line)
      sub(/ -->.*/, "", line)
      if (open != "") {
        print "Nested start marker: " line " inside " open > "/dev/stderr"
        bad = 1; exit 1
      }
      open = line
      next
    }
    /<!-- devflow-managed:end:[A-Za-z0-9_.-]+ -->/ {
      line = $0
      sub(/.*<!-- devflow-managed:end:/, "", line)
      sub(/ -->.*/, "", line)
      if (open == "") {
        print "Unpaired end marker: " line > "/dev/stderr"
        bad = 1; exit 1
      }
      if (open != line) {
        print "Mismatched end marker: expected " open ", got " line > "/dev/stderr"
        bad = 1; exit 1
      }
      open = ""
      next
    }
    END {
      if (!bad && open != "") {
        print "Unclosed start marker: " open > "/dev/stderr"
        exit 1
      }
    }
  ' "$file"
}

case "$SUBCMD" in
  check)
    FILE="${1:-}"
    [ -n "$FILE" ] || { echo "ERROR: check requires <file>" >&2; exit 2; }
    check_markers "$FILE"
    ;;

  list)
    FILE="${1:-}"
    [ -n "$FILE" ] || { echo "ERROR: list requires <file>" >&2; exit 2; }
    [ -f "$FILE" ] || exit 0
    grep -oE '<!-- devflow-managed:start:[A-Za-z0-9_.-]+ -->' "$FILE" \
      | sed -E 's/^<!-- devflow-managed:start://; s/ -->$//' || true
    ;;

  replace)
    FILE="${1:-}"
    SEC_ID="${2:-}"
    if [[ -z "$FILE" || -z "$SEC_ID" ]]; then
      echo "ERROR: replace requires <file> <section-id>" >&2
      exit 2
    fi
    shift 2
    CONTENT_SRC="-"
    APPEND_OK=false
    CONFLICT_HEADINGS=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --append) APPEND_OK=true; shift ;;
        --conflict-headings) CONFLICT_HEADINGS="$2"; shift 2 ;;
        frontmatter)
    FILE="${1:-}"
    SUMMARY="${2:-}"
    READ_WHEN="${3:-}"
    UPDATED="${4:-}"
    if [[ -z "$FILE" || -z "$SUMMARY" || -z "$READ_WHEN" || -z "$UPDATED" ]]; then
      echo "ERROR: frontmatter requires <file> <summary> <read_when> <updated> [owner] [--backlink <index-rel>]" >&2
      exit 2
    fi
    shift 4
    OWNER=""
    BACKLINK=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --backlink) BACKLINK="${2:-}"; shift 2 ;;
        *) [ -z "$OWNER" ] && OWNER="$1"; shift ;;
      esac
    done
    [ -f "$FILE" ] || { mkdir -p "$(dirname "$FILE")"; : > "$FILE"; }
    FM_TMP=$(mktemp)
    {
      printf '%s\n' "---"
      printf 'summary: %s\n' "$SUMMARY"
      printf 'read_when: %s\n' "$READ_WHEN"
      printf 'updated: %s\n' "$UPDATED"
      [ -n "$OWNER" ] && printf 'owner: %s\n' "$OWNER"
      printf '%s\n' "---"
      if [ -n "$BACKLINK" ]; then
        printf '> Index: [%s](README.md)\n\n' "$BACKLINK"
      fi
    } > "$FM_TMP"
    BODY_TMP=$(mktemp)
    if head -1 "$FILE" 2>/dev/null | grep -qE '^---[[:space:]]*$'; then
      awk '
        NR == 1 { fm = 1; next }
        fm && /^---[[:space:]]*$/ { fm = 0; after = 1; next }
        fm { next }
        after && /^>[[:space:]]*(Index|Indice):[[:space:]]*\[.*\]\(.*README\.md\)/ { after = 0; skip_blank = 1; next }
        skip_blank && /^[[:space:]]*$/ { skip_blank = 0; next }
        { after = 0; skip_blank = 0; print }
      ' "$FILE" > "$BODY_TMP"
    else
      awk '
        NR == 1 && /^>[[:space:]]*(Index|Indice):[[:space:]]*\[.*\]\(.*README\.md\)/ { skip_blank = 1; next }
        skip_blank && /^[[:space:]]*$/ { skip_blank = 0; next }
        { skip_blank = 0; print }
      ' "$FILE" > "$BODY_TMP"
    fi
    OUT=$(mktemp "${FILE}.XXXXXX")
    cat "$FM_TMP" "$BODY_TMP" > "$OUT"
    mv "$OUT" "$FILE"
    rm -f "$FM_TMP" "$BODY_TMP"
    ;;

  *) CONTENT_SRC="$1"; shift ;;
      esac
    done

    START_MARK="<!-- devflow-managed:start:${SEC_ID} -->"
    END_MARK="<!-- devflow-managed:end:${SEC_ID} -->"

    CTMP=$(mktemp)
    if [ "$CONTENT_SRC" = "-" ]; then
      cat > "$CTMP"
    else
      [ -f "$CONTENT_SRC" ] || { rm -f "$CTMP"; echo "ERROR: content file not found: $CONTENT_SRC" >&2; exit 2; }
      cat "$CONTENT_SRC" > "$CTMP"
    fi

    if [ ! -f "$FILE" ]; then
      mkdir -p "$(dirname "$FILE")"
      {
        printf '%s\n' "$START_MARK"
        cat "$CTMP"
        printf '%s\n' "$END_MARK"
      } > "$FILE"
      rm -f "$CTMP"
      exit 0
    fi

    check_markers "$FILE" || { rm -f "$CTMP"; exit 2; }

    if grep -qF "$START_MARK" "$FILE"; then
      OUT=$(mktemp "${FILE}.XXXXXX")
      awk -v s="$START_MARK" -v e="$END_MARK" -v cf="$CTMP" '
        $0 == s {
          print s
          while ((getline cline < cf) > 0) print cline
          close(cf)
          skip = 1
          next
        }
        skip && $0 == e {
          print e
          skip = 0
          next
        }
        !skip { print }
      ' "$FILE" > "$OUT"
      mv "$OUT" "$FILE"
      rm -f "$CTMP"
      exit 0
    fi

    # Markers for SEC_ID absent — check heading conflicts if requested
    if [ "$APPEND_OK" = false ] && [ -n "$CONFLICT_HEADINGS" ]; then
      IFS=',' read -ra HEADS <<< "$CONFLICT_HEADINGS"
      for h in "${HEADS[@]}"; do
        if grep -qE "^#+[[:space:]]+${h}[[:space:]]*$" "$FILE"; then
          rm -f "$CTMP"
          echo "CONFLICT: marker-less section matching '$h' in $FILE" >&2
          exit 3
        fi
      done
    fi

    OUT=$(mktemp "${FILE}.XXXXXX")
    cat "$FILE" > "$OUT"
    [ -s "$OUT" ] && printf '\n' >> "$OUT"
    {
      printf '%s\n' "$START_MARK"
      cat "$CTMP"
      printf '%s\n' "$END_MARK"
    } >> "$OUT"
    mv "$OUT" "$FILE"
    rm -f "$CTMP"
    ;;

  remove)
    FILE="${1:-}"
    SEC_ID="${2:-}"
    if [[ -z "$FILE" || -z "$SEC_ID" ]]; then
      echo "ERROR: remove requires <file> <section-id>" >&2
      exit 2
    fi
    [ -f "$FILE" ] || exit 0
    check_markers "$FILE" || exit 2

    START_MARK="<!-- devflow-managed:start:${SEC_ID} -->"
    END_MARK="<!-- devflow-managed:end:${SEC_ID} -->"
    grep -qF "$START_MARK" "$FILE" || exit 0

    OUT=$(mktemp "${FILE}.XXXXXX")
    awk -v s="$START_MARK" -v e="$END_MARK" '
      $0 == s { skip = 1; next }
      skip && $0 == e { skip = 0; next }
      !skip { print }
    ' "$FILE" > "$OUT"
    if [ -z "$(tr -d '[:space:]' < "$OUT")" ]; then
      rm -f "$OUT" "$FILE"
    else
      mv "$OUT" "$FILE"
    fi
    ;;

  frontmatter)
    FILE="${1:-}"
    SUMMARY="${2:-}"
    READ_WHEN="${3:-}"
    UPDATED="${4:-}"
    if [[ -z "$FILE" || -z "$SUMMARY" || -z "$READ_WHEN" || -z "$UPDATED" ]]; then
      echo "ERROR: frontmatter requires <file> <summary> <read_when> <updated> [owner] [--backlink <index-rel>]" >&2
      exit 2
    fi
    shift 4
    OWNER=""
    BACKLINK=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --backlink) BACKLINK="${2:-}"; shift 2 ;;
        *) [ -z "$OWNER" ] && OWNER="$1"; shift ;;
      esac
    done
    [ -f "$FILE" ] || { mkdir -p "$(dirname "$FILE")"; : > "$FILE"; }
    FM_TMP=$(mktemp)
    {
      printf '%s\n' "---"
      printf 'summary: %s\n' "$SUMMARY"
      printf 'read_when: %s\n' "$READ_WHEN"
      printf 'updated: %s\n' "$UPDATED"
      [ -n "$OWNER" ] && printf 'owner: %s\n' "$OWNER"
      printf '%s\n' "---"
      if [ -n "$BACKLINK" ]; then
        printf '> Index: [%s](README.md)\n\n' "$BACKLINK"
      fi
    } > "$FM_TMP"
    BODY_TMP=$(mktemp)
    if head -1 "$FILE" 2>/dev/null | grep -qE '^---[[:space:]]*$'; then
      awk '
        NR == 1 { fm = 1; next }
        fm && /^---[[:space:]]*$/ { fm = 0; after = 1; next }
        fm { next }
        after && /^>[[:space:]]*(Index|Indice):[[:space:]]*\[.*\]\(.*README\.md\)/ { after = 0; skip_blank = 1; next }
        skip_blank && /^[[:space:]]*$/ { skip_blank = 0; next }
        { after = 0; skip_blank = 0; print }
      ' "$FILE" > "$BODY_TMP"
    else
      awk '
        NR == 1 && /^>[[:space:]]*(Index|Indice):[[:space:]]*\[.*\]\(.*README\.md\)/ { skip_blank = 1; next }
        skip_blank && /^[[:space:]]*$/ { skip_blank = 0; next }
        { skip_blank = 0; print }
      ' "$FILE" > "$BODY_TMP"
    fi
    OUT=$(mktemp "${FILE}.XXXXXX")
    cat "$FM_TMP" "$BODY_TMP" > "$OUT"
    mv "$OUT" "$FILE"
    rm -f "$FM_TMP" "$BODY_TMP"
    ;;

  *)
    echo "ERROR: unknown subcommand '$SUBCMD'" >&2
    usage >&2
    exit 2
    ;;
esac
