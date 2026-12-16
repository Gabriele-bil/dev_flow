#!/usr/bin/env bash
# lib/emit.sh — host-correct hook output. Requires lib/payload.sh (DF_HOST, DF_EVENT).
#
# Claude Code contract (code.claude.com/docs/en/hooks):
#   PreToolUse deny   → hookSpecificOutput.permissionDecision = "deny"
#   context for Claude → hookSpecificOutput.additionalContext
#                        (SessionStart, UserPromptSubmit, PreToolUse, PostToolUse)
#   message for user  → top-level systemMessage (any event; the only visible
#                        channel for Stop / PreCompact)
#   stderr with exit 0 reaches nobody — never use it to talk to Claude.
# Antigravity CLI:
#   PreToolUse deny   → {decision: "deny", reason: "..."}
#   SessionStart / PreInvocation / PostInvocation context → {injectSteps: [{systemMessage: {systemMessage: "..."}}]}
#   User-only markdown notice → {injectSteps: [{systemMessage: {systemMessage: "", metadata: {user_markdown: "..."}}}]}
#   PreToolUse / PostToolUse / Stop have no injectSteps channel, so context
#   and notices are queued into .devflow-observe-state.json and flushed by
#   hooks/pre-invocation.sh on the next PreInvocation (with stderr fallback).

_df_agy_queue() {
  local key="$1" msg="$2"
  [ -n "${DF_WORKSPACE:-}" ] && [ -d "$DF_WORKSPACE" ] && command -v df_json_update >/dev/null 2>&1 || return 1
  local obs="${DEVFLOW_OBSERVE_STATE_FILE:-$DF_WORKSPACE/.devflow-observe-state.json}"
  df_json_update "$obs" \
    '.[$k] = (((.[$k] // []) + [$m]) | unique | .[-5:])' \
    --arg k "$key" --arg m "$msg"
  return 0
}

# df_deny <reason> — block the pending tool call. Caller exits 0 afterwards.
df_deny() {
  if [ "$DF_HOST" = "antigravity" ]; then
    jq -cn --arg r "$1" '{decision: "deny", reason: $r}'
  else
    jq -cn --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  fi
}

# df_block <reason> — generic {"decision":"block"} control JSON for Claude Code
# events that accept it (e.g. PreModelSwitch). No Antigravity equivalent: the
# caller is expected to be Claude-only. Caller exits 0 afterwards.
df_block() {
  jq -cn --arg r "$1" '{decision: "block", reason: $r}'
}

# df_context <text> — add context for the model. Falls back to systemMessage on
# events where Claude Code does not accept additionalContext.
# Every injection is measured in .devflow-metrics/context.jsonl (hook, size).
df_context() {
  df_context_metric "$1"
  if [ "$DF_HOST" = "antigravity" ]; then
    case "$DF_EVENT" in
      SessionStart|PreInvocation|PostInvocation)
        jq -cn --arg c "$1" '{injectSteps: [{systemMessage: {systemMessage: $c}}]}'
        ;;
      *)
        _df_agy_queue "pending_agy_context" "$1" || printf '%s\n' "$1" >&2
        ;;
    esac
    return 0
  fi
  case "$DF_EVENT" in
    SessionStart|UserPromptSubmit|PreToolUse|PostToolUse|PostToolUseFailure)
      jq -cn --arg e "$DF_EVENT" --arg c "$1" '{hookSpecificOutput: {hookEventName: $e, additionalContext: $c}}'
      ;;
    *)
      jq -cn --arg c "$1" '{systemMessage: $c}'
      ;;
  esac
}

# df_notify <text> — short notice shown to the user (not added to context).
df_notify() {
  if [ "$DF_HOST" = "antigravity" ]; then
    case "$DF_EVENT" in
      SessionStart|PreInvocation|PostInvocation)
        jq -cn --arg m "$1" '{injectSteps: [{systemMessage: {systemMessage: "", metadata: {user_markdown: $m}}}]}'
        ;;
      *)
        _df_agy_queue "pending_agy_notices" "$1" || true
        printf '%s\n' "$1" >&2
        ;;
    esac
    return 0
  fi
  jq -cn --arg m "$1" '{systemMessage: $m}'
}

# df_rewake <text> — asyncRewake hooks (Claude Code, ADR 0047): the body, plus a
# continuation instruction, goes to stderr (the channel CC delivers to the woken
# model), and stdout carries
# decision/reason for the sync fallback (single-shot `claude -p`, where an
# asyncRewake Stop hook runs synchronously). The caller then exits 2.
# Antigravity has no asyncRewake (the build registers the hook synchronously):
# fall back to df_notify and return 1 so the caller exits 0.
df_rewake() {
  if [ "$DF_HOST" = "antigravity" ]; then
    df_notify "$1"
    return 1
  fi
  # The woken model sees only this body (stderr || stdout): the hooks.json
  # rewakeMessage / rewakeSummary are user-facing and not guaranteed to reach
  # it, so the continuation instruction travels with the report.
  local body="$1

After fixing or acknowledging this, continue with the user's original request or keep waiting for their reply — this check is supplementary feedback, not a replacement for your previous response."
  printf '%s\n' "$body" >&2
  jq -cn --arg r "$body" '{decision: "block", reason: $r}'
  return 0
}

# df_context_metric <text> — log how much context a hook injects (chars, ~tokens).
df_context_metric() {
  command -v df_metric >/dev/null 2>&1 || return 0
  local hook entry
  hook="$(basename "${0:-unknown}" .sh)"
  entry=$(jq -cn --arg ts "$(date -u +"%Y-%m-%dT%H:%M:%SZ")" --arg session "$DF_SESSION" \
    --arg host "$DF_HOST" --arg event "$DF_EVENT" --arg hook "$hook" --argjson chars "${#1}" \
    '{ts:$ts, session:$session, host:$host, event:$event, hook:$hook,
      chars:$chars, est_tokens:(($chars / 4) | ceil)} | with_entries(select(.value != ""))' 2>/dev/null) || return 0
  df_metric context "$entry"
}
