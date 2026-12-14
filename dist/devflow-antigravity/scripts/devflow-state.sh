#!/usr/bin/env bash
# devflow-state.sh — pipeline state for every skill, identical on Claude Code
# and Antigravity CLI. Replaces the jq snippets skills used to compose by hand.
# Rules and schemas: references/state-machine.md (plan.md wins over the cache).
#
# Usage (from the project root; [F] = feature: NNN, NNN_name or a path inside it):
#   devflow-state.sh check-layout          verify devflow/config.md Layout version >= 3 (exit 2 if obsolete)
#   devflow-state.sh resolve [F]          active feature NNN_name (exit 1 → ask the user)
#   devflow-state.sh status [F]           one line: statuses, next step, progress
#   devflow-state.sh drift [F]            planned files modified in git since **Verified at:** sha
#   devflow-state.sh check-shipped [F]    verify working tree matches **Shipped tree:** (exit 2 on change)
#   devflow-state.sh ac-check [F]         task.md acceptance criteria still match plan.md **AC fingerprint:** (exit 2 on change; ADR 0045)
#   devflow-state.sh lint plan [F] [--adapter A]
#                                         deterministic plan.md structure lint (exit 2 on findings)
#   devflow-state.sh waves [F] [--json]   topological slice waves from (deps: ...)
#   devflow-state.sh report [F]           report lines for run/auto: files, checks,
#                                         verification, decision flags — computed, not recalled
#   devflow-state.sh set plan|task <status> [F] [--force]
#                                         write **Status:** + merge .devflow-state.json;
#                                         refuses illegal transitions (--force: user-confirmed)
#   devflow-state.sh mark-done <path>... [--feature F]
#                                         File List entries [pending] → [done] (a whole slice in one call)
#   devflow-state.sh checkpoint [F] [--step S] [--slice S] [--decision D]... [--constraint C]... [--error E]...
#                                         append to .checkpoint.json (arrays never lose entries)
#   devflow-state.sh sync [F]             rebuild .devflow-state.json from plan.md/task.md
#   devflow-state.sh base                 base branch: origin/HEAD, else main|master|develop|next, else main
#   devflow-state.sh branch <type>/<NNN>_<name>
#                                         switch to the feature branch, creating it from
#                                         origin/<base> (HEAD when offline — the line says so)
#   devflow-state.sh run arm --orchestrator devflow.run|devflow.auto --from X --until Y [--feature F] [--iterations N]
#   devflow-state.sh run feature <NNN_name> | bump | status | disarm [--result R] [--steps S]
#   devflow-state.sh handoff write [F] --step S --next N --reason R [--body file|-]
#   devflow-state.sh handoff show [F] [--section next|read|carry]
#   devflow-state.sh handoff consume [F] [--via resume|step|session-start] | lint [F]
#   devflow-state.sh red on [--test PATH] | off | status
#                                         mark a fail-first (RED) test run: test failures while
#                                         .devflow-red is fresh (< 20 min) count as expected_fail_first
#   devflow-state.sh session-cfg <key> [default]
#                                         read key from devflow/config.md ## Sessions (P6 optional)
#   devflow-state.sh config-cmd <key> [app]
#                                         read key from devflow/config.md ## Commands (exit 1 if missing)
#   devflow-state.sh review-log [F] --reviewers R --critical N --required N --optional N [--discarded N] [--rework T] [--iteration N]
#                    [--by-reviewer "code-reviewer=5/4,security-auditor=2/2"] (blocking reported/confirmed per reviewer)
#                    [--discarded-categories "readability,scope"] (review axis of each validator discard)
#                    [--proven N] [--suspected N] (ADR 0044: correctness findings proven by a failing test / not)
#   devflow-state.sh slice-log [F] --event wave|slice|wave_fix [--wave N] [--slices S] [--slice N] [--route R] [--model M] [--result R] [--files N] [--escalations N] [--duration-ms N]
#   devflow-state.sh backprop [F] [--ac AC] [--gap CLASS]   (also re-records the AC fingerprint: backprop is how ACs change)
#   devflow-state.sh gate [F] --gate <task-review|plan-review|consistency> --verdict <lgtm|issues|pass|fail> [--findings N]
#   devflow-state.sh product-status [F] <planned|in-progress|implemented|deprecated> [--notes TEXT]
#                                         update devflow/context/product.md feature-status managed table
#   devflow-state.sh feedback [F] <note...>
#                                         record user experience feedback for the feature
#   devflow-state.sh lint plan|task [F] [--adapter A]
#                                         deterministic spec/plan structural lint + ADR link check
#
# Exit codes: 0 ok · 1 nothing resolved / not found · 2 refused (illegal
# transition, stale marker, failing verification) · 3 grader cap reached (run bump)
# jq is optional: without it markdown is still updated, JSON files are skipped.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$SCRIPT_DIR/../hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1
FEATURES_DIR="devflow/features"
STATE_FILE=".devflow-state.json"
RUN_FILE=".devflow-run.json"
HAS_JQ=""; command -v jq >/dev/null 2>&1 && HAS_JQ=1

die() { printf 'devflow-state: %s\n' "$1" >&2; exit "${2:-1}"; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

_ACTIVE_LOCK=""
_release_lock() { [ -n "$_ACTIVE_LOCK" ] && { df_unlock "$_ACTIVE_LOCK"; _ACTIVE_LOCK=""; }; }
_acquire_lock() { df_lock "$1" || die "could not acquire lock $1.lock"; _ACTIVE_LOCK="$1"; trap _release_lock EXIT; }

# ── Markdown fields ───────────────────────────────────────────────────────────
_st() { grep -m1 '^\*\*Status:\*\*' "$1" 2>/dev/null | sed 's/^\*\*Status:\*\*[[:space:]]*//; s/[[:space:]]*$//' | tr -d '\r'; }
_field() { grep -m1 "^\*\*$2:\*\*" "$1" 2>/dev/null | sed "s/^\*\*$2:\*\*[[:space:]]*//; s/[[:space:]]*<!--.*//; s/[[:space:]]*\$//" | tr -d '\r'; }
_terminal() { if [ -f "$1/plan.md" ]; then [ "$(_st "$1/plan.md")" = "pr-opened" ]; else [ "$(_st "$1/task.md")" = "done" ]; fi; }
_open() {
  _terminal "$1" && return 1
  [ "$(_st "$1/plan.md")" = "blocked" ] && return 1
  local id b
  for id in $(grep -m1 '^\*\*Blockers:\*\*' "$1/task.md" 2>/dev/null | grep -oE '[0-9]{3}'); do
    b=$(find "$FEATURES_DIR" -maxdepth 1 -type d -name "${id}_*" 2>/dev/null | sort | head -1)
    [ -n "$b" ] && ! _terminal "$b" && return 1
  done
  return 0
}

# _feature_from_arg <arg> — NNN, NNN_name or any path containing NNN_name.
_feature_from_arg() {
  local a="$1" id d
  id=$(printf '%s' "$a" | grep -oE '(^|/)[0-9]{3}(_[^/]*)?' | head -1 | sed 's#^/##')
  [ -n "$id" ] || return 1
  case "$id" in
    *_*) [ -d "$FEATURES_DIR/$id" ] && { printf '%s' "$id"; return 0; } ;;
  esac
  d=$(find "$FEATURES_DIR" -maxdepth 1 -type d -name "${id%%_*}_*" 2>/dev/null | sort | head -1)
  [ -n "$d" ] && printf '%s' "${d##*/}"
}

# resolve_feature [arg] — state-machine.md → Active feature resolution, steps 1–3.
resolve_feature() {
  local f="" d
  if [ -n "$1" ]; then
    f=$(_feature_from_arg "$1") || true
    [ -n "$f" ] && { printf '%s' "$f"; return 0; }
    return 1
  fi
  if [ -n "$HAS_JQ" ] && [ -s "$STATE_FILE" ]; then
    f=$(jq -r '.feature // .active_feature // empty' "$STATE_FILE" 2>/dev/null)
  fi
  if [ -n "$f" ] && [ -d "$FEATURES_DIR/$f" ] && ! _terminal "$FEATURES_DIR/$f"; then
    printf '%s' "$f"; return 0
  fi
  for d in $(find "$FEATURES_DIR" -maxdepth 1 -type d -name '[0-9][0-9][0-9]_*' 2>/dev/null | sort); do
    _open "$d" && { printf '%s' "${d##*/}"; return 0; }
  done
  return 1
}

need_feature() {
  FEATURE=$(resolve_feature "$1") || die "no active feature${1:+ matching '$1'} — ask the user which feature (list: ls $FEATURES_DIR)"
  FDIR="$FEATURES_DIR/$FEATURE"
}

# ── Status tables ─────────────────────────────────────────────────────────────
PLAN_STATUSES="ready implementing implemented beautified tested shipped pr-opened blocked"
TASK_STATUSES="draft clarified done"  # clarified: legacy, read-only (devflow.clarify folded into devflow.task)

next_step_for() {
  case "$1:$2" in
    plan:ready|plan:implementing) echo "devflow.implement" ;;
    plan:implemented) echo "devflow.test" ;;  # beautify is an optional step offered by devflow.implement, not a command
    plan:beautified) echo "devflow.test" ;;
    plan:tested) echo "devflow.ship" ;;
    plan:shipped) echo "devflow.pr" ;;
    plan:blocked) echo "devflow.resume" ;;
    plan:pr-opened) echo "devflow.task" ;;  # pipeline complete — next feature (state-machine.md, orientation.md)
    task:draft|task:clarified) echo "devflow.plan" ;;
    *) echo "" ;;
  esac
}

# legal <plan|task> <from> <to> — references/state-machine.md → Legal transitions.
legal() {
  local kind="$1" from="$2" to="$3"
  [ "$from" = "$to" ] && return 0
  if [ "$kind" = task ]; then
    case "$from>$to" in ">draft"|"draft>done"|"clarified>done") return 0 ;; esac
    return 1
  fi
  [ "$to" = blocked ] && [ "$from" != pr-opened ] && return 0
  [ "$from" = blocked ] && return 0
  case "$from>$to" in
    ">ready"|"ready>implementing"|"implementing>implemented"|"implemented>beautified") return 0 ;;
    "implemented>tested"|"beautified>tested"|"tested>shipped"|"shipped>pr-opened") return 0 ;;
    "implemented>implementing"|"beautified>implementing"|"tested>implementing"|"shipped>implementing") return 0 ;;
    "implemented>ready"|"beautified>ready"|"tested>ready"|"shipped>ready") return 0 ;;
  esac
  return 1
}

progress_json() {
  local plan="$1" n_done n_pending
  n_done=$(grep -cE '^###.*\[done\]' "$plan" 2>/dev/null || true)
  n_pending=$(grep -cE '^###.*\[pending\]' "$plan" 2>/dev/null || true)
  printf '{"done":%d,"pending":%d,"total":%d}' "${n_done:-0}" "${n_pending:-0}" "$(( ${n_done:-0} + ${n_pending:-0} ))"
}

