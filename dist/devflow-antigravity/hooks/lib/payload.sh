#!/usr/bin/env bash
# shellcheck disable=SC2034  # DF_* are consumed by the hooks that source this file
# lib/payload.sh — host-neutral hook input. Source it, then call df_read_input.
#
# Claude Code stdin:  { hook_event_name, session_id, cwd, transcript_path,
#                       tool_name, tool_input, tool_response }
# Antigravity stdin:  { conversationId, workspacePaths[], transcriptPath,
#                       lastUserInput, modelName, toolCall: {name, args},
#                       error (PostToolUse), ... } — event name comes from
#                       DEVFLOW_EVENT (set by the generated hooks.json); hook
#                       cwd is the plugin dir, so the workspace comes from
#                       workspacePaths[0].
# Legacy `.tool_use.{name,input}` shape still parsed (old fixtures).
#
# After df_read_input:
#   DF_RAW DF_HOST(claude|antigravity) DF_EVENT DF_TOOL_RAW
#   DF_TOOL(shell|write|edit|read|explore|ask|fetch|subagent|other|"")
#   DF_FILE DF_CMD DF_URL DF_IS_ERROR(true|false|"") DF_SESSION DF_TRANSCRIPT
#   DF_WORKSPACE (cwd is changed to it; DEVFLOW_WORKSPACE overrides)
#   DF_SOURCE (SessionStart source: startup|resume|clear|compact|fork|"")
#   Telemetry: DF_CALL_ID (tool_use_id, or conversationId-stepIdx on agy)
#   DF_AGENT_TYPE (set when a subagent made the call) DF_SKILL DF_SUBAGENT_TYPE DF_MCP_SERVER
#   DF_RESPONSE_CHARS (size of the tool output fed back to the model)
#   DF_HOOK_INPUT=1 (marks hook context for df_may_write)
# Returns 1 when jq is missing — callers exit 0 (fail-open).
# Returns 3 outside a DevFlow project (ADR 0043): no devflow/config.md in
# DF_WORKSPACE. The payload is parsed first, so DF_* are still set; callers
# exit 0. DEVFLOW_HOOK_SCOPE=global (user opt-in) or DF_ALLOW_UNCONFIGURED=1
# (set by a hook that must run anywhere, e.g. session-start.sh) disables it.

# df_apply_plugin_options — Claude Code plugin options (plugin.json userConfig,
# exported as CLAUDE_PLUGIN_OPTION_<KEY>) become the DEVFLOW_* toggles hooks
# already read. An explicit DEVFLOW_* env var always wins, so CI, tests and
# Antigravity (no userConfig) behave as before.
df_apply_plugin_options() {
  local key var on off val up
  while IFS=: read -r key var on off; do
    up=$(printf '%s' "$key" | tr '[:lower:]' '[:upper:]')
    eval "val=\"\${CLAUDE_PLUGIN_OPTION_${up}:-\${CLAUDE_PLUGIN_OPTION_${key}:-}}\""
    [ -n "$val" ] || continue
    eval "[ -z \"\${${var}:-}\" ]" || continue
    case "$val" in
      true|1|on|yes) [ "$on" = "-" ] || export "$var=$on" ;;
      false|0|off|no) [ "$off" = "-" ] || export "$var=$off" ;;
      *) [ "$on" = "=" ] && export "$var=$val" ;;
    esac
  done <<'OPTS'
notify:DEVFLOW_NOTIFY:on:off
fetch_cache:DEVFLOW_FETCH_CACHE:on:off
stamp_guard:DEVFLOW_STAMP_GUARD:on:off
telemetry:DEVFLOW_METRICS_DIR:-:off
hook_scope:DEVFLOW_HOOK_SCOPE:=:=
OPTS
  return 0
}
df_apply_plugin_options

