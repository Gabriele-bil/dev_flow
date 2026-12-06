#!/usr/bin/env bash
# post-edit-instinct-context.sh
# PostToolUse hook: resurface project instincts deterministically when a
# matching file is touched, instead of relying only on the SessionStart dump
# (session-start-learnings.sh) which fires once and can be forgotten by the
# time the relevant file is actually edited much later in a long session.
#
# Matches instincts from .devflow-instincts.yaml merged with the team store
# .devflow-instincts.shared.yaml (team wins on the same id, as in session-start-learnings.sh) by domain (inferred from the edited
# file's extension) or by an exact "when editing <file>" trigger, same
# domain-inference table as session-start-learnings.sh.
#
# Triggered by: file write/edit tools (both hosts)
# Input: host payload, parsed by lib/payload.sh (DF_FILE)
# Output: lib/emit.sh df_context (additionalContext on Claude Code)
# Silent (exit 0, no stdout) when nothing matches or tooling is missing.
# Each instinct is sent once per session: lines already sent are kept in
# .devflow-observe-state.json (instincts_sent), so repeated edits of the same
# kind of file — or of plan.md while marking [done] — add no context.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$HOOK_DIR/.." && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
command -v jq >/dev/null 2>&1 || exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
INSTINCTS_FILE="${DEVFLOW_INSTINCTS_FILE:-$WORKSPACE_ROOT/.devflow-instincts.yaml}"
INSTINCTS_SHARED="${DEVFLOW_INSTINCTS_SHARED:-$WORKSPACE_ROOT/.devflow-instincts.shared.yaml}"
PLAYBOOK_FILE="${DEVFLOW_PLAYBOOK_FILE:-$WORKSPACE_ROOT/devflow/playbook.md}"
MIN_CONFIDENCE="${DEVFLOW_INSTINCT_MIN_CONFIDENCE:-0.4}"
MAX_SHOW=3

HAS_LOCAL=false
HAS_SHARED=false
if command -v yq >/dev/null 2>&1; then
  [[ -f "$INSTINCTS_FILE" && -s "$INSTINCTS_FILE" ]] && HAS_LOCAL=true
  [[ -f "$INSTINCTS_SHARED" && -s "$INSTINCTS_SHARED" ]] && HAS_SHARED=true
fi
HAS_INSTINCTS=false
[[ "$HAS_LOCAL" == true || "$HAS_SHARED" == true ]] && HAS_INSTINCTS=true
HAS_PLAYBOOK=false
[[ -f "$PLAYBOOK_FILE" && -s "$PLAYBOOK_FILE" && -f "$PLUGIN_ROOT/scripts/playbook.sh" ]] && HAS_PLAYBOOK=true
[[ "$HAS_INSTINCTS" == true || "$HAS_PLAYBOOK" == true ]] || exit 0

FILE_PATH="$DF_FILE"
[[ -z "$FILE_PATH" ]] && exit 0

DOMAIN="general"
case "$FILE_PATH" in *.dart)     DOMAIN="flutter"    ;; esac
case "$FILE_PATH" in *.ts|*.tsx) DOMAIN="typescript" ;; esac
case "$FILE_PATH" in *.py)       DOMAIN="python"     ;; esac
case "$FILE_PATH" in *.sh)       DOMAIN="shell"      ;; esac
case "$FILE_PATH" in *devflow*)  DOMAIN="devflow"    ;; esac

BASENAME="$(basename "$FILE_PATH")"

