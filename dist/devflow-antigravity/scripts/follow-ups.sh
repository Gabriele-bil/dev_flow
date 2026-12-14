#!/usr/bin/env bash
# follow-ups.sh — versioned registry of deferred work, devflow/follow-ups.md
# (ADR 0049). Every item a step decides not to do now is written here at once,
# with what / why / why deferred, so nothing deferred lives only in a chat.
#
# Usage (from the project root):
#   follow-ups.sh add --title T --from <plan|ship|pr|test|manual> [--feature F]
#                     --what W --why Y --deferred <impossible|missing-dependency|out-of-scope> [--detail D]
#   follow-ups.sh list [--status open|promoted|closed|all] [--json]
#   follow-ups.sh promote <FU-NNN> --feature <NNN_name>
#   follow-ups.sh close <FU-NNN> --reason R
#   follow-ups.sh lint
# Env: DEVFLOW_FOLLOW_UPS_FILE (default devflow/follow-ups.md).
# Exit: 0 ok · 1 not found / lint errors · 2 usage.

set -uo pipefail
export LC_ALL=C

FILE="${DEVFLOW_FOLLOW_UPS_FILE:-devflow/follow-ups.md}"
die() { echo "follow-ups: $1" >&2; exit "${2:-2}"; }
today() { date -u +%Y-%m-%d; }

ensure_file() {
  [ -f "$FILE" ] && return 0
  mkdir -p "$(dirname "$FILE")"
  cat > "$FILE" <<'EOF'
# Follow-ups

Deferred work, written when a step decides not to do it now (ADR 0049).
Managed by `follow-ups.sh` (`add`, `promote`, `close`); `devflow.task FU-NNN` turns an entry into a feature.

## Entries
EOF
}

