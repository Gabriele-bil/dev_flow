#!/usr/bin/env bash
# instincts.sh — Deterministic instinct store operations for devflow.learn
# Usage: bash instincts.sh <init|log|search|list|promote|prune|boost|check> [args]
set -euo pipefail
export LC_ALL=C

LOCAL_STORE="${DEVFLOW_LOCAL_INSTINCTS:-.devflow-instincts.yaml}"
SHARED_STORE="${DEVFLOW_SHARED_INSTINCTS:-.devflow-instincts.shared.yaml}"
REGISTRY_FILE="${DEVFLOW_REGISTRY_FILE:-devflow/context/registry.md}"

usage() {
  cat <<'EOF'
Usage: instincts.sh <subcommand> [options]

Subcommands:
  init [--shared]                        Ensure local (or shared) instinct store exists
  log --trigger T --action A [opts]      Log/dedup local instinct (--domain, --confidence, --evidence, --cause-key, --check-cmd, --ratchet-max)
  search <query>                         Search shared + local stores (case-insensitive)
  list                                   List all instincts sorted by confidence desc
  promote <id> [--force] [--registry] [--no-registry] [--defer]
                                         Promote local instinct to shared store (+ devflow/context/registry.md)
  prune [--stale]                        Remove local instincts <0.3 confidence (or list stale)
  boost <id>                             Increase confidence by +0.1 (cap 0.95)
  check                                  Run Rigor check_cmd rules in shared store
  -h, --help                             Show this help
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

require_tools() {
  local missing=0
  if ! command -v yq >/dev/null 2>&1; then
    echo "ERROR: yq not installed. Run: brew install yq" >&2
    missing=1
  fi
  if ! command -v jq >/dev/null 2>&1; then
    echo "ERROR: jq not installed. Run: brew install jq" >&2
    missing=1
  fi
  [ "$missing" -eq 0 ] || exit 2
}

require_tools

SUBCMD="$1"
shift

ensure_store() {
  local file="$1" header="$2"
  if [ ! -f "$file" ]; then
    printf '%s\n' "$header" "instincts: []" > "$file"
  fi
}

derive_id() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//' | cut -c1-50
}

tokens_of() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '\n' | grep -E '.+' | sort -u
}

jaccard_ge_06() {
  local a="$1" b="$2"
  local fa fb inter union
  fa=$(mktemp)
  fb=$(mktemp)
  tokens_of "$a" > "$fa"
  tokens_of "$b" > "$fb"
  inter=$(comm -12 "$fa" "$fb" | wc -l | tr -d ' ')
  union=$(cat "$fa" "$fb" | sort -u | wc -l | tr -d ' ')
  rm -f "$fa" "$fb"
  [ "$union" -eq 0 ] && return 1
  awk -v i="$inter" -v u="$union" 'BEGIN { exit !((i / u) >= 0.6) }'
}

