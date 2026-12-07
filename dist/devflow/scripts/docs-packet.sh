#!/usr/bin/env bash
# docs-packet.sh — Build focused doc-keeper context packet & log docs.update telemetry (ADR 0035).
# Usage:
#   docs-packet.sh [FEATURE] [--delta <f1,f2>] [--mode full|quick] [--out <path>] [--json]
#   docs-packet.sh log [FEATURE] --updated <N> --proposed <N> [--duration-ms <N>]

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
die() { printf 'docs-packet: %s\n' "$1" >&2; exit "${2:-2}"; }

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

# ── log subcommand ────────────────────────────────────────────────────────────
if [[ "${1:-}" == "log" ]]; then
  shift
  FEAT="" UPDATED=0 PROPOSED=0 DUR_MS=0
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --updated) UPDATED="$2"; shift 2 ;;
      --proposed) PROPOSED="$2"; shift 2 ;;
      --duration-ms) DUR_MS="$2"; shift 2 ;;
      -*) die "log: unknown option $1" 2 ;;
      *) FEAT="$1"; shift ;;
    esac
  done
  [ -n "$FEAT" ] || FEAT=$(bash "$SCRIPT_DIR/devflow-state.sh" resolve 2>/dev/null || true)
  if [ -n "$HAS_JQ" ] && command -v df_metric >/dev/null 2>&1; then
    ROW=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --arg f "$FEAT" \
      --argjson u "${UPDATED:-0}" --argjson p "${PROPOSED:-0}" --argjson d "${DUR_MS:-0}" \
      '{ts:$ts, event:"docs.update", feature:$f, docs_updated:$u, docs_proposed:$p, duration_ms:$d}')
    set +u
    df_metrics_dir >/dev/null 2>&1 && df_metric docs "$ROW" "${FEAT:+artifact}"
    set -u
  fi
  echo "docs-packet: logged update (feature=${FEAT:-none} updated=$UPDATED proposed=$PROPOSED)"
  exit 0
fi

# ── packet generation ─────────────────────────────────────────────────────────
FEATURE="" DELTA="" MODE="full" OUT=".devflow-docs-packet.md" JSON_OUT=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --delta) DELTA="$2"; shift 2 ;;
    --mode) MODE="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --json) JSON_OUT=true; shift ;;
    -h|--help) usage; exit 0 ;;
    -*) die "unknown option $1" 2 ;;
    *) FEATURE="$1"; shift ;;
  esac
done

case "$MODE" in full|quick) ;; *) die "invalid --mode '$MODE'" 2 ;; esac

if [ -z "$FEATURE" ] && [ -x "$SCRIPT_DIR/devflow-state.sh" ]; then
  FEATURE=$(bash "$SCRIPT_DIR/devflow-state.sh" resolve 2>/dev/null || true)
fi
FDIR=""
[ -n "$FEATURE" ] && FDIR="devflow/features/$FEATURE"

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

# Resolve changed files
CHANGED_FILES=""
if [ -n "$DELTA" ]; then
  CHANGED_FILES=$(printf '%s' "$DELTA" | tr ',' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | awk 'NF')
else
  BASE_REF=$(bash "$SCRIPT_DIR/devflow-state.sh" base 2>/dev/null || true)
  MB="HEAD"
  if [ -n "$BASE_REF" ] && git rev-parse --verify "$BASE_REF" >/dev/null 2>&1; then
    MB=$(git merge-base "$BASE_REF" HEAD 2>/dev/null || echo "HEAD")
  fi
  CHANGED_FILES=$( {
    [ "$MB" != "HEAD" ] && git diff --name-only "$MB"...HEAD 2>/dev/null || true
    git diff --name-only HEAD 2>/dev/null || true
    git diff --cached --name-only 2>/dev/null || true
    git ls-files --others --exclude-standard 2>/dev/null || true
  } | awk 'NF && !seen[$0]++' )
fi

# Detect active release generator → implicit CHANGELOG Mode: off (D4)
has_release_gen() {
  [ -f release-please-config.json ] || [ -f .release-please-manifest.json ] \
    || [ -d .changeset ] || ls .releaserc* .release-it* >/dev/null 2>&1
}