instinct_filter() {
  jq -c --arg domain "$DOMAIN" --arg file "$FILE_PATH" --arg base "$BASENAME" \
    --argjson min "$MIN_CONFIDENCE" --argjson max "$MAX_SHOW" '
    map(select((.confidence // 0) >= $min))
    # churn stubs on pipeline artefacts (distilled before they were skipped) are noise
    | map(select((.trigger // "") | test("(^when editing |/)devflow/features/") | not))
    | map(select(
        ((.domain // "general") == $domain)
        or ((.trigger // "") == ("when editing " + $file))
        or ((.trigger // "") | contains($base))))
    | sort_by(.confidence) | reverse | .[0:$max]
    | map({
        id: (.id // ""),
        line: ("• [" + (.confidence | tostring) + " " + (.domain // "general") + "] " + (.trigger // "") + " → " + (.action // "")
          + (if (.id // "") != "" then " [instinct:" + .id + "]" else "" end))
      })'
}

# YAML → JSON once (yq), then filter in jq with values passed as --arg, so
# file names like "[id].tsx" or quotes can't break the expression.
# Team store (.devflow-instincts.shared.yaml, versioned) and local store
# (.devflow-instincts.yaml, tuned by stop-learn-distill.sh) are merged and
# deduplicated by id; on the same id the team entry wins — the committed team
# rule is authoritative (ADR 0017), same precedence as session-start-learnings.sh
# (scripts/test-learning-hooks.sh T9c). Entries without id pass.
CANDIDATES="[]"
if [[ "$HAS_INSTINCTS" == true ]]; then
  SHARED_JSON="[]"
  LOCAL_JSON="[]"
  [[ "$HAS_SHARED" == true ]] && SHARED_JSON=$(yq -o=json '.instincts // []' "$INSTINCTS_SHARED" 2>/dev/null) || true
  [[ "$HAS_LOCAL" == true ]] && LOCAL_JSON=$(yq -o=json '.instincts // []' "$INSTINCTS_FILE" 2>/dev/null) || true
  CANDIDATES=$(
    jq -cn --argjson shared "${SHARED_JSON:-[]}" --argjson local "${LOCAL_JSON:-[]}" '
      ($shared + $local)
      | (map(select((.id // "") == "")) + (map(select((.id // "") != "")) | group_by(.id) | map(.[0])))
    ' 2>/dev/null | instinct_filter
  ) || CANDIDATES="[]"
fi

PB_CANDIDATES="[]"
if [[ "$HAS_PLAYBOOK" == true ]]; then
  PB_RAW=$(DEVFLOW_PLAYBOOK_FILE="$PLAYBOOK_FILE" bash "$PLUGIN_ROOT/scripts/playbook.sh" query \
    --paths "$FILE_PATH" --step implement --max 2 --format brief 2>/dev/null || true)
  if [[ -n "$PB_RAW" ]]; then
    PB_CANDIDATES=$(printf '%s\n' "$PB_RAW" | jq -Rsc '
      split("\n") | map(select(length > 0)) | map({id: "", line: ., kind: "playbook"})') || PB_CANDIDATES="[]"
  fi
fi

ALL_CANDIDATES=$(jq -cn --argjson i "${CANDIDATES:-[]}" --argjson p "${PB_CANDIDATES:-[]}" '$i + $p')
[[ "$ALL_CANDIDATES" == "[]" || -z "$ALL_CANDIDATES" ]] && exit 0

OBS_STATE="${DEVFLOW_OBSERVE_STATE_FILE:-$WORKSPACE_ROOT/.devflow-observe-state.json}"
SENT='[]'
[[ -s "$OBS_STATE" ]] && SENT=$(jq -c --arg s "$DF_SESSION" \
  'if (.instincts_sent.session // "") == $s then (.instincts_sent.lines // []) else [] end' "$OBS_STATE" 2>/dev/null || echo '[]')
NEW_OBJS=$(printf '%s' "$ALL_CANDIDATES" | jq -c --argjson sent "${SENT:-[]}" 'map(select(.line as $l | ($sent | index($l)) == null))')
[[ "$NEW_OBJS" == "[]" || -z "$NEW_OBJS" ]] && exit 0
NEW=$(printf '%s' "$NEW_OBJS" | jq -c '[.[].line]')
df_json_update "$OBS_STATE" '
  .instincts_sent = {session: $s,
    lines: ((if (.instincts_sent.session // "") == $s then (.instincts_sent.lines // []) else [] end) + $new | unique)}' \
  --arg s "$DF_SESSION" --argjson new "$NEW"
df_gitignore ".devflow-observe-state.json"
INJECTED_IDS=$(printf '%s' "$NEW_OBJS" | jq -c '[.[].id | select(. != "")]')
if [[ "$INJECTED_IDS" != "[]" && -n "$INJECTED_IDS" ]]; then
  TS_METRIC=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
  ROW=$(jq -cn --arg ts "$TS_METRIC" --arg hook "post-edit-instinct-context" --arg s "${DF_SESSION:-}" --argjson ids "$INJECTED_IDS" \
    '{ts: $ts, hook: $hook, session: $s, ids: $ids} | with_entries(select(.value != ""))' 2>/dev/null) || true
  [[ -n "$ROW" ]] && df_metric instincts "$ROW"
fi
INST_ENTRIES=$(printf '%s' "$NEW_OBJS" | jq -r '[.[] | select((.kind // "instinct") != "playbook") | .line] | .[]')
PB_ENTRIES=$(printf '%s' "$NEW_OBJS" | jq -r '[.[] | select((.kind // "") == "playbook") | .line] | .[]')

PARTS=()
[[ -n "$INST_ENTRIES" ]] && PARTS+=("🧠 Instincts relevant to $BASENAME:

$INST_ENTRIES")
[[ -n "$PB_ENTRIES" ]] && PARTS+=("📓 Playbook anti-patterns for $BASENAME:

$PB_ENTRIES")
CONTEXT=$(printf '%s\n\n' "${PARTS[@]}" | sed '$d')

df_context "$CONTEXT"
exit 0