df_read_input() {
  DF_RAW="$(cat 2>/dev/null || true)"
  DF_HOST="${DEVFLOW_HOST:-}"
  DF_EVENT="" DF_TOOL_RAW="" DF_TOOL="" DF_FILE="" DF_CMD="" DF_URL=""
  DF_IS_ERROR="" DF_SESSION="" DF_TRANSCRIPT="" DF_WORKSPACE="" DF_SOURCE=""
  DF_CALL_ID="" DF_AGENT_TYPE="" DF_SKILL="" DF_SUBAGENT_TYPE="" DF_MCP_SERVER="" DF_MCP_TOOL="" DF_RESPONSE_CHARS=0
  DF_ERROR_RAW="" DF_EXIT_CODE=""
  DF_HOOK_START_MS="" DF_HOOK_NAME="" _DF_PROFILING_DONE=0
  local cwd_in="" event_in="" agy_shape=""
  DF_HOOK_INPUT=1

  command -v jq >/dev/null 2>&1 || return 1

  if [ -n "$DF_RAW" ] && printf '%s' "$DF_RAW" | jq -e 'type == "object"' >/dev/null 2>&1; then
    eval "$(printf '%s' "$DF_RAW" | jq -r '
      def obj: if type == "object" then . else {} end;
      ((.tool_input // .toolInput // .toolCall.args // .args // .tool_use.input // {}) | obj) as $i
      | (.tool_name // .toolName // .toolCall.name // .tool.name // .tool_use.name // "") as $tname
      | (.tool_response | obj) as $resp
      | ($resp.is_error // $resp.isError // .tool_result.is_error) as $err
      | ((.error // (if (.tool_response | type) == "string" and ($err == true or (.hook_event_name // "") == "PostToolUseFailure") then .tool_response else null end) // $resp.error // $resp.stderr // .tool_result.error // "") | if type == "string" then . else tostring end) as $raw_err
      | ($resp.exit_code // $resp.exitCode // ($raw_err | capture("exit (?:code|status) (?<c>[0-9]+)"; "i")? | .c | tonumber?) // null) as $ec
      | @sh "event_in=\(.hook_event_name // .hookEventName // "")",
        @sh "agy_shape=\(if (has("conversationId") or has("workspacePaths")) then "1" else "" end)",
        @sh "DF_TOOL_RAW=\($tname)",
        @sh "DF_FILE=\($i.file_path // $i.FilePath // $i.TargetFile // $i.Path // $i.AbsolutePath // $i.notebook_path // $i.path // "")",
        @sh "DF_CMD=\($i.command // $i.CommandLine // $i.Command // "")",
        @sh "DF_URL=\($i.url // $i.Url // "")",
        @sh "DF_IS_ERROR=\(if $err != null then ($err | tostring) elif (.hook_event_name // "") == "PostToolUseFailure" then "true" elif (.error | type) == "string" and has("toolCall") then (.error != "" | tostring) else "" end)",
        @sh "DF_ERROR_RAW=\($raw_err)",
        @sh "DF_EXIT_CODE=\($ec // "")",
        @sh "DF_SESSION=\(.session_id // .conversationId // "")",
        @sh "DF_TRANSCRIPT=\(.transcript_path // .transcriptPath // "")",
        @sh "DF_SOURCE=\(.source // "")",
        @sh "cwd_in=\(.cwd // ((.workspacePaths // [])[0]) // "")",
        @sh "DF_CALL_ID=\(.tool_use_id // (if .stepIdx != null then "\(.conversationId // "")-\(.stepIdx)" else "" end))",
        @sh "DF_AGENT_TYPE=\(.agent_type // "")",
        @sh "DF_SKILL=\($i.skill // "")",
        @sh "DF_SUBAGENT_TYPE=\($i.subagent_type // $i.TypeName // ($i.Subagents[0]?.TypeName // ""))",
        @sh "DF_MCP_SERVER=\(if $tname == "call_mcp_tool" then ($i.ServerName // $i.serverName // "") else "" end)",
        @sh "DF_MCP_TOOL=\(if $tname == "call_mcp_tool" then ($i.ToolName // $i.toolName // "") else "" end)",
        @sh "DF_RESPONSE_CHARS=\(.tool_response // .toolCall.output // null | if . == null then 0 elif type == "string" then length else tojson | length end)"
    ' 2>/dev/null)" || true
  else
    DF_RAW=""
  fi

  if [ -z "$DF_HOST" ]; then
    if [ -n "$agy_shape" ]; then DF_HOST="antigravity"; else DF_HOST="claude"; fi
  fi
  DF_EVENT="${event_in:-${DEVFLOW_EVENT:-}}"

  case "$DF_TOOL_RAW" in
    Bash|run_command|execute_command|run_shell_command) DF_TOOL="shell" ;;
    Write|write_to_file|write_file) DF_TOOL="write" ;;
    Edit|MultiEdit|NotebookEdit|replace_file_content|multi_replace_file_content|edit_file) DF_TOOL="edit" ;;
    Read|view_file|read_file) DF_TOOL="read" ;;
    Grep|Glob|grep_search|find_by_name|list_dir) DF_TOOL="explore" ;;
    AskUserQuestion|ask_question) DF_TOOL="ask" ;;
    WebFetch|read_url_content) DF_TOOL="fetch" ;;
    Agent|Task|invoke_subagent) DF_TOOL="subagent" ;;
    "") DF_TOOL="" ;;
    *) DF_TOOL="other" ;;
  esac

  if [ -z "$DF_MCP_SERVER" ]; then
    case "$DF_TOOL_RAW" in
      mcp__*) DF_MCP_SERVER=$(printf '%s' "$DF_TOOL_RAW" | awk -F'__' '{print $2}') ;;
      mcp_*)  DF_MCP_SERVER=$(printf '%s' "$DF_TOOL_RAW" | awk -F'_' '{print $2}') ;;
    esac
  fi
  if [ -z "$DF_MCP_TOOL" ] && [ -n "$DF_MCP_SERVER" ]; then
    case "$DF_TOOL_RAW" in
      mcp__*__*) DF_MCP_TOOL="${DF_TOOL_RAW#mcp__"${DF_MCP_SERVER}"__}" ;;
      mcp_*_*)   DF_MCP_TOOL="${DF_TOOL_RAW#mcp_"${DF_MCP_SERVER}"_}" ;;
    esac
  fi

  # Workspace: payload cwd (Claude Code) or workspacePaths[0] (Antigravity),
  # else the hook's own cwd; then its git toplevel. CLAUDE_PROJECT_DIR is not
  # used: it leaks into test runs launched from inside a Claude Code session.
  local base="${DEVFLOW_WORKSPACE:-${cwd_in:-$PWD}}"
  [ -d "$base" ] || base="$PWD"
  DF_WORKSPACE="$(cd "$base" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null || (cd "$base" 2>/dev/null && pwd))"
  [ -n "$DF_WORKSPACE" ] || DF_WORKSPACE="$PWD"
  cd "$DF_WORKSPACE" 2>/dev/null || true
  if [ "${DF_ALLOW_UNCONFIGURED:-}" != "1" ] && ! df_in_devflow_project; then
    return 3
  fi
  if [ "${DEVFLOW_HOOK_PROFILE:-0}" = "1" ]; then
    DF_HOOK_START_MS=$(df_now_ms 2>/dev/null || echo "")
    DF_HOOK_NAME="${DEVFLOW_HOOK_NAME:-$(basename "$0" 2>/dev/null || echo hook)}"
    trap 'df_profile_hook_exit' EXIT
  fi
  return 0
}

