#!/usr/bin/env bash
# test-nextjs-scripts.sh — Positive & negative fixtures for Next.js adapter check scripts
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADAPTER_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
WRAPPER="$SCRIPT_DIR/check-nextjs.sh"
ANALYZE="$ADAPTER_DIR/skills/nextjs-performance/scripts/analyze.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; T=""; }

echo "── nextjs adapter checks ───────────────────────────────"

bash "$WRAPPER" --help >/dev/null && bash "$ANALYZE" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

out=$(bash "$ANALYZE" --dry-run)
grep -qF "pnpm exec next analyze" <<< "$out" && pass "T2: analyze dry-run" || fail "T2" "$out"

# Clean fixture
setup
mkdir -p "$T/app/dashboard" "$T/components"
touch "$T/app/robots.ts" "$T/app/sitemap.ts"
cat > "$T/app/layout.tsx" <<'EOF'
export default function RootLayout({ children }: { children: React.ReactNode }) {
  return <html><body>{children}</body></html>;
}
EOF
cat > "$T/app/dashboard/page.tsx" <<'EOF'
export const metadata = { title: 'Dashboard' };
export default function Page() { return <main>Hi</main>; }
EOF
cat > "$T/components/counter.tsx" <<'EOF'
'use client';
import { useShallow } from 'zustand/shallow';
const state = useUIStore(useShallow((s) => ({ a: s.a, b: s.b })));
EOF
bash "$WRAPPER" "$T" >/dev/null
assert_eq "T3: clean Next.js fixture passes (0)" "$?" "0"
teardown

# Violations fixture
setup
mkdir -p "$T/app" "$T/components"
cat > "$T/app/layout.tsx" <<'EOF'
'use client';
import { cookies } from 'next/headers';
export default function BadLayout({ children }: { children: React.ReactNode }) { return <>{children}</>; }
EOF
cat > "$T/app/page.tsx" <<'EOF'
export default function NoMetaPage() { return <img src="/a.png" alt="x" />; }
EOF
cat > "$T/components/bad.tsx" <<'EOF'
'use client';
const sel = useCartStore((s) => ({ items: s.items, total: s.total }));
export const Pic = () => <Image src="/a.png" width={10} height={10} priority />;
EOF

for rule in nextjs-architecture nextjs-metadata nextjs-performance nextjs-state; do
  set +e
  bash "$WRAPPER" --rule "$rule" "$T" >/dev/null
  rc=$?
  set -e
  assert_eq "T4 ($rule): detects violation (1)" "$rc" "1"
done

bash "$WRAPPER" --warn "$T" >/dev/null
assert_eq "T5: --warn always exits 0" "$?" "0"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
