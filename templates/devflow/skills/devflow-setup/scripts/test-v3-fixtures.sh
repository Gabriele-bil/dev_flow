#!/usr/bin/env bash
# test-v3-fixtures.sh — Behavioral fixture tests for DevFlow v3 layout (single-app migration + monorepo)
# Tests: devflow-state.sh check-layout, managed-blocks.sh frontmatter, git mv migration,
#        docs-index.sh --check, doctor.sh, review-packet.sh, board.sh.
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
STATE_SH="$PLUGIN_ROOT/scripts/devflow-state.sh"
DOCS_INDEX_SH="$PLUGIN_ROOT/scripts/docs-index.sh"
MANAGED_SH="$SCRIPT_DIR/managed-blocks.sh"
DOCTOR_SH="$PLUGIN_ROOT/skills/devflow-doctor/scripts/doctor.sh"
REVIEW_PKT_SH="$PLUGIN_ROOT/skills/devflow-ship/scripts/review-packet.sh"
BOARD_SH="$PLUGIN_ROOT/skills/devflow-board/scripts/board.sh"

PASS=0
FAIL=0
ORIG_DIR="$PWD"
TMP_ROOT=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}
assert_contains() {
  if printf '%s\n' "$2" | grep -qF "$3"; then pass "$1"; else fail "$1" "missing '$3'"; fi
}
assert_not_contains() {
  if printf '%s\n' "$2" | grep -qF "$3"; then fail "$1" "unexpected '$3'"; else pass "$1"; fi
}

cleanup() {
  cd "$ORIG_DIR" || true
  if [ -n "$TMP_ROOT" ] && [ -d "$TMP_ROOT" ]; then
    rm -rf "$TMP_ROOT"
  fi
  TMP_ROOT=""
}
trap cleanup EXIT

make_git_repo() {
  local dir
  dir="$(mktemp -d)"
  git -C "$dir" init -q -b main 2>/dev/null || git -C "$dir" init -q
  git -C "$dir" config user.email "fixture@devflow.test"
  git -C "$dir" config user.name "DevFlow Fixture"
  printf '%s' "$dir"
}

echo "── test-v3-fixtures.sh ─────────────────────────────────"

# ════════════════════════════════════════════════════════════════
# Fixture 1: Single-app v2 -> v3 atomic migration & pipeline smoke
# ════════════════════════════════════════════════════════════════
TMP_ROOT="$(make_git_repo)"
cd "$TMP_ROOT" || exit 1

mkdir -p docs/adr devflow/features/001_login devflow/ideas devflow/plans
cat > AGENTS.md <<'EOF'
# Agent Instructions
User custom instructions preserved.
EOF
cat > CLAUDE.md <<'EOF'
Legacy Claude memory
EOF
cat > REGISTRY.md <<'EOF'
# Registry
- AuthService: src/auth.ts
EOF
cat > constitution.md <<'EOF'
# Constitution
Never bypass server-side validation.
EOF
cat > docs/product.md <<'EOF'
# Product
Single-app sample product.
EOF
cat > docs/adr/ADR-001-initial.md <<'EOF'
# ADR-001: Initial Stack
- Status: Accepted
EOF
cat > devflow/config.md <<'EOF'
# DevFlow Config
**Adapter:** nextjs
**Main branch:** main
EOF
cat > devflow/ideas/alpha.md <<'EOF'
# Idea: Alpha
Initial concept.
EOF
cat > devflow/plans/project-blueprint.md <<'EOF'
# Project Blueprint
Milestone 1.
EOF
cat > devflow/features/001_login/task.md <<'EOF'
# Task 001: Login
**Status:** clarified

## Acceptance Criteria
- AC1: User logs in with email and password.
EOF
cat > devflow/features/001_login/plan.md <<'EOF'
# Plan 001: Login
**Status:** tested

## File List
### 001. `src/login.ts` [done]
EOF
mkdir -p src
printf 'export const login = () => true;\n' > src/login.ts
git add -A && git commit -q -m "chore: v2 fixture"

# Pre-migration checks MUST reject v2 layout
set +e
bash "$STATE_SH" check-layout >/dev/null 2>&1
rc_pre_layout=$?
pre_doc=$(bash "$DOCTOR_SH" 2>&1 || true)
set -e
assert_eq "S1: check-layout fails before v2->v3 migration" "$rc_pre_layout" "2"
assert_contains "S1: doctor reports obsolete layout" "$pre_doc" "Layout Version: Obsolete DevFlow layout"

