#!/usr/bin/env bash
# test-docs-index.sh — Behavioral tests for docs-index.sh (D8, D9, D11)
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IDX="$SCRIPT_DIR/docs-index.sh"

PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi; }
assert_contains() { if grep -qF -- "$3" <<< "$2"; then pass "$1"; else fail "$1" "'$3' not in: $2"; fi; }

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/devflow/context" "$T/devflow/docs/runbooks/db" "$T/devflow/adr" "$T/devflow/features/001_auth" "$T/devflow/board"
}
teardown() { rm -rf "$T"; }

echo "── docs-index.sh ───────────────────────────────────────"

bash "$IDX" --help >/dev/null 2>&1
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/devflow/config.md" <<'EOF'
# DevFlow Configuration
**Layout version:** 3
**Adapter:** nextjs
EOF
cat > "$T/devflow/context/constitution.md" <<'EOF'
---
summary: Engineering principles and layer boundaries.
read_when: Before planning or reviewing code.
updated: 2026-12-05
owner: devflow
---
> Index: [context/README.md](README.md)

# Constitution
Follow clean architecture.
EOF
cat > "$T/devflow/docs/guide.md" <<'EOF'
---
summary: Local dev setup guide.
read_when: Onboarding or running locally.
updated: 2026-12-05
owner: user
---
> Index: [docs/README.md](README.md)

# Guide
Run pnpm dev.
EOF
cat > "$T/devflow/docs/runbooks/db/reset.md" <<'EOF'
---
summary: Reset local Postgres database.
read_when: DB schema reset needed.
updated: 2026-12-05
owner: user
---
> Index: [db/README.md](README.md)

# Reset DB
Drop and migrate.
EOF
cat > "$T/devflow/adr/ADR-001-stack.md" <<'EOF'
---
summary: Choose Next.js App Router.
read_when: Touching routing or rendering.
updated: 2026-12-05
owner: devflow
---
> Index: [adr/README.md](README.md)

# ADR-001: Choose Next.js App Router

- **Status:** Accepted
- **Date:** 2026-12-05
- **Scope:** Architecture
EOF
cat > "$T/devflow/features/001_auth/task.md" <<'EOF'
# Task - User Auth
**Status:** clarified
**Branch:** feat/001_auth
EOF
cat > "$T/devflow/features/001_auth/plan.md" <<'EOF'
# Plan - User Auth
**Status:** implementing
EOF
echo "<html></html>" > "$T/devflow/board/index.html"
mkdir -p "$T/devflow/mockups/demo/site/mock"
cat > "$T/devflow/mockups/demo/spec.md" <<'EOF'
---
summary: Mockup behaviour spec for demo.
read_when: Implementing demo pages for real.
updated: 2026-12-18
owner: devflow
---
> Index: [mockups/demo/README.md](README.md)

# Mockup spec — Demo
EOF
echo "<html></html>" > "$T/devflow/mockups/demo/site/index.html"
echo "// MOCK(P-01.A1)" > "$T/devflow/mockups/demo/site/mock/api.js"

bash "$IDX" --root "$T" >/dev/null
assert_eq "T2a: generate exits 0" "$?" "0"
assert_eq "T2b: root README created" "$([ -f "$T/devflow/README.md" ] && echo yes || echo no)" "yes"
assert_eq "T2c: deep subdir README created (D9)" "$([ -f "$T/devflow/docs/runbooks/db/README.md" ] && echo yes || echo no)" "yes"
assert_eq "T2d: no README inside features/001_auth" "$([ -f "$T/devflow/features/001_auth/README.md" ] && echo yes || echo no)" "no"
assert_eq "T2e: no README inside board/" "$([ -f "$T/devflow/board/README.md" ] && echo yes || echo no)" "no"
assert_contains "T2f: features README lists 001_auth" "$(cat "$T/devflow/features/README.md")" "001_auth"
assert_contains "T2g: adr README lists ADR-001" "$(cat "$T/devflow/adr/README.md")" "ADR-001"
assert_contains "T2h: root README distinguishes PRODUCT.md" "$(cat "$T/devflow/README.md")" "PRODUCT.md"
assert_contains "T2i: mockup README lists spec.md" "$(cat "$T/devflow/mockups/demo/README.md")" "spec.md"
assert_eq "T2j: no README inside a mockup site/ (code, not docs)" "$(find "$T/devflow/mockups/demo/site" -name README.md | wc -l | tr -d ' ')" "0"
assert_contains "T2k: root README describes mockups/" "$(cat "$T/devflow/README.md")" "Clickable UI mockups"