# df_in_devflow_project — true when DF_WORKSPACE is a DevFlow project (it has
# devflow/config.md) or DEVFLOW_HOOK_SCOPE=global.
df_in_devflow_project() {
  [ "${DEVFLOW_HOOK_SCOPE:-project}" = "global" ] && return 0
  [ -n "${DF_WORKSPACE:-}" ] && [ -f "$DF_WORKSPACE/devflow/config.md" ]
}

# df_may_write — second line of defence for df_gitignore / df_metrics_dir: a
# hook (it called df_read_input) writes only inside a DevFlow project, even when
# it set DF_ALLOW_UNCONFIGURED. Skill scripts that source this file without
# df_read_input are run by DevFlow skills on purpose and are not gated.
df_may_write() {
  [ "${DF_HOOK_INPUT:-}" = "1" ] || return 0
  df_in_devflow_project
}

# DF_JQ_NEUTRALIZE — jq definition `neutralize`: escapes host control tags in
# tool output so text fetched or printed by a tool cannot pose as a harness
# message (<system-reminder> → <\system-reminder>, closing tag likewise).
# Usage: jq "$DF_JQ_NEUTRALIZE"' .text | neutralize'
DF_JQ_NEUTRALIZE='def neutralize: if type == "string" then gsub("<(?<c>/?)(?<t>system-reminder)"; "<\\\(.c)\(.t)"; "i") else . end;'

