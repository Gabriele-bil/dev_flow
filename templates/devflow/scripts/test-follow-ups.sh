#!/usr/bin/env bash
# test-follow-ups.sh — follow-ups.sh: add (ids, no duplicates, validation),
# list/json, promote, close, lint. Usage: bash templates/devflow/scripts/test-follow-ups.sh
set -uo pipefail
FU="$(cd "$(dirname "$0")" && pwd)/follow-ups.sh"
PASS=0; FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got '$2' want '$3'"; fi; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; cd "$T" || exit 1
echo "── follow-ups.sh ───────────────────────────────────────"
eq "add: first id" "$(bash "$FU" add --title "Rate limit the login" --from ship --feature 003_login --what "429 after 5 tries" --why "brute force" --deferred out-of-scope --detail "not in AC")" "FU-001"
eq "add: second id" "$(bash "$FU" add --title "Retry webhooks" --from plan --what "retry 3x" --why "lost events" --deferred missing-dependency)" "FU-002"
grep -q "already open" <<<"$(bash "$FU" add --title "Rate limit the login" --from ship --what x --why y --deferred out-of-scope)" && pass "add: open duplicate title skipped" || fail "dup" "added twice"
bash "$FU" add --title x --from nowhere --what a --why b --deferred out-of-scope >/dev/null 2>&1; eq "add: bad --from → exit 2" "$?" "2"
eq "list --json: open entries" "$(bash "$FU" list --json | jq -c '[.[].id]')" '["FU-001","FU-002"]'
eq "list --json: fields parsed" "$(bash "$FU" list --json | jq -r '.[0] | "\(.from)|\(.deferred)"')" "ship 003_login|out-of-scope — not in AC"
bash "$FU" promote FU-001 --feature 004_rate-limit >/dev/null
eq "promote: status recorded" "$(bash "$FU" list --status promoted --json | jq -r '.[0].status | startswith("promoted (004_rate-limit")')" "true"
bash "$FU" close FU-002 --reason "provider retries" >/dev/null
eq "close: nothing open" "$(bash "$FU" list --json | jq length)" "0"
eq "lint: ok" "$(bash "$FU" lint)" "follow-ups: ok"
bash "$FU" promote FU-099 --feature x >/dev/null 2>&1; eq "promote: unknown id → exit 1" "$?" "1"
echo ""; echo "follow-ups: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