bash "$IDX" --check --root "$T" >/dev/null 2>&1
assert_eq "T3: --check passes on clean tree" "$?" "0"

# docs-audit.md at devflow/ root is treated as ephemeral report (excluded from devflow/README.md index)
echo "# Docs Audit" > "$T/devflow/docs-audit.md"
bash "$IDX" --check --root "$T" >/dev/null 2>&1
assert_eq "T3b: --check ignores devflow/docs-audit.md" "$?" "0"
rm -f "$T/devflow/docs-audit.md"

# Preserves user notes outside managed markers
printf '\nCustom user note that must survive.\n' >> "$T/devflow/docs/README.md"
bash "$IDX" --root "$T" >/dev/null
assert_contains "T4a: user notes preserved" "$(cat "$T/devflow/docs/README.md")" "Custom user note that must survive."
bash "$IDX" --check --root "$T" >/dev/null 2>&1
assert_eq "T4b: --check still passes with user notes" "$?" "0"

# Fails --check on missing frontmatter
echo "# Broken doc" > "$T/devflow/docs/broken.md"
set +e
err_out=$(bash "$IDX" --check --root "$T" 2>&1)
rc=$?
set -e
assert_eq "T5a: --check fails on missing frontmatter" "$rc" "1"
assert_contains "T5b: error names broken.md" "$err_out" "broken.md"
rm -f "$T/devflow/docs/broken.md"

# Fails --check on missing backlink
cat > "$T/devflow/docs/noback.md" <<'EOF'
---
summary: Missing backlink.
read_when: Never.
updated: 2026-12-05
---
# No backlink
EOF
set +e
err_out=$(bash "$IDX" --check --root "$T" 2>&1)
rc=$?
set -e
assert_eq "T6a: --check fails on missing backlink" "$rc" "1"
assert_contains "T6b: error mentions backlink" "$err_out" "backlink"
rm -f "$T/devflow/docs/noback.md"

# Single-folder incremental update + monorepo architecture/design checks
mkdir -p "$T/devflow/architecture" "$T/devflow/design" "$T/apps/web" "$T/apps/api"
cat > "$T/devflow/config.md" <<'EOF'
# DevFlow Configuration
**Layout version:** 3
**Mode:** monorepo

## Apps

| App | Path | Adapter | Adapter root |
| --- | --- | --- | --- |
| web | `apps/web` | nextjs | `apps/web` |
| api | `apps/api` | nestjs | `apps/api` |
EOF
for f in "$T/ARCHITECTURE.md" "$T/apps/web/ARCHITECTURE.md" "$T/apps/api/ARCHITECTURE.md"; do
  cat > "$f" <<'EOF'
---
summary: System architecture.
read_when: Planning.
updated: 2026-12-05
owner: devflow
---
# Architecture
EOF
done
echo "# Design" > "$T/DESIGN.md"
echo "# Product" > "$T/PRODUCT.md"
echo "# Web Design" > "$T/apps/web/DESIGN.md"
echo "# Web Product" > "$T/apps/web/PRODUCT.md"

bash "$IDX" --root "$T" devflow/architecture >/dev/null
bash "$IDX" --root "$T" devflow/design >/dev/null
assert_contains "T7a: architecture index lists apps/web" "$(cat "$T/devflow/architecture/README.md")" "apps/web/ARCHITECTURE.md"
assert_contains "T7b: design index lists impeccable root DESIGN.md" "$(cat "$T/devflow/design/README.md")" "../../DESIGN.md"
bash "$IDX" --check --root "$T" >/dev/null 2>&1
assert_eq "T7c: --check passes on monorepo with all app docs" "$?" "0"

rm -f "$T/apps/api/ARCHITECTURE.md"
set +e
err_out=$(bash "$IDX" --check --root "$T" 2>&1)
rc=$?
set -e
assert_eq "T8a: --check fails when app ARCHITECTURE.md missing" "$rc" "1"
assert_contains "T8b: error names missing app file" "$err_out" "apps/api/ARCHITECTURE.md"

teardown

echo ""
echo "docs-index: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
