#!/usr/bin/env bash
# mock-ledger.sh — Keep a mockup's behaviour spec and its fake handlers in step (devflow.mockup)
# Exit: 0 = consistent / nothing mocked, 1 = gaps / markers left, 2 = usage error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage:
  mock-ledger.sh check <spec.md> [code-root ...]
  mock-ledger.sh residual <code-root ...> [--ids P-01.A1,P-02.A3]

Marker: a code comment carrying MOCK(P-NN.AN) on every fake handler.
Spec:   action rows `| P-NN.AN | action | type | fake|real | ... |` plus one
        `### P-NN.AN` details heading per fake action.

check     one line per gap, exit 1 on any:
            - fake action with no marker in code
            - fake action with no `### P-NN.AN` details heading (real logic undescribed)
            - marker whose ID is not an action row of the spec
            - real action that still has a marker
          code roots default to the spec frontmatter `code_root:` value.
residual  lists every marker left (file:line ID); exit 1 if any remain.
          --ids limits the check to those action IDs (one feature's slice).
Skipped:  .git node_modules dist build .next .dart_tool coverage, *.md files.
USAGE
}

ID_RE='P-[0-9]+\.A[0-9]+'

# markers <root...> → "file:line<TAB>ID" per marker
markers() {
  local root
  for root in "$@"; do
    [ -e "$root" ] || { echo "ERROR: code root not found: $root" >&2; exit 2; }
  done
  grep -rnoE "MOCK\\(${ID_RE}\\)" \
    --exclude-dir=.git --exclude-dir=node_modules --exclude-dir=dist --exclude-dir=build \
    --exclude-dir=.next --exclude-dir=.dart_tool --exclude-dir=coverage --exclude='*.md' \
    "$@" 2>/dev/null \
    | sed -E "s/^(.*):([0-9]+):MOCK\\((${ID_RE})\\)$/\\1:\\2	\\3/" || true
}

cmd_check() {
  local spec="${1:-}"
  [ -n "$spec" ] || { usage >&2; exit 2; }
  [ -f "$spec" ] || { echo "ERROR: $spec not found" >&2; exit 2; }
  shift
  local roots=("$@")
  if [ "${#roots[@]}" -eq 0 ]; then
    local fm_root
    fm_root=$(awk 'NR == 1 && $0 != "---" { exit } NR > 1 && $0 == "---" { exit } /^code_root:/ { sub(/^code_root:[[:space:]]*/, ""); gsub(/["`]/, ""); print; exit }' "$spec")
    [ -n "$fm_root" ] || { echo "ERROR: no code root given and no code_root: in $spec frontmatter" >&2; exit 2; }
    roots=("$fm_root")
  fi

  # Action rows: | P-NN.AN | action | type | mock | ...
  local rows fake real all details found
  rows=$(awk -F'|' -v re="^[[:space:]]*${ID_RE}[[:space:]]*$" '$2 ~ re { id = $2; m = $5; gsub(/[[:space:]]/, "", id); gsub(/[[:space:]`*]/, "", m); print id "\t" tolower(m) }' "$spec")
  [ -n "$rows" ] || { echo "ERROR: no P-NN.AN action rows in $spec" >&2; exit 2; }
  all=$(printf '%s\n' "$rows" | cut -f1 | sort -u)
  fake=$(printf '%s\n' "$rows" | awk -F'\t' '$2 == "fake" { print $1 }' | sort -u)
  real=$(printf '%s\n' "$rows" | awk -F'\t' '$2 == "real" { print $1 }' | sort -u)
  details=$(grep -oE "^### ${ID_RE}" "$spec" | sed 's/^### //' | sort -u || true)
  found=$(markers "${roots[@]}")
  local found_ids
  found_ids=$(printf '%s\n' "$found" | cut -f2 | sed '/^$/d' | sort -u)

  local gaps=0 id
  gap() { echo "$1"; gaps=$((gaps + 1)); }

  while IFS=$'\t' read -r id mock; do
    [ -n "$id" ] || continue
    case "$mock" in fake|real) ;; *) gap "$spec: $id Mock column is '$mock' (want fake or real)" ;; esac
  done <<< "$rows"
  for id in $fake; do
    grep -qx "$id" <<< "$found_ids" || gap "$spec: $id is fake but no MOCK($id) marker in code"
    grep -qx "$id" <<< "$details" || gap "$spec: $id is fake but has no '### $id' details (real logic undescribed)"
  done
  for id in $real; do
    grep -qx "$id" <<< "$found_ids" || continue
    gap "$spec: $id is real but MOCK($id) is still in code: $(printf '%s\n' "$found" | awk -F'\t' -v id="$id" '$2 == id { printf "%s ", $1 }')"
  done
  for id in $found_ids; do
    grep -qx "$id" <<< "$all" \
      || gap "MOCK($id) in code has no action row in $spec: $(printf '%s\n' "$found" | awk -F'\t' -v id="$id" '$2 == id { printf "%s ", $1 }')"
  done

  if [ "$gaps" -eq 0 ]; then
    echo "mock ledger: $(grep -c . <<< "$all") action(s), $(grep -c . <<< "$fake" || true) fake, markers in sync"
    exit 0
  fi
  echo "mock ledger: $gaps gap(s)"
  exit 1
}

cmd_residual() {
  local roots=() ids=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --ids) [ -n "${2:-}" ] || { echo "ERROR: --ids needs a value" >&2; exit 2; }; ids="$2"; shift 2 ;;
      *) roots+=("$1"); shift ;;
    esac
  done
  [ "${#roots[@]}" -gt 0 ] || { usage >&2; exit 2; }
  local found
  found=$(markers "${roots[@]}" | sed '/^$/d')
  if [ -n "$ids" ]; then
    local want
    want=$(printf '%s\n' "$ids" | tr ', ' '\n\n' | sed '/^$/d')
    found=$(printf '%s\n' "$found" | awk -F'\t' 'NR == FNR { w[$1] = 1; next } ($2 in w)' <(printf '%s\n' "$want") - | sed '/^$/d')
  fi
  if [ -z "$found" ]; then
    echo "mock ledger: no MOCK markers left${ids:+ for $ids}"
    exit 0
  fi
  printf '%s\n' "$found" | awk -F'\t' '{ print $1 " " $2 }'
  echo "mock ledger: $(grep -c . <<< "$found") MOCK marker(s) left"
  exit 1
}

case "${1:-}" in
  -h|--help) usage; exit 0 ;;
  check) shift; cmd_check "$@" ;;
  residual) shift; cmd_residual "$@" ;;
  *) usage >&2; exit 2 ;;
esac