case "$SUBCMD" in
  init)
    if [[ "${1:-}" == "--shared" ]]; then
      ensure_store "$SHARED_STORE" "# DevFlow shared team instincts (committed to git)"
      echo "Initialized $SHARED_STORE"
    else
      ensure_store "$LOCAL_STORE" "# DevFlow project instincts (local)"
      echo "Initialized $LOCAL_STORE"
    fi
    ;;

  log)
    TRIGGER="" ACTION="" DOMAIN="general" CONFIDENCE="0.75" EVIDENCE="manual"
    CAUSE_KEY="" CHECK_CMD="" RATCHET_MAX=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --trigger) TRIGGER="$2"; shift 2 ;;
        --action) ACTION="$2"; shift 2 ;;
        --domain) DOMAIN="$2"; shift 2 ;;
        --confidence) CONFIDENCE="$2"; shift 2 ;;
        --evidence) EVIDENCE="$2"; shift 2 ;;
        --cause-key) CAUSE_KEY="$2"; shift 2 ;;
        --check-cmd) CHECK_CMD="$2"; shift 2 ;;
        --ratchet-max) RATCHET_MAX="$2"; shift 2 ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    if [[ -z "$TRIGGER" || -z "$ACTION" ]]; then
      echo "ERROR: log requires --trigger and --action" >&2
      exit 2
    fi

    ensure_store "$LOCAL_STORE" "# DevFlow project instincts (local)"
    TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    ID=$(derive_id "$TRIGGER")

    # Dedup check against shared then local
    MATCH_FILE=""
    MATCH_ID=""
    for sf in "$SHARED_STORE" "$LOCAL_STORE"; do
      [ -f "$sf" ] || continue
      while IFS=$'\t' read -r eid etrig; do
        [ -n "$eid" ] || continue
        if [ "$eid" = "$ID" ] || jaccard_ge_06 "$TRIGGER" "$etrig"; then
          MATCH_FILE="$sf"
          MATCH_ID="$eid"
          break
        fi
      done < <(yq -r '.instincts[]? | [.id, .trigger] | @tsv' "$sf" 2>/dev/null || true)
      [ -n "$MATCH_ID" ] && break
    done

    if [ -n "$MATCH_ID" ]; then
      OLD_CONF=$(yq -r ".instincts[] | select(.id == \"$MATCH_ID\") | .confidence // 0" "$MATCH_FILE")
      NEW_CONF=$(awk -v a="$OLD_CONF" -v b="$CONFIDENCE" 'BEGIN { v = (a > b ? a : b); printf "%.2f", v }')
      ENTRY_JSON=$(jq -cn \
        --arg act "$ACTION" --arg ev "$EVIDENCE" --arg ts "$TS" \
        --argjson conf "$NEW_CONF" \
        --arg ck "$CAUSE_KEY" --arg cmd "$CHECK_CMD" --arg rmax "$RATCHET_MAX" \
        '{action: $act, evidence: $ev, ts: $ts, confidence: $conf}
         + (if $ck != "" then {cause_key: $ck} else {} end)
         + (if $cmd != "" then {check_cmd: $cmd} else {} end)
         + (if $rmax != "" then {ratchet_max: ($rmax | tonumber)} else {} end)')
      yq -i "(.instincts[] | select(.id == \"$MATCH_ID\")) *= $ENTRY_JSON" "$MATCH_FILE"
      echo "Merged instinct $MATCH_ID in $MATCH_FILE (confidence $NEW_CONF)."
      exit 0
    fi

    ENTRY_JSON=$(jq -cn \
      --arg id "$ID" --arg trig "$TRIGGER" --argjson conf "$CONFIDENCE" \
      --arg dom "$DOMAIN" --arg act "$ACTION" --arg ev "$EVIDENCE" --arg ts "$TS" \
      --arg ck "$CAUSE_KEY" --arg cmd "$CHECK_CMD" --arg rmax "$RATCHET_MAX" \
      '{id: $id, trigger: $trig, confidence: $conf, domain: $dom, scope: "local", action: $act, evidence: $ev, ts: $ts}
       + (if $ck != "" then {cause_key: $ck} else {} end)
       + (if $cmd != "" then {check_cmd: $cmd} else {} end)
       + (if $rmax != "" then {ratchet_max: ($rmax | tonumber)} else {} end)')
    yq -i ".instincts += [$ENTRY_JSON]" "$LOCAL_STORE"
    echo "Instinct $ID logged locally (confidence $CONFIDENCE)."
    ;;

  search)
    QUERY="${1:-}"
    [ -n "$QUERY" ] || { echo "ERROR: search requires <query>" >&2; exit 2; }
    FOUND=""
    for sf in "$SHARED_STORE" "$LOCAL_STORE"; do
      [ -f "$sf" ] || continue
      SCOPE="🏠 local"
      [ "$sf" = "$SHARED_STORE" ] && SCOPE="👥 team"
      OUT=$(yq -o=json '.instincts // []' "$sf" 2>/dev/null \
        | jq -r --arg q "$QUERY" --arg sc "$SCOPE" '
            .[]
            | select(((.trigger // "") + " " + (.action // "") + " " + (.domain // "")) | test($q; "i"))
            | (if .contested then "⚠ " else "• " end)
              + "[" + (.confidence | tostring) + " " + (.domain // "general") + " " + $sc + "] "
              + .trigger + " → " + .action
          ' 2>/dev/null || true)
      if [ -n "$OUT" ]; then
        FOUND="${FOUND}${OUT}"$'\n'
      fi
    done
    if [ -z "$FOUND" ]; then
      echo "No instincts matching $QUERY."
    else
      printf '%s' "$FOUND"
    fi
    ;;

  list)
    SHARED_JSON="[]"
    LOCAL_JSON="[]"
    [ -f "$SHARED_STORE" ] && SHARED_JSON=$(yq -o=json '.instincts // [] | map(.scope = "team")' "$SHARED_STORE" 2>/dev/null || echo "[]")
    [ -f "$LOCAL_STORE" ] && LOCAL_JSON=$(yq -o=json '.instincts // [] | map(.scope = "local")' "$LOCAL_STORE" 2>/dev/null || echo "[]")
    OUT=$(jq -r --argjson shared "$SHARED_JSON" --argjson local "$LOCAL_JSON" '
      ($shared + $local)
      | group_by(.id) | map(.[0])
      | sort_by(.confidence) | reverse
      | .[]
      | (if .contested then "⚠ " else "• " end)
        + "[" + (.confidence | tostring) + " " + (.domain // "general")
        + (if .scope == "team" then " 👥 team" else " 🏠 local" end)
        + "] " + .trigger + " → " + .action
        + (if .scope == "local" and .confidence >= 0.85 then " (⭐ eligible: /devflow.learn promote " + .id + ")" else "" end)
    ' 2>/dev/null || true)
    if [ -z "$OUT" ]; then
      echo "No instincts recorded yet for this project."
    else
      printf '%s\n' "$OUT"
    fi
    ;;

  promote)
    ID="" FORCE=false WRITE_REG="" DEFER=false
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --force) FORCE=true; shift ;;
        --registry) WRITE_REG=true; shift ;;
        --no-registry) WRITE_REG=false; shift ;;
        --defer) DEFER=true; shift ;;
        -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
        *) ID="$1"; shift ;;
      esac
    done
    [ -n "$ID" ] || { echo "ERROR: promote requires <id>" >&2; exit 2; }
    [ -f "$LOCAL_STORE" ] || { echo "No local instinct store ($LOCAL_STORE)." >&2; exit 1; }

    ENTRY=$(yq -o=json ".instincts[]? | select(.id == \"$ID\")" "$LOCAL_STORE" 2>/dev/null || true)
    if [ -z "$ENTRY" ]; then
      echo "No local instinct with id $ID." >&2
      exit 1
    fi

    CONF=$(printf '%s' "$ENTRY" | jq -r '.confidence // 0')
    if [ "$FORCE" = false ] && awk -v c="$CONF" 'BEGIN { exit !(c < 0.85) }'; then
      echo "Instinct $ID has confidence $CONF (< 0.85). Pass --force to promote." >&2
      exit 1
    fi

    ensure_store "$SHARED_STORE" "# DevFlow shared team instincts (committed to git)"
    TS=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    PROMOTED_ENTRY=$(printf '%s' "$ENTRY" | jq -c --arg ts "$TS" '.scope = "team" | .promoted_at = $ts')
    yq -i ".instincts = ([.instincts[]? | select(.id != \"$ID\")] + [$PROMOTED_ENTRY])" "$SHARED_STORE"
    yq -i ".instincts = [.instincts[]? | select(.id != \"$ID\")]" "$LOCAL_STORE"

    TRIG=$(printf '%s' "$ENTRY" | jq -r '.trigger')
    DOM=$(printf '%s' "$ENTRY" | jq -r '.domain // "general"')
    ACT=$(printf '%s' "$ENTRY" | jq -r '.action')

    # Verified-tree guard
    if [ "$DEFER" = false ] && [ -f .devflow-state.json ]; then
      ACTIVE_FEAT=$(jq -r '.feature // empty' .devflow-state.json 2>/dev/null || true)
      if [ -n "$ACTIVE_FEAT" ] && [ -f "devflow/features/$ACTIVE_FEAT/plan.md" ]; then
        PSTATUS=$(grep -m1 '^\*\*Status:\*\*' "devflow/features/$ACTIVE_FEAT/plan.md" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//' | tr -d '\r' || true)
        if [[ "$PSTATUS" == "tested" || "$PSTATUS" == "shipped" ]]; then
          DEFER=true
        fi
      fi
    fi

    if [ "$DEFER" = true ]; then
      if [ -f .devflow-state.json ]; then
        ACTIVE_FEAT=$(jq -r '.feature // empty' .devflow-state.json 2>/dev/null || true)
        PFILE="devflow/features/$ACTIVE_FEAT/plan.md"
        if [ -f "$PFILE" ]; then
          grep -q '^## Registry promotions' "$PFILE" || printf '\n## Registry promotions\n' >> "$PFILE"
          printf -- '- %s: %s\n' "$ID" "$TRIG" >> "$PFILE"
          echo "Promoted $ID to $SHARED_STORE (devflow/context/registry.md update deferred to $PFILE)."
          exit 0
        fi
      fi
    fi

    if [[ "$WRITE_REG" != "false" ]] && [ -f "$REGISTRY_FILE" ]; then
      if [[ "$WRITE_REG" == "true" ]] || awk -v c="$CONF" 'BEGIN { exit !(c >= 0.85) }'; then
        printf '\n### Pattern: %s\n- **Domain**: `%s` | **Confidence**: `%s`\n- **Action**: %s\n- **Source**: Promoted instinct `%s`\n' \
          "$TRIG" "$DOM" "$CONF" "$ACT" "$ID" >> "$REGISTRY_FILE"
      fi
    fi
    echo "Promoted instinct $ID to $SHARED_STORE (scope: team)."
    ;;

  prune)
    if [[ "${1:-}" == "--stale" ]]; then
      [ -f "$LOCAL_STORE" ] || { echo "No local instincts."; exit 0; }
      METRICS_FILE=".devflow-metrics/instincts.jsonl"
      [ -f "$METRICS_FILE" ] || { echo "No injection telemetry ($METRICS_FILE); no stale candidates."; exit 0; }
      while IFS=$'\t' read -r iid ic conf itrig; do
        [ -n "$iid" ] || continue
        INJ=$(jq -s --arg id "$iid" '[.[].ids[]? | select(. == $id)] | length' "$METRICS_FILE" 2>/dev/null || echo 0)
        if [ "${INJ:-0}" -ge 20 ] && ! grep -rqF "[instinct:$iid]" devflow/features/*/plan.md 2>/dev/null; then
          printf 'STALE\t%s\tinjected=%s\tconfidence=%s\t%s\n' "$iid" "$INJ" "$conf" "$itrig"
        fi
      done < <(yq -r '.instincts[]? | [.id, (.confidence | tostring), .confidence, .trigger] | @tsv' "$LOCAL_STORE" 2>/dev/null || true)
      exit 0
    fi
    [ -f "$LOCAL_STORE" ] || { echo "Pruned 0 local instincts. 0 remain."; exit 0; }
    BEFORE=$(yq '.instincts | length' "$LOCAL_STORE" 2>/dev/null || echo 0)
    yq -i '.instincts = [.instincts[]? | select(.confidence >= 0.3)]' "$LOCAL_STORE"
    AFTER=$(yq '.instincts | length' "$LOCAL_STORE" 2>/dev/null || echo 0)
    echo "Pruned $((BEFORE - AFTER)) local instincts. $AFTER remain."
    ;;

  boost)
    ID="${1:-}"
    [ -n "$ID" ] || { echo "ERROR: boost requires <id>" >&2; exit 2; }
    TARGET=""
    for sf in "$LOCAL_STORE" "$SHARED_STORE"; do
      if [ -f "$sf" ] && yq -e ".instincts[]? | select(.id == \"$ID\")" "$sf" >/dev/null 2>&1; then
        TARGET="$sf"
        break
      fi
    done
    [ -n "$TARGET" ] || { echo "Instinct $ID not found." >&2; exit 1; }
    CURRENT=$(yq -r ".instincts[] | select(.id == \"$ID\") | .confidence" "$TARGET")
    NEW=$(awk -v c="$CURRENT" 'BEGIN { v = c + 0.1; if (v > 0.95) v = 0.95; printf "%.2f", v }')
    yq -i "(.instincts[] | select(.id == \"$ID\") | .confidence) = $NEW" "$TARGET"
    echo "Instinct $ID confidence: $CURRENT → $NEW ($TARGET)."
    ;;

  check)
    [ -f "$SHARED_STORE" ] || { echo "No shared instincts file ($SHARED_STORE)."; exit 0; }
    FAILED=0
    while IFS=$'\t' read -r id cmd max; do
      [ -n "$id" ] || continue
      if [ -n "$max" ]; then
        raw=$(eval "$cmd" 2>/dev/null || true)
        n=$(printf '%s' "$raw" | tr -dc '0-9')
        n=${n:-0}
        if [ "$n" -gt "$max" ]; then
          echo "FAIL $id ($n > $max)"
          FAILED=1
        elif [ "$n" -lt "$max" ]; then
          echo "PASS $id ($n < $max — tighten ratchet_max to $n)"
        else
          echo "PASS $id ($n == $max)"
        fi
      else
        if eval "$cmd" >/dev/null 2>&1; then
          echo "PASS $id"
        else
          echo "FAIL $id"
          FAILED=1
        fi
      fi
    done < <(yq -r '.instincts[]? | select(.check_cmd != null and .check_cmd != "") | [.id, .check_cmd, (.ratchet_max // "")] | @tsv' "$SHARED_STORE" 2>/dev/null || true)
    exit "$FAILED"
    ;;

  *)
    echo "ERROR: unknown subcommand '$SUBCMD'" >&2
    usage >&2
    exit 2
    ;;
esac
