#!/bin/bash
# test-pre-bash-destructive-guard.sh — Unit tests for pre-bash-destructive-guard.sh
# Usage: bash templates/devflow/hooks/tests/test-pre-bash-destructive-guard.sh
# Exit code: 0 = all pass, non-zero = failure

set -euo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/pre-bash-destructive-guard.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
GUARD_WS=$(mktemp -d); df_fixture_project "$GUARD_WS"
trap 'rm -rf "$GUARD_WS"' EXIT
export DEVFLOW_WORKSPACE="$GUARD_WS"
PASS=0
FAIL=0
ERRORS=()

assert() {
  local label="$1" result="$2"
  if [ "$result" = "pass" ]; then
    PASS=$((PASS + 1)); echo "  PASS: $label"
  else
    FAIL=$((FAIL + 1)); ERRORS+=("FAIL: $label"); echo "  FAIL: $label"
  fi
}

run_hook() {
  local command="$1"
  local branch="${2:-${DEVFLOW_CURRENT_BRANCH:-}}"
  local payload
  payload=$(jq -cn --arg c "$command" '{hook_event_name: "PreToolUse", session_id: "s1", tool_name: "Bash", tool_input: {command: $c}}')
  printf '%s' "$payload" | DEVFLOW_CURRENT_BRANCH="$branch" bash "$HOOK" 2>/dev/null || true
}

expect_block() {
  local label="$1" command="$2" branch="${3:-${DEVFLOW_CURRENT_BRANCH:-}}"
  local out
  out=$(run_hook "$command" "$branch")
  grep -qE '"permissionDecision"[[:space:]]*:[[:space:]]*"deny"' <<< "$out" \
    && assert "$label blocked" pass \
    || assert "$label blocked (output: '$out')" fail
}

expect_allow() {
  local label="$1" command="$2" branch="${3:-${DEVFLOW_CURRENT_BRANCH:-}}"
  local out
  out=$(run_hook "$command" "$branch")
  [ -z "$out" ] \
    && assert "$label allowed" pass \
    || assert "$label allowed (unexpected output: '$out')" fail
}

echo "=== test-pre-bash-destructive-guard.sh ==="
echo ""

echo "--- T1: catastrophic rm -rf blocked ---"
expect_block "rm -rf /"          "rm -rf /"
expect_block "rm -rf ~"          "rm -rf ~"
expect_block "rm -rf ."          "rm -rf ."
expect_block "rm -rf .."         "rm -rf .."
expect_block "rm -rf *"          "rm -rf *"

echo "--- T2: git hard-reset / clean / discard blocked ---"
expect_block "git reset --hard"  "git reset --hard HEAD~1"
expect_block "git clean -fd"     "git clean -fd"
expect_block "git checkout -- ." "git checkout -- ."
expect_block "git restore ."     "git restore ."

echo "--- T3: force-push to protected branch blocked ---"
expect_block "push --force origin main"   "git push --force origin main"
expect_block "push -f origin master"      "git push -f origin master"
expect_block "bare push --force (on main)" "git push --force" "main"

echo "--- T4: commit hook/signature bypass blocked ---"
expect_block "commit --no-verify"    "git commit -m x --no-verify"
expect_block "commit --no-gpg-sign"  "git commit --no-gpg-sign -m x"

echo "--- T4b: bypasses of the naive patterns ---"
expect_block "rm -rf /*"                  "rm -rf /*"
expect_block 'rm -rf "$HOME"'             'rm -rf "$HOME"'
expect_block 'rm -rf ${HOME}/'            'rm -rf ${HOME}/'
expect_block "rm -r -f /"                 "rm -r -f /"
expect_block "rm --recursive --force ~"   "rm --recursive --force ~"
expect_block "sudo rm -fr /"              "sudo rm -fr /"
expect_block "chained: cd x && rm -rf ."  "cd x && rm -rf ."
expect_block "git -C . reset --hard"      "git -C . reset --hard"
expect_block "git -c x=y reset --hard"    "git -c color.ui=false reset --hard"
expect_block "git push origin +main"      "git push origin +main"
expect_block "git push origin +HEAD:main" "git push origin +HEAD:main"
expect_block "git push -uf origin main"   "git push -uf origin main"
expect_block "git commit -n"              "git commit -n -m x"
expect_block "git commit -anm"            "git commit -anm x"
expect_block "git -c core.hooksPath"      "git -c core.hooksPath=/dev/null commit -m x"
expect_block "git checkout -f"            "git checkout -f"

echo "--- T5: scoped/normal commands allowed ---"
expect_allow "message mentioning -n"             "git commit -m 'fix -n flag'"
expect_allow "rm -rf ./build"                    "rm -rf ./build"
expect_allow "rm -rf \$HOME/.cache/foo"          'rm -rf $HOME/.cache/foo'
expect_allow "push +feature"                     "git push origin +feature-x"
expect_allow "git -C repo status"                "git -C repo status"
expect_allow "rm -rf node_modules"               "rm -rf node_modules"
expect_allow "rm -rf dist/build"                 "rm -rf dist/build"
expect_allow "rm single file"                    "rm file.txt"
expect_allow "git status"                        "git status"
expect_allow "push to feature branch"            "git push origin feature-branch"
expect_allow "force-push to feature branch"      "git push --force origin feature-branch"
expect_allow "bare force-push on feature branch" "git push --force" "feature-branch"
expect_allow "normal commit"                     "git commit -m 'normal commit'"
expect_allow "git log"                           "git log --oneline"
expect_allow "npm install"                       "npm install"
expect_allow "soft git reset"                    "git reset HEAD~1"
expect_allow "gh pr merge --auto --squash"       "gh pr merge 42 --auto --squash"
expect_allow "gh pr merge --help"                "gh pr merge --help"
expect_allow "commit message mentioning gh pr merge" "git commit -m 'add gh pr merge guard'"

