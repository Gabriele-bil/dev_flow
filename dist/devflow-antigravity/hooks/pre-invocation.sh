#!/usr/bin/env bash
# pre-invocation.sh — Antigravity PreInvocation hook: flush any pending context
# or user notices queued by PreToolUse/PostToolUse/Stop hooks into injectSteps.
# Silent (exit 0) when nothing is queued.
# Not listed in hooks/hooks.json (Claude Code has no PreInvocation event): the
# Antigravity builder (scripts/builders/build-antigravity.sh) registers it.
set -uo pipefail

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"

df_read_input || exit 0
[ "$DF_HOST" = "antigravity" ] || exit 0

OBS_STATE="${DEVFLOW_OBSERVE_STATE_FILE:-$DF_WORKSPACE/.devflow-observe-state.json}"
[ -s "$OBS_STATE" ] || exit 0

PENDING=$(jq -c '{
  ctx: (.pending_agy_context // []),
  notices: (.pending_agy_notices // [])
} | select((.ctx | length) > 0 or (.notices | length) > 0)' "$OBS_STATE" 2>/dev/null) || true
[ -n "$PENDING" ] || exit 0

df_json_update "$OBS_STATE" 'del(.pending_agy_context, .pending_agy_notices)'

printf '%s' "$PENDING" | jq -cn '
  (input // {ctx:[], notices:[]}) as $p
  | {
      injectSteps: (
        [ $p.ctx[]?     | {systemMessage: {systemMessage: .}} ]
        + [ $p.notices[]? | {systemMessage: {systemMessage: "", metadata: {user_markdown: .}}} ]
      )
    }
  | select((.injectSteps | length) > 0)' 2>/dev/null || true

exit 0
