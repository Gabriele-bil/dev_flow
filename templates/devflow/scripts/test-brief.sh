#!/usr/bin/env bash
# test-brief.sh — Build specification-only test brief, track test-author file ownership,
# audit barrier reads, and emit test telemetry (ADR 0034).
# Usage:
#   test-brief.sh [FEATURE] [--out <path>] [--since-ts <ISO>] [--json]
#   test-brief.sh register [FEATURE] <test-file>...
#   test-brief.sh audit [FEATURE] [--since-ts <ISO>] [--obs-file <path>] [--json]
#   test-brief.sh log [FEATURE] --phase <acceptance|detail|arbitration|e2e> [--written N] [--e2e N] [--barrier-reads N] [--test T] [--verdict code|test|spec] [--rounds N] [--duration-ms N]

set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$PLUGIN_ROOT/hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1

HAS_JQ=""; command -v jq >/dev/null 2>&1 && HAS_JQ=1

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; }
die() { printf 'test-brief: %s\n' "$1" >&2; exit "${2:-2}"; }

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

_resolve_feat() {
  local f="${1:-}"
  if [ -n "$f" ] && [ -d "devflow/features/$f" ]; then
    printf '%s\n' "$f"
    return 0
  fi
  if [ -n "$f" ] && [ -x "$SCRIPT_DIR/devflow-state.sh" ]; then
    bash "$SCRIPT_DIR/devflow-state.sh" resolve "$f" 2>/dev/null && return 0
  fi
  if [ -x "$SCRIPT_DIR/devflow-state.sh" ]; then
    bash "$SCRIPT_DIR/devflow-state.sh" resolve 2>/dev/null && return 0
  fi
  return 1
}

_norm_rel() {
  local p="$1"
  p="${p#"$DF_WORKSPACE/"}"
  p="${p#./}"
  printf '%s\n' "$p"
}

SUBCMD="${1:-}"

# ── register ──────────────────────────────────────────────────────────────────
if [ "$SUBCMD" = "register" ]; then
  shift
  FEAT=""
  if [ -n "${1:-}" ] && { [ -d "devflow/features/$1" ] || [[ "${1:-}" =~ ^[0-9]{3}$ ]]; }; then
    FEAT=$(_resolve_feat "$1") || die "feature '$1' not found" 1
    shift
  else
    FEAT=$(_resolve_feat) || die "could not resolve active feature" 1
  fi
  [ $# -gt 0 ] || die "register requires at least one test file path" 2
  FDIR="devflow/features/$FEAT"
  OWNED_FILE="$FDIR/.test-owned"
  touch "$OWNED_FILE"
  ADDED=0
  for p in "$@"; do
    rp=$(_norm_rel "$p")
    [ -n "$rp" ] || continue
    if ! grep -qxF "$rp" "$OWNED_FILE" 2>/dev/null; then
      printf '%s\n' "$rp" >> "$OWNED_FILE"
      ADDED=$((ADDED + 1))
    fi
  done
  sort -u -o "$OWNED_FILE" "$OWNED_FILE"
  # Sync list into .checkpoint.json when present (or jq available)
  if [ -n "$HAS_JQ" ] && [ -f "$FDIR/.checkpoint.json" ]; then
    ARR=$(jq -Rsc 'split("\n") | map(select(length > 0))' "$OWNED_FILE")
    TMP=$(mktemp "$FDIR/.checkpoint.XXXXXX")
    if jq --argjson arr "$ARR" '.test_author_files = $arr' "$FDIR/.checkpoint.json" > "$TMP" 2>/dev/null; then
      mv -f "$TMP" "$FDIR/.checkpoint.json"
    else
      rm -f "$TMP"
    fi
  fi
  TOTAL=$(wc -l < "$OWNED_FILE" | tr -d ' ')
  echo "test-brief: registered +$ADDED path(s) in $OWNED_FILE (total=$TOTAL)"
  exit 0
fi

# ── log ───────────────────────────────────────────────────────────────────────
if [ "$SUBCMD" = "log" ]; then
  shift
  FEAT="" PHASE="acceptance" WRITTEN=0 E2E=0 BARRIER=0 TEST_NAME="" VERDICT="" ROUNDS=1 DUR_MS=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --phase) PHASE="$2"; shift 2 ;;
      --written) WRITTEN="$2"; shift 2 ;;
      --e2e) E2E="$2"; shift 2 ;;
      --barrier-reads) BARRIER="$2"; shift 2 ;;
      --test) TEST_NAME="$2"; shift 2 ;;
      --verdict) VERDICT="$2"; shift 2 ;;
      --rounds) ROUNDS="$2"; shift 2 ;;
      --duration-ms) DUR_MS="$2"; shift 2 ;;
      -*) die "log: unknown option $1" 2 ;;
      *) FEAT="$1"; shift ;;
    esac
  done
  [ -n "$FEAT" ] || FEAT=$(_resolve_feat 2>/dev/null || true)
  if [ -n "$HAS_JQ" ] && command -v df_metric >/dev/null 2>&1; then
    if [ "$PHASE" = "arbitration" ]; then
      ROW=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg f "$FEAT" \
        --arg t "$TEST_NAME" --arg v "${VERDICT:-code}" --argjson r "${ROUNDS:-1}" \
        '{ts:$ts, event:"test.arbitration", feature:(if $f=="" then null else $f end), test:$t, verdict:$v, rounds:$r} | with_entries(select(.value != null))')
    elif [ "$PHASE" = "e2e" ]; then
      ROW=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg f "$FEAT" \
        --argjson s "${E2E:-0}" --argjson r "${ROUNDS:-1}" --argjson d "${DUR_MS:-0}" \
        '{ts:$ts, event:"test.e2e", feature:(if $f=="" then null else $f end), specs:$s, runs:$r, flaky_detected:0, duration_ms:$d} | with_entries(select(.value != null))')
    else
      ROW=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg f "$FEAT" \
        --arg ph "$PHASE" --argjson w "${WRITTEN:-0}" --argjson e "${E2E:-0}" \
        --argjson b "${BARRIER:-0}" --argjson d "${DUR_MS:-0}" \
        '{ts:$ts, event:"test.author", feature:(if $f=="" then null else $f end), phase:$ph, tests_written:$w, e2e_written:$e, barrier_reads:$b, duration_ms:$d} | with_entries(select(.value != null))')
    fi
    set +u
    df_metrics_dir >/dev/null 2>&1 && df_metric tests "$ROW" "${FEAT:+artifact}"
    set -u
  fi
  echo "test-brief: logged $PHASE telemetry (feature=${FEAT:-none})"
  exit 0
