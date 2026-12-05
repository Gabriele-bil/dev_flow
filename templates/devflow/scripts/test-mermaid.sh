#!/usr/bin/env bash
# test-mermaid.sh — Unit and behavioral tests for validate-mermaid.sh (D13)
set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
VM_SH="$SCRIPT_DIR/validate-mermaid.sh"

PASS=0
FAIL=0
TMP=""

pass() { echo "  PASS: $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL: $1"; echo "        $2"; FAIL=$((FAIL + 1)); }
assert_eq() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "got='$2' want='$3'"; fi
}
assert_contains() {
  if printf '%s\n' "$2" | grep -qF -- "$3"; then pass "$1"; else fail "$1" "missing '$3' in: $2"; fi
}

cleanup() { [ -n "$TMP" ] && rm -rf "$TMP"; TMP=""; }
trap cleanup EXIT

TMP="$(mktemp -d)"

echo "── validate-mermaid.sh ─────────────────────────────────"

# T1: --help exits 0
out=$(bash "$VM_SH" --help 2>&1)
assert_eq "T1: --help exits 0" "$?" "0"
assert_contains "T1: usage shown" "$out" "--max-nodes"

# T2: Valid flowchart + sequenceDiagram pass
cat > "$TMP/valid.md" <<'EOF'
# Architecture

```mermaid
flowchart LR
  UI["App UI"] --> Store["Signal Store"]
  Store --> API["Backend API"]
```

```mermaid
sequenceDiagram
  User->>API: POST /login
  API-->>User: 200 OK
```
EOF
out=$(bash "$VM_SH" --no-mmdc "$TMP/valid.md" 2>&1)
assert_eq "T2a: valid blocks exit 0" "$?" "0"
assert_contains "T2b: reports 2 block(s) valid" "$out" "2 block(s) valid"

# T3: Invalid Mermaid cases caught cleanly
cat > "$TMP/unclosed.md" <<'EOF'
```mermaid
flowchart LR
  A --> B
EOF
set +e
out=$(bash "$VM_SH" --no-mmdc "$TMP/unclosed.md" 2>&1)
rc=$?
set -e
assert_eq "T3a: unclosed fence exits 1" "$rc" "1"
assert_contains "T3b: reports unclosed fence" "$out" "unclosed"

cat > "$TMP/bad_header.md" <<'EOF'
```mermaid
unknownDiagram
  A --> B
```
EOF
set +e
out=$(bash "$VM_SH" --no-mmdc "$TMP/bad_header.md" 2>&1)
rc=$?
set -e
assert_eq "T4a: invalid header exits 1" "$rc" "1"
assert_contains "T4b: reports invalid diagram type" "$out" "invalid or missing Mermaid diagram type"

cat > "$TMP/unbalanced.md" <<'EOF'
```mermaid
flowchart LR
  A["Open] --> B
```
EOF
set +e
out=$(bash "$VM_SH" --no-mmdc "$TMP/unbalanced.md" 2>&1)
rc=$?
set -e
assert_eq "T5a: unbalanced quotes/brackets exit 1" "$rc" "1"
assert_contains "T5b: reports unclosed quote" "$out" "unclosed double quote"

cat > "$TMP/dangling.md" <<'EOF'
```mermaid
flowchart LR
  A -->
```
EOF
set +e
out=$(bash "$VM_SH" --no-mmdc "$TMP/dangling.md" 2>&1)
rc=$?
set -e
assert_eq "T6a: dangling edge exits 1" "$rc" "1"
assert_contains "T6b: reports dangling edge" "$out" "dangling edge"

# T7: --max-nodes + --strict enforcement
cat > "$TMP/big.md" <<'EOF'
```mermaid
flowchart LR
  N1 --> N2
  N2 --> N3
  N3 --> N4
```
EOF
set +e
out=$(bash "$VM_SH" --no-mmdc --max-nodes 3 "$TMP/big.md" 2>&1)
rc_warn=$?
out_strict=$(bash "$VM_SH" --no-mmdc --max-nodes 3 --strict "$TMP/big.md" 2>&1)
rc_strict=$?
set -e
assert_eq "T7a: >max-nodes without --strict still exits 0 (warning)" "$rc_warn" "0"
assert_eq "T7b: >max-nodes with --strict exits 1" "$rc_strict" "1"

# T8: mmdc integration when present on PATH
mkdir -p "$TMP/bin"
cat > "$TMP/bin/mmdc" <<'EOF'
#!/usr/bin/env bash
out=""
while [ $# -gt 0 ]; do
  case "$1" in -o) out="$2"; shift 2 ;; *) shift ;; esac
done
printf '<svg/>' > "$out"
exit 0
EOF
chmod +x "$TMP/bin/mmdc"
out=$(PATH="$TMP/bin:$PATH" bash "$VM_SH" "$TMP/valid.md" 2>&1)
assert_eq "T8a: mmdc pass exits 0" "$?" "0"
assert_contains "T8b: mmdc verified reported" "$out" "mmdc: verified"

cat > "$TMP/bin/mmdc" <<'EOF'
#!/usr/bin/env bash
echo "Parse error on line 2" >&2
exit 1
EOF
chmod +x "$TMP/bin/mmdc"
set +e
out=$(PATH="$TMP/bin:$PATH" bash "$VM_SH" "$TMP/valid.md" 2>&1)
rc=$?
set -e
assert_eq "T8c: mmdc failure exits 1" "$rc" "1"
assert_contains "T8d: surfaces mmdc error" "$out" "mmdc failed"

echo ""
echo "── test-mermaid.sh: $PASS passed, $FAIL failed ──"
[ "$FAIL" -eq 0 ]
