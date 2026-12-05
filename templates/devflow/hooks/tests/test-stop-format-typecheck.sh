#!/bin/bash
# test-stop-format-typecheck.sh — behavioral tests for stop-format-typecheck.sh,
# covering ADR 0024 (## Commands in devflow/config.md, missing key = skip),
# single-app (Flutter, Next.js, NestJS) and monorepo per-app grouping.
# Usage: bash templates/devflow/hooks/tests/test-stop-format-typecheck.sh
# Exit code: 0 = all pass, non-zero = failure

set -uo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/stop-format-typecheck.sh"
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

WORKDIR=$(mktemp -d)
WORKDIR=$(cd "$WORKDIR" && pwd -P)
trap 'rm -rf "$WORKDIR" "$BIN"' EXIT
cd "$WORKDIR" || exit 1

BIN=$(mktemp -d)
ln -s "$(command -v jq)" "$BIN/jq"
BARE_PATH="$BIN:/usr/bin:/bin"
STUBS="$BIN/stubs"
mkdir -p "$STUBS"
for t in dart flutter pnpm npm npx; do
  printf '#!/bin/sh\necho "STUB %s $*"\nexit 1\n' "$t" > "$STUBS/$t"; chmod +x "$STUBS/$t"
done
STUB_PATH="$STUBS:$BARE_PATH"

PAYLOAD='{"hook_event_name":"Stop","session_id":"s1"}'

run_hook_with() {
  local f
  : > .devflow-changed-files.tmp
  while IFS= read -r f; do
    [ -z "$f" ] && continue
    mkdir -p "$(dirname "$f")"; : > "$f"
    printf '%s\n' "$WORKDIR/$f" >> .devflow-changed-files.tmp
  done <<< "$1"
  printf '%s' "$PAYLOAD" | PATH="${RUN_PATH:-$STUB_PATH}" bash "$HOOK"
}

msg() { printf '%s' "$1" | jq -r '.systemMessage // empty' 2>/dev/null; }

echo "=== test-stop-format-typecheck.sh ==="
echo ""

echo "--- T1: no accumulated changed files -> silent ---"
rm -rf .devflow-changed-files.tmp devflow
out=$(printf '%s' "$PAYLOAD" | PATH="$BARE_PATH" bash "$HOOK")
[ -z "$out" ] && assert "no tmp file: no output" pass || assert "no tmp file: no output (got '$out')" fail

echo "--- T2: no config.md / missing ## Commands -> silent skip (ADR 0024) ---"
out=$(run_hook_with "lib/main.dart")
[ -z "$out" ] && assert "missing config.md: silent skip (never guesses)" pass || assert "missing config.md (got '$out')" fail
mkdir -p devflow
printf '**Adapter:** flutter\n' > devflow/config.md
out=$(run_hook_with "lib/main.dart")
[ -z "$out" ] && assert "missing ## Commands: silent skip" pass || assert "missing ## Commands (got '$out')" fail
rm -rf devflow lib

echo "--- T3: single-app Flutter ## Commands (format {files:*.dart} + analyze) ---"
mkdir -p devflow
cat > devflow/config.md <<'EOF'
**Adapter:** flutter

## Commands

| Key | Value |
| --- | --- |
| format | `dart format {files:*.dart}` |
| lint | — |
| analyze | `dart analyze` |
EOF
out=$(run_hook_with "lib/foo.dart")
m=$(msg "$out")
echo "$m" | grep -q "STUB dart format $WORKDIR/lib/foo.dart" && assert "flutter: dart format on changed file only" pass || assert "flutter: dart format (got '$m')" fail
echo "$m" | grep -q "STUB dart analyze" && assert "flutter: dart analyze ran" pass || assert "flutter: dart analyze (got '$m')" fail
rm -rf devflow lib

echo "--- T3b: NestJS fixture uses npm/npx (not pnpm) ---"
mkdir -p devflow
cat > devflow/config.md <<'EOF'
**Adapter:** nestjs

## Commands

| Key | Value |
| --- | --- |
| format | — |
| lint | `npm run lint` |
| analyze | `npx tsc --noEmit` |
EOF
out=$(run_hook_with "src/app.service.ts")
m=$(msg "$out")
echo "$m" | grep -q "STUB npm run lint" && assert "nestjs: npm run lint" pass || assert "nestjs: npm run lint (got '$m')" fail
echo "$m" | grep -q "STUB npx tsc --noEmit" && assert "nestjs: npx tsc --noEmit" pass || assert "nestjs: npx tsc (got '$m')" fail
echo "$m" | grep -q "STUB pnpm" && assert "nestjs: no pnpm" fail || assert "nestjs: no pnpm" pass
rm -rf devflow src

echo "--- T3c: Next.js fixture + missing key skipped ---"
mkdir -p devflow
cat > devflow/config.md <<'EOF'
**Adapter:** nextjs

## Commands

| Key | Value |
| --- | --- |
| lint | `pnpm lint` |
EOF
out=$(run_hook_with "src/app/page.tsx")
m=$(msg "$out")
echo "$m" | grep -q "STUB pnpm lint" && assert "nextjs: pnpm lint ran" pass || assert "nextjs: pnpm lint (got '$m')" fail
echo "$m" | grep -q "tsc" && assert "missing analyze key skipped" fail || assert "missing analyze key skipped" pass
rm -rf devflow src

echo "--- T4: monorepo per-app ## Commands + unmatched file skipped ---"
mkdir -p devflow
cat > devflow/config.md <<'EOF'
**Mode:** monorepo

## Apps

| App | Path | Adapter | Adapter root |
| --- | --- | --- | --- |
| web | apps/web | nextjs | apps/web |
| mobile | apps/mobile/ | flutter | apps/mobile |