next_feature_number() {
  local n
  n=$(find "$FEATURES_DIR" -maxdepth 1 -type d -name '[0-9][0-9][0-9]_*' 2>/dev/null | sed 's#.*/##' | cut -c1-3 | sort -n | tail -1)
  echo $(( 10#${n:-0} + 1 ))
}

# merge_state — refresh the derived cache for $FEATURE (keys this script owns).
merge_state() {
  [ -n "$HAS_JQ" ] || return 0
  local ps ts ns branch app prog
  ps=$(_st "$FDIR/plan.md"); ts=$(_st "$FDIR/task.md")
  if [ -n "$ps" ]; then ns=$(next_step_for plan "$ps" "$FDIR/plan.md"); else ns=$(next_step_for task "$ts"); fi
  branch=$(_field "$FDIR/task.md" Branch)
  app=$(_field "$FDIR/plan.md" App); [ -n "$app" ] || app=$(_field "$FDIR/task.md" App)
  prog='null'; [ -f "$FDIR/plan.md" ] && prog=$(progress_json "$FDIR/plan.md")
  df_json_update "$STATE_FILE" '
    . + {feature: $f, feature_path: ("devflow/features/" + $f), next_step: $n, saved_at: $at}
    | (if $ps != "" then .plan_status = $ps else del(.plan_status) end)
    | (if $ts != "" then .task_status = $ts else . end)
    | (if $br != "" then .branch = $br else . end)
    | (if $app != "" then .app = $app else . end)
    | (if $prog != null then .progress = $prog else . end)
    | ((.next_feature_number // 0) | tonumber? // 0) as $cur
    | .next_feature_number = ([$cur, $nfn] | max)
    | del(.active_feature)' \
    --arg f "$FEATURE" --arg ps "$ps" --arg ts "$ts" --arg n "$ns" --arg br "$branch" --arg app "$app" \
    --arg at "$(now)" --argjson prog "$prog" --argjson nfn "$(next_feature_number)"
}

status_line() {
  local ps ts ns prog=""
  ps=$(_st "$FDIR/plan.md"); ts=$(_st "$FDIR/task.md")
  if [ -n "$ps" ]; then ns=$(next_step_for plan "$ps" "$FDIR/plan.md"); else ns=$(next_step_for task "$ts"); fi
  if [ -f "$FDIR/plan.md" ]; then
    prog=$(progress_json "$FDIR/plan.md" | sed -E 's/.*"done":([0-9]+).*"total":([0-9]+).*/\1\/\2 files/')
  fi
  printf '%s · task: %s · plan: %s · next: %s%s\n' "$FEATURE" "${ts:-—}" "${ps:-—}" "${ns:-none (pipeline complete)}" "${prog:+ · $prog}"
}

# write_status <file> <status> — replace the first **Status:** line in place.
write_status() {
  local tmp
  grep -q '^\*\*Status:\*\*' "$1" || return 1
  tmp=$(mktemp "$1.XXXXXX") || return 1
  awk -v s="$2" '!done && /^\*\*Status:\*\*/ { print "**Status:** " s; done = 1; next } { print }' "$1" > "$tmp" && mv -f "$tmp" "$1" || { rm -f "$tmp"; return 1; }
}

# write_field_after_status <file> <key> <value> — replace **<key>:** or insert after **Status:**.
write_field_after_status() {
  local file="$1" key="$2" val="$3" tmp rc=0
  tmp=$(mktemp "$file.XXXXXX") || return 1
  if grep -q "^\*\*$key:\*\*" "$file"; then
    awk -v k="$key" -v v="$val" '!done && $0 ~ "^\\*\\*" k ":\\*\\*" { print "**" k ":** " v; done = 1; next } { print }' "$file" > "$tmp" || rc=$?
  else
    awk -v k="$key" -v v="$val" '!done && /^\*\*Status:\*\*/ { print; print "**" k ":** " v; done = 1; next } { print }' "$file" > "$tmp" || rc=$?
  fi
  if [ "$rc" -eq 0 ] && mv -f "$tmp" "$file"; then return 0; fi
  rm -f "$tmp"; return 1
}

verification_result() { _field "$FDIR/verification.md" Result | awk '{print $1}'; }

# ac_fingerprint — hash of task.md "## Acceptance Criteria" (ADR 0045). Checkbox
# state and trailing spaces are ignored: ticking an AC is not changing it.
ac_fingerprint() {
  local body
  body=$(awk '/^## Acceptance Criteria[[:space:]]*$/{on=1; next} on && /^## /{exit} on' "$FDIR/task.md" 2>/dev/null \
    | sed -E 's/^([[:space:]]*- )\[[ xX]\] /\1/; s/[[:space:]]+$//' | sed '/^$/d')
  [ -n "$body" ] || return 1
  if command -v shasum >/dev/null 2>&1; then printf '%s' "$body" | shasum -a 256 | cut -c1-12
  else printf '%s' "$body" | sha256sum | cut -c1-12; fi
}

# ac_guard <to> — refuse tested/shipped when the ACs changed since plan ready
ac_guard() {
  local rec cur
  rec=$(_field "$FDIR/plan.md" "AC fingerprint" | awk '{print $1}')
  [ -n "$rec" ] || return 0   # plans written before ADR 0045 carry none
  cur=$(ac_fingerprint) || return 0
  [ "$rec" = "$cur" ] && return 0
  die "$1 refused: task.md acceptance criteria changed since plan ready (fingerprint $rec → $cur). Run devflow.backprop (records the change) or devflow.plan --revise, then re-run devflow.test" 2
}

cmd_ac_check() {
  need_feature "${1:-}"
  local rec cur
  rec=$(_field "$FDIR/plan.md" "AC fingerprint" | awk '{print $1}')
  cur=$(ac_fingerprint) || { echo "ac-check: no ## Acceptance Criteria in $FDIR/task.md"; return 0; }
  if [ -z "$rec" ]; then echo "ac-check: no AC fingerprint in plan.md (plan predates ADR 0045) — current $cur"; return 0; fi
  if [ "$rec" = "$cur" ]; then echo "ac-check: ok ($cur)"; return 0; fi
  echo "ac-check: CHANGED — plan.md records $rec, task.md is now $cur (devflow.backprop or devflow.plan --revise)"
  return 2
}

# ── Commands ──────────────────────────────────────────────────────────────────
record_lifecycle_metric() {
  local feat="$1" kind="$2" from="$3" to="$4"
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0

  local plan="$FDIR/plan.md"
  local planned=0 touched=0 added=0 deleted=0 loc_test=0
  if [ -f "$plan" ]; then
    planned=$(grep -E '^###[[:space:]]+.*\`.*\`' "$plan" 2>/dev/null | wc -l | tr -d ' ')
  fi
  if command -v git >/dev/null 2>&1; then
    local base; base=$(base_branch 2>/dev/null || echo "")
    local base_commit=""
    if [ -n "$base" ]; then
      base_commit=$(git merge-base HEAD "origin/$base" 2>/dev/null || git merge-base HEAD "$base" 2>/dev/null || echo "")
    fi
    if [ -n "$base_commit" ]; then
      # Generated code and lockfiles are not authored LOC
      local gen=() g
      while IFS= read -r g; do gen+=("$g"); done < <(df_generated_pathspecs)
      local stat; stat=$(git diff --shortstat "$base_commit" HEAD -- . "${gen[@]}" 2>/dev/null || echo "")
      if [ -n "$stat" ]; then
        touched=$(printf '%s' "$stat" | grep -oE '[0-9]+ file' | awk '{print $1}')
        added=$(printf '%s' "$stat" | grep -oE '[0-9]+ insertion' | awk '{print $1}')
        deleted=$(printf '%s' "$stat" | grep -oE '[0-9]+ deletion' | awk '{print $1}')
      fi
      local test_stat; test_stat=$(git diff --shortstat "$base_commit" HEAD -- '*test*' '*spec*' "${gen[@]}" 2>/dev/null || echo "")
      if [ -n "$test_stat" ]; then
        loc_test=$(printf '%s' "$test_stat" | grep -oE '[0-9]+ insertion' | awk '{print $1}')
      fi
    fi
  fi
  local event="status_change"
  if [ "$to" = "pr-opened" ] || { [ "$kind" = "task" ] && [ "$to" = "done" ]; }; then
    event="complete"
  fi
  local row; row=$(jq -cn \
    --arg ts "$(now)" \
    --arg feat "$feat" \
    --arg kind "$kind" \
    --arg from "$from" \
    --arg to "$to" \
    --arg event "$event" \
    --argjson planned "${planned:-0}" \
    --argjson touched "${touched:-0}" \
    --argjson loc_added "${added:-0}" \
    --argjson loc_deleted "${deleted:-0}" \
    --argjson loc_test_added "${loc_test:-0}" \
    '{ts: $ts, feature: $feat, kind: $kind, from: $from, to: $to, event: $event,
      planned_files: (if $planned > 0 then $planned else null end),
      touched_files: (if $touched > 0 then $touched else null end),
      loc_added: (if $loc_added > 0 then $loc_added else null end),
      loc_deleted: (if $loc_deleted > 0 then $loc_deleted else null end),
      loc_test_added: (if $loc_test_added > 0 then $loc_test_added else null end)}
     | with_entries(select(.value != "" and .value != null))' 2>/dev/null) || true
  [ -n "$row" ] && df_metric features "$row" artifact
}

record_verification_metric() {
  local feat="$1" ver="$FDIR/verification.md"
  [ -f "$ver" ] || return 0
  [ -n "$HAS_JQ" ] || return 0
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local pass partial fail total res levels attempt row
  pass=$(grep -cE '\|[[:space:]]*PASS[[:space:]]*\|[[:space:]]*$' "$ver" 2>/dev/null || true)
  partial=$(grep -cE '\|[[:space:]]*PARTIAL[[:space:]]*\|[[:space:]]*$' "$ver" 2>/dev/null || true)
  fail=$(grep -cE '\|[[:space:]]*FAIL[[:space:]]*\|[[:space:]]*$' "$ver" 2>/dev/null || true)
  pass=${pass:-0}; partial=${partial:-0}; fail=${fail:-0}
  total=$((pass + partial + fail))
  res=$(verification_result)
  levels=$(grep -oE 'L[1-4][ab]?' "$ver" 2>/dev/null | sort -u | paste -sd, - || true)
  [ -n "$levels" ] || levels="L1,L2,L3"
  attempt=1
  if [ -f "$DF_METRICS_DIR/verifications.jsonl" ]; then
    local prev
    prev=$(jq -s --arg f "$feat" 'map(select(.feature == $f)) | length' "$DF_METRICS_DIR/verifications.jsonl" 2>/dev/null || echo 0)
    attempt=$(( ${prev:-0} + 1 ))
  fi
  row=$(jq -cn \
    --arg ts "$(now)" --arg feat "$feat" --arg res "$res" --arg levels "$levels" \
    --argjson total "$total" --argjson pass "$pass" --argjson partial "$partial" --argjson fail "$fail" \
    --argjson attempt "$attempt" \
    '{ts:$ts, feature:$feat, result:$res, ac_total:$total, pass:$pass, partial:$partial, fail:$fail,
      levels_run:($levels | split(",")), attempt:$attempt}
     | with_entries(select(.value != "" and .value != null))' 2>/dev/null) || true
  [ -n "$row" ] && df_metric verifications "$row" artifact
}

cmd_review_log() {
  local feat="" reviewers="" crit=0 req=0 opt=0 disc=0 rework="none" iter=1 byrev="" disc_cats="" proven="" suspected=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --reviewers) reviewers="$2"; shift 2 ;;
      --by-reviewer) byrev="$2"; shift 2 ;;
      --discarded-categories) disc_cats="$2"; shift 2 ;;
      --proven) proven="$2"; shift 2 ;;
      --suspected) suspected="$2"; shift 2 ;;
      --critical) crit="$2"; shift 2 ;;
      --required) req="$2"; shift 2 ;;
      --optional) opt="$2"; shift 2 ;;
      --discarded) disc="$2"; shift 2 ;;
      --rework) rework="$2"; shift 2 ;;
      --iteration) iter="$2"; shift 2 ;;
      *) feat="$1"; shift ;;
    esac
  done
  need_feature "$feat"
  [ -n "$HAS_JQ" ] || { echo "review-log skipped: jq not installed"; return 0; }
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local row
  row=$(jq -cn \
    --arg ts "$(now)" --arg feat "$FEATURE" --arg revs "$reviewers" --arg rw "$rework" \
    --argjson crit "${crit:-0}" --argjson req "${req:-0}" --argjson opt "${opt:-0}" \
    --argjson disc "${disc:-0}" --argjson iter "${iter:-1}" --arg byrev "$byrev" --arg dcats "$disc_cats" --arg proven "$proven" --arg susp "$suspected" \
    '{ts:$ts, feature:$feat,
      reviewers:(if $revs == "" then [] else ($revs | split(",")) end),
      critical:$crit, required:$req, optional:$opt, discarded_by_validator:$disc,
      rework_target:$rw, iteration:$iter}
     + (if $byrev == "" then {} else {by_reviewer: ($byrev | split(",") | map(select(test("^[^=]+=[0-9]+/[0-9]+$"))
          | capture("^(?<r>[^=]+)=(?<rep>[0-9]+)/(?<conf>[0-9]+)$")
          | {key: .r, value: {reported: (.rep | tonumber), confirmed: (.conf | tonumber)}}) | from_entries)} end)
     + (if $dcats == "" then {} else {discarded_categories: ($dcats | split(",") | map(gsub("^ +| +$"; "")) | map(select(. != "")))} end)
     + (if $proven == "" then {} else {proven: ($proven | tonumber? // 0)} end)
     + (if $susp == "" then {} else {suspected: ($susp | tonumber? // 0)} end)' 2>/dev/null) || true
  [ -n "$row" ] && df_metric reviews "$row" artifact
  echo "review logged for $FEATURE (critical:$crit required:$req optional:$opt discarded:$disc rework:$rework)"
}

cmd_slice_log() {
  local feat="" ev="" wave="" slices="" slice="" route="" model="" res="" files=0 esc=0 dur=0 attr=0 unattr=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --event) ev="$2"; shift 2 ;;
      --wave) wave="$2"; shift 2 ;;
      --slices) slices="$2"; shift 2 ;;
      --slice) slice="$2"; shift 2 ;;
      --route) route="$2"; shift 2 ;;
      --model) model="$2"; shift 2 ;;
      --result) res="$2"; shift 2 ;;
      --files) files="$2"; shift 2 ;;
      --escalations) esc="$2"; shift 2 ;;
      --duration-ms) dur="$2"; shift 2 ;;
      --attributed) attr="$2"; shift 2 ;;
      --unattributed) unattr="$2"; shift 2 ;;
      *) feat="$1"; shift ;;
    esac
  done
  case "$ev" in wave|slice|wave_fix) ;; *) die "usage: slice-log [feature] --event wave|slice|wave_fix ..." 2 ;; esac
  need_feature "$feat"
  [ -n "$HAS_JQ" ] || { echo "slice-log skipped: jq not installed"; return 0; }
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local row
  row=$(jq -cn \
    --arg ts "$(now)" --arg feat "$FEATURE" --arg ev "implement.$ev" \
    --arg wave "$wave" --arg slices "$slices" --arg slice "$slice" \
    --arg route "$route" --arg model "$model" --arg res "$res" \
    --argjson files "${files:-0}" --argjson esc "${esc:-0}" --argjson dur "${dur:-0}" \
    --argjson attr "${attr:-0}" --argjson unattr "${unattr:-0}" \
    '{ts:$ts, feature:$feat, event:$ev,
      wave:(if $wave=="" then null else ($wave|tonumber? // $wave) end),
      slices:(if $slices=="" then null else ($slices|split(",")) end),
      slice:(if $slice=="" then null else ($slice|tonumber? // $slice) end),
      route:(if $route=="" then null else $route end),
      model:(if $model=="" then null else $model end),
      result:(if $res=="" then null else $res end),
      files:(if $ev=="implement.slice" then $files else null end),
      escalations:(if $ev=="implement.slice" then $esc else null end),
      attributed:(if $ev=="implement.wave_fix" then $attr else null end),
      unattributed:(if $ev=="implement.wave_fix" then $unattr else null end),
      duration_ms:$dur} | with_entries(select(.value != null))' 2>/dev/null) || true
  [ -n "$row" ] && df_metric slices "$row" artifact
  echo "slice-log recorded: implement.$ev ($FEATURE)"
}

cmd_backprop() {
  local feat="" ac="" gap=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --ac) ac="$2"; shift 2 ;;
      --gap) gap="$2"; shift 2 ;;
      *) feat="$1"; shift ;;
    esac
  done
  need_feature "$feat"
  # backprop is the sanctioned way ACs change: re-record the fingerprint
  if [ -f "$FDIR/plan.md" ] && _field "$FDIR/plan.md" "AC fingerprint" | grep -q .; then
    local acfp; acfp=$(ac_fingerprint) && write_field_after_status "$FDIR/plan.md" "AC fingerprint" "$acfp"
  fi
  [ -n "$HAS_JQ" ] || { echo "backprop log skipped: jq not installed"; return 0; }
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local row
  row=$(jq -cn --arg ts "$(now)" --arg feat "$FEATURE" --arg ac "$ac" --arg gap "$gap" \
    '{ts:$ts, feature:$feat, event:"backprop", ac_id:$ac, gap:$gap}
     | with_entries(select(.value != "" and .value != null))' 2>/dev/null) || true
  [ -n "$row" ] && df_metric features "$row" artifact
  echo "backprop recorded for $FEATURE${ac:+ ($ac)}"
}

cmd_gate() {
  local feat="" gate="" verdict="" findings=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --gate) gate="$2"; shift 2 ;;
      --verdict) verdict="$2"; shift 2 ;;
      --findings) findings="$2"; shift 2 ;;
      *) feat="$1"; shift ;;
    esac
  done
  [ -n "$gate" ] && [ -n "$verdict" ] || die "usage: gate [feature] --gate <task-review|plan-review|consistency> --verdict <lgtm|issues|pass|fail> [--findings N]" 2
  need_feature "$feat"
  [ -n "$HAS_JQ" ] || { echo "gate log skipped: jq not installed"; return 0; }
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local row
  row=$(jq -cn --arg ts "$(now)" --arg feat "$FEATURE" --arg g "$gate" --arg v "$verdict" --argjson fn "${findings:-0}" \
    '{ts:$ts, feature:$feat, event:"gate", gate:$g, verdict:$v, findings:$fn}' 2>/dev/null) || true
  [ -n "$row" ] && df_metric features "$row" artifact
  echo "gate recorded: $gate ($verdict, findings: $findings)"
}