# Load ## Docs table from devflow/config.md or P6 implicit defaults
CONFIG_FILE="${DEVFLOW_CONFIG_FILE:-devflow/config.md}"
MAP_ROWS=""
if [ -f "$CONFIG_FILE" ] && grep -q '^## Docs[[:space:]]*$' "$CONFIG_FILE" 2>/dev/null; then
  MAP_ROWS=$(awk '
    /^## Docs[[:space:]]*$/ { on=1; next }
    on && /^## / { exit }
    on && /^\|/ {
      if ($0 ~ /^\|[[:space:]]*Doc[[:space:]]*\|/ || $0 ~ /^\|[[:space:]]*---/) next
      n = split($0, c, "|")
      doc = c[2]; cov = c[3]; kind = c[4]; mode = c[5]
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", doc); gsub(/`/, "", doc)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", cov); gsub(/`/, "", cov)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", kind)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", mode)
      if (doc != "" && mode != "") printf "%s\t%s\t%s\t%s\n", doc, cov, kind, mode
    }
  ' "$CONFIG_FILE")
else
  # Implicit P6 default doc map
  [ -f README.md ] && MAP_ROWS="${MAP_ROWS}README.md	package.json, .env.example, src/cli/**, lib/**, app/**, templates/**	readme	sync"$'\n'
  [ -f devflow/context/product.md ] && MAP_ROWS="${MAP_ROWS}devflow/context/product.md	devflow/features/**	product-status	managed"$'\n'
  [ -f ARCHITECTURE.md ] && MAP_ROWS="${MAP_ROWS}ARCHITECTURE.md	src/**, lib/**, app/**, packages/**	architecture	propose"$'\n'
  [ -d devflow/adr ] && MAP_ROWS="${MAP_ROWS}devflow/adr/	—	adr	propose"$'\n'
  if [ -f CHANGELOG.md ]; then
    if has_release_gen; then
      MAP_ROWS="${MAP_ROWS}CHANGELOG.md	—	changelog	off"$'\n'
    else
      MAP_ROWS="${MAP_ROWS}CHANGELOG.md	src/**, lib/**, app/**, bin/**, templates/**	changelog	sync"$'\n'
    fi
  fi
fi

# Match changed files against Covers globs via awk (pass multiline inputs via env for BSD awk)
MATCH_TSV=$(CHANGED_NL="$CHANGED_FILES" MAP_NL="$MAP_ROWS" awk '
  function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
  function glob_to_re(g,    i, ch, re, has_slash) {
    gsub(/`/, "", g); g = trim(g)
    has_slash = (index(g, "/") > 0)
    re = ""; i = 1
    while (i <= length(g)) {
      if (substr(g, i, 3) == "**/") { re = re "(^|.*/)"; i += 3; continue }
      if (substr(g, i, 3) == "/**") { re = re "(/.*|$)"; i += 3; continue }
      if (substr(g, i, 2) == "**") { re = re ".*"; i += 2; continue }
      ch = substr(g, i, 1)
      if (ch == "*") re = re "[^/]*"
      else if (ch == "?") re = re "[^/]"
      else if (index(".+()[]{}^$|", ch) > 0) re = re "\\" ch
      else re = re ch
      i++
    }
    if (!has_slash && substr(re, 1, 7) != "(^|.*/)") return "(^|.*/)" re "$"
    return "^" re "$"
  }
  BEGIN {
    nc = split(ENVIRON["CHANGED_NL"], ch_arr, "\n")
    nm = split(ENVIRON["MAP_NL"], m_arr, "\n")
    for (i = 1; i <= nm; i++) {
      if (m_arr[i] == "") continue
      split(m_arr[i], f, "\t")
      doc = f[1]; cov = f[2]; kind = f[3]; mode = f[4]
      if (mode == "off") continue
      matched = ""
      if (cov != "" && cov != "—" && cov != "-") {
        ng = split(cov, gl, ",")
        for (k = 1; k <= ng; k++) {
          re = glob_to_re(gl[k])
          for (ci = 1; ci <= nc; ci++) {
            cf = trim(ch_arr[ci])
            if (cf == "") continue
            if (cf ~ re) {
              matched = (matched == "" ? cf : matched ", " cf)
            }
          }
        }
      }
      if (matched != "" || mode == "propose") {
        printf "%s\t%s\t%s\t%s\n", doc, kind, mode, (matched == "" ? "—" : matched)
      }
    }
  }
')

FLAGS_BODY=""; ARCH_IMPACT=""
if [ -n "$FDIR" ] && [ -f "$FDIR/plan.md" ]; then
  FLAGS_BODY=$(section "$FDIR/plan.md" "Decision flags")
  ARCH_IMPACT=$(field "$FDIR/plan.md" "Architecture impact")
fi

SYNC_TOUCHES=0 PROP_CANDIDATES=0
if [ -n "$MATCH_TSV" ]; then
  SYNC_TOUCHES=$(printf '%s\n' "$MATCH_TSV" | awk -F'\t' '$3 == "sync" || $3 == "managed" { c++ } END { print c+0 }')
  PROP_CANDIDATES=$(printf '%s\n' "$MATCH_TSV" | awk -F'\t' '$3 == "propose" && $4 != "—" { c++ } END { print c+0 }')
