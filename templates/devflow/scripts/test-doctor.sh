#!/bin/bash
# test-doctor.sh — Unit tests for doctor.sh consumer checks (## Commands, Consumer ADRs index + --fix).
# Usage: bash templates/devflow/scripts/test-doctor.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DOCTOR_SH="$SCRIPT_DIR/doctor.sh"

PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_equals() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi; }
assert_contains() { if printf '%s' "$2" | grep -qF -- "$3"; then pass "$1"; else fail "$1" "'$3' not in: $2"; fi; }

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/devflow" "$T/docs/adr"
  cat > "$T/devflow/config.md" <<'CEOF'
# DevFlow Config
- **Adapter:** nestjs

## Commands
| Key | Command |
|---|---|
| format | npx prettier --write |
| lint | npm run lint |
| analyze | npx tsc --noEmit |
| test | npm test |
| debug-pattern | console.log |
| protected-configs | nest-cli.json |
| dev-port | 3000 |
CEOF
}
teardown() { rm -rf "$T"; }

echo "── doctor.sh (Consumer ADRs + Commands) ───────────────"

setup
cat > "$T/docs/adr/ADR-001-storage.md" <<'AEOF'
# ADR-001: Storage Engine
- **Status:** Accepted
- **Date:** 2026-12-01
- **Scope:** Feature Architecture
AEOF
cat > "$T/docs/adr/ADR-003-cache.md" <<'AEOF'
# ADR-003: Cache Layer
- **Date:** 2026-12-02
AEOF
out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: warns missing README.md" "$out" "missing docs/adr/README.md index"
assert_contains "doctor: warns numbering gap ADR-002" "$out" "numbering gap: missing ADR-002"
assert_contains "doctor: warns ADR-003 missing Status" "$out" "ADR-003-cache.md missing **Status:**"

fix_out=$(cd "$T" && bash "$DOCTOR_SH" --fix 2>&1)
assert_contains "doctor --fix: regenerates docs/adr/README.md" "$fix_out" "Regenerated docs/adr/README.md"
assert_equals "doctor --fix: README.md created" "$([ -f "$T/docs/adr/README.md" ] && echo yes || echo no)" "yes"
assert_contains "doctor --fix: README.md indexes ADR-001" "$(cat "$T/docs/adr/README.md")" "[ADR-001](ADR-001-storage.md)"
assert_equals "doctor --fix: does not rewrite ADR-003 missing Status" "$(grep -c 'Status:' "$T/docs/adr/ADR-003-cache.md")" "0"

# Clean repo with matching README passes OK
rm -f "$T/docs/adr/ADR-003-cache.md"
(cd "$T" && bash "$DOCTOR_SH" --fix >/dev/null 2>&1)
ok_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: clean consumer ADRs pass" "$ok_out" "1 ADR(s) indexed cleanly in docs/adr/README.md"
assert_contains "doctor: Config Commands present (7/7)" "$ok_out" "present (7/7 keys)"
teardown

echo ""
echo "doctor: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