# df_has_control_tag <text> — true when <text> contains a host control tag.
df_has_control_tag() {
  printf '%s' "$1" | grep -qiE '</?system-reminder' 2>/dev/null
}

# df_rel_path <path> — path relative to DF_WORKSPACE (unchanged if outside).
df_rel_path() {
  local p="$1"
  printf '%s' "${p#"$DF_WORKSPACE/"}"
}

# df_is_edit — true when the current tool writes or edits a file.
df_is_edit() {
  [ "$DF_TOOL" = "write" ] || [ "$DF_TOOL" = "edit" ]
}

# ── Locked, atomic JSON state updates ─────────────────────────────────────────
# Hooks run concurrently (async hooks, parallel tool calls). Every read-modify-
# write of a shared file goes through df_lock + mktemp + mv. mkdir is atomic on
# every filesystem and needs no flock (absent on macOS).

df_lock() {
  local lock="$1.lock" i=0
  while ! mkdir "$lock" 2>/dev/null; do
    i=$((i + 1))
    # Stale lock (holder crashed): break it after ~3s of waiting
    if [ "$i" -ge 60 ]; then rm -rf "$lock" 2>/dev/null; mkdir "$lock" 2>/dev/null && return 0; return 1; fi
    sleep 0.05 2>/dev/null || sleep 1
  done
  return 0
}

df_unlock() {
  rm -rf "$1.lock" 2>/dev/null || true
}

# df_json_update <file> <jq-filter> [jq args...]
# Applies <jq-filter> to the file's current object ({} when absent/corrupt) and
# writes the result atomically. Never truncates the file on jq failure.
df_json_update() {
  local file="$1" filter="$2"; shift 2
  local dir tmp base
  dir="$(dirname "$file")"
  df_lock "$file" || return 0
  base="{}"
  if [ -s "$file" ] && jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
    base="$(cat "$file")"
  fi
  tmp="$(mktemp "$dir/.devflow-tmp.XXXXXX" 2>/dev/null)" || { df_unlock "$file"; return 0; }
  if printf '%s' "$base" | jq "$@" "$filter" > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
    mv -f "$tmp" "$file" 2>/dev/null || rm -f "$tmp"
  else
    rm -f "$tmp"
  fi
  df_unlock "$file"
  return 0
}

# df_append <file> <line> — locked append (keeps concurrent JSONL lines whole).
df_append() {
  df_lock "$1" || return 0
  printf '%s\n' "$2" >> "$1" 2>/dev/null || true
  df_unlock "$1"
}

# df_rotate <file> [max_bytes] — move <file> to <file>.1 when it grows past
# max_bytes (default 1 MiB). Locked so concurrent writers never lose the race.
df_rotate() {
  local file="$1" max="${2:-1048576}" size
  [ -f "$file" ] || return 0
  size=$(wc -c < "$file" 2>/dev/null | tr -d '[:space:]')
  [ -n "$size" ] && [ "$size" -gt "$max" ] 2>/dev/null || return 0
  df_lock "$file" || return 0
  mv -f "$file" "$file.1" 2>/dev/null || true
  df_unlock "$file"
}

# df_gitignore <entry...> — append runtime artefacts to the workspace
# .gitignore (only when one exists and the entry is missing; hooks only inside
# a DevFlow project, see df_may_write).
df_gitignore() {
  local gi="$DF_WORKSPACE/.gitignore" e
  df_may_write || return 0
  [ -f "$gi" ] || return 0
  for e in "$@"; do
    grep -qxF "$e" "$gi" 2>/dev/null || printf '%s\n' "$e" >> "$gi" 2>/dev/null || true
  done
}

