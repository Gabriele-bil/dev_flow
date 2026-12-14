#!/usr/bin/env bash
# lib/rules.sh — project guard rules from devflow/rules/*.md (P2-11).
# Requires lib/payload.sh (DF_WORKSPACE) and lib/emit.sh (df_deny, df_context).
#
# One rule per file:
#   ---
#   event: bash | edit           # bash = shell command, edit = file path written/edited
#   pattern: <POSIX ERE>         # matched against the command or the workspace-relative path
#   action: warn | block         # warn = context for the model, block = deny the call
#   enabled: true                # optional, false disables the rule
#   ---
#   Message shown to the model: why, and what to do instead.
#
# df_user_rules <event> <subject> — evaluates every matching rule. The first
# block denies (caller exits 0 right after). Warnings are collected in
# DF_RULE_WARN, never printed here: the caller emits them once — inside its
# own deny reason, or with df_rules_flush — so stdout carries one JSON object.
# Returns 0 when a rule blocked, 1 otherwise.
df_user_rules() {
  DF_RULE_WARN=""
  local event="$1" subject="$2" dir="${DF_WORKSPACE:-.}/devflow/rules" f ev pat act en msg warns="" name
  [ -d "$dir" ] && [ -n "$subject" ] || return 1
  for f in "$dir"/*.md; do
    [ -f "$f" ] || continue
    ev=$(awk '/^---$/{c++; next} c==1 && /^event:/{sub(/^event:[[:space:]]*/,""); print; exit}' "$f" | tr -d '\r')
    [ "$ev" = "$event" ] || continue
    en=$(awk '/^---$/{c++; next} c==1 && /^enabled:/{sub(/^enabled:[[:space:]]*/,""); print; exit}' "$f" | tr -d '\r')
    [ "$en" = "false" ] && continue
    pat=$(awk '/^---$/{c++; next} c==1 && /^pattern:/{sub(/^pattern:[[:space:]]*/,""); print; exit}' "$f" | tr -d '\r')
    pat="${pat#\'}"; pat="${pat%\'}"; pat="${pat#\"}"; pat="${pat%\"}"
    [ -n "$pat" ] || continue
    printf '%s' "$subject" | grep -qE -- "$pat" 2>/dev/null || continue
    act=$(awk '/^---$/{c++; next} c==1 && /^action:/{sub(/^action:[[:space:]]*/,""); print; exit}' "$f" | tr -d '\r')
    msg=$(awk '/^---$/{c++; next} c>=2' "$f" | sed '/^[[:space:]]*$/d' | head -20)
    name="devflow/rules/$(basename "$f")"
    if [ "$act" = "block" ]; then
      df_deny "Blocked by project rule $name:
${msg:-no message}

Do not retry it, or a variant of it, unless the user asks you to."
      return 0
    fi
    warns="${warns}${warns:+

}Project rule $name: ${msg:-no message}"
  done
  DF_RULE_WARN="$warns"
  return 1
}

# df_rules_flush — emit collected warnings as context (call on allow paths).
df_rules_flush() {
  [ -n "${DF_RULE_WARN:-}" ] && df_context "$DF_RULE_WARN"
  DF_RULE_WARN=""
  return 0
}
