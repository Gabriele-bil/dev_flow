#!/usr/bin/env bash
# playbook.sh — Deterministic AI anti-pattern playbook operations for devflow/playbook.md (ADR 0036).
# Pure bash + awk (jq optional for telemetry).
#
# Usage (from project root):
#   playbook.sh query [--paths <p>...] [--plan <plan.md> --slice <N>] [--step plan|implement|test|ship] [--domain <d>] [--max N] [--format brief|full] [--feature F]
#   playbook.sh match --title "<t>" --scope "<glob>"
#   playbook.sh add --title "<t>" --scope "<glob>" --anti-pattern "<ap>" --fix "<fix>" [--steps S] [--domain D] [--status candidate|active] [--seen SRC] [--why W] [--detect CMD] [--source S] [--feature F]
#   playbook.sh seen <AP-NNN> --source "<src>" [--feature F]
#   playbook.sh status <AP-NNN> <candidate|active|enforced|retired> [--reason R]
#   playbook.sh enforce <AP-NNN> [--detect "<cmd>"] [--ratchet <N>]
#   playbook.sh check [--promote-enforced]
#   playbook.sh prune --stale [--threshold N]
#   playbook.sh recurrence <AP-NNN> [--feature F]
#   playbook.sh lint
#   playbook.sh stats
#   playbook.sh renumber
#
# Exit codes: 0 ok · 1 no match / not found / check failure · 2 usage or lint error

set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$PLUGIN_ROOT/hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1

PLAYBOOK_FILE="${DEVFLOW_PLAYBOOK_FILE:-devflow/playbook.md}"
HAS_JQ=""; command -v jq >/dev/null 2>&1 && HAS_JQ=1

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; }
die() { printf 'playbook: %s\n' "$1" >&2; exit "${2:-2}"; }

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

_emit_metric() {
  local json_row="$1" feat="${2:-}"
  [ -n "$HAS_JQ" ] || return 0
  command -v df_metric >/dev/null 2>&1 || return 0
  set +u
  df_metrics_dir >/dev/null 2>&1 || { set -u; return 0; }
  df_metric playbook "$json_row" "${feat:+artifact}"
  set -u
}

_update_frontmatter_date() {
  local f="$1" today tmp
  today=$(date -u +%Y-%m-%d)
  tmp=$(mktemp "$f.XXXXXX") || return 1
  awk -v d="$today" '
    NR==1 && /^---[[:space:]]*$/ { fm=1; print; next }
    fm && /^---[[:space:]]*$/ { fm=0; print; next }
    fm && /^updated:[[:space:]]*/ { print "updated: " d; next }
    { print }
  ' "$f" > "$tmp" && mv -f "$tmp" "$f" || { rm -f "$tmp"; return 1; }
}

_LOCK_DIR=""
_acquire_lock() {
  local target="$1" tries=0
  _LOCK_DIR="${target}.lock"
  while ! mkdir "$_LOCK_DIR" 2>/dev/null; do
    tries=$((tries + 1))
    if [ "$tries" -gt 50 ]; then
      rm -rf "$_LOCK_DIR" 2>/dev/null || true
    fi
    [ "$tries" -gt 60 ] && die "could not acquire lock $_LOCK_DIR" 2
    sleep 0.05
  done
}
_release_lock() {
  [ -n "${_LOCK_DIR:-}" ] && rm -rf "$_LOCK_DIR" 2>/dev/null || true
  _LOCK_DIR=""
}