next_id() {
  local n
  n=$(grep -oE '^## FU-[0-9]{3}' "$FILE" 2>/dev/null | grep -oE '[0-9]{3}' | sort -n | tail -1)
  printf 'FU-%03d' $(( 10#${n:-0} + 1 ))
}

# entries_json — every entry as JSON (id, title, status, from, feature, what, why, deferred, added)
entries_json() {
  [ -f "$FILE" ] || { echo '[]'; return 0; }
  awk '
    function esc(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, " ", s); return s }
    function flush() {
      if (id == "") return
      printf "%s{\"id\":\"%s\",\"title\":\"%s\",\"status\":\"%s\",\"from\":\"%s\",\"what\":\"%s\",\"why\":\"%s\",\"deferred\":\"%s\",\"added\":\"%s\"}", sep, esc(id), esc(title), esc(status), esc(from), esc(what), esc(why), esc(def), esc(added)
      sep = ","; id = ""
    }
    BEGIN { printf "["; sep = "" }
    /^## FU-[0-9]+/ { flush(); id = $2; t = $0; sub(/^## FU-[0-9]+[[:space:]]*(—|-)?[[:space:]]*/, "", t); title = t; status = from = what = why = def = added = ""; next }
    id != "" && /^- \*\*Status:\*\*/          { v = $0; sub(/^- \*\*Status:\*\*[[:space:]]*/, "", v); status = v }
    id != "" && /^- \*\*From:\*\*/            { v = $0; sub(/^- \*\*From:\*\*[[:space:]]*/, "", v); from = v }
    id != "" && /^- \*\*What:\*\*/            { v = $0; sub(/^- \*\*What:\*\*[[:space:]]*/, "", v); what = v }
    id != "" && /^- \*\*Why:\*\*/             { v = $0; sub(/^- \*\*Why:\*\*[[:space:]]*/, "", v); why = v }
    id != "" && /^- \*\*Deferred because:\*\*/ { v = $0; sub(/^- \*\*Deferred because:\*\*[[:space:]]*/, "", v); def = v }
    id != "" && /^- \*\*Added:\*\*/           { v = $0; sub(/^- \*\*Added:\*\*[[:space:]]*/, "", v); added = v }
    END { flush(); printf "]\n" }
  ' "$FILE"
}

set_status() { # set_status <id> <new status text>
  local id="$1" st="$2" tmp
  grep -qE "^## $id( |$)" "$FILE" 2>/dev/null || die "$id not found in $FILE" 1
  tmp=$(mktemp "${FILE}.XXXXXX")
  awk -v id="$id" -v st="$st" '
    /^## FU-[0-9]+/ { cur = $2 }
    cur == id && /^- \*\*Status:\*\*/ { print "- **Status:** " st; next }
    { print }' "$FILE" > "$tmp" && mv "$tmp" "$FILE"
}

CMD="${1:-}"; shift 2>/dev/null || true
case "$CMD" in
  add)
    TITLE="" FROM="" FEATURE="" WHAT="" WHY="" DEFERRED="" DETAIL=""
    while [ $# -gt 0 ]; do
      case "$1" in
        --title) TITLE="$2"; shift 2 ;;
        --from) FROM="$2"; shift 2 ;;
        --feature) FEATURE="$2"; shift 2 ;;
        --what) WHAT="$2"; shift 2 ;;
        --why) WHY="$2"; shift 2 ;;
        --deferred) DEFERRED="$2"; shift 2 ;;
        --detail) DETAIL="$2"; shift 2 ;;
        *) die "unknown option $1" ;;
      esac
    done
    [ -n "$TITLE" ] && [ -n "$WHAT" ] && [ -n "$WHY" ] || die "add needs --title, --what and --why"
    case "$FROM" in plan|ship|pr|test|manual) ;; *) die "--from must be plan|ship|pr|test|manual" ;; esac
    case "$DEFERRED" in impossible|missing-dependency|out-of-scope) ;; *) die "--deferred must be impossible|missing-dependency|out-of-scope" ;; esac
    ensure_file
    # Same title still open → no duplicate
    if entries_json | jq -e --arg t "$TITLE" 'any(.[]; .title == $t and (.status | startswith("open")))' >/dev/null 2>&1; then
      echo "follow-ups: '$TITLE' already open — not added"; exit 0
    fi
    ID=$(next_id)
    {
      printf '\n## %s — %s\n\n' "$ID" "$TITLE"
      printf -- '- **Status:** open\n'
      printf -- '- **From:** %s%s\n' "$FROM" "${FEATURE:+ $FEATURE}"
      printf -- '- **What:** %s\n' "$WHAT"
      printf -- '- **Why:** %s\n' "$WHY"
      printf -- '- **Deferred because:** %s%s\n' "$DEFERRED" "${DETAIL:+ — $DETAIL}"
      printf -- '- **Added:** %s\n' "$(today)"
    } >> "$FILE"
    echo "$ID"
    ;;
  list)
    STATUS="open" JSON=0
    while [ $# -gt 0 ]; do
      case "$1" in --status) STATUS="$2"; shift 2 ;; --json) JSON=1; shift ;; *) die "unknown option $1" ;; esac
    done
    OUT=$(entries_json | jq --arg s "$STATUS" '[.[] | select($s == "all" or (.status | startswith($s)))]')
    if [ "$JSON" -eq 1 ]; then printf '%s\n' "$OUT"
    else printf '%s' "$OUT" | jq -r '.[] | "\(.id)  [\(.status)]  \(.title)  — \(.deferred)"'; fi
    ;;
  promote)
    ID="${1:-}"; shift 2>/dev/null || true; FEATURE=""
    while [ $# -gt 0 ]; do case "$1" in --feature) FEATURE="$2"; shift 2 ;; *) die "unknown option $1" ;; esac; done
    [[ "$ID" =~ ^FU-[0-9]{3}$ ]] && [ -n "$FEATURE" ] || die "usage: promote FU-NNN --feature NNN_name"
    set_status "$ID" "promoted ($FEATURE, $(today))"
    echo "$ID promoted to $FEATURE"
    ;;
  close)
    ID="${1:-}"; shift 2>/dev/null || true; REASON=""
    while [ $# -gt 0 ]; do case "$1" in --reason) REASON="$2"; shift 2 ;; *) die "unknown option $1" ;; esac; done
    [[ "$ID" =~ ^FU-[0-9]{3}$ ]] && [ -n "$REASON" ] || die "usage: close FU-NNN --reason R"
    set_status "$ID" "closed ($REASON, $(today))"
    echo "$ID closed"
    ;;
  lint)
    [ -f "$FILE" ] || { echo "follow-ups: no $FILE"; exit 0; }
    ERR=$(entries_json | jq -r '.[] | select(.what == "" or .why == "" or .deferred == "" or .status == "") | "\(.id): missing What, Why, Deferred because or Status"')
    DUP=$(grep -oE '^## FU-[0-9]{3}' "$FILE" | sort | uniq -d)
    [ -z "$ERR$DUP" ] && { echo "follow-ups: ok"; exit 0; }
    [ -n "$ERR" ] && printf '%s\n' "$ERR"
    [ -n "$DUP" ] && printf 'duplicate id: %s\n' $DUP
    exit 1
    ;;
  -h|--help|"") sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; [ -n "$CMD" ] || exit 2 ;;
  *) die "unknown subcommand $CMD" ;;
esac