# Execute atomic v2 -> v3 migration steps
mkdir -p devflow/context devflow/adr
git mv REGISTRY.md devflow/context/registry.md
git mv constitution.md devflow/context/constitution.md
git mv docs/product.md devflow/context/product.md
git mv docs/adr/ADR-001-initial.md devflow/adr/ADR-001-initial.md
rm -f CLAUDE.md
rmdir docs/adr docs 2>/dev/null || true

bash "$MANAGED_SH" frontmatter devflow/context/registry.md "Project code registry and reusable patterns" "before planning or implementing features" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/context/constitution.md "Non-negotiable engineering principles and constraints" "during plan Constitution Gate" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/context/product.md "Product vision, target users, and goals" "when scoping new features in task" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/adr/ADR-001-initial.md "ADR-001: Initial Stack decision record" "when evaluating architecture changes" "2026-12-05" devflow --backlink adr/README.md
bash "$MANAGED_SH" frontmatter devflow/ideas/alpha.md "Alpha concept brief" "before creating tasks from ideas" "2026-12-05" devflow --backlink ideas/README.md
bash "$MANAGED_SH" frontmatter devflow/plans/project-blueprint.md "Greenfield milestone blueprint" "when planning roadmap features" "2026-12-05" devflow --backlink plans/README.md

cat > devflow/config.md <<'EOF'
# DevFlow Config
**Layout version:** 3
**Adapter:** nextjs
**Main branch:** main
EOF

bash "$DOCS_INDEX_SH" --root "$TMP_ROOT" >/dev/null
git add -A && git commit -q -m "chore: migrate to v3 layout"

# Post-migration assertions
set +e
out_post_layout=$(bash "$STATE_SH" check-layout 2>&1)
rc_post_layout=$?
bash "$DOCS_INDEX_SH" --root "$TMP_ROOT" --check >/dev/null 2>&1
rc_idx=$?
set -e
assert_eq "S2: check-layout exits 0 after migration" "$rc_post_layout" "0"
assert_eq "S2: check-layout prints layout: v3" "$out_post_layout" "layout: v3"
assert_eq "S2: docs-index --check exits 0" "$rc_idx" "0"

for idx_file in devflow/README.md devflow/context/README.md devflow/adr/README.md devflow/features/README.md devflow/ideas/README.md devflow/plans/README.md; do
  if [ -f "$idx_file" ]; then pass "S2: index exists ($idx_file)"; else fail "S2: index exists ($idx_file)" "missing"; fi
done

assert_contains "S2: migrated constitution has owner: devflow" "$(cat devflow/context/constitution.md)" "owner: devflow"
assert_contains "S2: migrated constitution has Index backlink" "$(cat devflow/context/constitution.md)" "> Index: [context/README.md](README.md)"

# Pipeline scripts consume v3 paths cleanly
pkt_out=$(bash "$REVIEW_PKT_SH" 001_login 2>&1)
rc_pkt=$?
assert_eq "S3: review-packet.sh exits 0 on v3 layout" "$rc_pkt" "0"
if [ -f .devflow-review-packet.md ]; then
  pkt_body=$(cat .devflow-review-packet.md)
  assert_contains "S3: review-packet reads devflow/context/constitution.md" "$pkt_body" "Never bypass server-side validation."
else
  fail "S3: .devflow-review-packet.md created" "file missing"
fi

board_json=$(bash "$BOARD_SH" --json 2>/dev/null)
rc_board=$?
assert_eq "S3: board.sh --json exits 0 on v3 layout" "$rc_board" "0"
assert_contains "S3: board sees 001_login feature" "$board_json" "001_login"
assert_contains "S3: board sees ADR-001 from devflow/adr/" "$board_json" "ADR-001"

post_doc=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "S3: doctor reports Layout Version: v3" "$post_doc" "Layout Version: v3"
assert_contains "S3: doctor reports Docs Indexes valid" "$post_doc" "Docs Indexes: All devflow/ README.md indexes and frontmatter valid"

cleanup