_ensure_entries_heading() {
  [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found (run /devflow.setup or devflow.init)" 1
  if ! grep -q '^## Entries' "$PLAYBOOK_FILE" 2>/dev/null; then
    printf '\n## Entries\n' >> "$PLAYBOOK_FILE"
  fi
}

SUBCMD="$1"
shift

case "$SUBCMD" in
  query)
    PATHS=() STEP="" DOMAIN="" MAX="" FORMAT="brief" FEAT="" PLAN_PATH="" SLICE_NUM=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --paths)
          shift
          while [[ $# -gt 0 && "${1:-}" != --* ]]; do
            PATHS+=("$1"); shift
          done
          ;;
        --plan) PLAN_PATH="$2"; shift 2 ;;
        --slice) SLICE_NUM="$2"; shift 2 ;;
        --step) STEP="$2"; shift 2 ;;
        --domain) DOMAIN="$2"; shift 2 ;;
        --max) MAX="$2"; shift 2 ;;
        --format) FORMAT="$2"; shift 2 ;;
        --feature) FEAT="$2"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) die "query: unknown option $1" 2 ;;
      esac
    done
    if [ -n "$SLICE_NUM" ]; then
      [ -n "$MAX" ] || MAX=3
      [ -n "$STEP" ] || STEP="implement"
      if [ -z "$PLAN_PATH" ] && [ -n "$FEAT" ] && [ -f "devflow/features/$FEAT/plan.md" ]; then
        PLAN_PATH="devflow/features/$FEAT/plan.md"
      fi
      if [ -z "$PLAN_PATH" ] && [ -x "$SCRIPT_DIR/devflow-state.sh" ]; then
        _res_feat=$(bash "$SCRIPT_DIR/devflow-state.sh" resolve 2>/dev/null || true)
        [ -n "$_res_feat" ] && [ -f "devflow/features/$_res_feat/plan.md" ] && PLAN_PATH="devflow/features/$_res_feat/plan.md"
      fi
      if [ -n "$PLAN_PATH" ] && [ -f "$PLAN_PATH" ]; then
        while IFS= read -r _sp; do
          [ -n "$_sp" ] && PATHS+=("$_sp")
        done < <(awk -v target="$SLICE_NUM" '
          /^## File List/ { in_fl=1; next }
          in_fl && /^## / { exit }
          !in_fl { next }
          /^\*\*Slice[[:space:]]+/ {
            if (match($0, /^\*\*Slice[[:space:]]+[0-9]+/)) {
              sid = substr($0, RSTART + 8, RLENGTH - 8) + 0
              in_slice = (sid == (target + 0))
            } else {
              in_slice = 0
            }
            next
          }
          in_slice && /^###[[:space:]]+.*`[^`]+`/ {
            line = $0
            sub(/^###[^`]*`/, "", line)
            sub(/`.*/, "", line)
            if (line != "") print line
          }
        ' "$PLAN_PATH")
      fi
    fi
    [ -n "$MAX" ] || MAX=5
    [ -f "$PLAYBOOK_FILE" ] || exit 0
    PATHS_STR=""
    if [ ${#PATHS[@]} -gt 0 ]; then
      PATHS_STR=$(printf '%s\n' "${PATHS[@]}" | paste -sd '|' -)
    fi

    MATCHED_IDS=""
    OUT=$(awk -v paths_str="$PATHS_STR" -v step="$STEP" -v dom="$DOMAIN" -v max="$MAX" -v fmt="$FORMAT" '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      function glob_to_re(g,    i, ch, re, has_slash) {
        gsub(/`/, "", g); g = trim(g)
        has_slash = (index(g, "/") > 0)
        re = ""; i = 1
        while (i <= length(g)) {
          if (substr(g, i, 3) == "**/") { re = re "(^|.*/)"; i += 3; continue }
          if (substr(g, i, 3) == "/**") { re = re "(/.*|$)"; i += 3; continue }
          if (substr(g, i, 2) == "**") { re = re ".*"; i += 2; continue }
          ch = substr(g, i, 1)
          if (ch == "*") re = re "[^/]*"
          else if (ch == "?") re = re "[^/]"
          else if (index(".+()[]{}^$|", ch) > 0) re = re "\\" ch
          else re = re ch
          i++
        }
        if (!has_slash && substr(re, 1, 7) != "(^|.*/)") return "(^|.*/)" re "$"
        return "^" re "$"
      }
      function match_any_path(scope_globs,    ng, gl, k, pi, re) {
        if (npaths == 0) return 1
        ng = split(scope_globs, gl, ",")
        for (k = 1; k <= ng; k++) {
          re = glob_to_re(gl[k])
          for (pi = 1; pi <= npaths; pi++) {
            if (parr[pi] ~ re) return 1
          }
        }
        return 0
      }
      function flush_entry(    ok_step, p_match, d_match) {
        if (eid == "") return
        if (tolower(estatus) ~ /^retired/) return
        if (step != "" && esteps != "") {
          if (index(tolower(esteps), tolower(step)) == 0) return
        }
        p_match = match_any_path(eglobs)
        d_match = (dom != "" && tolower(edomain) == tolower(dom))
        if (npaths > 0) {
          if (p_match) {
            prim_cnt++
            prim[prim_cnt] = eid
          } else if (d_match) {
            sec_cnt++
            sec[sec_cnt] = eid
          }
        } else if (d_match || dom == "") {
          prim_cnt++
          prim[prim_cnt] = eid
        }
        if (p_match || d_match || (npaths == 0 && dom == "")) {
          e_title[eid] = etitle
          e_status[eid] = estatus
          e_globs[eid] = eglobs
          e_fix[eid] = efix
          e_raw[eid] = eraw
        }
      }
      BEGIN {
        npaths = (paths_str == "" ? 0 : split(paths_str, parr, /\|/))
        in_entries = 0; in_comment = 0; eid = ""; prim_cnt = 0; sec_cnt = 0
      }
      {
        if ($0 ~ /<!--/) { in_comment = 1 }
        if (in_comment) {
          if ($0 ~ /-->/) in_comment = 0
          next
        }
        if ($0 ~ /^## Entries[[:space:]]*$/) { in_entries = 1; next }
        if (!in_entries) next
        if ($0 ~ /^## / && $0 !~ /^## Entries/) { flush_entry(); eid = ""; in_entries = 0; next }
        if ($0 ~ /^### AP-[0-9]{3} — /) {
          flush_entry()
          eid = substr($0, 5, 6)
          etitle = $0; sub(/^### AP-[0-9]{3}[[:space:]]*(—|-)[[:space:]]*/, "", etitle)
          estatus = "active"; eglobs = ""; esteps = ""; edomain = ""; efix = ""; eraw = $0
          next
        }
        if (eid != "") {
          eraw = eraw "\n" $0
          if ($0 ~ /^- \*\*Status:\*\*/) {
            v = $0; sub(/^- \*\*Status:\*\*[[:space:]]*/, "", v); estatus = trim(v)
          } else if ($0 ~ /^- \*\*Scope:\*\*/) {
            v = $0; sub(/^- \*\*Scope:\*\*[[:space:]]*/, "", v)
            # Scope: `glob1, glob2` · steps: a, b · domain: d
            nparts = split(v, pts, "·")
            eglobs = trim(pts[1]); gsub(/`/, "", eglobs)
            for (i = 2; i <= nparts; i++) {
              p = trim(pts[i])
              if (p ~ /^steps:/) { sub(/^steps:[[:space:]]*/, "", p); esteps = trim(p) }
              else if (p ~ /^domain:/) { sub(/^domain:[[:space:]]*/, "", p); edomain = trim(p) }
            }
          } else if ($0 ~ /^- \*\*Fix:\*\*/) {
            v = $0; sub(/^- \*\*Fix:\*\*[[:space:]]*/, "", v); efix = trim(v)
          }
        }
      }
      END {
        flush_entry()
        shown = 0
        for (i = 1; i <= prim_cnt && shown < max; i++) {
          id = prim[i]; out_ids[++shown] = id
        }
        for (i = 1; i <= sec_cnt && shown < max; i++) {
          id = sec[i]; out_ids[++shown] = id
        }
        for (i = 1; i <= shown; i++) {
          id = out_ids[i]
          if (fmt == "full") {
            if (i > 1) print ""
            print e_raw[id]
          } else {
            cand = (tolower(e_status[id]) == "candidate" ? " (candidate)" : "")
            printf "• %s [%s] %s → %s [playbook:%s]%s\n", id, e_globs[id], e_title[id], e_fix[id], id, cand
          }
          id_list = (id_list == "" ? id : id_list "," id)
        }
        if (id_list != "") printf "__IDS__:%s\n", id_list > "/dev/stderr"
      }
    ' "$PLAYBOOK_FILE" 2>"/tmp/df-pb-ids.$$" || true)

    MATCHED_IDS=$(sed -n 's/^__IDS__://p' "/tmp/df-pb-ids.$$" 2>/dev/null || true)
    rm -f "/tmp/df-pb-ids.$$"
    if [ -n "$OUT" ]; then
      printf '%s\n' "$OUT"
      if [ -n "$HAS_JQ" ] && [ -n "$MATCHED_IDS" ]; then
        _emit_metric "$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg step "$STEP" \
          --arg ids "$MATCHED_IDS" --arg feat "$FEAT" --argjson pc "${#PATHS[@]}" \
          '{ts:$ts, event:"playbook.query", step:(if $step=="" then null else $step end),
            ids:($ids|split(",")), paths_count:$pc, feature:(if $feat=="" then null else $feat end)} | with_entries(select(.value != null))')" "$FEAT"
      fi
    fi
    ;;

  match)
    TITLE="" SCOPE=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --title) TITLE="$2"; shift 2 ;;
        --scope) SCOPE="$2"; shift 2 ;;
        *) die "match: unknown option $1" 2 ;;
      esac
    done
    [ -n "$TITLE" ] && [ -n "$SCOPE" ] || die "match requires --title and --scope" 2
    [ -f "$PLAYBOOK_FILE" ] || exit 1
    FOUND_ID=$(awk -v q_title="$TITLE" -v q_scope="$SCOPE" '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      function norm_toks(s, arr,    t, n, i, k) {
        delete arr
        s = tolower(s); gsub(/[^a-z0-9]+/, " ", s)
        n = split(s, t, " ")
        k = 0
        for (i = 1; i <= n; i++) {
          if (length(t[i]) >= 2 && !(t[i] in arr)) { arr[t[i]] = 1; k++ }
        }
        return k
      }
      function jaccard(s1, s2,    a1, a2, k1, k2, inter, un, w) {
        k1 = norm_toks(s1, a1); k2 = norm_toks(s2, a2)
        if (k1 == 0 || k2 == 0) return 0
        inter = 0; un = 0
        for (w in a1) { un++; if (w in a2) inter++ }
        for (w in a2) { if (!(w in a1)) un++ }
        return (un > 0 ? inter / un : 0)
      }
      function scope_overlap(s1, s2,    a1, a2, n1, n2, i, j, x, y) {
        gsub(/`/, "", s1); gsub(/`/, "", s2)
        n1 = split(s1, a1, ","); n2 = split(s2, a2, ",")
        for (i = 1; i <= n1; i++) {
          x = trim(a1[i])
          for (j = 1; j <= n2; j++) {
            y = trim(a2[j])
            if (x != "" && x == y) return 1
          }
        }
        return 0
      }
      function check_cur(    j1, j2) {
        if (eid == "" || tolower(estatus) ~ /^retired/) return 0
        if (!scope_overlap(eglobs, q_scope)) return 0
        j1 = jaccard(etitle, q_title)
        j2 = jaccard(eap, q_title)
        if (j1 >= 0.6 || j2 >= 0.6) { print eid; return 1 }
        return 0
      }
      BEGIN { in_entries=0; in_comment=0; eid="" }
      {
        if ($0 ~ /<!--/) in_comment = 1
        if (in_comment) { if ($0 ~ /-->/) in_comment = 0; next }
        if ($0 ~ /^## Entries[[:space:]]*$/) { in_entries = 1; next }
        if (!in_entries) next
        if ($0 ~ /^### AP-[0-9]{3} — /) {
          if (check_cur()) exit 0
          eid = substr($0, 5, 6)
          etitle = $0; sub(/^### AP-[0-9]{3}[[:space:]]*(—|-)[[:space:]]*/, "", etitle)
          estatus = "active"; eglobs = ""; eap = ""
          next
        }
        if (eid != "") {
          if ($0 ~ /^- \*\*Status:\*\*/) { v=$0; sub(/^- \*\*Status:\*\*[[:space:]]*/, "", v); estatus=trim(v) }
          else if ($0 ~ /^- \*\*Scope:\*\*/) { v=$0; sub(/^- \*\*Scope:\*\*[[:space:]]*/, "", v); split(v, pts, "·"); eglobs=trim(pts[1]) }
          else if ($0 ~ /^- \*\*Anti-pattern:\*\*/) { v=$0; sub(/^- \*\*Anti-pattern:\*\*[[:space:]]*/, "", v); eap=trim(v) }
        }
      }
      END { check_cur() }
    ' "$PLAYBOOK_FILE" | head -1)
    if [ -n "$FOUND_ID" ]; then
      printf '%s\n' "$FOUND_ID"
      exit 0
    fi
    exit 1
    ;;

  add)
    TITLE="" SCOPE="" STEPS="plan,implement" DOMAIN="general" STATUS="active"
    SEEN_SRC="manual" AP="" WHY="" FIX="" DETECT="" SOURCE="manual" FEAT=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --title) TITLE="$2"; shift 2 ;;
        --scope) SCOPE="$2"; shift 2 ;;
        --steps) STEPS="$2"; shift 2 ;;
        --domain) DOMAIN="$2"; shift 2 ;;
        --status) STATUS="$2"; shift 2 ;;
        --seen) SEEN_SRC="$2"; shift 2 ;;
        --anti-pattern) AP="$2"; shift 2 ;;
        --why) WHY="$2"; shift 2 ;;
        --fix) FIX="$2"; shift 2 ;;
        --detect) DETECT="$2"; shift 2 ;;
        --source) SOURCE="$2"; shift 2 ;;
        --feature) FEAT="$2"; shift 2 ;;
        *) die "add: unknown option $1" 2 ;;
      esac
    done
    [ -n "$TITLE" ] && [ -n "$SCOPE" ] && [ -n "$AP" ] && [ -n "$FIX" ] \
      || die "add requires --title, --scope, --anti-pattern, and --fix" 2
    case "$STATUS" in candidate|active|enforced|retired) ;; *) die "add: invalid status '$STATUS'" 2 ;; esac
    _ensure_entries_heading

    # Dedup first
    MATCH_ID=$(bash "$0" match --title "$TITLE" --scope "$SCOPE" 2>/dev/null || true)
    if [ -n "$MATCH_ID" ]; then
      bash "$0" seen "$MATCH_ID" --source "$SEEN_SRC" ${FEAT:+--feature "$FEAT"}
      exit 0
    fi

    # Cap at 3 new candidate entries per feature (D9)
    if [ "$STATUS" = "candidate" ] && [ -n "$FEAT" ]; then
      CAND_CNT=$(awk -v f="$FEAT" '
        BEGIN { in_entries=0; in_comment=0; is_cand=0; cnt=0 }
        /<!--/ { in_comment=1 }
        in_comment { if (/-->/) in_comment=0; next }
        /^## Entries/ { in_entries=1; next }
        !in_entries { next }
        /^### AP-/ { is_cand=0; next }
        /^- \*\*Status:\*\* candidate/ { is_cand=1; next }
        /^- \*\*Seen:\*\*/ && is_cand && index($0, f) > 0 { cnt++ }
        END { print cnt+0 }
      ' "$PLAYBOOK_FILE")
      if [ "${CAND_CNT:-0}" -ge 3 ]; then
        echo "playbook: candidate cap (3/feature) reached for $FEAT — skipped '$TITLE'"
        exit 0
      fi
    fi

    _acquire_lock "$PLAYBOOK_FILE"
    MAX_NUM=$(awk '
      BEGIN { in_comment=0; m=0 }
      /<!--/ { in_comment=1 }
      in_comment { if (/-->/) in_comment=0; next }
      /^### AP-[0-9]{3}/ { n = substr($0, 8, 3) + 0; if (n > m) m = n }
      END { print m }
    ' "$PLAYBOOK_FILE")
    NEXT_ID=$(printf 'AP-%03d' "$(( ${MAX_NUM:-0} + 1 ))")

    TMP=$(mktemp "$PLAYBOOK_FILE.XXXXXX") || { _release_lock; die "mktemp failed" 2; }
    cp "$PLAYBOOK_FILE" "$TMP"
    {
      printf '\n### %s — %s\n' "$NEXT_ID" "$TITLE"
      printf -- '- **Status:** %s\n' "$STATUS"
      printf -- '- **Scope:** `%s` · steps: %s · domain: %s\n' "$SCOPE" "$STEPS" "$DOMAIN"
      printf -- '- **Seen:** 1 — %s\n' "$SEEN_SRC"
      printf -- '- **Anti-pattern:** %s\n' "$AP"
      [ -n "$WHY" ] && printf -- '- **Why wrong:** %s\n' "$WHY"
      printf -- '- **Fix:** %s\n' "$FIX"
      [ -n "$DETECT" ] && printf -- '- **Detect:** %s\n' "$DETECT"
    } >> "$TMP"
    mv -f "$TMP" "$PLAYBOOK_FILE" || { rm -f "$TMP"; _release_lock; die "write failed" 2; }
    _update_frontmatter_date "$PLAYBOOK_FILE" || true
    _release_lock

    if [ -n "$HAS_JQ" ]; then
      _emit_metric "$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg id "$NEXT_ID" \
        --arg src "$SOURCE" --arg st "$STATUS" --arg feat "$FEAT" \
        '{ts:$ts, event:"playbook.add", id:$id, source:$src, status:$st, feature:(if $feat=="" then null else $feat end)} | with_entries(select(.value != null))')" "$FEAT"
    fi
    echo "playbook: added $NEXT_ID ($STATUS) — $TITLE"
    ;;

  seen)
    TARGET_ID="${1:-}"
    shift || die "usage: seen <AP-NNN> --source <src> [--feature F]" 2
    SEEN_SRC="" FEAT=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --source) SEEN_SRC="$2"; shift 2 ;;
        --feature) FEAT="$2"; shift 2 ;;
        *) die "seen: unknown option $1" 2 ;;
      esac
    done
    [ -n "$TARGET_ID" ] && [ -n "$SEEN_SRC" ] || die "seen requires <AP-NNN> and --source" 2
    [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found" 1

    _acquire_lock "$PLAYBOOK_FILE"
    TMP=$(mktemp "$PLAYBOOK_FILE.XXXXXX") || { _release_lock; die "mktemp failed" 2; }
    NEW_CNT=$(awk -v id="$TARGET_ID" -v src="$SEEN_SRC" -v out="$TMP" '
      BEGIN { in_comment=0; cur=""; found=0; cnt=0 }
      {
        if ($0 ~ /<!--/) in_comment = 1
        if (in_comment) {
          print $0 > out
          if ($0 ~ /-->/) in_comment = 0
          next
        }
        if ($0 ~ /^### AP-[0-9]{3} — /) cur = substr($0, 5, 6)
        if (cur == id && $0 ~ /^- \*\*Seen:\*\*/) {
          found = 1
          line = $0
          sub(/^- \*\*Seen:\*\*[[:space:]]*/, "", line)
          match(line, /^[0-9]+/)
          cnt = (RSTART > 0 ? substr(line, RSTART, RLENGTH) + 0 : 0) + 1
          rest = substr(line, RSTART + RLENGTH)
          sub(/^[[:space:]]*(—|-)[[:space:]]*/, "", rest)
          if (rest == "") new_line = "- **Seen:** " cnt " — " src
          else if (index(rest, src) > 0) new_line = "- **Seen:** " cnt " — " rest
          else new_line = "- **Seen:** " cnt " — " rest ", " src
          print new_line > out
          next
        }
        print $0 > out
      }
      END { if (found) print cnt; else print 0 }
    ' "$PLAYBOOK_FILE")
    if [ "${NEW_CNT:-0}" -eq 0 ]; then
      rm -f "$TMP"; _release_lock; die "seen: $TARGET_ID not found in $PLAYBOOK_FILE" 1
    fi
    mv -f "$TMP" "$PLAYBOOK_FILE" || { rm -f "$TMP"; _release_lock; die "write failed" 2; }
    _update_frontmatter_date "$PLAYBOOK_FILE" || true
    _release_lock

    if [ -n "$HAS_JQ" ]; then
      _emit_metric "$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg id "$TARGET_ID" \
        --arg src "$SEEN_SRC" --arg feat "$FEAT" --argjson s "$NEW_CNT" \
        '{ts:$ts, event:"playbook.seen", id:$id, seen:$s, source:$src, feature:(if $feat=="" then null else $feat end)} | with_entries(select(.value != null))')" "$FEAT"
    fi
    echo "playbook: $TARGET_ID Seen → $NEW_CNT ($SEEN_SRC)"
    if [ "${NEW_CNT:-0}" -ge 3 ]; then
      _cur_st=$(awk -v id="$TARGET_ID" '
        BEGIN{in_c=0;cur=""}
        /<!--/{in_c=1} in_c{if(/-->/)in_c=0;next}
        /^### AP-[0-9]{3} — /{cur=substr($0,5,6)}
        cur==id && /^- \*\*Status:\*\*/{sub(/^- \*\*Status:\*\*[[:space:]]*/,""); print; exit}
      ' "$PLAYBOOK_FILE" 2>/dev/null || true)
      case "$_cur_st" in
        active*) echo "playbook: $TARGET_ID Seen >= 3 — consider promoting to enforced (/devflow.learn playbook enforce $TARGET_ID)" ;;
      esac
    fi
    ;;

  status)
    TARGET_ID="${1:-}" NEW_ST="${2:-}"
    shift 2 || die "usage: status <AP-NNN> <candidate|active|enforced|retired> [--reason R]" 2
    REASON=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --reason) REASON="$2"; shift 2 ;;
        *) die "status: unknown option $1" 2 ;;
      esac
    done
    case "$NEW_ST" in candidate|active|enforced|retired) ;; *) die "status: invalid '$NEW_ST'" 2 ;; esac
    [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found" 1

    _acquire_lock "$PLAYBOOK_FILE"
    TMP=$(mktemp "$PLAYBOOK_FILE.XXXXXX") || { _release_lock; die "mktemp failed" 2; }
    FOUND=$(awk -v id="$TARGET_ID" -v st="$NEW_ST" -v rsn="$REASON" -v out="$TMP" '
      BEGIN { in_comment=0; cur=""; found=0 }
      {
        if ($0 ~ /<!--/) in_comment = 1
        if (in_comment) { print $0 > out; if ($0 ~ /-->/) in_comment = 0; next }
        if ($0 ~ /^### AP-[0-9]{3} — /) cur = substr($0, 5, 6)
        if (cur == id && $0 ~ /^- \*\*Status:\*\*/) {
          found = 1
          if (rsn != "") printf "- **Status:** %s — %s\n", st, rsn > out
          else printf "- **Status:** %s\n", st > out
          next
        }
        print $0 > out
      }
      END { print found+0 }
    ' "$PLAYBOOK_FILE")
    if [ "${FOUND:-0}" -eq 0 ]; then
      rm -f "$TMP"; _release_lock; die "status: $TARGET_ID not found" 1
    fi
    mv -f "$TMP" "$PLAYBOOK_FILE" || { rm -f "$TMP"; _release_lock; die "write failed" 2; }
    _update_frontmatter_date "$PLAYBOOK_FILE" || true
    _release_lock
    echo "playbook: $TARGET_ID → $NEW_ST"
    ;;

  enforce)
    TARGET_ID="${1:-}"
    shift || die "usage: enforce <AP-NNN> [--detect \"<cmd>\"] [--ratchet <N>]" 2
    DETECT_CMD="" RATCHET_VAL=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --detect) DETECT_CMD="$2"; shift 2 ;;
        --ratchet)
          [[ "${2:-}" =~ ^[0-9]+$ ]] || die "enforce: --ratchet requires integer" 2
          RATCHET_VAL="$2"; shift 2 ;;
        *) die "enforce: unknown option $1" 2 ;;
      esac
    done
    [ -n "$TARGET_ID" ] || die "enforce requires <AP-NNN>" 2
    [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found" 1

    _acquire_lock "$PLAYBOOK_FILE"
    TMP=$(mktemp "$PLAYBOOK_FILE.XXXXXX") || { _release_lock; die "mktemp failed" 2; }
    ENF_RES=$(awk -v id="$TARGET_ID" -v dcmd="$DETECT_CMD" -v rval="$RATCHET_VAL" -v out="$TMP" '
      BEGIN { in_comment=0; cur=""; found=0; has_det=0; det_written=0; cur_det="" }
      function format_det(cmd, r) {
        if (r != "") return "- **Detect:** `" cmd "` · ratchet " r
        return "- **Detect:** `" cmd "`"
      }
      function finish_prev() {
        if (cur == id && found && !det_written && dcmd != "") {
          print format_det(dcmd, rval) > out
          det_written = 1
          has_det = 1
        }
      }
      {
        if ($0 ~ /<!--/) { in_comment = 1; print $0 > out; if ($0 ~ /-->/) in_comment = 0; next }
        if (in_comment) { print $0 > out; if ($0 ~ /-->/) in_comment = 0; next }
        if ($0 ~ /^### AP-[0-9]{3} — /) {
          finish_prev()
          cur = substr($0, 5, 6)
          print $0 > out
          next
        }
        if (cur == id && $0 ~ /^## /) {
          finish_prev()
          cur = ""
          print $0 > out
          next
        }
        if (cur == id) {
          if ($0 ~ /^- \*\*Status:\*\*/) {
            found = 1
            print "- **Status:** enforced" > out
            next
          }
          if ($0 ~ /^- \*\*Detect:\*\*/) {
            has_det = 1
            if (dcmd != "") {
              print format_det(dcmd, rval) > out
              det_written = 1
              next
            } else if (rval != "") {
              line = $0
              sub(/[[:space:]]*·[[:space:]]*ratchet.*/, "", line)
              print line " · ratchet " rval > out
              det_written = 1
              next
            }
            det_written = 1
          }
        }
        print $0 > out
      }
      END {
        finish_prev()
        if (!found) print "NOT_FOUND"
        else if (!has_det && dcmd == "") print "NO_DETECT"
        else print "OK"
      }
    ' "$PLAYBOOK_FILE")
    if [ "$ENF_RES" = "NOT_FOUND" ]; then
      rm -f "$TMP"; _release_lock; die "enforce: $TARGET_ID not found" 1
    elif [ "$ENF_RES" = "NO_DETECT" ]; then
      rm -f "$TMP"; _release_lock; die "enforce: $TARGET_ID has no Detect rule (pass --detect \"<cmd>\")" 2
    fi
    mv -f "$TMP" "$PLAYBOOK_FILE" || { rm -f "$TMP"; _release_lock; die "write failed" 2; }
    _update_frontmatter_date "$PLAYBOOK_FILE" || true
    _release_lock
    echo "playbook: $TARGET_ID → enforced"
    ;;

  check)
    PROMOTE=false
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --promote-enforced) PROMOTE=true; shift ;;
        *) die "check: unknown option $1" 2 ;;
      esac
    done
    [ -f "$PLAYBOOK_FILE" ] || { echo "playbook check: no $PLAYBOOK_FILE"; exit 0; }
    CHECK_ROWS=$(awk '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      function flush() {
        if (eid == "") return
        st_low = tolower(estatus)
        if ((st_low ~ /^active/ || st_low ~ /^enforced/) && edetect != "") {
          printf "%s\t%s\t%s\n", eid, st_low, edetect
        }
      }
      BEGIN { in_entries=0; in_comment=0; eid="" }
      /<!--/ { in_comment=1 }
      in_comment { if (/-->/) in_comment=0; next }
      /^## Entries[[:space:]]*$/ { in_entries=1; next }
      !in_entries { next }
      /^## / { flush(); eid=""; in_entries=0; next }
      /^### AP-[0-9]{3} — / { flush(); eid=substr($0,5,6); estatus=""; edetect=""; next }
      eid != "" {
        if ($0 ~ /^- \*\*Status:\*\*/) { v=$0; sub(/^- \*\*Status:\*\*[[:space:]]*/,"",v); estatus=trim(v) }
        else if ($0 ~ /^- \*\*Detect:\*\*/) { v=$0; sub(/^- \*\*Detect:\*\*[[:space:]]*/,"",v); gsub(/\t/, " ", v); edetect=trim(v) }
      }
      END { flush() }
    ' "$PLAYBOOK_FILE")
    if [ -z "$CHECK_ROWS" ]; then
      echo "playbook check: 0 active/enforced Detect rules"
      exit 0
    fi
    FAILED=0
    PROMOTE_IDS=()
    while IFS=$'\t' read -r cid cst cdet; do
      [ -n "$cid" ] || continue
      ratchet=""
      if printf '%s' "$cdet" | grep -qE 'ratchet[[:space:]:]+[0-9]+'; then
        ratchet=$(printf '%s' "$cdet" | sed -E 's/.*ratchet[[:space:]:]+([0-9]+).*/\1/')
      fi
      cmd=$(printf '%s' "$cdet" | sed -E 's/[[:space:]]*·[[:space:]]*ratchet.*$//')
      if printf '%s' "$cmd" | grep -qE '^`.*`$'; then
        cmd=$(printf '%s' "$cmd" | sed -E 's/^`//; s/`$//')
      fi
      [ -n "$cmd" ] || continue
      if [ -n "$ratchet" ]; then
        raw=$(eval "$cmd" 2>/dev/null || true)
        n=$(printf '%s' "$raw" | tr -dc '0-9')
        n=${n:-0}
        if [ "$n" -gt "$ratchet" ]; then
          echo "FAIL $cid ($n > $ratchet)"
          FAILED=1
        elif [ "$n" -lt "$ratchet" ]; then
          echo "PASS $cid ($n < $ratchet — tighten ratchet to $n)"
          [[ "$cst" == active* ]] && PROMOTE_IDS+=("$cid")
        else
          echo "PASS $cid ($n == $ratchet)"
          [[ "$cst" == active* ]] && PROMOTE_IDS+=("$cid")
        fi
      else
        if eval "$cmd" >/dev/null 2>&1; then
          echo "PASS $cid"
          [[ "$cst" == active* ]] && PROMOTE_IDS+=("$cid")
        else
          echo "FAIL $cid"
          FAILED=1
        fi
      fi
    done <<< "$CHECK_ROWS"
    if [ "$PROMOTE" = true ] && [ ${#PROMOTE_IDS[@]} -gt 0 ]; then
      for pid in "${PROMOTE_IDS[@]}"; do
        bash "$0" status "$pid" enforced >/dev/null
        echo "playbook: promoted $pid → enforced"
      done
    fi
    exit "$FAILED"
    ;;

  prune)
    STALE_MODE=false THRESHOLD=20
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --stale) STALE_MODE=true; shift ;;
        --threshold)
          [[ "${2:-}" =~ ^[0-9]+$ ]] || die "prune: --threshold requires integer" 2
          THRESHOLD="$2"; shift 2 ;;
        *) die "prune: unknown option $1" 2 ;;
      esac
    done
    [ "$STALE_MODE" = true ] || die "usage: prune --stale [--threshold N]" 2
    [ -f "$PLAYBOOK_FILE" ] || { echo "No playbook ($PLAYBOOK_FILE)."; exit 0; }
    METRICS_DIR="${DEVFLOW_METRICS_DIR:-$DF_WORKSPACE/.devflow-metrics}"
    PB_JSONL="$METRICS_DIR/playbook.jsonl"

    ENTRIES=$(awk '
      function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
      function flush() {
        if (eid == "") return
        st_low = tolower(estatus)
        if (st_low ~ /^active/ || st_low ~ /^enforced/) {
          printf "%s\t%s\t%s\n", eid, eglobs, etitle
        }
      }
      BEGIN { in_entries=0; in_comment=0; eid="" }
      /<!--/ { in_comment=1 }
      in_comment { if (/-->/) in_comment=0; next }
      /^## Entries[[:space:]]*$/ { in_entries=1; next }
      !in_entries { next }
      /^## / { flush(); eid=""; in_entries=0; next }
      /^### AP-[0-9]{3} — / {
        flush()
        eid=substr($0,5,6)
        etitle=$0; sub(/^### AP-[0-9]{3}[[:space:]]*(—|-)[[:space:]]*/,"",etitle)
        estatus=""; eglobs=""
        next
      }
      eid != "" {
        if ($0 ~ /^- \*\*Status:\*\*/) { v=$0; sub(/^- \*\*Status:\*\*[[:space:]]*/,"",v); estatus=trim(v) }
        else if ($0 ~ /^- \*\*Scope:\*\*/) {
          v=$0; sub(/^- \*\*Scope:\*\*[[:space:]]*/,"",v); split(v, pts, "·")
          eglobs=trim(pts[1]); gsub(/`/, "", eglobs)
        }
      }
      END { flush() }
    ' "$PLAYBOOK_FILE")
    [ -n "$ENTRIES" ] || { echo "No active/enforced playbook entries."; exit 0; }

    WS_FILES=""
    if git rev-parse --git-dir >/dev/null 2>&1; then
      WS_FILES=$(git ls-files --cached --others --exclude-standard 2>/dev/null || true)
    fi
    if [ -z "$WS_FILES" ]; then
      WS_FILES=$(find . -maxdepth 4 -type f ! -path './.git/*' ! -path './node_modules/*' ! -path './.devflow-*' 2>/dev/null | sed 's#^\./##' || true)
    fi

    STALE_CNT=0
    while IFS=$'\t' read -r pid pglobs ptitle; do
      [ -n "$pid" ] || continue
      q_cnt=0
      if [ -f "$PB_JSONL" ] && [ -n "$HAS_JQ" ]; then
        q_cnt=$(jq -s --arg id "$pid" '[.[] | select(.event == "playbook.query") | .ids[]? | select(. == $id)] | length' "$PB_JSONL" 2>/dev/null || echo 0)
      fi
      cite_cnt=0
      if [ -d devflow/features ]; then
        cite_cnt=$( (grep -rcF "[playbook:$pid]" devflow/features/*/*.md 2>/dev/null || true) | awk -F: '{s+=$NF} END{print s+0}' )
      fi
      scope_matches=1
      if [ -n "$WS_FILES" ] && [ -n "$pglobs" ]; then
        scope_matches=$(FILES_NL="$WS_FILES" GLOBS="$pglobs" awk '
          function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
          function glob_to_re(g,    i, ch, re, has_slash) {
            gsub(/`/, "", g); g = trim(g)
            has_slash = (index(g, "/") > 0)
            re = ""; i = 1
            while (i <= length(g)) {
              if (substr(g, i, 3) == "**/") { re = re "(^|.*/)"; i += 3; continue }
              if (substr(g, i, 3) == "/**") { re = re "(/.*|$)"; i += 3; continue }
              if (substr(g, i, 2) == "**") { re = re ".*"; i += 2; continue }
              ch = substr(g, i, 1)
              if (ch == "*") re = re "[^/]*"
              else if (ch == "?") re = re "[^/]"
              else if (index(".+()[]{}^$|", ch) > 0) re = re "\\" ch
              else re = re ch
              i++
            }
            if (!has_slash && substr(re, 1, 7) != "(^|.*/)") return "(^|.*/)" re "$"
            return "^" re "$"
          }
          BEGIN {
            nf = split(ENVIRON["FILES_NL"], fl, "\n")
            ng = split(ENVIRON["GLOBS"], gl, ",")
            for (k = 1; k <= ng; k++) gre[k] = glob_to_re(gl[k])
            cnt = 0
            for (i = 1; i <= nf; i++) {
              f = trim(fl[i]); if (f == "") continue
              for (k = 1; k <= ng; k++) {
                if (f ~ gre[k]) { cnt++; break }
              }
            }
            print cnt
          }
        ')
      fi
      reason=""
      if [ "${q_cnt:-0}" -ge "$THRESHOLD" ] && [ "${cite_cnt:-0}" -eq 0 ]; then
        reason="queried>=${THRESHOLD}_uncited"
      elif [ "${scope_matches:-1}" -eq 0 ]; then
        reason="no_scope_files_on_disk"
      fi
      if [ -n "$reason" ]; then
        printf 'STALE\t%s\tqueried=%s\tcitations=%s\tscope_matches=%s\treason=%s\t%s\n' \
          "$pid" "$q_cnt" "$cite_cnt" "$scope_matches" "$reason" "$ptitle"
        STALE_CNT=$((STALE_CNT + 1))
      fi
    done <<< "$ENTRIES"
    if [ "$STALE_CNT" -eq 0 ]; then
      echo "No stale playbook entries."
    fi
    ;;

  recurrence)
    TARGET_ID="${1:-}" FEAT=""
    shift || die "usage: recurrence <AP-NNN> [--feature F]" 2
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --feature) FEAT="$2"; shift 2 ;;
        *) die "recurrence: unknown option $1" 2 ;;
      esac
    done
    [ -n "$TARGET_ID" ] || die "recurrence requires <AP-NNN>" 2
    if [ -n "$HAS_JQ" ]; then
      _emit_metric "$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg id "$TARGET_ID" --arg feat "$FEAT" \
        '{ts:$ts, event:"playbook.recurrence", id:$id, feature:(if $feat=="" then null else $feat end)} | with_entries(select(.value != null))')" "$FEAT"
    fi
    echo "playbook: recurrence recorded for $TARGET_ID"
    ;;

  lint)
    [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found" 1
    FINDINGS=$(awk -v fname="$PLAYBOOK_FILE" '
      function add_err(ln, msg) { errs = errs fname ":" ln ": " msg "\n" }
      function check_entry() {
        if (eid == "") return
        if (!has_status) add_err(eline, eid " missing **Status:**")
        if (!has_scope) add_err(eline, eid " missing **Scope:**")
        else if (scope_glob == "" || scope_glob !~ /[*?\/.]/) add_err(eline, eid " Scope must include a concrete path/glob")
        if (!has_seen) add_err(eline, eid " missing **Seen:**")
        if (!has_ap) add_err(eline, eid " missing **Anti-pattern:**")
        if (!has_fix) add_err(eline, eid " missing **Fix:**")
        else if (fix_val !~ /[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+|`[^`]+`/) add_err(eline, eid " Fix must name a concrete path or `symbol`")
      }
      BEGIN { in_entries=0; in_comment=0; eid="" }
      {
        if ($0 ~ /<!--/) in_comment = 1
        if (in_comment) { if ($0 ~ /-->/) in_comment = 0; next }
        if ($0 ~ /^## Entries[[:space:]]*$/) { in_entries = 1; next }
        if (!in_entries) next
        if ($0 ~ /^### AP-[0-9]{3} — /) {
          check_entry()
          eid = substr($0, 5, 6); eline = NR
          if (eid in seen_id) add_err(NR, "duplicate ID " eid)
          seen_id[eid] = 1
          has_status=0; has_scope=0; has_seen=0; has_ap=0; has_fix=0; scope_glob=""; fix_val=""
          next
        }
        if (eid != "") {
          if ($0 ~ /^- \*\*Status:\*\*/) {
            has_status=1
            if ($0 !~ /^- \*\*Status:\*\*[[:space:]]*(candidate|active|enforced|retired)/) add_err(NR, eid " invalid Status")
          } else if ($0 ~ /^- \*\*Scope:\*\*/) {
            has_scope=1
            v=$0; sub(/^- \*\*Scope:\*\*[[:space:]]*/, "", v); split(v, pts, "·")
            scope_glob = pts[1]; gsub(/[`[:space:]]/, "", scope_glob)
          } else if ($0 ~ /^- \*\*Seen:\*\*/) has_seen=1
          else if ($0 ~ /^- \*\*Anti-pattern:\*\*/) has_ap=1
          else if ($0 ~ /^- \*\*Fix:\*\*/) {
            has_fix=1
            fix_val=$0; sub(/^- \*\*Fix:\*\*[[:space:]]*/, "", fix_val)
          }
        }
      }
      END { check_entry(); printf "%s", errs }
    ' "$PLAYBOOK_FILE")
    if [ -n "$FINDINGS" ]; then
      printf '%s\n' "$FINDINGS"
      exit 2
    fi
    echo "playbook lint: ok ($PLAYBOOK_FILE)"
    ;;

  stats)
    [ -f "$PLAYBOOK_FILE" ] || { echo "playbook: none"; exit 0; }
    awk '
      BEGIN { in_entries=0; in_comment=0; cand=0; act=0; enf=0; ret=0; total=0 }
      /<!--/ { in_comment=1 }
      in_comment { if (/-->/) in_comment=0; next }
      /^## Entries/ { in_entries=1; next }
      !in_entries { next }
      /^### AP-[0-9]{3} — / { total++; next }
      /^- \*\*Status:\*\* candidate/ { cand++ }
      /^- \*\*Status:\*\* active/ { act++ }
      /^- \*\*Status:\*\* enforced/ { enf++ }
      /^- \*\*Status:\*\* retired/ { ret++ }
      END {
        printf "Playbook: %d entries (active: %d · candidate: %d · enforced: %d · retired: %d)\n", total, act, cand, enf, ret
      }
    ' "$PLAYBOOK_FILE"
    ;;

  renumber)
    [ -f "$PLAYBOOK_FILE" ] || die "$PLAYBOOK_FILE not found" 1
    _acquire_lock "$PLAYBOOK_FILE"
    TMP=$(mktemp "$PLAYBOOK_FILE.XXXXXX") || { _release_lock; die "mktemp failed" 2; }
    awk -v out="$TMP" '
      BEGIN { in_entries=0; in_comment=0; seq=0 }
      {
        if ($0 ~ /<!--/) { in_comment=1; print $0 > out; if ($0 ~ /-->/) in_comment=0; next }
        if (in_comment) { print $0 > out; if ($0 ~ /-->/) in_comment=0; next }
        if ($0 ~ /^## Entries[[:space:]]*$/) { in_entries=1; print $0 > out; next }
        if (in_entries && $0 ~ /^### AP-[0-9]{3} — /) {
          seq++
          title = $0; sub(/^### AP-[0-9]{3}[[:space:]]*(—|-)[[:space:]]*/, "", title)
          printf "### AP-%03d — %s\n", seq, title > out
          next
        }
        print $0 > out
      }
    ' "$PLAYBOOK_FILE"
    mv -f "$TMP" "$PLAYBOOK_FILE" || { rm -f "$TMP"; _release_lock; die "write failed" 2; }
    _release_lock
    echo "playbook: renumbered entries sequentially ($PLAYBOOK_FILE)"
    ;;

  *)
    die "unknown subcommand '$SUBCMD'" 2
    ;;
esac
