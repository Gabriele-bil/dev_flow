#!/usr/bin/env bash
# test-consumer-paths.sh — Tests for inventory-consumer-paths.sh and validate-consumer-paths.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INV="$SCRIPT_DIR/inventory-consumer-paths.sh"
VAL="$SCRIPT_DIR/validate-consumer-paths.sh"

PASS=0
FAIL=0
T=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi; }
assert_contains() { if printf '%s' "$2" | grep -qF -- "$3"; then pass "$1"; else fail "$1" "'$3' not in: $2"; fi; }

setup() {
  T=$(mktemp -d)
  mkdir -p "$T/skills/devflow-task" "$T/references" "$T/skills/devflow-setup"
}
teardown() { rm -rf "$T"; }

echo "── consumer-paths scripts ──────────────────────────────"

bash "$INV" --help >/dev/null 2>&1 && bash "$VAL" --help >/dev/null 2>&1
assert_eq "T1: --help exits 0" "$?" "0"

setup
cat > "$T/skills/devflow-task/SKILL.md" <<'EOF'
Read `devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, and `devflow/adr/ADR-001.md`.
Use `AGENTS.md` and `devflow/config.md`.
EOF
cat > "$T/references/project-layout.md" <<'EOF'
Legacy mapping: `docs/product.md`, `constitution.md`, `REGISTRY.md`, `docs/adr/`, `CLAUDE.md`.
EOF
cat > "$T/skills/devflow-setup/SKILL.md" <<'EOF'
Migrate `constitution.md` and `REGISTRY.md` via git mv.
EOF

inv_out=$(bash "$INV" --root "$T" --tsv)
assert_contains "T2a: inventory finds allowlisted legacy refs" "$inv_out" "references/project-layout.md"

bash "$VAL" --root "$T" >/dev/null 2>&1
assert_eq "T2b: validator passes on clean v3 + allowlist" "$?" "0"

# Inject unallowlisted legacy paths
echo 'Read `docs/product.md` and `CLAUDE.md`.' >> "$T/skills/devflow-task/SKILL.md"
set +e
val_out=$(bash "$VAL" --root "$T" 2>&1)
rc=$?
set -e
assert_eq "T3a: validator fails on unallowlisted legacy paths" "$rc" "1"
assert_contains "T3b: violation names offending file" "$val_out" "skills/devflow-task/SKILL.md"

# Inline marker allows explicit migration fixtures
cat > "$T/skills/devflow-task/SKILL.md" <<'EOF'
Read `devflow/context/product.md`.
echo "legacy fixture" > CLAUDE.md # legacy-ok
EOF
bash "$VAL" --root "$T" >/dev/null 2>&1
assert_eq "T4: explicit # legacy-ok marker allowed" "$?" "0"

# Detect docs/design.md and REGISTRY.md
echo 'Fallback to `docs/design.md` or `REGISTRY.md`.' >> "$T/skills/devflow-task/SKILL.md"
set +e
val_out=$(bash "$VAL" --root "$T" 2>&1)
rc=$?
set -e
assert_eq "T5a: validator catches docs/design.md & REGISTRY.md" "$rc" "1"
assert_contains "T5b: output contains violation" "$val_out" "legacy consumer path"

teardown

echo ""
echo "consumer-paths: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
