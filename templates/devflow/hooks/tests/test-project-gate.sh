#!/usr/bin/env bash
# test-project-gate.sh — ADR 0043: hooks act only in DevFlow projects.
# Runs every command registered in hooks/hooks.json (and the generated
# Antigravity hooks.json, when built) against every host fixture, in a plain git
# repository that has a tracked .gitignore but no devflow/config.md, and asserts:
#   - no file is created and .gitignore is unchanged;
#   - no tool call is blocked and stdout is empty, except the session-start.sh
#     setup hint;
#   - no notification (osascript) and no network call (curl) is made.
# Then checks the two ways in: devflow/config.md and DEVFLOW_HOOK_SCOPE=global.
# Usage: bash templates/devflow/hooks/tests/test-project-gate.sh

set -uo pipefail

HOOKS_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_SRC="$(cd "$HOOKS_DIR/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_SRC/../.." && pwd)"
FIX="$HOOKS_DIR/tests/fixtures"
CC_HOOKS_JSON="$HOOKS_DIR/hooks.json"
AG_HOOKS_JSON="$REPO_ROOT/dist/devflow-antigravity/hooks.json"
. "$FIX/project.sh"

PASS=0
FAIL=0
ERRORS=()
assert() {
  if [ "$2" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $1"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $1"); echo "  FAIL: $1"
  fi
}

# Hook env must come from this test only (a parent Claude Code session or a
# developer shell may export DEVFLOW_*).
while IFS= read -r v; do unset "$v"; done < <(env | sed -n 's/^\(DEVFLOW_[A-Z_]*\)=.*/\1/p')
unset DF_ALLOW_UNCONFIGURED
while IFS= read -r v; do unset "$v"; done < <(env | sed -n 's/^\(CLAUDE_PLUGIN_OPTION_[A-Za-z_]*\)=.*/\1/p')
unset CLAUDE_PLUGIN_DATA

WS=$(mktemp -d); WS=$(cd "$WS" && pwd -P)
SHIMS=$(mktemp -d); SHIMS=$(cd "$SHIMS" && pwd -P)
CALLS="$SHIMS/calls.log"
trap 'rm -rf "$WS" "$SHIMS"' EXIT
(cd "$WS" && git init -q && printf 'node_modules/\n' > .gitignore \
  && git add .gitignore && git -c user.name=t -c user.email=t@t commit -qm init) || exit 1
GI_BEFORE=$(cat "$WS/.gitignore")

# Record any notification or network call instead of making it.
for b in osascript curl notify-send terminal-notifier; do
  printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$b" "$CALLS" > "$SHIMS/$b"
  chmod +x "$SHIMS/$b"
done
export PATH="$SHIMS:$PATH"

fixture() { sed -e "s|__WS__|$WS|g" -e "s|__HOME__|$HOME|g" "$1"; }

# untracked_or_ignored — every path git sees besides the committed .gitignore
untracked_or_ignored() {
  (cd "$WS" && git status --porcelain --ignored --untracked-files=all 2>/dev/null)
}

# check_quiet <label> <stdout> <allow_setup_hint>
check_quiet() {
  local label="$1" out="$2" hint="$3" bad=""
  if [ -n "$out" ]; then
    if [ "$hint" = "1" ] && grep -q 'not set up in this project' <<<"$out" \
       && ! grep -qiE 'deny|"decision"|"block"' <<<"$out"; then
      :
    else
      bad="stdout: $(printf '%s' "$out" | head -c 200)"
    fi
  fi
  [ -z "$bad" ] && [ -n "$(untracked_or_ignored)" ] && bad="files: $(untracked_or_ignored | tr '\n' ' ')"
  [ -z "$bad" ] && [ "$(cat "$WS/.gitignore")" != "$GI_BEFORE" ] && bad=".gitignore changed"
  [ -z "$bad" ] && [ -s "$CALLS" ] && bad="external call: $(head -1 "$CALLS")"
  if [ -n "$bad" ]; then
    assert "$label — $bad" fail
    # reset so one offender does not mask the next
    (cd "$WS" && git clean -qfdx && git checkout -q -- .gitignore) 2>/dev/null
    : > "$CALLS"
    return 1
  fi
  return 0
}

echo "=== test-project-gate.sh ==="
echo ""

