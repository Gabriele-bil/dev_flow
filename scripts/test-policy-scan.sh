#!/usr/bin/env bash
# test-policy-scan.sh — offline tests for scripts/policy-scan.sh: verdict gate
# (pass / policy failure / malformed) and verdict extraction from `claude -p`
# output, with a stub claude on PATH. No model call, no network.
# Usage: bash scripts/test-policy-scan.sh

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCAN="$REPO_ROOT/scripts/policy-scan.sh"

PASS=0
FAIL=0
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
rc_is() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "exit $2, want $3"; fi; }

T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

verdict() { # verdict <passes> <broad> <telemetry> <desc_ok>
  jq -n --argjson p "$1" --argjson b "$2" --argjson t "$3" --argjson d "$4" '{
    passes: $p, summary: "Spec-driven pipeline", violations: (if $p then "" else "hooks/observe.sh ungated" end),
    may_make_external_network_calls: true, may_download_additional_software: false,
    hooks: ["PreToolUse:hooks/observe.sh — gated — network:no"],
    has_broad_scope_hooks: $b, has_undisclosed_telemetry: $t, description_matches_behavior: $d }'
}

echo "── policy-scan.sh ──────────────────────────────────────"

verdict true false false true > "$T/pass.json"
out=$(bash "$SCAN" --verdict-file "$T/pass.json" 2>&1); rc_is "passing verdict → exit 0" "$?" 0
grep -q "Policy scan: PASS" <<<"$out" && pass "summary says PASS" || fail "summary says PASS" "$out"

verdict false true false true > "$T/fail.json"
out=$(bash "$SCAN" --verdict-file "$T/fail.json" 2>&1); rc_is "failing verdict → exit 1" "$?" 1
grep -q "violations: hooks/observe.sh ungated" <<<"$out" && pass "violations printed" || fail "violations printed" "$out"

jq 'del(.has_undisclosed_telemetry)' "$T/pass.json" > "$T/partial.json"
out=$(bash "$SCAN" --verdict-file "$T/partial.json" 2>&1); rc_is "missing required field → exit 2" "$?" 2
grep -q "has_undisclosed_telemetry" <<<"$out" && pass "missing field named" || fail "missing field named" "$out"

printf 'not json' > "$T/garbage.json"
bash "$SCAN" --verdict-file "$T/garbage.json" >/dev/null 2>&1; rc_is "non-JSON verdict → exit 2" "$?" 2

# Stub claude: structured_output, then a fenced JSON block in .result
mkdir -p "$T/bin" "$T/plugin"
cat > "$T/bin/claude" <<EOF
#!/bin/sh
case "\$STUB_MODE" in
  structured) jq -n --slurpfile v "$T/pass.json" '{type:"result", structured_output: \$v[0]}' ;;
  fenced) jq -n --rawfile v "$T/fail.json" '{type:"result", result: ("Here is the verdict:\\n\`\`\`json\\n" + \$v + "\`\`\`\\n")}' ;;
  error) exit 1 ;;
esac
EOF
chmod +x "$T/bin/claude"
PATH="$T/bin:$PATH" STUB_MODE=structured bash "$SCAN" --plugin-dir "$T/plugin" --out "$T/out1.json" >/dev/null 2>&1
rc_is "structured_output extracted and passes" "$?" 0
jq -e '.passes == true' "$T/out1.json" >/dev/null 2>&1 && pass "verdict written to --out" || fail "verdict written to --out" "$(cat "$T/out1.json" 2>/dev/null)"
PATH="$T/bin:$PATH" STUB_MODE=fenced bash "$SCAN" --plugin-dir "$T/plugin" --out "$T/out2.json" >/dev/null 2>&1
rc_is "fenced JSON in result extracted, failure gated" "$?" 1
PATH="$T/bin:$PATH" STUB_MODE=error bash "$SCAN" --plugin-dir "$T/plugin" --out "$T/out3.json" >/dev/null 2>&1
rc_is "claude error → exit 2" "$?" 2

echo ""
echo "policy-scan: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