## Commands

### web

| Key | Value |
| --- | --- |
| format | — |
| lint | `pnpm lint` |
| analyze | `pnpm exec tsc --noEmit` |

### mobile

| Key | Value |
| --- | --- |
| format | `dart format {files:*.dart}` |
| lint | — |
| analyze | `dart analyze` |
EOF
changed=$'apps/web/src/app/page.tsx\napps/mobile/lib/main.dart\nREADME.md'
out=$(run_hook_with "$changed")
m=$(msg "$out")
echo "$m" | grep -q "\[web\]" && echo "$m" | grep -q "STUB pnpm lint" && assert "monorepo: web/nextjs group reached" pass || assert "monorepo: web/nextjs group reached (got '$m')" fail
echo "$m" | grep -q "\[mobile\]" && echo "$m" | grep -q "STUB dart format $WORKDIR/apps/mobile/lib/main.dart" && assert "monorepo: mobile/flutter group reached" pass || assert "monorepo: mobile/flutter group reached (got '$m')" fail
[ ! -f .devflow-changed-files.tmp ] && assert "monorepo: tmp file consumed" pass || assert "monorepo: tmp file consumed" fail
rm -rf devflow apps README.md

echo "--- T5: monorepo, no files match any declared app -> silent ---"
mkdir -p devflow
cat > devflow/config.md <<'EOF'
## Apps

| App | Path | Adapter | Adapter root |
| --- | --- | --- | --- |
| web | apps/web | nextjs | apps/web |

## Commands

### web
| Key | Value |
| --- | --- |
| lint | `pnpm lint` |
EOF
out=$(run_hook_with "devflow/context/product.md")
[ -z "$out" ] && assert "monorepo unmatched file: silent" pass || assert "monorepo unmatched file: silent (got '$out')" fail
rm -rf devflow

echo "--- T6: husky pre-commit covers lint+format -> checks skipped silently ---"
mkdir -p devflow .husky
cat > devflow/config.md <<'EOF'
## Commands
| Key | Value |
| --- | --- |
| format | `dart format {files:*.dart}` |
| analyze | `dart analyze` |
EOF
printf '#!/bin/sh\ndart format --set-exit-if-changed .\nflutter analyze\n' > .husky/pre-commit
out=$(run_hook_with "lib/main.dart")
[ -z "$out" ] && assert "husky covers: no message" pass || assert "husky covers: no message (got '$out')" fail
rm -rf .husky

echo "--- T7: DEVFLOW_FORCE_TYPECHECK overrides hook-manager detection ---"
mkdir -p .husky
printf '#!/bin/sh\ndart format .\nflutter analyze\n' > .husky/pre-commit
out=$(DEVFLOW_FORCE_TYPECHECK=1 run_hook_with "lib/main.dart")
msg "$out" | grep -q "STUB dart" && assert "force override: dart checks attempted despite husky" pass || assert "force override (got '$out')" fail
rm -rf .husky devflow lib

echo "--- T8: missing timeout binary never breaks a check ---"
mkdir -p devflow
printf '**Adapter:** nextjs\n\n## Commands\n| Key | Value |\n| --- | --- |\n| lint | `pnpm lint` |\n' > devflow/config.md
out=$(run_hook_with "src/x.ts")
m=$(msg "$out")
echo "$m" | grep -q "timeout: command not found" && assert "no 'timeout: command not found'" fail || assert "no 'timeout: command not found'" pass
echo "$m" | grep -q "STUB pnpm lint" && assert "real lint output reported" pass || assert "real lint output reported (got '$m')" fail
rm -rf devflow src

echo "--- T9: missing toolchain is a silent skip ---"
mkdir -p devflow
printf '## Commands\n| Key | Value |\n| --- | --- |\n| format | `dart format {files:*.dart}` |\n' > devflow/config.md
out=$(RUN_PATH="$BARE_PATH" run_hook_with "lib/main.dart")
[ -z "$out" ] && assert "dart absent: no message" pass || assert "dart absent: no message (got '$out')" fail
rm -rf devflow lib

echo "--- T10: run armed -> silent ---"
mkdir -p devflow
printf '## Commands\n| Key | Value |\n| --- | --- |\n| lint | `pnpm lint` |\n' > devflow/config.md
echo '{"active":true}' > .devflow-run.json
out=$(run_hook_with "src/a.ts")
[ -z "$out" ] && assert "run marker: no checks" pass || assert "run marker: no checks (got '$out')" fail
rm -f .devflow-run.json

echo "--- T11: fresh lint/analyze stamp on this tree -> silent; stale -> checks run ---"
git init -q . && git config user.email t@t && git config user.name t
mkdir -p src && : > src/a.ts
bash "$(dirname "$HOOK")/../scripts/verify-stamp.sh" run analyze -- true >/dev/null
out=$(run_hook_with "src/a.ts")
[ -z "$out" ] && assert "fresh stamp: checks skipped" pass || assert "fresh stamp: checks skipped (got '$out')" fail
echo "changed" > src/a.ts; printf '%s\n' "$WORKDIR/src/a.ts" > .devflow-changed-files.tmp
m=$(msg "$(printf '%s' "$PAYLOAD" | PATH="$STUB_PATH" bash "$HOOK")")
echo "$m" | grep -q "STUB pnpm lint" && assert "stale stamp: checks run" pass || assert "stale stamp: checks run (got '$m')" fail
rm -rf devflow src .git .devflow-verify .devflow-verify.json .gitignore

echo ""
echo "Results: $PASS passed, $FAIL failed"
if [ ${#ERRORS[@]} -gt 0 ]; then
  echo ""; echo "Failures:"; for e in "${ERRORS[@]}"; do echo "  $e"; done
  exit 1
fi
exit 0