echo "--- T1: Claude Code — every registered command × every fixture is inert ---"
CC_CMDS=()
while IFS= read -r c; do CC_CMDS+=("$c"); done < <(jq -r '.. | objects | select(has("command")) | .command' "$CC_HOOKS_JSON" | sort -u)
[ "${#CC_CMDS[@]}" -gt 10 ] && assert "hooks.json lists ${#CC_CMDS[@]} commands" pass \
  || assert "hooks.json commands not found (${#CC_CMDS[@]})" fail
bad=0
for cmd in "${CC_CMDS[@]}"; do
  run="${cmd//\$\{CLAUDE_PLUGIN_ROOT\}/$PLUGIN_SRC}"
  hint=0; case "$cmd" in *session-start.sh*) hint=1 ;; esac
  for f in "$FIX"/claude/*.json; do
    out=$(fixture "$f" | (cd "$WS" && bash -c "$run" 2>/dev/null)) || true
    check_quiet "CC $(basename "$f") → ${cmd##*/hooks/}" "$out" "$hint" || bad=$((bad + 1))
  done
done
[ "$bad" -eq 0 ] && assert "Claude Code hooks: no file, no .gitignore edit, no output, no external call" pass

echo "--- T2: Antigravity — generated hooks.json commands are inert ---"
if [ -f "$AG_HOOKS_JSON" ]; then
  AG_CMDS=()
  while IFS= read -r c; do AG_CMDS+=("$c"); done < <(jq -r '.. | objects | select(has("command")) | .command' "$AG_HOOKS_JSON" | sort -u)
  bad=0
  for cmd in "${AG_CMDS[@]}"; do
    # async-run.sh detaches the real hook; run the wrapped command in the
    # foreground so its writes (if any) happen before the check.
    run="$cmd"
    case "$cmd" in
      *hooks/lib/async-run.sh*) run=$(printf '%s' "$cmd" | sed -E "s/^bash \"hooks\/lib\/async-run.sh\" [0-9]+ '(.*)'$/\1/") ;;
    esac
    hint=0; case "$cmd" in *session-start.sh*) hint=1 ;; esac
    for f in "$FIX"/antigravity/*.json; do
      out=$(fixture "$f" | (cd "$PLUGIN_SRC" && sh -c "$run" 2>/dev/null)) || true
      # SessionStart hint on Antigravity is an injectSteps systemMessage
      check_quiet "AG $(basename "$f") → ${cmd##*hooks/}" "$out" "$hint" || bad=$((bad + 1))
    done
  done
  [ "$bad" -eq 0 ] && assert "Antigravity hooks: no file, no .gitignore edit, no output, no external call" pass
else
  echo "  SKIP: $AG_HOOKS_JSON not built (run scripts/build-plugin.sh)"
fi

echo "--- T3: guards do not block outside a project ---"
for p in \
  '{"hook_event_name":"PreToolUse","cwd":"__WS__","tool_name":"Bash","tool_input":{"command":"gh pr merge 12"}}' \
  '{"hook_event_name":"PreToolUse","cwd":"__WS__","tool_name":"Edit","tool_input":{"file_path":"__WS__/.editorconfig"}}'; do
  out=$(printf '%s' "${p//__WS__/$WS}" | (cd "$WS" && bash "$HOOKS_DIR/pre-bash-destructive-guard.sh"; bash "$HOOKS_DIR/pre-config-protect.sh") 2>/dev/null)
  [ -z "$out" ] && assert "no deny: $(printf '%s' "$p" | jq -r '.tool_input | .command // .file_path' | sed "s|__WS__/||")" pass \
    || assert "denied outside a project: $out" fail
done

echo "--- T4: session-start.sh prints only the setup hint ---"
out=$(fixture "$FIX/claude/session-start.json" | (cd "$WS" && bash "$HOOKS_DIR/session-start.sh") 2>/dev/null)
printf '%s' "$out" | jq -e '.hookSpecificOutput.additionalContext | test("/devflow.setup")' >/dev/null 2>&1 \
  && assert "setup hint emitted" pass || assert "setup hint missing ($out)" fail
[ -z "$(untracked_or_ignored)" ] && assert "session-start wrote nothing" pass \
  || assert "session-start wrote: $(untracked_or_ignored | tr '\n' ' ')" fail

echo "--- T5: devflow/config.md turns the hooks on ---"
df_fixture_project "$WS"
fixture "$FIX/claude/pre-bash.json" | (cd "$WS" && bash "$HOOKS_DIR/observe.sh" pre) >/dev/null 2>&1
[ -d "$WS/.devflow-metrics" ] || [ -f "$WS/.devflow-observe.jsonl" ] \
  && assert "observe.sh records inside a DevFlow project" pass \
  || assert "observe.sh inert inside a DevFlow project" fail
out=$(fixture "$FIX/claude/pre-bash.json" | (cd "$WS" && bash "$HOOKS_DIR/pre-bash-destructive-guard.sh") 2>/dev/null)
grep -q '"deny"' <<<"$out" && assert "destructive guard blocks inside a DevFlow project" pass \
  || assert "destructive guard inert inside a DevFlow project ($out)" fail
(cd "$WS" && git clean -qfdx && git checkout -q -- .gitignore) 2>/dev/null

echo "--- T6: DEVFLOW_HOOK_SCOPE=global opts in outside a project ---"
out=$(fixture "$FIX/claude/pre-bash.json" | (cd "$WS" && DEVFLOW_HOOK_SCOPE=global bash "$HOOKS_DIR/pre-bash-destructive-guard.sh") 2>/dev/null)
grep -q '"deny"' <<<"$out" && assert "global scope: guard blocks" pass \
  || assert "global scope: guard inert ($out)" fail
(cd "$WS" && git clean -qfdx && git checkout -q -- .gitignore) 2>/dev/null

echo "--- T6b: plugin options (userConfig) map to the DEVFLOW_* toggles (P1-6) ---"
out=$(fixture "$FIX/claude/pre-bash.json" | (cd "$WS" && CLAUDE_PLUGIN_OPTION_HOOK_SCOPE=global bash "$HOOKS_DIR/pre-bash-destructive-guard.sh") 2>/dev/null)
grep -q '"deny"' <<<"$out" && assert "hook_scope=global option opts in" pass || assert "hook_scope option ignored ($out)" fail
(cd "$WS" && git clean -qfdx && git checkout -q -- .gitignore) 2>/dev/null
opt() { env -i PATH="$PATH" HOME="$HOME" "$@" bash -c '. "$1/lib/payload.sh"; printf "%s|%s|%s|%s|%s" "${DEVFLOW_NOTIFY:-}" "${DEVFLOW_FETCH_CACHE:-}" "${DEVFLOW_STAMP_GUARD:-}" "${DEVFLOW_METRICS_DIR:-}" "${DEVFLOW_HOOK_SCOPE:-}"' _ "$HOOKS_DIR"; }
[ "$(opt CLAUDE_PLUGIN_OPTION_NOTIFY=false CLAUDE_PLUGIN_OPTION_FETCH_CACHE=false CLAUDE_PLUGIN_OPTION_STAMP_GUARD=false CLAUDE_PLUGIN_OPTION_TELEMETRY=false)" = "off|off|off|off|" ] \
  && assert "false options → off toggles" pass || assert "false options ($(opt CLAUDE_PLUGIN_OPTION_NOTIFY=false CLAUDE_PLUGIN_OPTION_TELEMETRY=false))" fail
[ "$(opt CLAUDE_PLUGIN_OPTION_TELEMETRY=true)" = "||||" ] && assert "telemetry=true leaves the default" pass || assert "telemetry=true ($(opt CLAUDE_PLUGIN_OPTION_TELEMETRY=true))" fail
[ "$(opt CLAUDE_PLUGIN_OPTION_NOTIFY=false DEVFLOW_NOTIFY=on)" = "on||||" ] && assert "explicit DEVFLOW_* env wins over the option" pass || assert "env precedence ($(opt CLAUDE_PLUGIN_OPTION_NOTIFY=false DEVFLOW_NOTIFY=on))" fail

echo "--- T7: skill scripts sourcing payload.sh are not gated ---"
out=$(cd "$WS" && bash -c '. "$1/lib/payload.sh"; DF_WORKSPACE="$PWD"; df_gitignore ".devflow-state.json"; grep -c devflow-state .gitignore' _ "$HOOKS_DIR")
[ "$out" = "1" ] && assert "df_gitignore without df_read_input still acts" pass \
  || assert "df_gitignore gated for scripts (got '$out')" fail
(cd "$WS" && git checkout -q -- .gitignore) 2>/dev/null

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
  printf '  %s\n' "${ERRORS[@]}"
  exit 1
fi
exit 0