# df_generated_pathspecs — git exclude pathspecs (one per line) for generated
# code and lockfiles: kept out of review diffs and LOC counts. Files marked
# linguist-generated in .gitattributes are excluded too; DEVFLOW_GENERATED_GLOBS
# (space-separated globs) adds project-specific patterns.
df_generated_pathspecs() {
  local g extra=()
  # split on spaces without letting the shell expand the globs against cwd
  [ -n "${DEVFLOW_GENERATED_GLOBS:-}" ] && read -r -a extra <<<"$DEVFLOW_GENERATED_GLOBS"
  for g in '*.g.dart' '*.freezed.dart' '*.mocks.dart' '*.gr.dart' '*.pb.dart' '*.pbenum.dart' '*.pbjson.dart' \
           '*.generated.ts' '*.min.js' '*.min.css' 'next-env.d.ts' \
           'pubspec.lock' 'package-lock.json' 'yarn.lock' 'pnpm-lock.yaml' 'bun.lock' 'bun.lockb' \
           ${extra[@]+"${extra[@]}"}; do
    printf ':(exclude,glob)**/%s\n' "$g"
  done
  # attr magic needs git ≥ 2.13 — probe once, skip silently when unsupported
  git ls-files -- ':(attr:linguist-generated)' >/dev/null 2>&1 \
    && printf '%s\n' ':(exclude,attr:linguist-generated)'
}

# ── Local telemetry (.devflow-metrics/) ───────────────────────────────────────
# One gitignored folder per workspace for every usage/cost/timing log.
# DEVFLOW_METRICS_DIR=<path> relocates it, =off disables all telemetry.

# df_metrics_dir — sets DF_METRICS_DIR, creating the folder on first use.
# Returns 1 when telemetry is off, the folder cannot be created, or a hook
# runs outside a DevFlow project (df_may_write).
df_metrics_dir() {
  DF_METRICS_DIR="${DEVFLOW_METRICS_DIR:-$DF_WORKSPACE/.devflow-metrics}"
  [ "$DF_METRICS_DIR" = "off" ] && return 1
  df_may_write || return 1
  if [ ! -d "$DF_METRICS_DIR" ]; then
    # mkdir (not -p) is the race winner: only one concurrent hook migrates
    mkdir -p "$(dirname "$DF_METRICS_DIR")" 2>/dev/null || return 1
    if mkdir "$DF_METRICS_DIR" 2>/dev/null; then
      df_metrics_migrate
    fi
    [ -d "$DF_METRICS_DIR" ] || return 1
    [ -z "${DEVFLOW_METRICS_DIR:-}" ] && df_gitignore ".devflow-metrics/"
  fi
  return 0
}

# df_metrics_migrate — one-time move of the pre-2.1 root-level logs.
df_metrics_migrate() {
  local pair old new
  for pair in ".devflow-metrics.jsonl:turns.jsonl" ".devflow-timings.jsonl:timings.jsonl" \
              ".devflow-filter-stats.jsonl:filter-stats.jsonl" ".devflow-model-switch.jsonl:model-switch.jsonl"; do
    old="$DF_WORKSPACE/${pair%%:*}" new="$DF_METRICS_DIR/${pair#*:}"
    [ -f "$old.1" ] && { cat "$old.1" >> "$new" 2>/dev/null && rm -f "$old.1"; }
    [ -f "$old" ] && { cat "$old" >> "$new" 2>/dev/null && rm -f "$old"; }
  done
  return 0
}

# df_metric <name> <json-line> [source_hint] — locked append with Envelope v2 (rotated at 2 MiB).
df_metric() {
  df_metrics_dir || return 0
  [ -n "$2" ] || return 0
  local row
  row=$(df_envelope_json "$2" "${3:-}") || row="$2"
  df_rotate "$DF_METRICS_DIR/$1.jsonl" 2097152
  df_append "$DF_METRICS_DIR/$1.jsonl" "$row"
}

