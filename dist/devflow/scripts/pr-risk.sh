#!/usr/bin/env bash
# pr-risk.sh — Deterministic PR risk scoring (0-100), classification, hard vetoes,
# and telemetry emission (.devflow-metrics/risk.jsonl) for devflow.pr Step 5b (ADR 0037).
#
# Usage (from project root):
#   pr-risk.sh [feature] [--pr <number>] [--base <branch>] [--policy <path>] [--json] [--no-metric]
#
# Output:
#   Writes .devflow-risk.json (gitignored), appends one Envelope v2 row to
#   .devflow-metrics/risk.jsonl (unless --no-metric or DEVFLOW_METRICS_DIR=off),
#   and prints JSON (--json) or one compact summary line.
#
# Exit codes: 0 ok · 1 usage/git error · 2 missing jq

set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$PLUGIN_ROOT/hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,/^$/s/^# \{0,1\}//p' "$0"
  exit 0
fi

command -v jq >/dev/null 2>&1 || { echo "pr-risk: jq is required" >&2; exit 2; }
git rev-parse --git-dir >/dev/null 2>&1 || { echo "pr-risk: not a git repository" >&2; exit 1; }

FEAT_ARG="" PR_NUM="" BASE="" POLICY_ARG="" JSON_OUT=0 NO_METRIC=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --pr) PR_NUM="$2"; shift 2 ;;
    --base) BASE="$2"; shift 2 ;;
    --policy) POLICY_ARG="$2"; shift 2 ;;
    --json) JSON_OUT=1; shift ;;
    --no-metric) NO_METRIC=1; shift ;;
    -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
    -*) echo "pr-risk: unknown option '$1'" >&2; exit 1 ;;
    *) FEAT_ARG="$1"; shift ;;
  esac
done

DEFAULT_POLICY="$PLUGIN_ROOT/references/risk-policy.default.json"
[[ -f "$DEFAULT_POLICY" ]] || { echo "pr-risk: missing default policy $DEFAULT_POLICY" >&2; exit 1; }

# ── Merge policy: plugin default + devflow/risk-policy.json / --policy + config.md ## Risk policy ──
TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/df-risk.XXXXXX") || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT

EFFECTIVE_POLICY="$TMP_DIR/policy.json"
USER_POLICY=""
if [[ -n "$POLICY_ARG" ]]; then
  [[ -f "$POLICY_ARG" ]] || { echo "pr-risk: policy not found: $POLICY_ARG" >&2; exit 1; }
  USER_POLICY="$POLICY_ARG"
elif [[ -f "devflow/risk-policy.json" ]]; then
  USER_POLICY="devflow/risk-policy.json"
fi