fi

# ── audit ─────────────────────────────────────────────────────────────────────
if [ "$SUBCMD" = "audit" ]; then
  shift
  FEAT="" SINCE_TS="" OBS_FILE="${DEVFLOW_OBSERVE_LOG:-.devflow-observe.jsonl}" JSON_OUT=false
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --since-ts) SINCE_TS="$2"; shift 2 ;;
      --obs-file) OBS_FILE="$2"; shift 2 ;;
      --json) JSON_OUT=true; shift ;;
      -h|--help) usage; exit 0 ;;
      -*) die "audit: unknown option $1" 2 ;;
      *) FEAT="$1"; shift ;;
    esac
  done
  FEAT=$(_resolve_feat "$FEAT") || die "could not resolve feature" 1
  FDIR="devflow/features/$FEAT"
  BARRIER_LIST="$FDIR/.test-barrier.paths"
  if [ -z "$SINCE_TS" ] && [ -f "$FDIR/.test-barrier.ts" ]; then
    SINCE_TS=$(cat "$FDIR/.test-barrier.ts" 2>/dev/null || true)
  fi

  VIOLATIONS=""
  COUNT=0
  if [ -f "$OBS_FILE" ] && [ -s "$BARRIER_LIST" ] && [ -n "$HAS_JQ" ]; then
    READ_PATHS=$(jq -r --arg since "$SINCE_TS" '
      select((.tool == "Read" or .tool == "read_file" or .event == "read") and ((.file // .path // "") != ""))
      | select($since == "" or ((.ts // "") >= $since))
      | (.file // .path)
    ' "$OBS_FILE" 2>/dev/null | sort -u || true)
    while IFS= read -r rp; do
      [ -n "$rp" ] || continue
      norm=$(_norm_rel "$rp")
      if grep -qxF "$norm" "$BARRIER_LIST" 2>/dev/null; then
        VIOLATIONS="${VIOLATIONS}${VIOLATIONS:+, }$norm"
        COUNT=$((COUNT + 1))
      fi
    done <<< "$READ_PATHS"
  fi
  if [ "$JSON_OUT" = true ] && [ -n "$HAS_JQ" ]; then
    jq -cn --arg feat "$FEAT" --argjson count "$COUNT" --arg files "$VIOLATIONS" \
      '{feature:$feat, barrier_reads:$count, files:(if $files=="" then [] else ($files|split(", ")) end)}'
  else
    echo "barrier_reads=$COUNT${VIOLATIONS:+ files=$VIOLATIONS}"
  fi
  exit 0
fi

# ── build packet (.devflow-test-brief.md) ─────────────────────────────────────
FEATURE="" OUT=".devflow-test-brief.md" SINCE_TS="" JSON_OUT=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --out) OUT="$2"; shift 2 ;;
    --since-ts) SINCE_TS="$2"; shift 2 ;;
    --json) JSON_OUT=true; shift ;;
    -*) die "unknown option $1" 2 ;;
    *) FEATURE="$1"; shift ;;
  esac
done

FEATURE=$(_resolve_feat "$FEATURE") || die "could not resolve active feature" 1
FDIR="devflow/features/$FEATURE"
TASK="$FDIR/task.md"
PLAN="$FDIR/plan.md"
[ -f "$TASK" ] || die "$TASK not found" 1
[ -f "$PLAN" ] || die "$PLAN not found" 1

section() {
  local f="$1" heading="$2"
  [ -f "$f" ] || return 0
  awk -v h="$heading" '
    $0 ~ "^##[[:space:]]+" h "[[:space:]]*$" { on=1; next }
    on && /^##[[:space:]]+/ { exit }
    on { print }
  ' "$f"
}

field() {
  local f="$1" key="$2"
  [ -f "$f" ] || return 0
  grep -m1 "^[*][*]${key}:[*][*]" "$f" 2>/dev/null | sed -E "s/^[*][*]${key}:[*][*][[:space:]]*//" || true
}

PROFILE=$(field "$PLAN" Complexity | grep -oE 'quick|standard|thorough' | head -1 || true)
[ -n "$PROFILE" ] || PROFILE="standard"
APP=$(field "$PLAN" App)

# Classify plan.md File List into Slice 1 (contracts) vs protected non-contract impl files
SLICE1_PATHS=""
PROTECTED_PATHS=""
IN_SLICE1=1
HAS_SLICE_HDR=$(grep -c '^####[[:space:]]*Slice ' "$PLAN" 2>/dev/null || true)
while IFS= read -r line; do
  if printf '%s' "$line" | grep -qE '^####[[:space:]]*Slice '; then
    if printf '%s' "$line" | grep -qE '^####[[:space:]]*Slice[[:space:]]+1([^0-9]|$)'; then
      IN_SLICE1=1
    else
      IN_SLICE1=0
    fi
    continue
  fi
  if printf '%s' "$line" | grep -qE '^###[[:space:]]+[0-9]+\.'; then
    fpath=$(printf '%s' "$line" | grep -oE '`[^`]+`' | head -1 | tr -d '`')
    [ -n "$fpath" ] || continue
    case "$fpath" in
      *test*|*spec*|*_test.*|e2e/*|integration_test/*|.maestro/*) continue ;;
    esac
    if [ "${HAS_SLICE_HDR:-0}" -gt 0 ] && [ "$IN_SLICE1" -eq 1 ]; then
      SLICE1_PATHS="${SLICE1_PATHS}${SLICE1_PATHS:+$'\n'}${fpath}"
    else
      # When unsliced or in slices >= 2, files with Contract/Type/Schema/Interface names can be contract or impl:
      if [ "${HAS_SLICE_HDR:-0}" -eq 0 ] && printf '%s' "$line" | grep -qiE 'contract|type|schema|interface|model|dto'; then
        SLICE1_PATHS="${SLICE1_PATHS}${SLICE1_PATHS:+$'\n'}${fpath}"
      else
        PROTECTED_PATHS="${PROTECTED_PATHS}${PROTECTED_PATHS:+$'\n'}${fpath}"
      fi
    fi
  fi
done < <(section "$PLAN" "File List")

# Record barrier baseline timestamp & non-contract impl paths for post-test audit
TS_NOW="${SINCE_TS:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}"
printf '%s\n' "$TS_NOW" > "$FDIR/.test-barrier.ts"
printf '%s\n' "$PROTECTED_PATHS" | awk 'NF' > "$FDIR/.test-barrier.paths"

# Extract public signatures ONLY (no function bodies) from protected impl files
PUBLIC_SIGS=""
while IFS= read -r pf; do
  [ -n "$pf" ] && [ -f "$pf" ] || continue
  sigs=$(grep -nE '^(export |public |abstract |sealed |class |enum |interface |type |@(Controller|Get|Post|Put|Delete|Patch|Injectable)|def |async def |func )' "$pf" 2>/dev/null | head -n 25 || true)
  if [ -n "$sigs" ]; then
    PUBLIC_SIGS="${PUBLIC_SIGS}### $pf"$'\n```text\n'"$sigs"$'\n```\n'
  fi
done <<< "$PROTECTED_PATHS"

# Slice 1 selector / API contract lines from plan.md
SELECTORS=$(section "$PLAN" "File List" | grep -iE 'Testability|data-testid|Key|role=|METHOD /|POST |GET |PUT |DELETE |PATCH |Contract:' | head -n 30 || true)

# Registry test helper matches
REG_TEST_HITS=""
if [ -f "devflow/context/registry.md" ]; then
  REG_TEST_HITS=$(grep -iE 'test|mock|fixture|helper|factory|page.?object|e2e' "devflow/context/registry.md" 2>/dev/null | head -n 20 || true)
fi

TEST_CMD=""
if [ -f "devflow/config.md" ]; then
  TEST_CMD=$(awk '/^\|[[:space:]]*test[[:space:]]*\|/{split($0,c,"|"); gsub(/^[[:space:]]+|[[:space:]]+$/,"",c[3]); print c[3]}' devflow/config.md | head -n 1 || true)
fi

{
  echo "# Test brief — $FEATURE"
  echo
  echo "- Profile: $PROFILE${APP:+ · app: $APP} · generated: $TS_NOW"
  echo "- **Barrier:** Read ONLY this brief, Slice 1 contracts, and test helpers. Never open protected implementation files in \`$FDIR/.test-barrier.paths\`."
  echo
  echo "## Acceptance criteria (task.md)"
  echo
  section "$TASK" "Acceptance Criteria"
  echo
  echo "## Test plan (plan.md)"
  echo
  TP=$(section "$PLAN" "Test plan")
  printf '%s\n\n' "${TP:-none declared}"
  if [ -n "$SELECTORS" ]; then
    echo "## Selector & API contracts"
    echo
    printf '%s\n\n' "$SELECTORS"
  fi
  echo "## Slice 1 contracts (authorized full read)"
  echo
  if [ -n "$SLICE1_PATHS" ]; then
    printf '%s\n' "$SLICE1_PATHS" | sed 's/^/- `/' | sed 's/$/`/'
  else
    echo "- (none separated in File List — rely on Public signatures below)"
  fi
  echo
  if [ -n "$PUBLIC_SIGS" ]; then
    echo "## Public signatures (bodies omitted)"
    echo
    printf '%s\n' "$PUBLIC_SIGS"
  fi
  echo "## Test infrastructure & commands"
  echo
  [ -n "$TEST_CMD" ] && echo "- Config \`test\` command: $TEST_CMD"
  if [ -n "$REG_TEST_HITS" ]; then
    echo "- Registry test helpers:"
    printf '%s\n' "$REG_TEST_HITS"
  else
    echo "- Registry test helpers: none matched"
  fi
} > "$OUT"

PROT_CNT=$(wc -l < "$FDIR/.test-barrier.paths" | tr -d ' ')
if [ "$JSON_OUT" = true ] && [ -n "$HAS_JQ" ]; then
  jq -cn --arg out "$OUT" --arg feat "$FEATURE" --arg profile "$PROFILE" \
    --arg ts "$TS_NOW" --argjson prot "$PROT_CNT" \
    '{brief:$out, feature:$feat, profile:$profile, barrier_ts:$ts, protected_impl_files:$prot}'
else
  echo "test-brief: $OUT · $FEATURE · profile=$PROFILE · protected_impl=$PROT_CNT"
fi
