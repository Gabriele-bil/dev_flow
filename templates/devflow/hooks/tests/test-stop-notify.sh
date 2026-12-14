#!/bin/bash
# test-stop-notify.sh — Behavioral tests for stop-notify.sh.
# uname and osascript are replaced by PATH shims, so the suite runs the same on
# macOS and Linux and never shows a real notification.
# Usage: bash templates/devflow/hooks/tests/test-stop-notify.sh

set -uo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/stop-notify.sh"
. "$(cd "$(dirname "$0")" && pwd)/fixtures/project.sh"  # df_fixture_project (ADR 0043 gate)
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

D=$(mktemp -d); D=$(cd "$D" && pwd -P); df_fixture_project "$D"
SHIM="$D/.shim"
trap 'rm -rf "$D"' EXIT
mkdir -p "$SHIM"
LOG="$D/osascript.log"

# make_shims <uname output>
make_shims() {
  printf '#!/bin/sh\necho %s\n' "$1" > "$SHIM/uname"
  printf '#!/bin/sh\nshift 6\nprintf "%%s|%%s\\n" "$1" "$2" >> "%s"\n' "$LOG" > "$SHIM/osascript"
  chmod +x "$SHIM/uname" "$SHIM/osascript"
}

PAYLOAD=$(jq -cn --arg cwd "$D" '{hook_event_name: "Stop", session_id: "s1", cwd: $cwd}')

# run_hook [env...] — runs the hook, then waits up to ~2 s for the background osascript
run_hook() {
  rm -f "$LOG"
  out=$(printf '%s' "$PAYLOAD" | env PATH="$SHIM:$PATH" "$@" bash "$HOOK" 2>/dev/null); rc=$?
  local i=0
  while [ ! -s "$LOG" ] && [ "$i" -lt 20 ]; do sleep 0.1; i=$((i + 1)); done
}

echo "=== test-stop-notify.sh ==="

echo "--- T1: Darwin, no state → default title/body ---"
make_shims Darwin
run_hook
[ "$rc" -eq 0 ] && [ -z "$out" ] && assert "exit 0, no stdout" pass || assert "exit 0, no stdout (rc=$rc out=$out)" fail
[ "$(cat "$LOG" 2>/dev/null)" = "Claude is done|DevFlow" ] \
  && assert "default notification text" pass \
  || assert "default notification text (got '$(cat "$LOG" 2>/dev/null)')" fail

echo "--- T2: Darwin, state file → feature in title, next step in body ---"
printf '{"feature":"003_login","next_step":"devflow.test"}\n' > "$D/.devflow-state.json"
run_hook
[ "$(cat "$LOG" 2>/dev/null)" = "Ready for devflow.test|DevFlow: 003_login" ] \
  && assert "feature and next step from state" pass \
  || assert "feature and next step from state (got '$(cat "$LOG" 2>/dev/null)')" fail

echo "--- T3: DEVFLOW_NOTIFY=off → no notification ---"
run_hook DEVFLOW_NOTIFY=off
[ "$rc" -eq 0 ] && [ ! -s "$LOG" ] && assert "disabled by DEVFLOW_NOTIFY=off" pass || assert "disabled by DEVFLOW_NOTIFY=off" fail

echo "--- T4: non-Darwin → no notification ---"
make_shims Linux
run_hook
[ "$rc" -eq 0 ] && [ ! -s "$LOG" ] && assert "silent on non-Darwin" pass || assert "silent on non-Darwin" fail

echo ""
echo "── test-stop-notify.sh: $PASS passed, $FAIL failed ──"
[ "$FAIL" -eq 0 ] || { printf '%s\n' "${ERRORS[@]}"; exit 1; }
exit 0