if [[ -n "$USER_POLICY" ]]; then
  jq -s '
    .[0] as $d | .[1] as $u |
    $d * $u
    | .thresholds = (($d.thresholds // {}) * ($u.thresholds // {}))
    | .types = (($d.types // {}) * ($u.types // {}))
    | .weights = (($d.weights // {}) * ($u.weights // {}))
    | .labels = (if ($u.labels | type) == "object" then (($d.labels // {}) * $u.labels) else $d.labels end)
    | .automerge = (($d.automerge // {}) * ($u.automerge // {}))
    | .labels_enabled = (
        if ($u | has("labels_enabled")) then $u.labels_enabled
        elif ($u.labels | type) == "boolean" then $u.labels
        elif (($u.labels | type) == "object") and ($u.labels | has("enabled")) then $u.labels.enabled
        else $d.labels_enabled
        end
      )
  ' "$DEFAULT_POLICY" "$USER_POLICY" > "$EFFECTIVE_POLICY"
else
  cp "$DEFAULT_POLICY" "$EFFECTIVE_POLICY"
fi

# Optional P6 overrides from devflow/config.md ## Risk policy
if [[ -f "devflow/config.md" ]] && grep -q '^## Risk policy' "devflow/config.md" 2>/dev/null; then
  CFG_PAIRS=$(awk '
    /^## Risk policy/ { on=1; next }
    on && /^## / { exit }
    on && /^\|/ {
      if ($0 ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) next
      n = split($0, c, "|")
      k = c[2]; v = c[3]
      gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", k)
      gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", v)
      if (tolower(k) == "key" || k == "") next
      print k "\t" v
    }
  ' "devflow/config.md")
  while IFS=$'\t' read -r ck cv; do
    [[ -n "$ck" ]] || continue
    case "$ck" in
      labels)
        if [[ "$cv" == "true" || "$cv" == "on" ]]; then
          jq '.labels_enabled = true' "$EFFECTIVE_POLICY" > "$EFFECTIVE_POLICY.n" && mv "$EFFECTIVE_POLICY.n" "$EFFECTIVE_POLICY"
        elif [[ "$cv" == "false" || "$cv" == "off" ]]; then
          jq '.labels_enabled = false' "$EFFECTIVE_POLICY" > "$EFFECTIVE_POLICY.n" && mv "$EFFECTIVE_POLICY.n" "$EFFECTIVE_POLICY"
        fi
        ;;
      automerge)
        case "$cv" in
          off|label|native)
            jq --arg m "$cv" '.automerge.mode = $m' "$EFFECTIVE_POLICY" > "$EFFECTIVE_POLICY.n" && mv "$EFFECTIVE_POLICY.n" "$EFFECTIVE_POLICY"
            ;;
        esac
        ;;
      max_score)
        if [[ "$cv" =~ ^[0-9]+$ ]]; then
          jq --argjson ms "$cv" '.automerge.max_score = $ms' "$EFFECTIVE_POLICY" > "$EFFECTIVE_POLICY.n" && mv "$EFFECTIVE_POLICY.n" "$EFFECTIVE_POLICY"
        fi
        ;;
      core_paths)
        if [[ -n "$cv" && "$cv" != "—" && "$cv" != "-" ]]; then
          jq --arg cp "$cv" '.core_paths = ($cp | split(",") | map(gsub("^\\s+|\\s+$";"")) | map(select(. != "")))' "$EFFECTIVE_POLICY" > "$EFFECTIVE_POLICY.n" && mv "$EFFECTIVE_POLICY.n" "$EFFECTIVE_POLICY"
        fi
        ;;
    esac
  done <<< "$CFG_PAIRS"
fi

# ── Feature & artifact resolution ─────────────────────────────────────────────
FEATURE=$(bash "$PLUGIN_ROOT/scripts/devflow-state.sh" resolve "$FEAT_ARG" 2>/dev/null || true)
FDIR=""
if [[ -n "$FEATURE" && -d "devflow/features/$FEATURE" ]]; then
  FDIR="devflow/features/$FEATURE"
fi

# ── Base branch & diff collection ─────────────────────────────────────────────
[[ -n "$BASE" ]] || BASE=$(bash "$PLUGIN_ROOT/scripts/devflow-state.sh" base 2>/dev/null || echo "main")
BASE_REF=""
for r in "origin/$BASE" "$BASE"; do
  if git rev-parse --verify --quiet "$r^{commit}" >/dev/null 2>&1; then
    BASE_REF="$r"; break
  fi
done
MB=""
[[ -n "$BASE_REF" ]] && MB=$(git merge-base HEAD "$BASE_REF" 2>/dev/null || true)
if [[ -z "$MB" ]]; then
  if git rev-parse --verify --quiet HEAD~1 >/dev/null 2>&1; then
    MB="HEAD~1"
  else
    MB="4b825dc642cb6eb9a060e54bf8d69288fbee4904"
  fi
fi

# Exclude devflow/ runtime artifacts from code diff if desired? Note: devflow/ changes count as docs
NAME_STATUS_FILE="$TMP_DIR/name_status.txt"
NUMSTAT_FILE="$TMP_DIR/numstat.txt"
git diff --name-status "$MB"..HEAD > "$NAME_STATUS_FILE" 2>/dev/null || : > "$NAME_STATUS_FILE"
git diff --numstat "$MB"..HEAD > "$NUMSTAT_FILE" 2>/dev/null || : > "$NUMSTAT_FILE"

# If no committed diff against base (e.g., working tree only in tests), inspect staged/working diff
if [[ ! -s "$NAME_STATUS_FILE" ]]; then
  git diff --name-status HEAD > "$NAME_STATUS_FILE" 2>/dev/null || : > "$NAME_STATUS_FILE"
  git diff --numstat HEAD > "$NUMSTAT_FILE" 2>/dev/null || : > "$NUMSTAT_FILE"
fi

# ── Collect CODEOWNERS patterns when enabled ──────────────────────────────────
CODEOWNERS_PATTERNS="$TMP_DIR/codeowners.txt"
: > "$CODEOWNERS_PATTERNS"
USE_CO=$(jq -r '.use_codeowners // true' "$EFFECTIVE_POLICY")
if [[ "$USE_CO" == "true" ]]; then
  for co in ".github/CODEOWNERS" "CODEOWNERS" "docs/CODEOWNERS"; do
    if [[ -f "$co" ]]; then
      awk '!/^[[:space:]]*#/ && NF >= 2 { p=$1; sub(/^\//, "", p); if (p ~ /\/$/) p = p "**"; print p }' "$co" >> "$CODEOWNERS_PATTERNS"
      break
    fi
  done
fi

# ── Classify files & compute deterministic signals via awk ────────────────────
PATTERNS_TSV="$TMP_DIR/patterns.tsv"
jq -r '
  (.types // {} | to_entries[] | .key as $k | .value[] | "type\t\($k)\t\(.)"),
  ((.security_paths // [])[] | "security\tsecurity\t\(.)"),
  ((.core_paths // [])[] | "core\tcore\t\(.)"),
  ((.agent_instruction_paths // [])[] | "core\tagent-instructions\t\(.)", "never_am\tnever_am\t\(.)"),
  ((.automerge.never_automerge_paths // [])[] | "never_am\tnever_am\t\(.)")
' "$EFFECTIVE_POLICY" > "$PATTERNS_TSV"
while IFS= read -r cop; do
  [[ -n "$cop" ]] && printf 'core\tcodeowners\t%s\n' "$cop" >> "$PATTERNS_TSV"
done < "$CODEOWNERS_PATTERNS"

# Check manifest changes for new dependencies / major bumps
NEW_DEP=0
MAJOR_BUMP=0
if grep -qE '(^|/)(package\.json|pubspec\.yaml)$' "$NAME_STATUS_FILE" 2>/dev/null; then
  PKG_DIFF=$(git diff "$MB"..HEAD -- '**/package.json' 'package.json' '**/pubspec.yaml' 'pubspec.yaml' 2>/dev/null || true)
  if grep -qE '^\+[[:space:]]*"[^"]+":' <<< "$PKG_DIFF" 2>/dev/null; then
    NEW_DEP=1
  fi
  if printf '%s\n' "$PKG_DIFF" | grep -E '^\-' | grep -cE '[0-9]+\.[0-9]+' >/dev/null && printf '%s\n' "$PKG_DIFF" | grep -E '^\+' | grep -cE '[0-9]+\.[0-9]+' >/dev/null; then
    MAJOR_BUMP=$(awk '
      /^-/ { if (match($0, /"[A-Za-z0-9_@\/-]+":[[:space:]]*"[\^~>= ]*([0-9]+)\./)) {
               s = substr($0, RSTART, RLENGTH); split(s, a, "\""); pkg=a[2]
               match(a[4], /[0-9]+/); oldv[pkg]=substr(a[4], RSTART, RLENGTH)+0
             } }
      /^\+/ { if (match($0, /"[A-Za-z0-9_@\/-]+":[[:space:]]*"[\^~>= ]*([0-9]+)\./)) {
                s = substr($0, RSTART, RLENGTH); split(s, a, "\""); pkg=a[2]
                match(a[4], /[0-9]+/); nv=substr(a[4], RSTART, RLENGTH)+0
                if ((pkg in oldv) && nv > oldv[pkg]) { print 1; exit }
              } }
    ' <<< "$PKG_DIFF")
    MAJOR_BUMP=${MAJOR_BUMP:-0}
  fi
fi

# Public API signal heuristic from diff of non-test/non-doc code files
PUBLIC_API=0
CODE_DIFF=$(git diff "$MB"..HEAD -- . ':(exclude)devflow' ':(exclude)*.md' ':(exclude)*test*' ':(exclude)*spec*' 2>/dev/null || true)
if grep -qE '^[+-][[:space:]]*(export[[:space:]]+(function|class|const|type|interface|enum|async)|@(Controller|Get|Post|Put|Delete|Patch)|router\.|app\.(get|post|put|delete))' <<< "$CODE_DIFF" 2>/dev/null; then
  PUBLIC_API=1
fi
if [[ -n "$FDIR" && -f "$FDIR/plan.md" ]]; then
  if grep -qiE 'Irreversible after merge|public API|contract.*changed' "$FDIR/plan.md" 2>/dev/null; then
    PUBLIC_API=1
  fi
fi

# Artifact & history signals
HAS_PLAN=0 THOROUGH=0 HOTFIX=0 DEC_FLAGS=0 REQ_EXCEPTIONS=0 CRITICAL_HIST=0
PARTIAL_AC=0 E2E_GAP=0 COV_GAPS=0
CUR_BRANCH=$(git branch --show-current 2>/dev/null || echo "")
[[ "$CUR_BRANCH" == fix/* ]] && HOTFIX=1

if [[ -n "$FDIR" && -f "$FDIR/plan.md" ]]; then
  HAS_PLAN=1
  grep -qiE '^\*\*Complexity:\*\*.*\(thorough\)' "$FDIR/plan.md" && THOROUGH=1
  grep -qiE 'hotfix|fast-track' "$FDIR/plan.md" && HOTFIX=1
  DEC_FLAGS=$(awk '/^## Decision flags/{on=1;next} on&&/^## /{exit} on&&/^- /{n++} END{print n+0}' "$FDIR/plan.md")
  REQ_EXCEPTIONS=$(awk '/^## Decision flags/{on=1;next} on&&/^## /{exit} on&&/^- /&&/Required|exception/{n++} END{print n+0}' "$FDIR/plan.md")
  grep -qiE 'Critical' "$FDIR/plan.md" && CRITICAL_HIST=1
fi

if [[ -n "$FDIR" && -f "$FDIR/verification.md" ]]; then
  PARTIAL_AC=$(grep -cE '\|[[:space:]]*PARTIAL[[:space:]]*\|[[:space:]]*$' "$FDIR/verification.md" 2>/dev/null || true)
  PARTIAL_AC=${PARTIAL_AC:-0}
  if grep -qE 'L4[[:space:]]*(N/A|PARTIAL|missing)' "$FDIR/verification.md" 2>/dev/null; then
    E2E_GAP=1
  fi
  COV_GAPS=$(awk '/^## Coverage gaps/{on=1;next} on&&/^## /{exit} on&&/^- /{if($0 !~ /^- *(none|—)/i) n++} END{print n+0}' "$FDIR/verification.md")
fi

# Check tests.jsonl / verification.md for test-author barrier reads (Doc 19 Level 2)
BARRIER_READS=0
if [[ -n "$FEATURE" && -f ".devflow-metrics/tests.jsonl" ]]; then
  BARRIER_READS=$(jq -s --arg f "$FEATURE" '[.[] | select(.feature == $f and .event == "test.author") | (.barrier_reads // 0)] | max // 0' ".devflow-metrics/tests.jsonl" 2>/dev/null || echo 0)
fi
if [[ "${BARRIER_READS:-0}" -eq 0 && -n "$FDIR" && -f "$FDIR/verification.md" ]]; then
  _br_line=$(awk '/^## Test independence/{on=1;next} on&&/^## /{exit} on{print}' "$FDIR/verification.md" | grep -oE 'barrier_reads[[:space:]]*[:=][[:space:]]*[0-9]+' | head -1 | grep -oE '[0-9]+$' || true)
  [[ -n "$_br_line" ]] && BARRIER_READS="$_br_line"
fi

# Check reviews.jsonl for any confirmed Critical in feature history
if [[ -n "$FEATURE" && -f ".devflow-metrics/reviews.jsonl" ]]; then
  CRIT_ROWS=$(jq -s --arg f "$FEATURE" '[.[] | select(.feature == $f and (.critical // 0) > 0)] | length' ".devflow-metrics/reviews.jsonl" 2>/dev/null || echo 0)
  [[ "${CRIT_ROWS:-0}" -gt 0 ]] && CRITICAL_HIST=1
fi

# History signals: churn (>=3 commits in 14d on any touched file) & revert/backprop
CHURN=0 HIST_BACKPROP=0
TOUCHED_LIST=$(awk -F'\t' 'NF { print $NF }' "$NAME_STATUS_FILE")
if [[ -n "$TOUCHED_LIST" ]]; then
  while IFS= read -r tf; do
    [[ -n "$tf" ]] || continue
    cc=$(git log --since="14 days ago" --oneline -- "$tf" 2>/dev/null | wc -l | tr -d ' ')
    if [[ "${cc:-0}" -ge 3 ]]; then CHURN=1; break; fi
  done <<< "$TOUCHED_LIST"
  if git log -n 50 --grep="Revert" --name-only --pretty=format: 2>/dev/null | grep -cxF -f <(printf '%s\n' "$TOUCHED_LIST") >/dev/null 2>&1; then
    HIST_BACKPROP=1
  fi
fi
if [[ -n "$FEATURE" && -f ".devflow-metrics/features.jsonl" ]]; then
  BP_CNT=$(jq -s --arg f "$FEATURE" '[.[] | select(.feature == $f and .event == "backprop")] | length' ".devflow-metrics/features.jsonl" 2>/dev/null || echo 0)
  [[ "${BP_CNT:-0}" -gt 0 ]] && HIST_BACKPROP=1
fi

# PR author (if gh available and --pr set)
PR_AUTHOR=""
if [[ -n "$PR_NUM" ]] && command -v gh >/dev/null 2>&1; then
  PR_AUTHOR=$(gh pr view "$PR_NUM" --json author -q '.author.login // empty' 2>/dev/null || true)
fi
[[ -n "$PR_AUTHOR" ]] || PR_AUTHOR=$(git log -1 --format='%an' 2>/dev/null || echo "")

# Run deterministic classification + scoring in awk -> JSON
ANALYSIS_JSON=$(awk -v pfile="$PATTERNS_TSV" -v nsfile="$NAME_STATUS_FILE" \
  -v new_dep="$NEW_DEP" -v major_bump="$MAJOR_BUMP" -v public_api="$PUBLIC_API" \
  -v has_plan="$HAS_PLAN" -v thorough="$THOROUGH" -v hotfix="$HOTFIX" \
  -v dec_flags="$DEC_FLAGS" -v req_exc="$REQ_EXCEPTIONS" -v crit_hist="$CRITICAL_HIST" \
  -v partial_ac="$PARTIAL_AC" -v e2e_gap="$E2E_GAP" -v cov_gaps="$COV_GAPS" \
  -v churn="$CHURN" -v hist_bp="$HIST_BACKPROP" '
  function glob_to_re(g,    i, ch, re, has_slash) {
    has_slash = (index(g, "/") > 0)
    re = ""
    i = 1
    while (i <= length(g)) {
      if (substr(g, i, 3) == "**/") {
        re = re "(^|.*/)"
        i += 3
        continue
      }
      if (substr(g, i, 3) == "/**") {
        re = re "(/.*|$)"
        i += 3
        continue
      }
      if (substr(g, i, 2) == "**") {
        re = re ".*"
        i += 2
        continue
      }
      ch = substr(g, i, 1)
      if (ch == "*") re = re "[^/]*"
      else if (ch == "?") re = re "[^/]"
      else if (index(".+()[]{}^$|", ch) > 0) re = re "\\" ch
      else re = re ch
      i++
    }
    if (!has_slash && substr(re, 1, 7) != "(^|.*/)") {
      return "(^|.*/)" re "$"
    }
    return "^" re "$"
  }
  function jesc(s) {
    gsub(/\\/, "\\\\", s)
    gsub(/"/, "\\\"", s)
    return s
  }
  BEGIN {
    np = 0
    while ((getline line < pfile) > 0) {
      split(line, a, "\t")
      np++
      pk[np] = a[1]; pt[np] = a[2]; pre[np] = glob_to_re(a[3]); ppat[np] = a[3]
    }
    close(pfile)

    while ((getline line < nsfile) > 0) {
      nf = split(line, a, "\t")
      if (nf < 2) continue
      st = substr(a[1], 1, 1)
      fp = a[nf]
      status_of[fp] = st
      if (!(fp in seen_f)) { seen_f[fp] = 1; files[++nfiles] = fp }
    }
    close(nsfile)

    base_risk["docs"] = 0
    base_risk["tests"] = 5
    base_risk["ui"] = 15
    base_risk["feature"] = 20
    base_risk["config"] = 25
    base_risk["deps"] = (major_bump == 1 ? 45 : 30)
    base_risk["ci"] = 35
    base_risk["migration"] = 60
    base_risk["security"] = 60

    code_files = 0; del_rename = 0; core_hit = 0; never_am_hit = 0
    for (i = 1; i <= nfiles; i++) {
      fp = files[i]
      # Check security, migration, ci, deps, tests, docs, ui, config
      delete ftypes
      matched_any = 0
      for (j = 1; j <= np; j++) {
        if (pk[j] == "core" && fp ~ pre[j]) {
          core_hit = 1
          if (!(fp in core_seen)) { core_seen[fp] = 1; core_files[++ncore] = fp " (" pt[j] ")" }
        } else if (pk[j] == "never_am" && fp ~ pre[j]) {
          never_am_hit = 1
        } else if ((pk[j] == "type" || pk[j] == "security") && fp ~ pre[j]) {
          ftypes[pt[j]] = 1
          matched_any = 1
        }
      }
      # Precedence per file if multiple match: security > migration > ci > deps > tests > docs > ui > config
      ft = "feature"
      if ("security" in ftypes) ft = "security"
      else if ("migration" in ftypes) ft = "migration"
      else if ("ci" in ftypes) ft = "ci"
      else if ("deps" in ftypes) ft = "deps"
      else if ("tests" in ftypes) ft = "tests"
      else if ("docs" in ftypes) ft = "docs"
      else if ("ui" in ftypes) ft = "ui"
      else if ("config" in ftypes) ft = "config"

      file_type[fp] = ft
      all_types[ft] = 1
      if (ft != "docs" && ft != "tests") {
        code_files++
        if (status_of[fp] == "D" || status_of[fp] == "R") del_rename = 1
      }
    }
  }
  {
    # numstat lines: added \t deleted \t path
    if (NF >= 3) {
      add = ($1 == "-" ? 0 : $1 + 0)
      del = ($2 == "-" ? 0 : $2 + 0)
      fp = $NF
      # handle rename path like a/{b => c}
      ft = (fp in file_type ? file_type[fp] : "feature")
      if (ft == "tests") test_lines += add + del
      else if (ft != "docs" && fp !~ /lock\.(yaml|json)$|pubspec\.lock$/) code_lines += add + del
    }
  }
  END {
    # Primary type = type with highest base risk
    primary = "docs"; max_b = -1
    if (nfiles == 0) { primary = "docs"; max_b = 0; all_types["docs"] = 1 }
    for (t in all_types) {
      b = (t in base_risk ? base_risk[t] : 20)
      if (b > max_b) { max_b = b; primary = t }
    }
    only_docs_tests = 1
    for (t in all_types) {
      if (t != "docs" && t != "tests") { only_docs_tests = 0; break }
    }

    printf "{"
    printf "\"primary_type\":\"%s\",", primary
    printf "\"base_risk\":%d,", max_b
    printf "\"only_docs_tests\":%s,", (only_docs_tests ? "true" : "false")
    printf "\"code_lines\":%d,", code_lines + 0
    printf "\"test_lines\":%d,", test_lines + 0
    printf "\"code_files\":%d,", code_files + 0
    printf "\"del_rename\":%s,", (del_rename ? "true" : "false")
    printf "\"core\":%s,", (core_hit ? "true" : "false")
    printf "\"never_automerge_path\":%s,", (never_am_hit ? "true" : "false")
    printf "\"types\":["
    first = 1
    for (t in all_types) {
      if (!first) printf ","; printf "\"%s\"", t; first = 0
    }
    printf "],\"core_files\":["
    for (i = 1; i <= ncore; i++) {
      if (i > 1) printf ","; printf "\"%s\"", jesc(core_files[i])
    }
    printf "],\"files\":["
    for (i = 1; i <= nfiles; i++) {
      if (i > 1) printf ","; printf "\"%s\"", jesc(files[i])
    }
    printf "]}"
  }
' "$NUMSTAT_FILE")

# Compute final score, vetoes, class, and automerge eligibility using policy weights in jq
FINAL_JSON=$(jq -n \
  --argjson a "$ANALYSIS_JSON" \
  --slurpfile p "$EFFECTIVE_POLICY" \
  --arg pr "${PR_NUM:-}" \
  --arg feat "${FEATURE:-}" \
  --arg author "${PR_AUTHOR:-}" \
  --argjson new_dep "$NEW_DEP" \
  --argjson major_bump "$MAJOR_BUMP" \
  --argjson public_api "$PUBLIC_API" \
  --argjson has_plan "$HAS_PLAN" \
  --argjson thorough "$THOROUGH" \
  --argjson hotfix "$HOTFIX" \
  --argjson dec_flags "$DEC_FLAGS" \
  --argjson req_exc "$REQ_EXCEPTIONS" \
  --argjson crit_hist "$CRITICAL_HIST" \
  --argjson partial_ac "$PARTIAL_AC" \
  --argjson e2e_gap "$E2E_GAP" \
  --argjson cov_gaps "$COV_GAPS" \
  --argjson barrier_reads "${BARRIER_READS:-0}" \
  --argjson churn "$CHURN" \
  --argjson hist_bp "$HIST_BACKPROP" '
  ($p[0]) as $pol | ($pol.weights // {}) as $w | ($pol.thresholds // {low:20,normal:50}) as $th |
  (if $a.code_lines <= 50 then 0 elif $a.code_lines <= 200 then 5 elif $a.code_lines <= 500 then 15 else 25 end) as $pts_loc |
  (if $a.code_files <= 5 then 0 elif $a.code_files <= 15 then 5 else 10 end) as $pts_files |
  (if $a.core then ($w.core_paths // 25) else 0 end) as $pts_core |
  (if $public_api == 1 then ($w.public_api // 15) else 0 end) as $pts_api |
  (if $a.del_rename then ($w.delete_rename // 5) else 0 end) as $pts_del |
  (if $major_bump == 1 then ($w.major_bump // 15) elif $new_dep == 1 then ($w.new_dep // 10) else 0 end) as $pts_dep |
  (if ($a.code_lines > 50 and (($a.test_lines / $a.code_lines) < 0.2)) then ($w.low_test_ratio // 10) else 0 end) as $pts_ratio |
  (([ ($partial_ac * ($w.partial_ac // 5)), ($w.partial_ac_max // 15) ] | min)) as $pts_partial |
  (if $e2e_gap == 1 then ($w.e2e_gap // 10) else 0 end) as $pts_e2e |
  (if $cov_gaps > 0 then ($w.coverage_gaps // 5) else 0 end) as $pts_cov |
  (if $barrier_reads > 0 then ($w.barrier_reads // 10) else 0 end) as $pts_barrier |
  (if $thorough == 1 then ($w.thorough // 10) else 0 end) as $pts_thorough |
  (([ ($dec_flags * ($w.decision_flag // 3)), ($w.decision_flag_max // 15) ] | min)) as $pts_flags |
  ($req_exc * ($w.required_exception // 10)) as $pts_req_exc |
  (if $hotfix == 1 then ($w.hotfix // 10) else 0 end) as $pts_hotfix |
  (if $has_plan == 0 then ($w.non_devflow // 10) else 0 end) as $pts_non_df |
  (if $churn == 1 then ($w.churn // 5) else 0 end) as $pts_churn |
  (if $hist_bp == 1 then ($w.history_backprop_revert // 10) else 0 end) as $pts_hist |

  ([
    {group:"type", signal:"primary_type", points:$a.base_risk, detail:$a.primary_type},
    {group:"size", signal:"code_lines", points:$pts_loc, detail:"\($a.code_lines) lines"},
    {group:"size", signal:"code_files", points:$pts_files, detail:"\($a.code_files) files"},
    {group:"surface", signal:"core_paths", points:$pts_core, detail:($a.core_files | join(", "))},
    {group:"surface", signal:"public_api", points:$pts_api, detail:"exported contract/route diff"},
    {group:"surface", signal:"delete_rename", points:$pts_del, detail:"deleted/renamed non-test file"},
    {group:"surface", signal:"dependencies", points:$pts_dep, detail:(if $major_bump == 1 then "major bump" else "new dependency" end)},
    {group:"evidence", signal:"low_test_ratio", points:$pts_ratio, detail:"test/code < 0.2"},
    {group:"evidence", signal:"partial_ac", points:$pts_partial, detail:"\($partial_ac) PARTIAL AC(s)"},
    {group:"evidence", signal:"e2e_gap", points:$pts_e2e, detail:"L4/e2e missing or PARTIAL"},
    {group:"evidence", signal:"coverage_gaps", points:$pts_cov, detail:"\($cov_gaps) coverage gap(s)"},
    {group:"evidence", signal:"barrier_reads", points:$pts_barrier, detail:"\($barrier_reads) test-author barrier read(s)"},
    {group:"process", signal:"thorough", points:$pts_thorough, detail:"thorough profile"},
    {group:"process", signal:"decision_flags", points:$pts_flags, detail:"\($dec_flags) open flag(s)"},
    {group:"process", signal:"required_exceptions", points:$pts_req_exc, detail:"\($req_exc) ship exception(s)"},
    {group:"process", signal:"hotfix", points:$pts_hotfix, detail:"hotfix branch/plan"},
    {group:"process", signal:"non_devflow", points:$pts_non_df, detail:"no DevFlow plan.md"},
    {group:"history", signal:"churn", points:$pts_churn, detail:"high 14d churn on touched file"},
    {group:"history", signal:"backprop_revert", points:$pts_hist, detail:"prior backprop/revert on path"}
  ] | map(select(.points > 0))) as $why |

  ([100, ($why | map(.points) | add // 0)] | min) as $score |
  (if $score <= ($th.low // 20) then "low" elif $score <= ($th.normal // 50) then "normal" else "high" end) as $raw_class |

  # Hard vetoes
  (
    (if ($a.primary_type == "migration" or $a.primary_type == "security" or ($a.types | index("migration")) != null or ($a.types | index("security")) != null)
      then ["migration_or_security_high"] else [] end)
    + (if $a.core then ["core_paths_min_normal"] else [] end)
    + (if $crit_hist == 1 then ["critical_history_min_normal"] else [] end)
    + (if ($a.only_docs_tests and ($a.core | not)) then ["docs_tests_only_max_low"] else [] end)
  ) as $vetoes |

  (
    if ($vetoes | index("migration_or_security_high")) != null then "high"
    elif (($vetoes | index("core_paths_min_normal")) != null or ($vetoes | index("critical_history_min_normal")) != null) then
      (if $raw_class == "low" then "normal" else $raw_class end)
    elif ($vetoes | index("docs_tests_only_max_low")) != null then "low"
    else $raw_class
    end
  ) as $class |

  ($pol.automerge // {mode:"native",max_score:15,allowed_types:["docs","tests","ui"],never_automerge_authors:[]}) as $am |
  (($am.never_automerge_authors // []) | index($author) != null) as $author_veto |
  (
    if ($am.mode // "off") == "off" then {eligible:false, status:"off", reason:"automerge.mode is off"}
    elif $class != "low" then {eligible:false, status:"vetoed", reason:"class is \($class), requires low"}
    elif $score > ($am.max_score // 15) then {eligible:false, status:"vetoed", reason:"score \($score) > max_score \($am.max_score // 15)"}
    elif $a.never_automerge_path then {eligible:false, status:"vetoed", reason:"never_automerge_paths matched"}
    elif $author_veto then {eligible:false, status:"vetoed", reason:"author in never_automerge_authors"}
    elif (($a.types - ($am.allowed_types // ["docs","tests","ui"])) | length) > 0 then {eligible:false, status:"vetoed", reason:"types outside allowed_types"}
    else {eligible:true, status:"eligible", reason:"meets \($am.mode) policy"}
    end
  ) as $am_eval |

  {
    schema: 1,
    pr: (if $pr == "" then null else ($pr | tonumber? // $pr) end),
    feature: (if $feat == "" then null else $feat end),
    score: $score,
    raw_class: $raw_class,
    class: $class,
    adjusted_by_agent: null,
    primary_type: $a.primary_type,
    types: $a.types,
    core: $a.core,
    core_files: $a.core_files,
    vetoes: $vetoes,
    why: $why,
    labels_enabled: ($pol.labels_enabled // false),
    label: (($pol.labels // {})[$class] // "risk:\($class)"),
    automerge_mode: ($am.mode // "off"),
    automerge_eligible: $am_eval.eligible,
    automerge_status: $am_eval.status,
    automerge_reason: $am_eval.reason,
    files: $a.files
  }
')

set +u
df_gitignore ".devflow-risk.json"
printf '%s\n' "$FINAL_JSON" > ".devflow-risk.json"

if [[ "$NO_METRIC" -eq 0 ]] && command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
  METRIC_ROW=$(printf '%s' "$FINAL_JSON" | jq -c '{
    pr, feature, score, class, adjusted_by_agent, primary_type, types, core,
    automerge: .automerge_status, labels_enabled, files
  }')
  df_metric risk "$METRIC_ROW" "${FEATURE:+artifact}"
fi
set -u

if [[ "$JSON_OUT" -eq 1 ]]; then
  printf '%s\n' "$FINAL_JSON"
else
  printf '%s\n' "$FINAL_JSON" | jq -r '
    "Risk: \(.class) (\(.score)/100) · primary=\(.primary_type) · core=\(if .core then "yes" else "no" end) · labels=\(if .labels_enabled then "on" else "shadow" end) · automerge=\(.automerge_status)"
  '
fi