# ════════════════════════════════════════════════════════════════
# Fixture 2: Monorepo v3 layout (apps/web + apps/api)
# ════════════════════════════════════════════════════════════════
TMP_ROOT="$(make_git_repo)"
cd "$TMP_ROOT" || exit 1

mkdir -p apps/web apps/api devflow/context devflow/adr devflow/apps/web/context devflow/apps/web/adr devflow/apps/api/context devflow/features/001_landing
cat > AGENTS.md <<'EOF'
# Agent Instructions
Monorepo root rules.
EOF
cat > devflow/config.md <<'EOF'
# DevFlow Config
**Layout version:** 3
**Adapter:** monorepo
**Main branch:** main

## Apps
| App | Path | Adapter |
| --- | --- | --- |
| web | apps/web | nextjs |
| api | apps/api | nestjs |
EOF
cat > devflow/context/constitution.md <<'EOF'
# Constitution
Strict type safety across apps.
EOF
cat > devflow/context/product.md <<'EOF'
# Product
Multi-app platform.
EOF
cat > devflow/context/registry.md <<'EOF'
# Shared Registry
- DesignTokens: apps/web/src/tokens.ts
EOF
cat > devflow/apps/web/context/registry.md <<'EOF'
# Web App Registry
- LandingHero: apps/web/src/hero.tsx
EOF
cat > devflow/apps/api/context/registry.md <<'EOF'
# API App Registry
- HealthController: apps/api/src/health.controller.ts
EOF
cat > devflow/apps/web/adr/ADR-001-ui.md <<'EOF'
# ADR-001: Web UI Framework
- Status: Accepted
EOF
cat > devflow/features/001_landing/task.md <<'EOF'
# Task 001: Landing
**Status:** clarified
EOF
cat > devflow/features/001_landing/plan.md <<'EOF'
# Plan 001: Landing
**App:** web
**Status:** ready

## File List
### 001. `apps/web/src/hero.tsx` [pending]
EOF

bash "$MANAGED_SH" frontmatter devflow/context/constitution.md "Workspace non-negotiable engineering principles" "during plan Constitution Gate" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/context/product.md "Workspace product vision" "when scoping features in task" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/context/registry.md "Workspace shared symbol registry" "before planning or implementing features" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/apps/web/context/registry.md "Web app symbol registry" "when working on web app" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/apps/api/context/registry.md "API app symbol registry" "when working on api app" "2026-12-05" devflow --backlink context/README.md
bash "$MANAGED_SH" frontmatter devflow/apps/web/adr/ADR-001-ui.md "ADR-001: Web UI Framework decision" "when changing web UI stack" "2026-12-05" devflow --backlink adr/README.md

bash "$DOCS_INDEX_SH" --root "$TMP_ROOT" >/dev/null
git add -A && git commit -q -m "chore: monorepo v3 fixture"

set +e
mono_layout=$(bash "$STATE_SH" check-layout 2>&1)
rc_mono_layout=$?
bash "$DOCS_INDEX_SH" --root "$TMP_ROOT" --check >/dev/null 2>&1
rc_mono_idx=$?
set -e

assert_eq "M1: monorepo check-layout exits 0" "$rc_mono_layout" "0"
assert_eq "M1: monorepo check-layout prints layout: v3" "$mono_layout" "layout: v3"
assert_eq "M1: monorepo docs-index --check exits 0" "$rc_mono_idx" "0"

for idx_file in devflow/README.md devflow/apps/README.md devflow/apps/web/README.md devflow/apps/web/context/README.md devflow/apps/web/adr/README.md devflow/apps/api/README.md devflow/apps/api/context/README.md; do
  if [ -f "$idx_file" ]; then pass "M1: monorepo index exists ($idx_file)"; else fail "M1: monorepo index exists ($idx_file)" "missing"; fi
done

mono_doc=$(bash "$DOCTOR_SH" 2>&1 || true)
assert_contains "M1: monorepo doctor reports Layout Version: v3" "$mono_doc" "Layout Version: v3"
assert_contains "M1: monorepo doctor reports Docs Indexes valid" "$mono_doc" "Docs Indexes: All devflow/ README.md indexes and frontmatter valid"

echo ""
echo "── test-v3-fixtures.sh: $PASS passed, $FAIL failed ──"
[ "$FAIL" -eq 0 ]
