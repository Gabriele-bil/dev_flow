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
  mkdir -p "$T/devflow/adr"
  cat > "$T/devflow/config.md" <<'CEOF'
# DevFlow Config
**Layout version:** 3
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

echo "── doctor.sh (Consumer ADRs + Commands + Layout v3) ────"

setup
cat > "$T/devflow/adr/ADR-001-storage.md" <<'AEOF'
---
summary: Storage Engine selection.
read_when: Touching persistence layer.
updated: 2026-12-01
---
> Index: [adr/README.md](README.md)

# ADR-001: Storage Engine
- **Status:** Accepted
- **Date:** 2026-12-01
- **Scope:** Feature Architecture
AEOF
cat > "$T/devflow/adr/ADR-003-cache.md" <<'AEOF'
---
summary: Cache Layer selection.
read_when: Touching caching.
updated: 2026-12-02
---
> Index: [adr/README.md](README.md)

# ADR-003: Cache Layer
- **Date:** 2026-12-02
AEOF
out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: Layout Version v3 OK" "$out" "Layout Version: v3"
assert_contains "doctor: warns missing README.md" "$out" "missing devflow/adr/README.md index"
assert_contains "doctor: warns numbering gap ADR-002" "$out" "numbering gap: missing ADR-002"
assert_contains "doctor: warns ADR-003 missing Status" "$out" "ADR-003-cache.md missing **Status:**"

fix_out=$(cd "$T" && bash "$DOCTOR_SH" --fix 2>&1)
assert_contains "doctor --fix: regenerates devflow/adr/README.md" "$fix_out" "Regenerated devflow/adr/README.md"
assert_equals "doctor --fix: README.md created" "$([ -f "$T/devflow/adr/README.md" ] && echo yes || echo no)" "yes"
assert_contains "doctor --fix: README.md indexes ADR-001" "$(cat "$T/devflow/adr/README.md")" "[ADR-001](ADR-001-storage.md)"
assert_equals "doctor --fix: does not rewrite ADR-003 missing Status" "$(grep -c 'Status:' "$T/devflow/adr/ADR-003-cache.md")" "0"

# Clean repo with matching README passes OK (both Consumer ADRs and Docs Indexes)
rm -f "$T/devflow/adr/ADR-003-cache.md"
(cd "$T" && bash "$DOCTOR_SH" --fix >/dev/null 2>&1)
ok_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: clean consumer ADRs pass" "$ok_out" "1 ADR(s) indexed cleanly in devflow/adr/README.md"
assert_contains "doctor: Docs Indexes valid" "$ok_out" "Docs Indexes: All devflow/ README.md indexes and frontmatter valid"
assert_contains "doctor: Config Commands present (7/7)" "$ok_out" "present (7/7 keys)"

# Root clutter & obsolete layout detection
echo "# Legacy" > "$T/CLAUDE.md" # legacy-ok
clutter_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: warns unexpected root markdown CLAUDE.md" "$clutter_out" "Unexpected root Markdown file(s): CLAUDE.md" # legacy-ok
rm -f "$T/CLAUDE.md"
printf '# DevFlow Config\n**Adapter:** nestjs\n' > "$T/devflow/config.md"
obs_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1)
assert_contains "doctor: fails on missing Layout version" "$obs_out" "Obsolete DevFlow layout"
teardown

# Architecture validation, Verified at drift check, and optional mmdc reporting
setup
cd "$T" || exit 1
git init -q && git config user.email t@t && git config user.name t
mkdir -p src && echo "export const a = 1;" > src/index.ts
git add -A && git commit -qm "init"
HEAD_SHA=$(git rev-parse --short HEAD)

miss_arch_out=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: reports Mermaid optional status" "$miss_arch_out" "Mermaid Validator:"
assert_contains "doctor: warns missing ARCHITECTURE.md" "$miss_arch_out" "Missing ARCHITECTURE.md"

cat > "$T/ARCHITECTURE.md" <<EOF
---
summary: Architecture
read_when: Planning
updated: 2026-12-05
owner: devflow
---

# Architecture

**Verified at:** $HEAD_SHA (2026-12-05)

\`\`\`mermaid
flowchart LR
  UI --> API
\`\`\`
EOF
ok_arch_out=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: valid ARCHITECTURE.md passes at HEAD" "$ok_arch_out" "1 ARCHITECTURE.md file(s) valid and up to date"

# Commit a code change -> should trigger architecture drift warning
echo "export const b = 2;" > src/module.ts
git add src/module.ts && git commit -qm "feat: new module"
drift_arch_out=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: detects Verified at drift after code commit" "$drift_arch_out" "architecture drift"

# Bad Mermaid syntax triggers WARN
cat > "$T/ARCHITECTURE.md" <<EOF
# Architecture
**Verified at:** $(git rev-parse --short HEAD) (2026-12-05)

\`\`\`mermaid
badDiagramType
  A --> B
\`\`\`
EOF
bad_mmd_out=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: warns invalid Mermaid diagram" "$bad_mmd_out" "invalid Mermaid diagram"
cd / && teardown

# UI design context check (ADR 0030): missing DESIGN/PRODUCT FAIL, valid PASS, owner: devflow suggestion
setup
printf '# Config\n**Layout version:** 3\n**Adapter:** nextjs\n## Commands\n| Key | Command |\n|---|---|\n| format | x |\n| lint | x |\n| analyze | x |\n| test | x |\n| debug-pattern | x |\n| protected-configs | x |\n| dev-port | 3000 |\n' > "$T/devflow/config.md"
ui_fail_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: FAIL when UI DESIGN.md/PRODUCT.md missing" "$ui_fail_out" "Missing DESIGN.md, PRODUCT.md"
printf -- '---\nname: "Demo"\nowner: devflow\n---\n# Design System: Demo\n' > "$T/DESIGN.md"
printf -- '---\nsummary: Product\nowner: devflow\n---\n# Product\n' > "$T/PRODUCT.md"
mkdir -p "$T/devflow/design"
printf '# UI Guidelines\n' > "$T/devflow/design/ui-guidelines.md"
ui_ok_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: Design Context OK when DESIGN.md + PRODUCT.md + ui-guidelines present" "$ui_ok_out" "DESIGN.md, PRODUCT.md, and ui-guidelines present"
assert_contains "doctor: E2E Smoke Target info when playwright config absent" "$ui_ok_out" "E2E Smoke Target"
printf 'export default {};\n' > "$T/playwright.config.ts"
mkdir -p "$T/node_modules/.bin"
printf '#!/bin/sh\nexit 0\n' > "$T/node_modules/.bin/playwright"
chmod +x "$T/node_modules/.bin/playwright"
e2e_ok_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: E2E Smoke Target OK when playwright config and binary present" "$e2e_ok_out" "Playwright config and runner detected"
teardown

# Missing .gitignore: WARN without --fix, created + populated with --fix
setup
rm -f "$T/.gitignore"
gi_out=$(cd "$T" && bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "doctor: warns when .gitignore missing" "$gi_out" "No .gitignore"
(cd "$T" && bash "$DOCTOR_SH" --fix >/dev/null 2>&1 || true)
assert_equals "doctor --fix: creates .gitignore with .devflow-state.json" "$(grep -c '^.devflow-state.json$' "$T/.gitignore" 2>/dev/null)" "1"
teardown

echo ""
echo "doctor: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