cmd_feedback() {
  local feat=""
  if [ $# -ge 2 ] && [[ "$1" =~ ^[0-9]{3} ]]; then
    feat="$1"
    shift
  else
    feat=$(resolve_feature "" 2>/dev/null || echo "")
  fi
  local note="$*"
  [ -n "$note" ] || die "usage: feedback [feature] <note...>"
  command -v df_metric >/dev/null 2>&1 || return 0
  df_metrics_dir >/dev/null 2>&1 || return 0
  local row; row=$(jq -cn \
    --arg ts "$(now)" \
    --arg feat "$feat" \
    --arg feedback "$note" \
    '{ts: $ts, feature: $feat, feedback: $feedback}
     | with_entries(select(.value != "" and .value != null))' 2>/dev/null) || true
  [ -n "$row" ] && df_metric feedback "$row" artifact
  echo "feedback recorded for ${feat:-workspace}"
}

cmd_set() {
  local kind="$1" to="$2" arg="" force="" file from
  shift 2 || die "usage: set plan|task <status> [feature] [--force]"
  for a in "$@"; do case "$a" in --force) force=1 ;; *) arg="$a" ;; esac; done
  case "$kind" in
    plan) file=plan.md; case " $PLAN_STATUSES " in *" $to "*) ;; *) die "unknown plan status '$to' (valid: $PLAN_STATUSES)" 2 ;; esac ;;
    task) file=task.md; case " $TASK_STATUSES " in *" $to "*) ;; *) die "unknown task status '$to' (valid: $TASK_STATUSES)" 2 ;; esac ;;
    *) die "usage: set plan|task <status> [feature] [--force]" ;;
  esac
  need_feature "$arg"
  _acquire_lock "$FDIR/.state"
  [ -f "$FDIR/$file" ] || die "$FDIR/$file not found"
  from=$(_st "$FDIR/$file")
  if [ -z "$force" ] && ! legal "$kind" "$from" "$to"; then
    die "$kind.md: '$from' → '$to' is not a legal transition (references/state-machine.md). Use --force only for a user-confirmed reset." 2
  fi
  local cur_tree="" vtree=""
  if [ "$kind" = plan ] && [ -z "$force" ] && { [ "$to" = tested ] || [ "$to" = shipped ]; }; then
    ac_guard "$to"
  fi
  if [ "$kind" = plan ] && { [ "$to" = tested ] || [ "$to" = shipped ]; }; then
    [ -f "$FDIR/verification.md" ] || die "$to needs $FDIR/verification.md (devflow.test Step 6b)" 2
    [ "$(verification_result)" != FAIL ] || die "$to refused: verification.md Result is FAIL" 2
    if git rev-parse --git-dir >/dev/null 2>&1; then
      cur_tree=$(bash "$SCRIPT_DIR/verify-stamp.sh" tree 2>/dev/null) || die "$to refused: could not compute tree hash" 2
      vtree=$(_field "$FDIR/verification.md" Tree | awk '{print $1}')
      [ -n "$vtree" ] || die "$to refused: verification.md missing **Tree:** header (re-run devflow.test Step 6b)" 2
      [ "$vtree" = "$cur_tree" ] || die "verification.md was produced on tree $vtree, working tree is now $cur_tree — run devflow.test (or --changed <files>)" 2
    fi
  fi
  write_status "$FDIR/$file" "$to" || die "could not write $FDIR/$file"
  if [ "$kind" = plan ] && [ "$to" = shipped ]; then
    write_field_after_status "$FDIR/$file" "Shipped tree" "${cur_tree:-n/a}" || die "could not write Shipped tree to $FDIR/$file"
  fi
  # plan ready (first plan or --revise) records the ACs it was planned against
  if [ "$kind" = plan ] && [ "$to" = ready ]; then
    local acfp; acfp=$(ac_fingerprint) && write_field_after_status "$FDIR/$file" "AC fingerprint" "$acfp"
  fi
  merge_state
  # Same status → no lifecycle row: a re-run (or a feature resolved by
  # fallback) must not stamp another feature's diff as a completion
  [ "$from" = "$to" ] || record_lifecycle_metric "$FEATURE" "$kind" "$from" "$to"
  if [ "$kind" = plan ] && [ "$to" = tested ] && [ "$from" != "$to" ]; then
    record_verification_metric "$FEATURE"
  fi
  # Feature closed: its slice stamps (test:slice1…) would only clutter the next packet
  if [ "$kind" = plan ] && [ "$to" = pr-opened ]; then
    bash "$SCRIPT_DIR/verify-stamp.sh" prune >/dev/null 2>&1 || true
  fi
  printf '%s: %s → %s · ' "$file" "${from:-—}" "$to"
  status_line
  _release_lock
}

cmd_mark_done() {
  local paths=() feat="" path entry tmp done_list="" already=""
  while [ $# -gt 0 ]; do
    case "$1" in --feature) feat="$2"; shift 2 ;; *) paths+=("$1"); shift ;; esac
  done
  [ ${#paths[@]} -gt 0 ] || die "usage: mark-done <path>... [--feature F]"
  need_feature "$feat"
  _acquire_lock "$FDIR/.state"
  local plan="$FDIR/plan.md"
  [ -f "$plan" ] || die "$plan not found"
  # Check every path first: one unknown path → nothing is written
  for path in "${paths[@]}"; do
    entry=$(grep -E '^###' "$plan" | grep -F "\`$path\`")
    case "$entry" in
      *"[pending]"*|*"[done]"*) ;;
      *) die "no File List entry for \`$path\` in $plan" ;;
    esac
  done
  tmp=$(mktemp "$plan.XXXXXX") || die "mktemp failed"
  cp "$plan" "$tmp"
  for path in "${paths[@]}"; do
    if grep -E '^###' "$tmp" | grep -F "\`$path\`" | grep -q '\[pending\]'; then
      awk -v p="\`$path\`" '/^###/ && index($0, p) && /\[pending\]/ { sub(/\[pending\]/, "[done]") } { print }' "$tmp" > "$tmp.n" && mv -f "$tmp.n" "$tmp"
      done_list="$done_list $path"
    else
      already="$already $path"
    fi
  done
  mv -f "$tmp" "$plan" || { rm -f "$tmp"; die "could not write $plan"; }
  merge_state
  [ -n "$already" ] && echo "already [done]:$already"
  [ -n "$done_list" ] && { printf '[done]%s · ' "$done_list"; status_line; }
  _release_lock
  return 0
}

