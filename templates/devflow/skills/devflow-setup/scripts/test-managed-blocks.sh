#!/usr/bin/env bash
# test-managed-blocks.sh — Behavioral tests for skills/devflow-setup/scripts/managed-blocks.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MB_SH="$SCRIPT_DIR/managed-blocks.sh"

PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; }

echo "── managed-blocks.sh ───────────────────────────────────"

# T1: --help exits 0
bash "$MB_SH" --help >/dev/null
assert_eq "T1: --help exit 0" "$?" "0"

# T2: replace creates new file, then updates block preserving user head/tail byte-for-byte
setup
F="$T/AGENTS.md"
printf 'line 1\n' | bash "$MB_SH" replace "$F" stack
assert_eq "T2a: file created" "$([ -f "$F" ] && echo yes || echo no)" "yes"

cat > "$F" <<'EOF'
# Custom Header
Keep me exact.

<!-- devflow-managed:start:stack -->
old content
<!-- devflow-managed:end:stack -->

## Custom Footer
Also keep me exact.
EOF

printf 'new content line 1\nnew content line 2\n' | bash "$MB_SH" replace "$F" stack
if grep -qF "# Custom Header" "$F" && grep -qF "## Custom Footer" "$F" && grep -qF "new content line 2" "$F" && ! grep -qF "old content" "$F"; then
  pass "T2b: replace preserved user head/tail and replaced fenced region"
else
  fail "T2b: replace" "$(cat "$F")"
fi

# T3: check and list work
bash "$MB_SH" check "$F"
assert_eq "T3a: check valid file exit 0" "$?" "0"
assert_eq "T3b: list returns stack" "$(bash "$MB_SH" list "$F")" "stack"

# T4: conflict heading check when markers absent
CF="$T/CONFLICT.md"
printf '# Rules\n## Stack\nsome legacy text\n' > "$CF"
set +e
printf 'managed\n' | bash "$MB_SH" replace "$CF" stack --conflict-headings "Stack,Rules" 2>/dev/null
rc=$?
set -e
assert_eq "T4: heading conflict exits 3" "$rc" "3"

# T5: remove deletes block and preserves user content; deletes file when empty
bash "$MB_SH" remove "$F" stack
if grep -qF "## Custom Footer" "$F" && ! grep -qF "devflow-managed:start:stack" "$F"; then
  pass "T5a: remove stripped only fenced block"
else
  fail "T5a: remove" "$(cat "$F")"
fi

EF="$T/ONLY_MANAGED.md"
printf 'hello\n' | bash "$MB_SH" replace "$EF" only
bash "$MB_SH" remove "$EF" only
assert_eq "T5b: empty file deleted after remove" "$([ -f "$EF" ] && echo yes || echo no)" "no"

# T6: frontmatter adds and idempotently updates YAML frontmatter + backlink
FMF="$T/doc.md"
printf '# Guide\nBody line.\n' > "$FMF"
bash "$MB_SH" frontmatter "$FMF" "Project guide." "Onboarding." "2026-12-05" "devflow" --backlink "docs/README.md"
if grep -qF "summary: Project guide." "$FMF" && grep -qF "> Index: [docs/README.md](README.md)" "$FMF" && grep -qF "Body line." "$FMF"; then
  pass "T6a: frontmatter + backlink prepended"
else
  fail "T6a: frontmatter" "$(cat "$FMF")"
fi
bash "$MB_SH" frontmatter "$FMF" "Updated guide." "Always." "2026-12-06" "user" --backlink "docs/README.md"
if [ "$(grep -c '^summary:' "$FMF")" = "1" ] && grep -qF "summary: Updated guide." "$FMF" && [ "$(grep -c '^> Index:' "$FMF")" = "1" ]; then
  pass "T6b: frontmatter update is idempotent"
else
  fail "T6b: frontmatter update" "$(cat "$FMF")"
fi
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
