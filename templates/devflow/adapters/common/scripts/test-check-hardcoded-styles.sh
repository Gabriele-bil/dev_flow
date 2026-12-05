#!/usr/bin/env bash
# test-check-hardcoded-styles.sh — Positive & negative fixtures for check-hardcoded-styles.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CHK="$SCRIPT_DIR/check-hardcoded-styles.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── check-hardcoded-styles.sh ───────────────────────────"

bash "$CHK" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

# Flutter fixtures
setup
mkdir -p "$T/lib/core/theme" "$T/lib/features/home/ui"
cat > "$T/lib/core/theme/app_theme.dart" <<'EOF'
const brand = Color(0xFF123456);
EOF
cat > "$T/lib/features/home/ui/home_page.dart" <<'EOF'
final style = Theme.of(context).textTheme.bodyMedium;
EOF
bash "$CHK" --stack flutter "$T" >/dev/null
assert_eq "T2: flutter tokenized passes (0)" "$?" "0"

cat > "$T/lib/features/home/ui/bad_widget.dart" <<'EOF'
final c = const Color(0xFFFF0000);
EOF
set +e
out=$(bash "$CHK" --stack flutter "$T")
rc=$?
set -e
assert_eq "T3a: flutter hardcoded Color fails (1)" "$rc" "1"
grep -qF "bad_widget.dart" <<< "$out" && pass "T3b: flutter names bad_widget.dart" || fail "T3b" "$out"
teardown

# Angular & Next.js fixtures
setup
mkdir -p "$T/src"
cat > "$T/src/tokens.css" <<'EOF'
:root { --color-brand: #0055ff; }
EOF
cat > "$T/src/card.css" <<'EOF'
.card { color: var(--color-brand); }
EOF
bash "$CHK" --stack angular "$T" >/dev/null
assert_eq "T4: angular CSS variable passes (0)" "$?" "0"

cat > "$T/src/button.tsx" <<'EOF'
export const Btn = () => <button style={{ color: '#ff00aa' }}>Go</button>;
EOF
set +e
out=$(bash "$CHK" --stack nextjs "$T")
rc=$?
set -e
assert_eq "T5a: nextjs hardcoded hex fails (1)" "$rc" "1"
grep -qF "button.tsx" <<< "$out" && pass "T5b: nextjs names button.tsx" || fail "T5b" "$out"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