# df_profile_hook_exit — opt-in (DEVFLOW_HOOK_PROFILE=1) hook timing logger (.devflow-metrics/hooks.jsonl).
df_profile_hook_exit() {
  local rc=$?
  [ "${DEVFLOW_HOOK_PROFILE:-0}" = "1" ] || return $rc
  [ "${_DF_PROFILING_DONE:-0}" -eq 0 ] || return $rc
  _DF_PROFILING_DONE=1
  [[ "${DF_HOOK_START_MS:-}" =~ ^[0-9]+$ ]] || return $rc
  local end_ms dur ts sync_flag hook_name row
  end_ms=$(df_now_ms 2>/dev/null || echo "")
  [[ "$end_ms" =~ ^[0-9]+$ ]] || return $rc
  dur=$(( end_ms - DF_HOOK_START_MS ))
  [ "$dur" -lt 0 ] && dur=0
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
  hook_name="${DF_HOOK_NAME:-$(basename "$0" 2>/dev/null || echo hook)}"
  case "$hook_name" in
    observe.sh|session-start-learnings.sh|post-edit-instinct-context.sh|post-task-create.sh|post-fetch-cache.sh|stop-debug-check.sh|stop-learn-distill.sh|stop-metrics.sh)
      sync_flag=false ;;
    *)
      sync_flag=true ;;
  esac
  if [ -n "${DEVFLOW_HOOK_SYNC:-}" ]; then
    [ "$DEVFLOW_HOOK_SYNC" = "true" ] && sync_flag=true || sync_flag=false
  fi
  row=$(jq -cn \
    --arg ts "$ts" --arg hook "$hook_name" --arg event "${DF_EVENT:-}" \
    --argjson duration_ms "$dur" --argjson sync "$sync_flag" \
    '{ts:$ts, hook:$hook, event:$event, duration_ms:$duration_ms, sync:$sync}
     | with_entries(select(.value != ""))' 2>/dev/null || true)
  [ -n "$row" ] && df_metric hooks "$row" 2>/dev/null || true
  return $rc
}

DF_PRICING_VERSION="2026-12-04"

# df_resolve_feature_attr — sets DF_ATTR_FEATURE and DF_ATTR_SOURCE ("branch" | "state").
# Prefers git branch matching <type>/NNN_<name> (worktree-safe), else .devflow-state.json.
df_resolve_feature_attr() {
  DF_ATTR_FEATURE="" DF_ATTR_SOURCE=""
  local ws="${DF_WORKSPACE:-.}" br="" st="${DEVFLOW_STATE_FILE:-}"
  [ -n "$st" ] || st="$ws/.devflow-state.json"
  br=$(git -C "$ws" branch --show-current 2>/dev/null || true)
  case "$br" in
    feat/[0-9][0-9][0-9]_*|fix/[0-9][0-9][0-9]_*|chore/[0-9][0-9][0-9]_*|doc/[0-9][0-9][0-9]_*|perf/[0-9][0-9][0-9]_*)
      DF_ATTR_FEATURE="${br#*/}"
      DF_ATTR_SOURCE="branch"
      return 0
      ;;
  esac
  if [ -f "$st" ] && command -v jq >/dev/null 2>&1; then
    DF_ATTR_FEATURE=$(jq -r '.feature // .active_feature // empty' "$st" 2>/dev/null || true)
    [ -n "$DF_ATTR_FEATURE" ] && DF_ATTR_SOURCE="state"
  fi
  return 0
}

