#!/usr/bin/env bash
# pre-config-protect.sh
# PreToolUse hook: blocks modifications to linter/formatter/analyzer config files
# (common configs always; stack configs from devflow/config.md ## Commands
# protected-configs per ADR 0024 — missing key = skip stack patterns).
#
# Triggered by: Write|Edit|MultiEdit (Claude Code), file-write tools (Antigravity CLI)
# Input: host payload, parsed by lib/payload.sh (DF_FILE)
# Block output: lib/emit.sh df_deny → stdout, exit 0
# Allow output: (silent) → exit 0
# Fail-open: missing jq or unparseable input never blocks.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"
. "$HOOK_DIR/lib/rules.sh"

df_read_input || exit 0
FILE_PATH="$DF_FILE"
[[ -z "$FILE_PATH" ]] && exit 0
# Project rules (devflow/rules/*.md, event: edit) match the workspace-relative path
df_user_rules edit "$(df_rel_path "$FILE_PATH")" && exit 0

BASENAME="$(basename "$FILE_PATH")"

is_common_protected() {
  case "$1" in
    .editorconfig|biome.json|prettier.config.js|.prettierrc|.prettierrc.json) return 0 ;;
  esac
  return 1
}

is_config_protected() {
  local name="$1" rel app pats pat
  rel="$(df_rel_path "$FILE_PATH")"
  app=$(df_config_app_for_path "$rel" 2>/dev/null || true)
  pats=$(df_config_cmd "protected-configs" "$app" 2>/dev/null || true)
  [[ -n "$pats" ]] || return 1
  local IFS=','
  for pat in $pats; do
    pat="${pat#"${pat%%[![:space:]]*}"}"
    pat="${pat%"${pat##*[![:space:]]}"}"
    [[ -z "$pat" ]] && continue
    # shellcheck disable=SC2254
    case "$name" in $pat) return 0 ;; esac
  done
  return 1
}

if is_common_protected "$BASENAME" || is_config_protected "$BASENAME"; then
  REASON="Config file protected: ${BASENAME}

DevFlow blocks modifications to linter/formatter/analyzer config files.
Fix the code to satisfy the rules instead of weakening them.

To override: rename the file temporarily or ask the user to edit manually."

  df_deny "$REASON${DF_RULE_WARN:+

$DF_RULE_WARN}"
  exit 0
fi

df_rules_flush
exit 0
