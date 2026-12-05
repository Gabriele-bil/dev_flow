#!/usr/bin/env bash
# test-scan-ui.sh — Positive & negative fixtures for common-web-interface-guidelines/scripts/scan-ui.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK="$SCRIPT_DIR/scan-ui.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── scan-ui.sh ──────────────────────────────────────────"

bash "$CHK" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/good.tsx" <<'EOF'
export function Hero() {
  return (
    <button type="button" className="focus-visible:ring-2" onClick={() => {}}>
      <img src="/logo.png" alt="Brand" />
    </button>
  );
}
EOF
bash "$CHK" "$T/good.tsx" >/dev/null
assert_eq "T2: accessible UI passes (0)" "$?" "0"

cat > "$T/bad.html" <<'EOF'
<meta name="viewport" content="width=device-width, user-scalable=no">
<div (click)="save()">Save</div>
<img src="/pic.png">
<style>.btn { outline: none; }</style>
EOF
set +e
out=$(bash "$CHK" "$T/bad.html")
rc=$?
set -e
assert_eq "T3a: violations fail (1)" "$rc" "1"
if grep -qF "user-scalable=no" <<< "$out" \
  && grep -qF "div/span" <<< "$out" \
  && grep -qF "<img> missing alt" <<< "$out" \
  && grep -qF "outline removed" <<< "$out"; then
  pass "T3b: detects all 4 rules"
else
  fail "T3b" "$out"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