# df_envelope_json <json_row> [source_hint] — attach Telemetry Schema v2 envelope fields.
df_envelope_json() {
  local raw="$1" hint="${2:-}"
  command -v jq >/dev/null 2>&1 || { printf '%s' "$raw"; return 0; }
  local ws="${DF_WORKSPACE:-.}"
  local run_file="${DEVFLOW_RUN_FILE:-$ws/.devflow-run.json}"
  local run_id="" host="${DF_HOST:-}" pv="" feat="" fsrc=""
  if [ -z "$host" ]; then
    if [ -n "${CLAUDECODE:-}" ]; then host="claude"
    elif [ -n "${ANTIGRAVITY_CONVERSATION_ID:-}" ]; then host="antigravity"
    fi
  fi
  pv=$(df_plugin_version 2>/dev/null || true)
  [ -f "$run_file" ] && run_id=$(jq -r '.run_id // empty' "$run_file" 2>/dev/null || true)
  df_resolve_feature_attr
  feat="$DF_ATTR_FEATURE"
  fsrc="$DF_ATTR_SOURCE"
  jq -cn \
    --argjson row "$raw" \
    --arg host "$host" \
    --arg pver "$pv" \
    --arg run_id "$run_id" \
    --arg feat "$feat" \
    --arg fsrc "$fsrc" \
    --arg hint "$hint" \
    --arg price_v "$DF_PRICING_VERSION" \
    '
    ($row.feature // "") as $rf |
    (if $hint == "artifact" and $rf != "" then
       {feature: $rf, feature_source: "artifact"}
     elif $fsrc == "branch" and $feat != "" then
       {feature: $feat, feature_source: "branch"}
     elif $rf != "" then
       {feature: $rf, feature_source: ($row.feature_source // (if $fsrc != "" then $fsrc else "state" end))}
     elif $feat != "" then
       {feature: $feat, feature_source: $fsrc}
     else {} end) as $fattr |
    (
      {
        schema: ($row.schema // 2),
        plugin_version: ($row.plugin_version // (if $pver != "" then $pver else null end)),
        host: ($row.host // (if $host != "" then $host else null end)),
        run_id: ($row.run_id // (if $run_id != "" then $run_id else null end))
      }
      + $row
      + $fattr
      + (if ($row | has("estimated_cost_usd")) and ($row.estimated_cost_usd != null)
         then {pricing_version: ($row.pricing_version // $price_v)} else {} end)
    )
    | with_entries(select(.value != null and .value != ""))
    ' 2>/dev/null || printf '%s' "$raw"
}

# df_now_ms — wall clock in milliseconds (bash 5 EPOCHREALTIME, else perl, else seconds).
df_now_ms() {
  if [ -n "${EPOCHREALTIME:-}" ]; then
    local t="${EPOCHREALTIME/,/.}"; printf '%s' "$(( ${t%.*} * 1000 + 10#$(printf '%.3s' "${t#*.}000") ))"
  elif command -v perl >/dev/null 2>&1; then
    perl -MTime::HiRes=time -e 'printf "%d", time * 1000' 2>/dev/null
  else
    printf '%s' "$(( $(date +%s) * 1000 ))"
  fi
}

# df_plugin_version — plugin version (top-level `version:` of agent.yaml, shipped to both hosts).
df_plugin_version() {
  local root; root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd)"
  sed -n 's/^version:[[:space:]]*//p' "$root/agent.yaml" 2>/dev/null | head -1 | tr -d "\"' "
}

# df_estimate_cost <model> <in> <out> <cache_write> <cache_read> — USD estimate,
# "null" for unknown model families. Latest generation per family (Fable 5.1,
# Opus 5.5, Sonnet 5.5, Haiku 5.5), USD/MTok, cache_write = 1.25 × input.
# Local estimate for relative tracking, not billing. Override with
# DEVFLOW_PRICING_JSON='{"opus":{"in":4,"out":20,"cache_write":5,"cache_read":0.2}, ...}'
df_estimate_cost() {
  local key cost
  case "$1" in
    *fable*|*mythos*) key="fable" ;;
    *opus*)   key="opus" ;;
    *sonnet*) key="sonnet" ;;
    *haiku*)  key="haiku" ;;
    *gemini*flash-lite*|*gemini*flash_lite*) key="gemini_flash_lite" ;;
    *gemini*flash*) key="gemini_flash" ;;
    *gemini*pro*|*gemini*hydrogen*|*gemini*neon*|*gemini*carbon*) key="gemini_pro" ;;
    *) printf 'null'; return 0 ;;
  esac
  local pricing='{
    "fable":  {"in": 10,  "out": 50,  "cache_write": 12.5,  "cache_read": 0.25},
    "opus":   {"in": 4,   "out": 20,  "cache_write": 5,     "cache_read": 0.2},
    "sonnet": {"in": 2,   "out": 10,  "cache_write": 2.5,   "cache_read": 0.2},
    "haiku":  {"in": 0.1, "out": 0.5, "cache_write": 0.125, "cache_read": 0.01},
    "gemini_pro":        {"in": 1.25, "out": 10,   "cache_write": 1.25, "cache_read": 0.3125},
    "gemini_flash":      {"in": 0.3,  "out": 2.5,  "cache_write": 0.3,  "cache_read": 0.075},
    "gemini_flash_lite": {"in": 0.1,  "out": 0.4,  "cache_write": 0.1,  "cache_read": 0.025}
  }'
  cost=$(jq -n --argjson p "${DEVFLOW_PRICING_JSON:-$pricing}" --arg k "$key" \
    --argjson i "${2:-0}" --argjson o "${3:-0}" --argjson cw "${4:-0}" --argjson cr "${5:-0}" \
    '($p[$k] // null) as $r
     | if $r == null then null
       else ($i * $r.in + $o * $r.out + $cw * ($r.cache_write // $r.in) + $cr * ($r.cache_read // ($r.in / 10))) / 1000000
       end' 2>/dev/null) || cost=""
  printf '%s' "${cost:-null}"
}

# ── Config commands (ADR 0024) ────────────────────────────────────────────────
# df_config_apps — prints "name|path" rows from devflow/config.md ## Apps table.
df_config_apps() {
  local cfg="${DEVFLOW_CONFIG_FILE:-${DF_WORKSPACE:-.}/devflow/config.md}"
  [ -f "$cfg" ] && grep -q '^## Apps' "$cfg" || return 1
  awk -F'|' '
    function trim(s) { gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", s); return s }
    /^## Apps[[:space:]]*$/ { on=1; next }
    on && /^## / { exit }
    on && /^\|/ {
      n = trim($2); p = trim($3)
      if (n == "" || n == "App" || n ~ /^-+$/) next
      gsub(/^\.\//, "", p); gsub(/\/+$/, "", p)
      if (p != "") print n "|" p
    }
  ' "$cfg" 2>/dev/null
}

# df_config_app_for_path <rel_path> — prints matching app name (longest Path prefix).
df_config_app_for_path() {
  local rel="${1#./}" best_app="" best_len=0 name path
  while IFS='|' read -r name path; do
    [ -n "$name" ] && [ -n "$path" ] || continue
    case "$rel" in
      "$path"|"$path"/*)
        if [ "${#path}" -gt "$best_len" ]; then
          best_app="$name"; best_len=${#path}
        fi
        ;;
    esac
  done < <(df_config_apps || true)
  [ -n "$best_app" ] || return 1
  printf '%s' "$best_app"
}

# df_config_cmd <key> [app] — read stack command/setting from devflow/config.md ## Commands.
# Missing section, missing key, or placeholder (`—`, `-`, `none`, `n/a`, `[TODO...`)
# returns 1 with empty stdout ("skip", never guess).
df_config_cmd() {
  local key="$1" app="${2:-}"
  local cfg="${DEVFLOW_CONFIG_FILE:-${DF_WORKSPACE:-.}/devflow/config.md}"
  [ -n "$key" ] && [ -f "$cfg" ] || return 1
  local val
  val=$(awk -v k="$key" -v app="$app" '
    function trim(s) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
      gsub(/^`|`$/, "", s)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
      return s
    }
    BEGIN { in_cmd=0; cur_app=""; top_val=""; app_val="" }
    /^## Commands[[:space:]]*$/ { in_cmd=1; cur_app=""; next }
    in_cmd && /^## / { exit }
    !in_cmd { next }
    /^### / {
      h = substr($0, 5)
      sub(/^App:[[:space:]]*/, "", h)
      sub(/[[:space:]]*\(.*$/, "", h)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", h)
      cur_app = h
      next
    }
    /^\|/ {
      n = split($0, cols, /\|/)
      if (n < 3) next
      ck = trim(cols[2]); cv = trim(cols[3])
      if (ck == "" || ck == "Key" || ck ~ /^-+$/) next
      if (ck == k) {
        if (app != "" && cur_app == app && app_val == "") app_val = cv
        else if (cur_app == "" && top_val == "") top_val = cv
      }
      next
    }
    /^[[:space:]]*(-[[:space:]]*)?[A-Za-z0-9_-]+:[[:space:]]*/ {
      line = $0
      sub(/^[[:space:]]*(-[[:space:]]*)?/, "", line)
      idx = index(line, ":")
      ck = trim(substr(line, 1, idx - 1))
      cv = trim(substr(line, idx + 1))
      sub(/[[:space:]]*<!--.*$/, "", cv); cv = trim(cv)
      if (ck == k) {
        if (app != "" && cur_app == app && app_val == "") app_val = cv
        else if (cur_app == "" && top_val == "") top_val = cv
      }
    }
    END {
      out = (app != "" && app_val != "") ? app_val : top_val
      print out
    }
  ' "$cfg" 2>/dev/null)
  case "$val" in
    ""|"—"|"-") return 1 ;;
    none|n/a|N/A|"[TODO"*) return 1 ;;
  esac
  printf '%s' "$val"
  return 0
}
