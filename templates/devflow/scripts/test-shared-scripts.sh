#!/usr/bin/env bash
# test-shared-scripts.sh — Tests for next-adr-number.sh and check-dag.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ADR_SH="$SCRIPT_DIR/next-adr-number.sh"
DAG_SH="$SCRIPT_DIR/check-dag.sh"

PASS=0 FAIL=0 T=""
pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() { [ "$2" = "$3" ] && pass "$1" || fail "$1" "got='$2' want='$3'"; }

setup() { T=$(mktemp -d); }
teardown() { rm -rf "$T"; }

echo "── shared scripts (next-adr-number.sh, check-dag.sh) ───"

bash "$ADR_SH" --help >/dev/null && bash "$DAG_SH" --help >/dev/null
assert_eq "T1: --help exits 0" "$?" "0"

setup
mkdir -p "$T/devflow/adr"
assert_eq "T2a: empty dir -> 001" "$(bash "$ADR_SH" "$T/devflow/adr")" "001"
touch "$T/devflow/adr/ADR-002-storage.md"
assert_eq "T2b: slug path -> ADR-003-auth-flow.md" "$(bash "$ADR_SH" "$T/devflow/adr" "Auth Flow")" "$T/devflow/adr/ADR-003-auth-flow.md"

cat > "$T/good-bp.md" <<'EOF'
| Task ID | Feature Directory | App | Lane | Blockers | Unlocks | Parallel-Safe |
|---|---|---|---|---|---|---|
| TASK-001 | `001_core` | — | `lane: core` | none | TASK-002, TASK-003 | no |
| TASK-002 | `002_ui` | — | `lane: ui` | TASK-001 | none | yes |
| TASK-003 | `003_api` | — | `lane: api` | TASK-001 | none | yes |
EOF
out=$(bash "$DAG_SH" "$T/good-bp.md")
assert_eq "T3a: valid DAG exits 0" "$?" "0"
if printf '%s' "$out" | grep -qF "critical_path=2"; then pass "T3b: critical_path=2"; else fail "T3b" "$out"; fi

cat > "$T/cycle-bp.md" <<'EOF'
| Task ID | Lane | Blockers | Parallel-Safe |
|---|---|---|---|
| TASK-001 | `lane: a` | TASK-002 | no |
| TASK-002 | `lane: b` | TASK-001 | no |
EOF
set +e
bash "$DAG_SH" "$T/cycle-bp.md" >/dev/null
rc=$?
set -e
assert_eq "T4: cycle exits 1" "$rc" "1"

cat > "$T/lane-conflict.md" <<'EOF'
| Task ID | Lane | Blockers | Parallel-Safe |
|---|---|---|---|
| TASK-001 | `lane: core` | none | no |
| TASK-002 | `lane: shared` | TASK-001 | yes |
| TASK-003 | `lane: shared` | TASK-001 | yes |
EOF
set +e
bash "$DAG_SH" "$T/lane-conflict.md" >/dev/null
rc=$?
set -e
assert_eq "T5: parallel-safe lane conflict exits 1" "$rc" "1"
teardown

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