echo "--- T5b: gh pr merge without --auto blocked (ADR 0037) ---"
expect_block "gh pr merge direct"                "gh pr merge 42"
expect_block "gh pr merge --squash without auto" "gh pr merge --squash 42"
expect_block "chained gh pr merge"               "echo ok && gh pr merge 42 --merge"

echo "--- T6: degenerate input allowed silently ---"
out=$(printf '' | bash "$HOOK" 2>/dev/null || true)
[ -z "$out" ] && assert "empty stdin allowed" pass || assert "empty stdin allowed" fail
out=$(printf '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{}}' | bash "$HOOK" 2>/dev/null || true)
[ -z "$out" ] && assert "missing command allowed" pass || assert "missing command allowed" fail

echo "--- T5c: glab mr merge without --auto-merge blocked (ADR 0037, P2-2) ---"
expect_block "glab mr merge"                  "glab mr merge 12 --squash"
expect_allow "glab mr merge --auto-merge"     "glab mr merge 12 --auto-merge --squash --yes"
expect_allow "glab mr view"                   "glab mr view 12"

echo "--- T7: deny messages measure the impact (P2-7) ---"
IMP=$(mktemp -d)
(cd "$IMP" && git init -q -b main && git -c user.name=t -c user.email=t@t commit -q --allow-empty -m init \
  && printf 'a\n' > a.txt && printf 'b\n' > b.txt && git add . && git -c user.name=t -c user.email=t@t commit -qm files \
  && printf 'changed\n' >> a.txt && printf 'changed\n' >> b.txt && touch new1.tmp new2.tmp)
df_fixture_project "$IMP"
reason() { jq -cn --arg c "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c}}' \
  | DEVFLOW_WORKSPACE="$IMP" DEVFLOW_CURRENT_BRANCH="${2:-}" bash "$HOOK" 2>/dev/null | jq -r '.hookSpecificOutput.permissionDecisionReason // empty'; }
R=$(reason "git reset --hard")
grep -qF "It would have discarded: 2 modified/staged file(s)" <<<"$R" && assert "reset --hard: modified files counted" pass || assert "reset --hard impact ($R)" fail
grep -qF "2 files changed" <<<"$R" && assert "reset --hard: shortstat included" pass || assert "reset --hard shortstat ($R)" fail
grep -qF "Do not retry it" <<<"$R" && assert "deny ends with do-not-retry" pass || assert "do-not-retry ($R)" fail
R=$(reason "git clean -fd")
grep -qE "It would have deleted [0-9]+ untracked path" <<<"$R" && grep -qF "new1.tmp" <<<"$R" && assert "clean -fd: dry-run with same flags lists paths" pass || assert "clean impact ($R)" fail
R=$(reason "git push --force origin main" main)
grep -qE "origin/main (could not be compared|.*commit)" <<<"$R" && assert "force push: remote comparison reported" pass || assert "force push impact ($R)" fail
[ -f "$IMP/a.txt" ] && grep -q changed "$IMP/a.txt" && assert "probes changed nothing" pass || assert "probes modified the tree" fail
rm -rf "$IMP"

echo "--- T8: project rules in devflow/rules/*.md (P2-11) ---"
RW=$(mktemp -d); df_fixture_project "$RW"; mkdir -p "$RW/devflow/rules"
printf -- '---\nevent: bash\npattern: "prisma migrate reset"\naction: block\n---\nResets the shared dev database. Use prisma migrate dev.\n' > "$RW/devflow/rules/no-db-reset.md"
printf -- '---\nevent: bash\npattern: "npm install"\naction: warn\n---\nThis repo uses pnpm.\n' > "$RW/devflow/rules/use-pnpm.md"
printf -- '---\nevent: bash\npattern: "echo"\naction: block\nenabled: false\n---\nDisabled.\n' > "$RW/devflow/rules/off.md"
rr() { jq -cn --arg c "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c}}' | DEVFLOW_WORKSPACE="$RW" bash "$HOOK" 2>/dev/null; }
O=$(rr "npx prisma migrate reset --force")
jq -e '.hookSpecificOutput.permissionDecision == "deny" and (.hookSpecificOutput.permissionDecisionReason | test("no-db-reset.md"))' <<<"$O" >/dev/null 2>&1 \
  && assert "block rule denies with its file and message" pass || assert "block rule ($O)" fail
O=$(rr "npm install lodash")
jq -e '.hookSpecificOutput.additionalContext | test("uses pnpm")' <<<"$O" >/dev/null 2>&1 && assert "warn rule adds context, no deny" pass || assert "warn rule ($O)" fail
[ -z "$(rr 'echo hi')" ] && assert "enabled: false rule ignored" pass || assert "disabled rule fired" fail
O=$(rr "npm install x && git reset --hard")
[ "$(printf '%s' "$O" | jq -s 'length')" = "1" ] && jq -e '(.hookSpecificOutput.permissionDecisionReason | test("reset --hard")) and (.hookSpecificOutput.permissionDecisionReason | test("uses pnpm"))' <<<"$O" >/dev/null 2>&1 \
  && assert "warn + built-in block → one JSON, warning inside the deny" pass || assert "warn+block ($O)" fail
rm -rf "$RW"

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