fi
[ -n "$FLAGS_BODY" ] && [ "$FLAGS_BODY" != "none" ] && PROP_CANDIDATES=$((PROP_CANDIDATES + 1))
[ -n "$ARCH_IMPACT" ] && [ "$ARCH_IMPACT" != "none" ] && PROP_CANDIDATES=$((PROP_CANDIDATES + 1))

# Extract compact public-surface diff lines (env vars, exports, routes, CLI flags, config keys)
PUBLIC_DIFF=$(git diff HEAD -- . ':(exclude)devflow/features' 2>/dev/null \
  | grep -E '^\+[^+].*(export |router\.|@Controller|@Get|@Post|process\.env|ENV|CLI|flag|arg|option|command)' \
  | head -n 60 || true)

# Build .devflow-docs-packet.md
{
  echo "# Docs packet — ${FEATURE:-workspace}"
  echo
  echo "- Mode: $MODE${DELTA:+ · delta: $DELTA}"
  echo "- Matched write targets (sync/managed): $SYNC_TOUCHES · proposal triggers: $PROP_CANDIDATES"
  echo
  echo "## Doc Map (resolved)"
  echo
  echo "| Doc | Kind | Mode | Matched Files |"
  echo "| --- | --- | --- | --- |"
  if [ -n "$MATCH_TSV" ]; then
    printf '%s\n' "$MATCH_TSV" | awk -F'\t' '{ printf "| %s | %s | %s | %s |\n", $1, $2, $3, $4 }'
  else
    echo "| — | — | — | none |"
  fi
  echo
  if [ -n "$FDIR" ]; then
    echo "## Feature Context ($FDIR)"
    echo
    AC_BODY=$(section "$FDIR/task.md" "Acceptance Criteria")
    DEC_BODY=$(section "$FDIR/plan.md" "Architecture decisions")
    DEV_BODY=$(section "$FDIR/plan.md" "Deviations")
    [ -n "$AC_BODY" ] && { echo "### Acceptance Criteria"; printf '%s\n\n' "$AC_BODY"; }
    [ -n "$DEC_BODY" ] && { echo "### Architecture decisions"; printf '%s\n\n' "$DEC_BODY"; }
    [ -n "$DEV_BODY" ] && { echo "### Deviations"; printf '%s\n\n' "$DEV_BODY"; }
    [ -n "$FLAGS_BODY" ] && { echo "### Decision flags"; printf '%s\n\n' "$FLAGS_BODY"; }
    [ -n "$ARCH_IMPACT" ] && printf '**Architecture impact:** %s\n\n' "$ARCH_IMPACT"
  fi
  echo "## Changed Files"
  echo
  echo '```text'
  printf '%s\n' "${CHANGED_FILES:-none}"
  echo '```'
  if [ -n "$PUBLIC_DIFF" ]; then
    echo
    echo "## Public Surface Additions (excerpt)"
    echo
    echo '```diff'
    printf '%s\n' "$PUBLIC_DIFF"
    echo '```'
  fi
  echo
  echo "## Target Doc Headings (sync/managed)"
  echo
  while IFS=$'\t' read -r doc _kind mode _matched; do
    [ -z "$doc" ] && continue
    case "$mode" in sync|managed) ;; *) continue ;; esac
    if [ -f "$doc" ]; then
      echo "### $doc"
      grep -nE '^#{1,3} ' "$doc" 2>/dev/null | head -n 30 || echo "(no headings)"
      echo
    fi
  done <<< "$MATCH_TSV"
} > "$OUT"

if [ "$JSON_OUT" = true ] && [ -n "$HAS_JQ" ]; then
  jq -cn --arg out "$OUT" --arg feat "${FEATURE:-}" --arg mode "$MODE" \
    --argjson sync "$SYNC_TOUCHES" --argjson prop "$PROP_CANDIDATES" \
    '{packet:$out, feature:$feat, mode:$mode, write_targets:$sync, proposal_triggers:$prop, action_needed:(($sync + $prop) > 0)}'
else
  if [ "$SYNC_TOUCHES" -eq 0 ] && [ "$PROP_CANDIDATES" -eq 0 ]; then
    echo "docs-packet: nothing-to-do ($OUT · mode=$MODE)"
  else
    echo "docs-packet: $OUT · write_targets=$SYNC_TOUCHES · proposal_triggers=$PROP_CANDIDATES · mode=$MODE"
  fi
fi