cmd_checkpoint() {
  local arg="" step="" slice="" dec=() con=() err=()
  while [ $# -gt 0 ]; do
    case "$1" in
      --step) step="$2"; shift 2 ;;
      --slice) slice="$2"; shift 2 ;;
      --decision) dec+=("$2"); shift 2 ;;
      --constraint) con+=("$2"); shift 2 ;;
      --error) err+=("$2"); shift 2 ;;
      *) arg="$1"; shift ;;
    esac
  done
  need_feature "$arg"
  _acquire_lock "$FDIR/.state"
  [ -n "$HAS_JQ" ] || { _release_lock; echo "checkpoint skipped: jq not installed"; return 0; }
  local to_json='$ARGS.positional'
  df_json_update "$FDIR/.checkpoint.json" '
    (if $step != "" then .step = $step else . end)
    | (if $slice != "" then .slice = $slice else . end)
    | .decisions = ((.decisions // []) as $a | $a + ($dec - $a))
    | .constraints = ((.constraints // []) as $a | $a + ($con - $a))
    | .errors_tried = ((.errors_tried // []) as $a | $a + ($err - $a))
    | .updated_at = $at' \
    --arg step "$step" --arg slice "$slice" --arg at "$(now)" \
    --argjson dec "$(jq -n "$to_json" --args ${dec[@]+"${dec[@]}"})" \
    --argjson con "$(jq -n "$to_json" --args ${con[@]+"${con[@]}"})" \
    --argjson err "$(jq -n "$to_json" --args ${err[@]+"${err[@]}"})"
  jq -r '"checkpoint: \(.step // "—") · \(.slice // "—") · \(.decisions | length) decisions · \(.constraints | length) constraints · \(.errors_tried | length) errors tried"' "$FDIR/.checkpoint.json"
  _release_lock
}

# count_items <file> <heading> — "- " bullets under "## <heading>".
count_items() {
  awk -v h="## $2" '$0 == h || index($0, h " ") == 1 { on = 1; next } on && /^## / { exit } on && /^- / { n++ } END { print n + 0 }' "$1" 2>/dev/null
}

cmd_drift() {
  need_feature "$1"
  local plan="$FDIR/plan.md" raw sha paths changed p
  [ -f "$plan" ] || die "$plan not found"
  raw=$(_field "$plan" "Verified at")
  sha=$(printf '%s' "$raw" | awk '{print $1}')
  if [ -z "$sha" ] || ! git rev-parse --verify --quiet "$sha^{commit}" >/dev/null 2>&1; then
    echo "drift: no pinned commit in $plan"
    return 0
  fi
  paths=()
  while IFS= read -r p; do
    [ -n "$p" ] && paths+=("$p")
  done < <(grep -E '^###[[:space:]]+.*`[^`]+`' "$plan" 2>/dev/null | sed -E 's/^###[^`]*`([^`]+)`.*/\1/')
  if [ ${#paths[@]} -eq 0 ]; then
    echo "drift: clean ($sha..HEAD)"
    return 0
  fi
  changed=$(git diff --name-only "$sha"..HEAD -- "${paths[@]}" 2>/dev/null || true)
  if [ -z "$changed" ]; then
    echo "drift: clean ($sha..HEAD)"
  else
    printf 'drift: %d planned file(s) changed since %s: %s\n' \
      "$(printf '%s\n' "$changed" | grep -c .)" "$sha" "$(printf '%s' "$changed" | paste -sd, -)"
  fi
}

cmd_check_shipped() {
  need_feature "$1"
  local plan="$FDIR/plan.md" stree cur_tree
  [ -f "$plan" ] || die "$plan not found"
  if ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo "shipped tree: n/a (non-git)"
    return 0
  fi
  stree=$(_field "$plan" "Shipped tree" | awk '{print $1}')
  [ -n "$stree" ] || die "$plan missing **Shipped tree:** — run devflow.ship Step 5 (or devflow.hotfix Step 3)" 2
  cur_tree=$(bash "$SCRIPT_DIR/verify-stamp.sh" tree 2>/dev/null) || die "could not compute tree hash" 2
  if [ "$stree" != "$cur_tree" ]; then
    die "code changed after the ship gate — re-run test + ship (--since $stree keeps it a delta review)" 2
  fi
  echo "shipped tree: clean ($stree)"
}

_resolve_adapter_for_plan() {
  local plan="$1" cfg="devflow/config.md" app ad
  [ -f "$cfg" ] || return 0
  if grep -q '^## Apps' "$cfg"; then
    app=$(_field "$plan" "App" | tr -d ' `')
    [ -n "$app" ] || return 0
    ad=$(awk -F'|' -v a="$app" '
      /^## Apps/ { on=1; next }
      on && /^## / { exit }
      on && /^\|/ {
        c1=$2; gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", c1)
        if (c1 == a) { c3=$4; gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", c3); print c3; exit }
      }' "$cfg")
  else
    ad=$(_field "$cfg" "Adapter" | tr -d ' `')
  fi
  case "$ad" in ""|"["*) return 0 ;; esac
  printf '%s' "$ad"
}

_adapter_test_targets() {
  local test_md="$SCRIPT_DIR/../adapters/$1/steps/test.md"
  [ -f "$test_md" ] || return 0
  awk '
    /^```bash/ { on=1; next }
    /^```/ { on=0; next }
    on && !/^[[:space:]]*#/ && NF {
      gsub(/^[[:space:]]+/, "")
      n = split($0, w, /[[:space:]]+/)
      if (n >= 3 && (w[2] == "run" || w[2] == "exec")) print w[1] " " w[2] " " w[3]
      else if (n >= 2 && w[2] !~ /^-/) print w[1] " " w[2]
      else print w[1]
    }
  ' "$test_md" | sort -u
  grep -oiE '(^|[^[:alnum:]_])(playwright|maestro|vitest|jest)([^[:alnum:]_]|$)' "$test_md" 2>/dev/null | sed -E 's/^[^[:alnum:]]+//; s/[^[:alnum:]]+$//' | tr '[:upper:]' '[:lower:]' | sort -u || true
}

# _lint_adr_refs <file> — emit lint errors for ADR-NNN references missing in devflow/adr/ or Superseded/Deprecated.
_lint_adr_refs() {
  local target_file="$1" adr_dir="devflow/adr"
  [ -f "$target_file" ] || return 0
  local hits ln adr_id num matches f st_line
  hits=$(awk '
    BEGIN { in_fence = 0; in_comment = 0 }
    {
      clean = $0
      if (in_comment) {
        if (index(clean, "-->") > 0) { sub(/.*-->/, "", clean); in_comment = 0 }
        else clean = ""
      }
      while (match(clean, /<!--.*-->/)) {
        clean = substr(clean, 1, RSTART - 1) substr(clean, RSTART + RLENGTH)
      }
      if (index(clean, "<!--") > 0) { sub(/<!--.*/, "", clean); in_comment = 1 }
      if (clean ~ /^[[:space:]]*```/) { in_fence = !in_fence; clean = "" }
      if (in_fence || clean == "") next
      tmp = clean
      while (match(tmp, /ADR-[0-9]{3,}/)) {
        id = substr(tmp, RSTART, RLENGTH)
        print NR ":" id
        tmp = substr(tmp, RSTART + RLENGTH)
      }
    }
  ' "$target_file")
  [ -n "$hits" ] || return 0
  while IFS=: read -r ln adr_id; do
    [ -n "$adr_id" ] || continue
    num="${adr_id#ADR-}"
    matches=""
    if [ -d "$adr_dir" ]; then
      for f in "$adr_dir/ADR-${num}.md" "$adr_dir/ADR-${num}-"*.md; do
        [ -f "$f" ] && { matches="$f"; break; }
      done
    fi
    if [ -z "$matches" ]; then
      printf '%s:%s: references unknown %s (no devflow/adr/ADR-%s*.md found)\n' "$target_file" "$ln" "$adr_id" "$num"
      continue
    fi
    st_line=$(awk '
      /^\*\*Status:\*\*|^- \*\*Status:\*\*/ {
        s = $0
        sub(/.*\*\*Status:\*\*[[:space:]]*/, "", s)
        sub(/<!--.*/, "", s)
        gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, "", s)
        print s
        exit
      }
    ' "$matches")
    case "$(printf '%s' "$st_line" | tr '[:upper:]' '[:lower:]')" in
      superseded*|deprecated*)
        printf '%s:%s: references %s which has Status "%s"\n' "$target_file" "$ln" "$adr_id" "$st_line"
        ;;
    esac
  done <<< "$hits"
}

cmd_lint() {
  local kind="$1" feat="" adapter=""
  shift || die "usage: lint plan|task [feature] [--adapter stack]"
  [ "$kind" = "plan" ] || [ "$kind" = "task" ] || die "usage: lint plan|task [feature] [--adapter stack]"
  while [ $# -gt 0 ]; do
    case "$1" in
      --adapter) adapter="$2"; shift 2 ;;
      *) feat="$1"; shift ;;
    esac
  done
  need_feature "$feat"
  if [ "$kind" = "task" ]; then
    local task="$FDIR/task.md"
    [ -f "$task" ] || die "$task not found"
    local t_findings=""
    t_findings=$(_lint_adr_refs "$task")
    if [ -n "$t_findings" ]; then
      printf '%s\n' "$t_findings"
      exit 2
    fi
    echo "lint: ok ($task)"
    return 0
  fi
  local plan="$FDIR/plan.md"
  [ -f "$plan" ] || die "$plan not found"
  [ -n "$adapter" ] || adapter=$(_resolve_adapter_for_plan "$plan")
  local targets=""
  if [ -n "$adapter" ] && [ -f "$SCRIPT_DIR/../adapters/$adapter/steps/test.md" ]; then
    targets=$(_adapter_test_targets "$adapter" | tr '[:upper:]' '[:lower:]' | paste -sd '|' -)
  fi
  local findings
  findings=$(awk -v fname="$plan" -v adapter="$adapter" -v targets="$targets" '
    BEGIN {
      has_status = 0; has_trace = 0; has_fl = 0; fl_line = 1; fl_count = 0
      sec = ""; in_comment = 0; in_fence = 0; cur_slice = 0; total_slices = 0
      nt = split(targets, tarr, /\|/)
    }
    function add_err(ln, msg) { errs = errs fname ":" ln ": " msg "\n" }
    {
      line = $0
      if (line ~ /^\*\*Status:\*\*/) has_status = 1
      if (line ~ /^## /) {
        sec = substr(line, 4); sub(/[[:space:]]*$/, "", sec)
        if (sec == "Traceability") has_trace = 1
        if (sec == "File List") { has_fl = 1; fl_line = NR }
        if (sec != "File List") cur_slice = 0
      }

      clean = line
      if (in_comment) {
        if (index(clean, "-->") > 0) { sub(/.*-->/, "", clean); in_comment = 0 }
        else clean = ""
      }
      while (match(clean, /<!--.*-->/)) {
        clean = substr(clean, 1, RSTART - 1) substr(clean, RSTART + RLENGTH)
      }
      if (index(clean, "<!--") > 0) { sub(/<!--.*/, "", clean); in_comment = 1 }
      if (clean ~ /^[[:space:]]*```/) { in_fence = !in_fence; clean = "" }

      if (!in_fence && clean != "" && (sec == "Overview" || sec == "Architecture decisions" || sec == "Risks and mitigations" || sec == "Open questions" || sec == "Traceability" || sec == "Test plan" || sec == "File List" || sec == "Decision flags" || sec == "Implementation checkpoints" || sec == "Edge Cases & Error Handling")) {
        if (clean ~ /(^|[^[:alnum:]_])(TODO|TBD|[Pp]laceholder)([^[:alnum:]_]|$)|\{\{/) {
          add_err(NR, "placeholder or unresolved template marker in " sec)
        }
      }

      if (sec == "File List") {
        if (line ~ /^\*\*Slice[[:space:]]+/) {
          total_slices++
          cur_slice = total_slices
          if (match(line, /^\*\*Slice[[:space:]]+[0-9]+/)) {
            sid = substr(line, RSTART + 8, RLENGTH - 8) + 0
          } else {
            sid = total_slices
          }
          slice_order[total_slices] = sid
          slice_exists[sid] = 1
          slice_line[cur_slice] = NR
          slice_line_by_id[sid] = NR
          slice_text[cur_slice] = ""
          if (match(line, /\(deps:[[:space:]]*[^)]*\)/)) {
            has_deps[sid] = 1
            raw_d = substr(line, RSTART + 6, RLENGTH - 7)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", raw_d)
            if (tolower(raw_d) != "none" && raw_d != "-" && raw_d != "") {
              # extract numeric slice IDs from raw_d
              tmp_d = raw_d
              while (match(tmp_d, /[0-9]+/)) {
                d_id = substr(tmp_d, RSTART, RLENGTH) + 0
                if (!((sid SUBSEP d_id) in sdep_seen)) {
                  sdep_seen[sid, d_id] = 1
                  sdep_cnt[sid]++
                  sdeps[sid, sdep_cnt[sid]] = d_id
                }
                tmp_d = substr(tmp_d, RSTART + RLENGTH)
              }
            }
          } else {
            has_deps[sid] = 0
          }
        }
        if (cur_slice > 0) slice_text[cur_slice] = slice_text[cur_slice] "\n" tolower(line)
        if (line ~ /^###/) {
          fl_count++
          if (match(line, /`[^`]+`/)) {
            p = substr(line, RSTART + 1, RLENGTH - 2)
            fl_paths[p] = 1
            if (cur_slice > 0) {
              csid = slice_order[cur_slice]
              if (!((csid SUBSEP p) in slice_file_line)) {
                slice_file_line[csid, p] = NR
                slice_file_cnt[csid]++
                slice_file_list[csid, slice_file_cnt[csid]] = p
              }
            }
          } else {
            add_err(NR, "File List entry missing backticked path")
          }
          if (index(line, "[pending]") == 0 && index(line, "[done]") == 0) {
            add_err(NR, "File List entry missing [pending] or [done] marker")
          }
        }
      }

      if (sec == "Implementation checkpoints") {
        ckpt_text = ckpt_text "\n" tolower(line)
      }

      if (sec == "Traceability" && line ~ /^\|/) {
        if (line ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) next
        if (line ~ /Use Case|Subtask|Acceptance criteria|File\(s\)/) next
        if (index(line, "[wont]") > 0 || index(line, "[retired]") > 0) next
        tr_rows++
        tr_line[tr_rows] = NR
        nc = split(line, cols, /\|/)
        cell = (nc >= 2 && cols[nc] ~ /^[[:space:]]*$/) ? cols[nc - 1] : cols[nc]
        tr_cell[tr_rows] = cell
      }
    }
    END {
      if (!has_status) add_err(1, "missing required **Status:** field")
      if (!has_trace) add_err(1, "missing required ## Traceability heading")
      if (!has_fl) add_err(1, "missing required ## File List heading")
      if (has_fl && fl_count == 0) add_err(fl_line, "## File List has no ### entries")
      for (i = 1; i <= tr_rows; i++) {
        matched = 0
        for (p in fl_paths) {
          if (index(tr_cell[i], p) > 0) { matched = 1; break }
        }
        if (!matched) add_err(tr_line[i], "Traceability row maps to no File List path")
      }
      if (targets != "" && total_slices > 0) {
        for (s = 1; s <= total_slices; s++) {
          ok_t = 0
          for (k = 1; k <= nt; k++) {
            if (tarr[k] != "" && index(slice_text[s], tarr[k]) > 0) { ok_t = 1; break }
          }
          if (!ok_t && ckpt_text != "") {
            # Also check checkpoint lines mentioning "slice <s>"
            nck = split(ckpt_text, ck_lines, "\n")
            for (ci = 1; ci <= nck; ci++) {
              if (index(ck_lines[ci], "slice " s) > 0) {
                for (k = 1; k <= nt; k++) {
                  if (tarr[k] != "" && index(ck_lines[ci], tarr[k]) > 0) { ok_t = 1; break }
                }
              }
              if (ok_t) break
            }
          }
          if (!ok_t) add_err(slice_line[s], "Slice " s " names no verification target from adapters/" adapter "/steps/test.md")
        }
      }
      if (total_slices > 0) {
        # Default omitted deps: to sequential chain (previous slice)
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          if (!has_deps[sid] && i > 1) {
            prev = slice_order[i - 1]
            sdep_cnt[sid] = 1
            sdeps[sid, 1] = prev
          }
        }
        # Validate dep targets and compute waves + transitive ancestor closure
        dag_err = 0
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          for (j = 1; j <= sdep_cnt[sid]; j++) {
            d_id = sdeps[sid, j]
            if (d_id == sid) {
              add_err(slice_line_by_id[sid], "Slice " sid " depends on itself")
              dag_err = 1
            } else if (!(d_id in slice_exists)) {
              add_err(slice_line_by_id[sid], "Slice " sid " depends on unknown Slice " d_id)
              dag_err = 1
            }
          }
        }
        if (!dag_err) {
          for (pass = 1; pass <= total_slices; pass++) {
            for (i = 1; i <= total_slices; i++) {
              sid = slice_order[i]
              if (sid in swave) continue
              if ((sdep_cnt[sid] + 0) == 0) { swave[sid] = 1; continue }
              all_ok = 1; max_w = 0
              for (j = 1; j <= sdep_cnt[sid]; j++) {
                d_id = sdeps[sid, j]
                if (!(d_id in swave)) { all_ok = 0; break }
                if (swave[d_id] > max_w) max_w = swave[d_id]
              }
              if (all_ok) swave[sid] = max_w + 1
            }
          }
          for (i = 1; i <= total_slices; i++) {
            sid = slice_order[i]
            if (!(sid in swave)) {
              add_err(slice_line_by_id[sid], "cyclic slice dependency involving Slice " sid)
              dag_err = 1
            }
          }
        }
        if (!dag_err) {
          # Transitive closure: anc[u, v] = 1 if u is an ancestor of v
          for (i = 1; i <= total_slices; i++) {
            sid = slice_order[i]
            for (j = 1; j <= sdep_cnt[sid]; j++) anc[sdeps[sid, j], sid] = 1
          }
          for (k = 1; k <= total_slices; k++) {
            sk = slice_order[k]
            for (i = 1; i <= total_slices; i++) {
              si = slice_order[i]
              if (!((si SUBSEP sk) in anc)) continue
              for (j = 1; j <= total_slices; j++) {
                sj = slice_order[j]
                if ((sk SUBSEP sj) in anc) anc[si, sj] = 1
              }
            }
          }
          # Disjointness check: non-ancestor slices must not share any File List path
          for (i = 1; i <= total_slices; i++) {
            sa = slice_order[i]
            for (j = i + 1; j <= total_slices; j++) {
              sb = slice_order[j]
              if (((sa SUBSEP sb) in anc) || ((sb SUBSEP sa) in anc)) continue
              for (fi = 1; fi <= (slice_file_cnt[sa] + 0); fi++) {
                fp = slice_file_list[sa, fi]
                if ((sb SUBSEP fp) in slice_file_line) {
                  add_err(slice_file_line[sb, fp], "parallel slices " sa " and " sb " share file `" fp "` (move to shared Slice 1 or a slice depending on both)")
                }
              }
            }
          }
        }
      }
      printf "%s", errs
    }
  ' "$plan")
  local adr_findings=""
  adr_findings=$(_lint_adr_refs "$plan")
  if [ -f "$FDIR/task.md" ]; then
    local tf; tf=$(_lint_adr_refs "$FDIR/task.md")
    [ -n "$tf" ] && adr_findings="${adr_findings:+$adr_findings$'\n'}$tf"
  fi
  if [ -n "$adr_findings" ]; then
    findings="${findings:+$findings$'\n'}$adr_findings"
  fi
  if [ -n "$findings" ]; then
    printf '%s\n' "$findings"
    exit 2
  fi
  echo "lint: ok ($plan)"
}

cmd_waves() {
  local feat="" json_mode=""
  while [ $# -gt 0 ]; do
    case "$1" in
      --json) json_mode=1; shift ;;
      *) feat="$1"; shift ;;
    esac
  done
  need_feature "$feat"
  local plan="$FDIR/plan.md"
  [ -f "$plan" ] || die "$plan not found"
  local sched_mode max_slices out rc=0
  sched_mode=$(_parallel_cfg scheduling availability)
  case "$sched_mode" in
    availability|wave) ;;
    *) sched_mode="availability" ;;
  esac
  max_slices=$(_parallel_cfg max_slices 3)
  [[ "$max_slices" =~ ^[0-9]+$ ]] && [ "$max_slices" -gt 0 ] || max_slices=3
  out=$(awk -v fname="$plan" -v feat="$FEATURE" -v jmode="$json_mode" -v sched="$sched_mode" -v mxs="$max_slices" '
    BEGIN { sec=""; total_slices=0; cur_slice=0 }
    /^## / { sec = substr($0, 4); gsub(/[[:space:]]*$/, "", sec); if (sec != "File List") cur_slice = 0; next }
    sec == "File List" {
      if ($0 ~ /^\*\*Slice[[:space:]]+/) {
        total_slices++
        cur_slice = total_slices
        if (match($0, /^\*\*Slice[[:space:]]+[0-9]+/)) sid = substr($0, RSTART + 8, RLENGTH - 8) + 0
        else sid = total_slices
        slice_order[total_slices] = sid
        slice_exists[sid] = 1
        slice_line[sid] = NR
        if (match($0, /\(deps:[[:space:]]*[^)]*\)/)) {
          has_deps[sid] = 1
          raw_d = substr($0, RSTART + 6, RLENGTH - 7)
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", raw_d)
          if (tolower(raw_d) != "none" && raw_d != "-" && raw_d != "") {
            tmp_d = raw_d
            while (match(tmp_d, /[0-9]+/)) {
              d_id = substr(tmp_d, RSTART, RLENGTH) + 0
              if (!((sid SUBSEP d_id) in sdep_seen)) {
                sdep_seen[sid, d_id] = 1
                sdep_cnt[sid]++
                sdeps[sid, sdep_cnt[sid]] = d_id
              }
              tmp_d = substr(tmp_d, RSTART + RLENGTH)
            }
          }
        } else {
          has_deps[sid] = 0
        }
      } else if (cur_slice > 0 && $0 ~ /^###/ && match($0, /`[^`]+`/)) {
        p = substr($0, RSTART + 1, RLENGTH - 2)
        csid = slice_order[cur_slice]
        if (!((csid SUBSEP p) in sf_seen)) {
          sf_seen[csid, p] = 1
          sf_cnt[csid]++
          sf_list[csid, sf_cnt[csid]] = p
          if ($0 ~ /\[done\]/) sf_done[csid]++
          else sf_pend[csid]++
        }
      }
    }
    END {
      if (total_slices == 0) {
        if (jmode == "1") printf "{\"feature\":\"%s\",\"scheduling\":\"%s\",\"max_slices\":%d,\"waves\":[],\"ready_slices\":[],\"slices\":[]}\n", feat, sched, mxs
        else print "Parallel waves: sequential (no slices)"
        exit 0
      }
      for (i = 1; i <= total_slices; i++) {
        sid = slice_order[i]
        if (!has_deps[sid] && i > 1) {
          sdep_cnt[sid] = 1; sdeps[sid, 1] = slice_order[i - 1]
        }
        for (j = 1; j <= sdep_cnt[sid]; j++) {
          d_id = sdeps[sid, j]
          if (d_id == sid || !(d_id in slice_exists)) {
            printf "%s:%d: invalid dependency Slice %d in Slice %d\n", fname, slice_line[sid], d_id, sid > "/dev/stderr"
            exit 2
          }
        }
      }
      max_wave = 0
      for (pass = 1; pass <= total_slices; pass++) {
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          if (sid in swave) continue
          if ((sdep_cnt[sid] + 0) == 0) { swave[sid] = 1; if (1 > max_wave) max_wave = 1; continue }
          all_ok = 1; mw = 0
          for (j = 1; j <= sdep_cnt[sid]; j++) {
            d_id = sdeps[sid, j]
            if (!(d_id in swave)) { all_ok = 0; break }
            if (swave[d_id] > mw) mw = swave[d_id]
          }
          if (all_ok) { swave[sid] = mw + 1; if (swave[sid] > max_wave) max_wave = swave[sid] }
        }
      }
      for (i = 1; i <= total_slices; i++) {
        sid = slice_order[i]
        if (!(sid in swave)) {
          printf "%s:%d: cyclic slice dependency involving Slice %d\n", fname, slice_line[sid], sid > "/dev/stderr"
          exit 2
        }
      }
      if (jmode == "1") {
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          sdone[sid] = ((sf_cnt[sid] + 0) > 0 && (sf_pend[sid] + 0) == 0) ? 1 : 0
        }
        printf "{\"feature\":\"%s\",\"scheduling\":\"%s\",\"max_slices\":%d,\"waves\":[", feat, sched, mxs
        for (w = 1; w <= max_wave; w++) {
          if (w > 1) printf ","
          printf "["
          first = 1
          for (i = 1; i <= total_slices; i++) {
            sid = slice_order[i]
            if (swave[sid] == w) {
              if (!first) printf ","
              printf "%d", sid; first = 0
            }
          }
          printf "]"
        }
        printf "],\"ready_slices\":["
        rfirst = 1
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          if (sdone[sid]) { sready[sid] = 0; continue }
          ok_r = 1
          for (j = 1; j <= sdep_cnt[sid]; j++) {
            if (!sdone[sdeps[sid, j]]) { ok_r = 0; break }
          }
          sready[sid] = ok_r
          if (ok_r) {
            if (!rfirst) printf ","
            printf "%d", sid; rfirst = 0
          }
        }
        printf "],\"slices\":["
        for (i = 1; i <= total_slices; i++) {
          sid = slice_order[i]
          if (i > 1) printf ","
          printf "{\"id\":%d,\"wave\":%d,\"done\":%s,\"ready\":%s,\"deps\":[", sid, swave[sid], (sdone[sid] ? "true" : "false"), (sready[sid] ? "true" : "false")
          for (j = 1; j <= sdep_cnt[sid]; j++) {
            if (j > 1) printf ","
            printf "%d", sdeps[sid, j]
          }
          printf "],\"files\":[";
          for (fi = 1; fi <= (sf_cnt[sid] + 0); fi++) {
            fp = sf_list[sid, fi]; gsub(/\\/, "\\\\", fp); gsub(/"/, "\\\"", fp)
            if (fi > 1) printf ","
            printf "\"%s\"", fp
          }
          printf "]}"
        }
        printf "]}\n"
      } else {
        line = "Parallel waves: "
        for (w = 1; w <= max_wave; w++) {
          if (w > 1) line = line " → "
          cnt = 0; grp = ""
          for (i = 1; i <= total_slices; i++) {
            sid = slice_order[i]
            if (swave[sid] == w) {
              cnt++
              grp = (grp == "" ? sid : grp ", " sid)
            }
          }
          if (cnt > 1) line = line "{" grp "}"
          else line = line grp
        }
        print line
      }
    }
  ' "$plan") || rc=$?
  [ "$rc" -eq 0 ] || exit "$rc"
  printf '%s\n' "$out"
}

cmd_report() {
  need_feature "$1"
  local plan="$FDIR/plan.md" ver="$FDIR/verification.md" stamps total ok
  printf 'Feature:       '; status_line
  if [ -f "$plan" ]; then
    printf 'Files:         %s create · %s modify (plan.md File List)\n' \
      "$(grep -cE '^###.*` - create' "$plan" || true)" "$(grep -cE '^###.*` - modify' "$plan" || true)"
  fi
  stamps=$(bash "$SCRIPT_DIR/verify-stamp.sh" show 2>/dev/null)
  printf 'Checks:        %s\n' "$(printf '%s\n' "${stamps:-no stamps}" | sed '2,$s/^/               /')"
  if [ -f "$ver" ]; then
    total=$(grep -cE '\|[[:space:]]*(PASS|FAIL|PARTIAL)[[:space:]]*\|[[:space:]]*$' "$ver" || true)
    ok=$(grep -cE '\|[[:space:]]*(PASS|PARTIAL)[[:space:]]*\|[[:space:]]*$' "$ver" || true)
    printf 'Verification:  %s — %s/%s ACs verified (%s)\n' "$(verification_result)" "$ok" "$total" "$ver"
  else
    echo "Verification:  not written yet"
  fi
  [ -f "$plan" ] && printf 'Flags:         decision flags: %s · deviations: %s (plan.md)\n' \
    "$(count_items "$plan" "Decision flags")" "$(count_items "$plan" "Deviations")"
  return 0
}

base_branch() {
  local b c
  b=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@')
  if [ -z "$b" ]; then
    for c in main master develop next; do
      git show-ref --verify --quiet "refs/remotes/origin/$c" && { b="$c"; break; }
    done
  fi
  echo "${b:-main}"
}

cmd_branch() {
  local name="$1" base
  [ -n "$name" ] || die "usage: branch <type>/<NNN>_<name>"
  if [ "$(git branch --show-current 2>/dev/null)" = "$name" ]; then echo "branch: on $name"; return 0; fi
  if git show-ref --verify --quiet "refs/heads/$name"; then
    git switch -q "$name" || die "could not switch to $name (uncommitted changes in the way?)" 2
    echo "branch: switched to existing $name"; return 0
  fi
  base=$(base_branch)
  git fetch -q origin "$base" 2>/dev/null || true
  if git switch -q -c "$name" "origin/$base" 2>/dev/null; then
    echo "branch: created $name from origin/$base"
  else
    git switch -q -c "$name" || die "could not create $name" 2
    echo "branch: created $name from HEAD — origin/$base unavailable (offline or no remote); tell the user"
  fi
}

_section_cfg() {
  local sec="$1" key="$2" def="${3:-}" cfg="${DEVFLOW_CONFIG_FILE:-devflow/config.md}" val=""
  if [ -f "$cfg" ] && grep -qE "^## ${sec}([[:space:]]|$)" "$cfg" 2>/dev/null; then
    val=$(awk -v sec="$sec" -v k="$key" '
      $0 ~ ("^## " sec "([[:space:]]|$)") { on=1; next }
      on && /^## / { exit }
      on && /^\|/ {
        if ($0 ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) next
        n = split($0, c, "|")
        c1 = c[2]; c2 = c[3]
        gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", c1)
        gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", c2)
        sub(/[[:space:]]*<!--.*$/, "", c2)
        gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", c2)
        if (c1 == k && c2 != "" && c2 != "—") { print c2; exit }
      }
    ' "$cfg")
  fi
  printf '%s' "${val:-$def}"
}

_session_cfg() { _section_cfg "Sessions" "$1" "${2:-}"; }
_parallel_cfg() { _section_cfg "Parallelism" "$1" "${2:-}"; }

# _handoff_state_block <next> — the generated ## State block (markers included)
# for $FDIR, shared by `handoff write` and `handoff refresh`.
_handoff_state_block() {
  local next="$1" plan="$FDIR/plan.md" ps prog_str slices="" stamps="" verified_at="—" cp_dec="—" next_cmd
  ps=$(_st "$plan")
  if [ -f "$plan" ]; then
    prog_str=$(progress_json "$plan" | sed -E 's/.*"done":([0-9]+).*"total":([0-9]+).*/\1\/\2 files/')
    slices=$(awk '/^\*\*Slice[[:space:]]+[0-9]+/ {
      n=$2; deps="none"
      if (match($0, /\(deps:[[:space:]]*[^)]+\)/)) {
        deps=substr($0, RSTART+6, RLENGTH-7)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", deps)
      }
      out = (out ? out " · " : "") n " (deps: " deps ")"
    } END { print out }' "$plan" 2>/dev/null)
    verified_at=$(_field "$plan" "Verified at"); [ -n "$verified_at" ] || verified_at="—"
  else
    prog_str="0/0 files"
  fi
  stamps=$(bash "$SCRIPT_DIR/verify-stamp.sh" show 2>/dev/null | grep -v '^no stamps' | paste -sd ' · ' - || true)
  [ -n "$stamps" ] || stamps="—"
  if [ -n "$HAS_JQ" ] && [ -s "$FDIR/.checkpoint.json" ]; then
    cp_dec=$(jq -r '(.decisions // []) | if length == 0 then "—" else join("; ") end' "$FDIR/.checkpoint.json" 2>/dev/null || echo "—")
    [ -n "$cp_dec" ] || cp_dec="—"
  fi
  case "$next" in /*) next_cmd="$next" ;; *) next_cmd="/$next" ;; esac
  printf '<!-- generated: devflow-state.sh handoff (do not edit) -->\n'
  printf '## State\n'
  printf 'Plan status: %s → next: %s\n' "${ps:-—}" "$next_cmd"
  printf 'Progress: %s%s\n' "$prog_str" "${slices:+ · Slices: $slices}"
  printf 'Stamps: %s · Verified at: %s\n' "$stamps" "$verified_at"
  printf 'Checkpoint decisions: %s\n' "$cp_dec"
  printf '<!-- /generated -->\n'
}

cmd_handoff() {
  local sub="$1"; shift || die "usage: handoff write|refresh|show|consume|lint [feature] ..."
  local feat=""
  case "$sub" in
    write)
      local step="" next="" reason="" body_src=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --step) step="$2"; shift 2 ;;
          --next) next="$2"; shift 2 ;;
          --reason) reason="$2"; shift 2 ;;
          --body) body_src="$2"; shift 2 ;;
          *) feat="$1"; shift ;;
        esac
      done
      case "$reason" in
        planned-boundary|slice-boundary|context-pressure|user-pause|blocked|auto-fallback) ;;
        "") die "handoff write: --reason is required" 2 ;;
        *) die "handoff write: invalid --reason '$reason' (expected: planned-boundary|slice-boundary|context-pressure|user-pause|blocked|auto-fallback)" 2 ;;
      esac
      need_feature "$feat"
      _acquire_lock "$FDIR/.state"
      local hoff="$FDIR/handoff.md" plan="$FDIR/plan.md" task="$FDIR/task.md"
      if [ -f "$hoff" ] && [ "$(_session_cfg archive off)" = "on" ]; then
        mkdir -p "$FDIR/.handoffs"
        cp -f "$hoff" "$FDIR/.handoffs/handoff-$(date -u +%Y%m%dT%H%M%SZ).md" 2>/dev/null || true
        df_gitignore ".handoffs/"
      fi
      local body_txt=""
      if [ "$body_src" = "-" ]; then
        body_txt=$(cat)
      elif [ -n "$body_src" ]; then
        [ -f "$body_src" ] || die "handoff write: body file '$body_src' not found" 1
        body_txt=$(cat "$body_src")
      fi

      local ps ts ns
      ps=$(_st "$plan"); ts=$(_st "$task")
      if [ -n "$ps" ]; then ns=$(next_step_for plan "$ps"); else ns=$(next_step_for task "$ts"); fi
      [ -n "$step" ] || step="${ns:-devflow.resume}"
      [ -n "$next" ] || next="${ns:-devflow.resume}"

      # Parse sections from incoming body (stripping any duplicate header/State block)
      local tmp_dir tmp_body tmp_out
      tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/df-handoff.XXXXXX") || die "mktemp failed"
      tmp_body="$tmp_dir/body.md"
      printf '%s\n' "$body_txt" > "$tmp_body"
      awk -v d="$tmp_dir" '
        BEGIN { sec=""; in_gen=0 }
        /^<!-- generated: devflow-state\.sh handoff/ { in_gen=1; next }
        /^<!-- \/generated -->/ { in_gen=0; next }
        in_gen { next }
        /^# Handoff/ { next }
        /^\*\*Written:\*\*/ || /^\*\*Consumed:\*\*/ { next }
        /^## / {
          sec = substr($0, 4); gsub(/^[[:space:]]+|[[:space:]]+$/, "", sec)
          if (sec == "State") { skip_state=1; next }
          skip_state=0
          fn = sec; gsub(/[^A-Za-z0-9_-]/, "_", fn)
          if (!(fn in seen)) { seen[fn]=1; order[++n]=fn; title[fn]=sec }
          next
        }
        skip_state { next }
        sec != "" {
          fn = sec; gsub(/[^A-Za-z0-9_-]/, "_", fn)
          print $0 >> (d "/sec_" fn)
        }
        END {
          for (i=1; i<=n; i++) print order[i] "\t" title[order[i]] > (d "/order")
        }
      ' "$tmp_body"

      # Carry forward unresolved Open questions and Dead ends from prior handoff.md
      if [ -f "$hoff" ]; then
        awk -v d="$tmp_dir" '
          /^## Open questions[[:space:]]*$/ { mode="Open_questions"; next }
          /^## Dead ends[[:space:]]*$/ { mode="Dead_ends"; next }
          /^## / { mode=""; next }
          mode != "" {
            if ($0 ~ /^[[:space:]]*$/) next
            if ($0 ~ /^- \[x\]/ || $0 ~ /^- —[[:space:]]*$/ || $0 == "—" || $0 ~ /^- none[[:space:]]*$/ || $0 == "none") next
            print $0 >> (d "/old_" mode)
          }
        ' "$hoff"
      fi

      _merge_sec_file() {
        local key="$1" newf="$tmp_dir/sec_$1" oldf="$tmp_dir/old_$1" outf="$tmp_dir/merged_$1"
        : > "$outf"
        local has_old=""
        [ -s "$oldf" ] && has_old=1
        if [ -s "$newf" ]; then
          while IFS= read -r line; do
            if [ -n "$has_old" ] && { [ "$line" = "- —" ] || [ "$line" = "—" ]; }; then continue; fi
            [ -n "$line" ] && printf '%s\n' "$line" >> "$outf"
          done < "$newf"
        fi
        if [ -s "$oldf" ]; then
          while IFS= read -r line; do
            grep -qxF -- "$line" "$outf" 2>/dev/null || printf '%s\n' "$line" >> "$outf"
          done < "$oldf"
        fi
      }
      _merge_sec_file "Open_questions"
      _merge_sec_file "Dead_ends"

      local next_cmd="/$next"
      case "$next" in devflow.*) next_cmd="/$next" ;; /*) next_cmd="$next" ;; *) next_cmd="/$next" ;; esac

      tmp_out=$(mktemp "$hoff.XXXXXX") || { rm -rf "$tmp_dir"; die "mktemp failed"; }
      {
        printf '# Handoff — %s\n\n' "$FEATURE"
        printf '**Written:** %s · **Step:** %s → %s · **Reason:** %s\n' "$(now)" "$step" "$next" "$reason"
        printf '**Consumed:** —\n\n'
        _handoff_state_block "$next"
        printf '\n'

        printf '## Done this session\n'
        if [ -s "$tmp_dir/sec_Done_this_session" ]; then
          awk 'NF{p=1} p' "$tmp_dir/sec_Done_this_session"
        else
          printf -- '- —\n'
        fi
        printf '\n## Next action\n'
        if [ -s "$tmp_dir/sec_Next_action" ]; then
          awk 'NF{p=1} p' "$tmp_dir/sec_Next_action"
        else
          printf '%s\n' "$next_cmd"
        fi
        printf '\n## Read first\n'
        if [ -s "$tmp_dir/sec_Read_first" ]; then
          awk 'NF{p=1} p' "$tmp_dir/sec_Read_first"
        else
          printf -- '- `%s/plan.md`\n' "$FDIR"
        fi
        if [ -s "$tmp_dir/sec_Carry_forward" ]; then
          printf '\n## Carry forward\n'
          awk 'NF{p=1} p' "$tmp_dir/sec_Carry_forward"
        fi
        if [ -s "$tmp_dir/merged_Open_questions" ]; then
          printf '\n## Open questions\n'
          cat "$tmp_dir/merged_Open_questions"
        fi
        if [ -s "$tmp_dir/merged_Dead_ends" ]; then
          printf '\n## Dead ends\n'
          cat "$tmp_dir/merged_Dead_ends"
        fi
        if [ -s "$tmp_dir/order" ]; then
          while IFS='	' read -r fn title; do
            case "$fn" in
              Done_this_session|Next_action|Read_first|Carry_forward|Open_questions|Dead_ends|State) continue ;;
            esac
            if [ -s "$tmp_dir/sec_$fn" ]; then
              printf '\n## %s\n' "$title"
              awk 'NF{p=1} p' "$tmp_dir/sec_$fn"
            fi
          done < "$tmp_dir/order"
        fi
      } > "$tmp_out"
      mv -f "$tmp_out" "$hoff" || { rm -f "$tmp_out"; rm -rf "$tmp_dir"; die "could not write $hoff"; }
      rm -rf "$tmp_dir"
      local nlines bytes writer="model"
      nlines=$(wc -l < "$hoff" | tr -d ' ')
      bytes=$(wc -c < "$hoff" | tr -d ' ')
      [ "$reason" = "auto-fallback" ] && writer="script-fallback"
      if [ -n "$HAS_JQ" ] && command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
        df_metric handoffs "$(jq -cn --arg ts "$(now)" --arg f "$FEATURE" --arg sf "$step" --arg st "$next" \
          --arg r "$reason" --arg w "$writer" --argjson l "$nlines" --argjson b "$bytes" \
          '{ts:$ts, event:"handoff.write", feature:$f, step_from:$sf, step_to:$st, reason:$r, lines:$l, bytes:$b, writer:$w}')" artifact
      fi
      echo "handoff written: $hoff ($nlines lines · reason: $reason)"
      _release_lock
      ;;
    show)
      local sec=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --section) sec="$2"; shift 2 ;;
          *) feat="$1"; shift ;;
        esac
      done
      need_feature "$feat"
      local hoff="$FDIR/handoff.md"
      [ -f "$hoff" ] || die "$hoff not found" 1
      if [ -z "$sec" ]; then
        cat "$hoff"
        return 0
      fi
      local heading=""
      case "$sec" in
        next) heading="## Next action" ;;
        read) heading="## Read first" ;;
        carry) heading="## Carry forward" ;;
        *) die "handoff show: unknown --section '$sec' (expected: next|read|carry)" 2 ;;
      esac
      awk -v h="$heading" '
        $0 == h { on=1; next }
        on && /^## / { exit }
        on { print }
      ' "$hoff"
      ;;
    refresh)
      # Regenerate only the ## State block; keeps Written/Step/Reason, Consumed
      # and every narrative section (Stop fallback D10, orchestrator lifebuoy).
      feat="${1:-}"
      need_feature "$feat"
      _acquire_lock "$FDIR/.state"
      local hoff="$FDIR/handoff.md" ns_r to_r tmp_r blk_r ts_r
      [ -f "$hoff" ] || { _release_lock; die "$hoff not found" 1; }
      to_r=$(grep -m1 '^\*\*Written:\*\*' "$hoff" | sed -nE 's/.*\*\*Step:\*\*[^→]*→[[:space:]]*([^[:space:]·]+).*/\1/p')
      if [ -f "$FDIR/plan.md" ]; then ns_r=$(next_step_for plan "$(_st "$FDIR/plan.md")"); else ns_r=$(next_step_for task "$(_st "$FDIR/task.md")"); fi
      ts_r=$(now)
      blk_r=$(mktemp "$hoff.blk.XXXXXX") || { _release_lock; die "mktemp failed"; }
      _handoff_state_block "${ns_r:-${to_r:-devflow.resume}}" > "$blk_r"
      tmp_r=$(mktemp "$hoff.XXXXXX") || { rm -f "$blk_r"; _release_lock; die "mktemp failed"; }
      awk -v blk="$blk_r" -v t="$ts_r" '
        function emit_blk() { while ((getline l < blk) > 0) print l; done_blk=1 }
        /^\*\*Refreshed:\*\*/ { next }
        /^<!-- generated: devflow-state\.sh handoff/ { emit_blk(); in_gen=1; next }
        /^<!-- \/generated -->/ { in_gen=0; next }
        in_gen { next }
        /^## State[[:space:]]*$/ && !done_blk { emit_blk(); skip_state=1; next }
        skip_state && /^## / { skip_state=0 }
        skip_state { next }
        /^## / && !done_blk { emit_blk(); print "" }
        { print }
        !ref && /^\*\*Consumed:\*\*/ { print "**Refreshed:** " t; ref=1 }
        END { if (!done_blk) { print ""; emit_blk() } }
      ' "$hoff" > "$tmp_r"
      rm -f "$blk_r"
      mv -f "$tmp_r" "$hoff" || { rm -f "$tmp_r"; _release_lock; die "could not write $hoff"; }
      echo "handoff refreshed: $hoff ($ts_r)"
      _release_lock
      ;;
    consume)
      local via="step"
      while [ $# -gt 0 ]; do
        case "$1" in
          --via) via="$2"; shift 2 ;;
          *) feat="$1"; shift ;;
        esac
      done
      need_feature "$feat"
      _acquire_lock "$FDIR/.state"
      local hoff="$FDIR/handoff.md" ts_now tmp written_ts age_s=0
      [ -f "$hoff" ] || die "$hoff not found" 1
      ts_now=$(now)
      written_ts=$(grep -m1 '^\*\*Written:\*\*' "$hoff" 2>/dev/null | sed -nE 's/^\*\*Written:\*\*[[:space:]]*([^[:space:]·]+).*/\1/p' || true)
      if [ -n "$HAS_JQ" ] && [ -n "$written_ts" ]; then
        local w_ep n_ep
        w_ep=$(jq -rn --arg t "$written_ts" '$t | fromdateiso8601? // empty' 2>/dev/null || true)
        n_ep=$(date -u +%s)
        [ -n "$w_ep" ] && [ "$n_ep" -ge "$w_ep" ] && age_s=$((n_ep - w_ep))
      fi
      tmp=$(mktemp "$hoff.XXXXXX") || die "mktemp failed"
      if grep -q '^\*\*Consumed:\*\*' "$hoff"; then
        awk -v t="$ts_now" '!done && /^\*\*Consumed:\*\*/ { print "**Consumed:** " t; done=1; next } { print }' "$hoff" > "$tmp"
      elif grep -q '^\*\*Written:\*\*' "$hoff"; then
        awk -v t="$ts_now" '!done && /^\*\*Written:\*\*/ { print; print "**Consumed:** " t; done=1; next } { print }' "$hoff" > "$tmp"
      else
        { printf '**Consumed:** %s\n' "$ts_now"; cat "$hoff"; } > "$tmp"
      fi
      mv -f "$tmp" "$hoff" || { rm -f "$tmp"; die "could not write $hoff"; }
      if [ -n "$HAS_JQ" ] && command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
        df_metric handoffs "$(jq -cn --arg ts "$ts_now" --arg f "$FEATURE" --arg v "$via" --argjson age "$age_s" \
          '{ts:$ts, event:"handoff.consume", feature:$f, age_s:$age, via:$v}')" artifact
      fi
      echo "handoff consumed: $hoff ($ts_now)"
      _release_lock
      ;;
    lint)
      feat="$1"
      need_feature "$feat"
      local hoff="$FDIR/handoff.md"
      [ -f "$hoff" ] || die "$hoff not found" 1
      local findings
      findings=$(awk -v fname="$hoff" '
        BEGIN {
          has_title=0; has_written=0; has_consumed=0; has_gen_start=0; has_gen_end=0
          has_state=0; has_done=0; has_next=0; has_read=0
          done_lines=0; sec=""; in_fence=0
        }
        function add_err(ln, msg) { errs = errs fname ":" ln ": " msg "\n" }
        NR == 1 && /^# Handoff/ { has_title=1 }
        /^\*\*Written:\*\*/ {
          has_written=1
          if ($0 !~ /\*\*Step:\*\*/) add_err(NR, "missing **Step:** in Written header")
          if ($0 !~ /\*\*Reason:\*\*[[:space:]]*(planned-boundary|slice-boundary|context-pressure|user-pause|blocked|auto-fallback)/) {
            add_err(NR, "missing or invalid **Reason:** (expected planned-boundary|slice-boundary|context-pressure|user-pause|blocked|auto-fallback)")
          }
        }
        /^\*\*Consumed:\*\*/ { has_consumed=1 }
        /^<!-- generated: devflow-state\.sh handoff/ { has_gen_start=1 }
        /^<!-- \/generated -->/ { has_gen_end=1 }
        /^## / {
          sec = substr($0, 4); gsub(/^[[:space:]]+|[[:space:]]+$/, "", sec)
          if (sec == "State") has_state=1
          if (sec == "Done this session") has_done=1
          if (sec == "Next action") has_next=1
          if (sec == "Read first") has_read=1
          next
        }
        {
          if ($0 ~ /^[[:space:]]*```/) { in_fence = !in_fence; next }
          if (!in_fence && $0 !~ /^<!--/ && $0 ~ /(^|[^[:alnum:]_])(TODO|TBD)([^[:alnum:]_]|$)|\{\{/) {
            add_err(NR, "placeholder or unresolved marker")
          }
          if (sec == "Done this session" && $0 !~ /^[[:space:]]*$/) done_lines++
        }
        END {
          if (!has_title) add_err(1, "missing # Handoff header on line 1")
          if (!has_written) add_err(1, "missing **Written:** header")
          if (!has_consumed) add_err(1, "missing **Consumed:** header")
          if (!has_gen_start || !has_gen_end) add_err(1, "missing generated State markers")
          if (!has_state) add_err(1, "missing ## State section")
          if (!has_done) add_err(1, "missing ## Done this session section")
          if (!has_next) add_err(1, "missing ## Next action section")
          if (!has_read) add_err(1, "missing ## Read first section")
          if (done_lines > 8) add_err(1, "## Done this session exceeds 8 lines (" done_lines ")")
          if (NR > 60) add_err(NR, "handoff exceeds 60-line budget (" NR " lines)")
          printf "%s", errs
        }
      ' "$hoff")
      if [ -n "$findings" ]; then
        printf '%s\n' "$findings"
        exit 2
      fi
      local nlines; nlines=$(wc -l < "$hoff" | tr -d ' ')
      echo "handoff lint: ok ($hoff · $nlines lines)"
      ;;
    *) die "usage: handoff write|refresh|show|consume|lint [feature] ..." ;;
  esac
}

cmd_run() {
  local sub="$1"; shift
  [ -n "$HAS_JQ" ] || die "run marker needs jq"
  case "$sub" in
    arm)
      local orch="" from="" until="" feat="" iters=2 tmp_run run_id mode
      while [ $# -gt 0 ]; do
        case "$1" in
          --orchestrator) orch="$2"; shift 2 ;;
          --from) from="$2"; shift 2 ;;
          --until) until="$2"; shift 2 ;;
          --feature) feat="$2"; shift 2 ;;
          --iterations) iters="$2"; shift 2 ;;
          *) die "run arm: unknown option $1" ;;
        esac
      done
      case "$orch" in devflow.run|devflow.auto) ;; *) die "run arm: --orchestrator devflow.run|devflow.auto" ;; esac
      [ -n "$from" ] && [ -n "$until" ] || die "run arm: --from and --until are required"
      _acquire_lock "$RUN_FILE.op"
      [ -e "$RUN_FILE" ] && die "stale $RUN_FILE found — ask the user: delete it (run disarm) or route devflow.resume" 2
      run_id="run_$(date -u +%Y%m%dT%H%M%SZ)_$$"
      mode="${orch#devflow.}"
      tmp_run=$(mktemp "$RUN_FILE.XXXXXX") || die "mktemp failed"
      jq -n --arg rid "$run_id" --arg o "$orch" --arg from "$from" --arg until "$until" --arg f "$feat" --arg at "$(now)" --argjson n "$iters" \
        '{active: true, run_id: $rid, feature: (if $f == "" then null else $f end), from: $from, until: $until, orchestrator: $o,
          started_at: $at, ship_grader_iterations: $n, ship_grader_iteration_count: 0}' > "$tmp_run" && mv -f "$tmp_run" "$RUN_FILE" || { rm -f "$tmp_run"; die "could not write $RUN_FILE"; }
      df_gitignore "$RUN_FILE"
      if command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
        df_metric runs "$(jq -cn --arg ts "$(now)" --arg rid "$run_id" --arg m "$mode" --arg f "$feat" --arg fr "$from" --arg un "$until" \
          '{ts:$ts, run_id:$rid, event:"arm", mode:$m, feature:(if $f=="" then null else $f end), from:$fr, until:$un} | with_entries(select(.value != null))')" "${feat:+artifact}"
      fi
      echo "run armed: $orch $from → $until${feat:+ · $feat}"
      _release_lock
      ;;
    feature)
      _acquire_lock "$RUN_FILE.op"
      [ -f "$RUN_FILE" ] || die "no run marker"
      df_json_update "$RUN_FILE" '.feature = $f' --arg f "$1"
      echo "run feature: $1"
      _release_lock
      ;;
    bump)
      _acquire_lock "$RUN_FILE.op"
      [ -f "$RUN_FILE" ] || die "no run marker"
      local cap count rfeat rid rmode
      cap=$(jq -r '.ship_grader_iterations // 2' "$RUN_FILE"); count=$(jq -r '.ship_grader_iteration_count // 0' "$RUN_FILE")
      if [ "$count" -ge "$cap" ]; then _release_lock; echo "grader cap reached: $count/$cap"; exit 3; fi
      df_json_update "$RUN_FILE" '.ship_grader_iteration_count = ((.ship_grader_iteration_count // 0) + 1)'
      rfeat=$(jq -r '.feature // empty' "$RUN_FILE" 2>/dev/null)
      rid=$(jq -r '.run_id // empty' "$RUN_FILE" 2>/dev/null)
      rmode=$(jq -r '(.orchestrator // "devflow.run") | sub("^devflow\\."; "")' "$RUN_FILE" 2>/dev/null)
      if [ -n "$rfeat" ] && command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
        df_metric features "$(jq -cn --arg ts "$(now)" --arg f "$rfeat" --argjson it "$((count + 1))" \
          '{ts: $ts, feature: $f, event: "ship_bump", iteration: $it}')" artifact
        df_metric runs "$(jq -cn --arg ts "$(now)" --arg rid "$rid" --arg m "$rmode" --arg f "$rfeat" --argjson it "$((count + 1))" \
          '{ts:$ts, run_id:(if $rid=="" then null else $rid end), event:"bump", mode:$m, feature:$f, iteration:$it} | with_entries(select(.value != null))')" artifact
      fi
      echo "grader iteration $((count + 1))/$cap"
      _release_lock
      ;;
    status)
      [ -f "$RUN_FILE" ] || { echo "run: inactive"; return 0; }
      jq -r '"run: \(.orchestrator) \(.from) → \(.until) · feature: \(.feature // "—") · grader \(.ship_grader_iteration_count // 0)/\(.ship_grader_iterations // 2)"' "$RUN_FILE" 2>/dev/null \
        || die "$RUN_FILE is corrupt — ask the user, then run disarm" 2
      ;;
    disarm)
      local res="" steps=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --result) res="$2"; shift 2 ;;
          --steps) steps="$2"; shift 2 ;;
          *) shift ;;
        esac
      done
      _acquire_lock "$RUN_FILE.op"
      if [ -f "$RUN_FILE" ] && command -v df_metric >/dev/null 2>&1 && df_metrics_dir >/dev/null 2>&1; then
        local rid rfeat rmode sat dur_ms=0 st_ep now_ep
        rid=$(jq -r '.run_id // empty' "$RUN_FILE" 2>/dev/null || true)
        rfeat=$(jq -r '.feature // empty' "$RUN_FILE" 2>/dev/null || true)
        rmode=$(jq -r '(.orchestrator // "devflow.run") | sub("^devflow\\."; "")' "$RUN_FILE" 2>/dev/null || true)
        sat=$(jq -r '.started_at // empty' "$RUN_FILE" 2>/dev/null || true)
        if [ -n "$sat" ]; then
          st_ep=$(jq -rn --arg t "$sat" '$t | fromdateiso8601? // empty' 2>/dev/null || true)
          now_ep=$(date -u +%s)
          [ -n "$st_ep" ] && [ "$now_ep" -ge "$st_ep" ] && dur_ms=$(( (now_ep - st_ep) * 1000 ))
        fi
        df_metric runs "$(jq -cn \
          --arg ts "$(now)" --arg rid "$rid" --arg m "$rmode" --arg f "$rfeat" \
          --arg res "$res" --arg steps "$steps" --argjson ms "$dur_ms" \
          '{ts:$ts, run_id:(if $rid=="" then null else $rid end), event:"disarm", mode:$m,
            feature:(if $f=="" then null else $f end),
            result:(if $res=="" then null else $res end),
            steps:(if $steps=="" then [] else ($steps | split(",")) end),
            duration_ms:$ms} | with_entries(select(.value != null))')" "${rfeat:+artifact}"
      fi
      rm -f "$RUN_FILE"; echo "run disarmed"
      _release_lock
      ;;
    *) die "usage: run arm|feature|bump|status|disarm" ;;
  esac
}

cmd_check_layout() {
  local cfg="devflow/config.md" ver=""
  [ -f "$cfg" ] || die "devflow/config.md missing — run /devflow.setup" 2
  ver=$(sed -nE 's/^\*\*Layout version:\*\*[[:space:]]*([0-9]+).*/\1/p' "$cfg" | head -1)
  if [ -z "$ver" ] || [ "$ver" -lt 3 ] 2>/dev/null; then
    die "Obsolete DevFlow layout (expected Layout version: 3) — run /devflow.setup to upgrade" 2
  fi
  echo "layout: v$ver"
}

_normalize_product_status() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    planned) echo "planned" ;;
    in-progress|in_progress|implementing) echo "in-progress" ;;
    implemented|shipped|pr-opened) echo "implemented" ;;
    deprecated) echo "deprecated" ;;
    *) return 1 ;;
  esac
}

cmd_product_status() {
  local feat="" raw_status="" status="" notes="" notes_set=0
  while [ $# -gt 0 ]; do
    case "$1" in
      --notes) notes="$2"; notes_set=1; shift 2 ;;
      --feature) feat="$2"; shift 2 ;;
      -*) die "product-status: unknown option $1" 2 ;;
      *)
        if [ -z "$raw_status" ] && _normalize_product_status "$1" >/dev/null 2>&1; then
          raw_status="$1"
        elif [ -z "$feat" ]; then
          feat="$1"
        elif [ -z "$raw_status" ]; then
          raw_status="$1"
        else
          die "usage: product-status [feature] <planned|in-progress|implemented|deprecated> [--notes TEXT]" 2
        fi
        shift
        ;;
    esac
  done
  [ -n "$raw_status" ] || die "usage: product-status [feature] <planned|in-progress|implemented|deprecated> [--notes TEXT]" 2
  status=$(_normalize_product_status "$raw_status") || die "product-status: invalid status '$raw_status' (expected: planned|in-progress|implemented|deprecated)" 2
  need_feature "$feat"

  local pfile="devflow/context/product.md"
  if [ ! -f "$pfile" ]; then
    echo "product-status: $pfile not found (skipped)"
    return 0
  fi

  _acquire_lock "$FDIR/.state"
  if ! grep -qF '<!-- devflow-managed:start:feature-status -->' "$pfile" || ! grep -qF '<!-- devflow-managed:end:feature-status -->' "$pfile"; then
    _release_lock
    echo "product-status: feature-status managed block missing in $pfile (skipped)"
    return 0
  fi

  local f_num="${FEATURE%%_*}" f_slug="${FEATURE#*_}" f_title="" f_app="" today tmp action
  [ "$f_slug" = "$FEATURE" ] && f_slug=""
  if [ -f "$FDIR/task.md" ]; then
    f_title=$(awk '/^#[[:space:]]+/ {
      t = $0
      sub(/^#[[:space:]]+/, "", t)
      sub(/^(Task|Feature):[[:space:]]*/, "", t)
      sub(/^TASK-[0-9]+:[[:space:]]*/, "", t)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", t)
      print t
      exit
    }' "$FDIR/task.md" 2>/dev/null)
    f_app=$(_field "$FDIR/task.md" "App" | tr -d ' `')
  fi
  if [ -z "$f_app" ] && [ -f "$FDIR/plan.md" ]; then
    f_app=$(_field "$FDIR/plan.md" "App" | tr -d ' `')
  fi
  today=$(date -u +%Y-%m-%d)

  tmp=$(mktemp "$pfile.XXXXXX") || { _release_lock; die "mktemp failed"; }
  action=$(awk -v feat_id="$FEATURE" -v f_num="$f_num" -v f_slug="$f_slug" -v f_title="$f_title" -v f_app="$f_app" \
               -v new_status="$status" -v new_notes="$notes" -v notes_set="$notes_set" -v today="$today" -v out_file="$tmp" '
    function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
    function clean_md(s) {
      s = trim(s)
      gsub(/[`*]/, "", s)
      return trim(s)
    }
    function norm(s) {
      s = tolower(clean_md(s))
      gsub(/[-_[:space:]]+/, " ", s)
      return trim(s)
    }
    function is_match(cell,    c, nl) {
      c = clean_md(cell)
      if (c == "" || c ~ /^\{\{/) return 0
      if (tolower(c) == tolower(feat_id)) return 1
      if (f_slug != "" && tolower(c) == tolower(f_slug)) return 1
      if (f_slug != "" && norm(c) == norm(f_slug)) return 1
      if (f_title != "" && norm(c) == norm(f_title)) return 1
      if (f_num != "" && (c ~ ("^" f_num "([_-]|$)") || tolower(c) ~ ("^task-" f_num "([^0-9]|$)"))) return 1
      return 0
    }
    function format_row(arr, ncols,    k, r) {
      r = "|"
      for (k = 1; k <= ncols; k++) r = r " " trim(arr[k]) " |"
      return r
    }
    function build_new_row(    arr, k, res) {
      for (k = 1; k <= ncols; k++) arr[k] = "—"
      if (c_feat > 0) arr[c_feat] = feat_id
      if (c_stat > 0) arr[c_stat] = new_status
      if (c_app > 0) arr[c_app] = (f_app != "" ? f_app : "—")
      if (c_notes > 0) arr[c_notes] = (notes_set == 1 ? new_notes : (f_title != "" ? f_title : "—"))
      return format_row(arr, ncols)
    }
    BEGIN {
      in_fm = 0; fm_done = 0; in_block = 0; in_table = 0; sep_seen = 0
      c_feat = 0; c_stat = 0; c_app = 0; c_notes = 0; ncols = 0
      matched = 0; buf_count = 0; insert_after = -1
    }
    {
      lines[NR] = $0
      if (NR == 1 && $0 ~ /^---[[:space:]]*$/) { in_fm = 1 }
      else if (in_fm && !fm_done) {
        if ($0 ~ /^---[[:space:]]*$/) { fm_done = 1 }
        else if ($0 ~ /^updated:[[:space:]]*/) { lines[NR] = "updated: " today }
      }
      if ($0 ~ /<!-- devflow-managed:start:feature-status -->/) { in_block = 1; next }
      if (in_block && $0 ~ /<!-- devflow-managed:end:feature-status -->/) {
        if (!matched && c_feat > 0 && c_stat > 0 && insert_after > 0) {
          new_row = build_new_row()
          insert_line = insert_after
        }
        in_block = 0
        next
      }
      if (in_block) {
        if ($0 ~ /^\|/) {
          n = split($0, raw, "|")
          # pipe-delimited: raw[2]..raw[n-1] (or raw[n] if no trailing pipe)
          last_c = (trim(raw[n]) == "" ? n - 1 : n)
          col_cnt = last_c - 1
          if (c_feat == 0 && tolower($0) ~ /feature/ && tolower($0) ~ /status/) {
            ncols = col_cnt
            for (k = 1; k <= ncols; k++) {
              h = tolower(trim(raw[k + 1]))
              if (h ~ /^feature/) c_feat = k
              else if (h ~ /^status/) c_stat = k
              else if (h ~ /^app/) c_app = k
              else if (h ~ /^notes/) c_notes = k
            }
            insert_after = NR
          } else if (c_feat > 0 && $0 ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) {
            sep_seen = 1
            insert_after = NR
          } else if (c_feat > 0 && sep_seen && col_cnt == ncols) {
            insert_after = NR
            for (k = 1; k <= ncols; k++) cols[k] = trim(raw[k + 1])
            if (!matched && is_match(cols[c_feat])) {
              cols[c_stat] = new_status
              if (notes_set == 1 && c_notes > 0) cols[c_notes] = new_notes
              if (c_app > 0 && f_app != "" && (cols[c_app] == "" || cols[c_app] == "—")) cols[c_app] = f_app
              lines[NR] = format_row(cols, ncols)
              matched = 1
            }
          }
        }
      }
    }
    END {
      for (i = 1; i <= NR; i++) {
        print lines[i] > out_file
        if (insert_line == i && new_row != "") {
          print new_row > out_file
        }
      }
      if (matched) print "updated"
      else if (new_row != "") print "added"
      else print "unchanged"
    }
  ' "$pfile") || { rm -f "$tmp"; _release_lock; die "failed to update $pfile"; }

  mv -f "$tmp" "$pfile" || { rm -f "$tmp"; _release_lock; die "could not write $pfile"; }
  _release_lock
  echo "product-status: $FEATURE → $status ($action: $pfile)"
}

# ── RED phase marker (ADR 0027: expected fail-first runs) ────────────────────
RED_FILE=".devflow-red"
cmd_red() {
  case "${1:-}" in
    on)
      shift
      local test_path=""
      while [ $# -gt 0 ]; do
        case "$1" in
          --test) test_path="$2"; shift 2 ;;
          *) die "usage: red on [--test PATH] | off | status" ;;
        esac
      done
      df_gitignore "$RED_FILE"
      if [ -n "$HAS_JQ" ]; then
        jq -cn --arg at "$(now)" --argjson ep "$(date -u +%s)" --arg t "$test_path" \
          '{at:$at, epoch:$ep} + (if $t != "" then {test:$t} else {} end)' > "$RED_FILE"
      else
        printf '{"at":"%s","epoch":%s}\n' "$(now)" "$(date -u +%s)" > "$RED_FILE"
      fi
      echo "red: on${test_path:+ ($test_path)} — test failures count as expected fail-first until 'red off'"
      ;;
    off) rm -f "$RED_FILE"; echo "red: off" ;;
    status) if [ -f "$RED_FILE" ]; then echo "red: on · $(cat "$RED_FILE")"; else echo "red: off"; fi ;;
    *) die "usage: red on [--test PATH] | off | status" ;;
  esac
}

case "$1" in
  check-layout) cmd_check_layout ;;
  resolve) resolve_feature "$2" && echo || exit 1 ;;
  status) need_feature "$2"; status_line ;;
  drift) cmd_drift "$2" ;;
  check-shipped) cmd_check_shipped "$2" ;;
  ac-check) cmd_ac_check "${2:-}" ;;
  lint) shift; cmd_lint "$@" ;;
  waves) shift; cmd_waves "$@" ;;
  report) cmd_report "$2" ;;
  base) base_branch ;;
  branch) cmd_branch "$2" ;;
  set) shift; cmd_set "$@" ;;
  mark-done) shift; cmd_mark_done "$@" ;;
  checkpoint) shift; cmd_checkpoint "$@" ;;
  sync) need_feature "$2"; _acquire_lock "$FDIR/.state"; merge_state; printf 'synced · '; status_line; _release_lock ;;
  feedback) shift; cmd_feedback "$@" ;;
  review-log) shift; cmd_review_log "$@" ;;
  slice-log) shift; cmd_slice_log "$@" ;;
  backprop) shift; cmd_backprop "$@" ;;
  gate) shift; cmd_gate "$@" ;;
  product-status) shift; cmd_product_status "$@" ;;
  run) shift; cmd_run "$@" ;;
  handoff) shift; cmd_handoff "$@" ;;
  red) shift; cmd_red "$@" ;;
  session-cfg) shift; [ -n "${1:-}" ] || die "usage: session-cfg <key> [default]"; _session_cfg "$1" "${2:-}"; echo ;;
  parallel-cfg) shift; [ -n "${1:-}" ] || die "usage: parallel-cfg <key> [default]"; _parallel_cfg "$1" "${2:-}"; echo ;;
  config-cmd) shift; [ -n "${1:-}" ] || die "usage: config-cmd <key> [app]"; df_config_cmd "$1" "${2:-}" && echo || exit 1 ;;
  ""|-h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" ;;
  *) die "unknown command '$1' (see --help)" ;;
esac
