#!/usr/bin/env bash
# resolve-entry.sh — Classify devflow.auto's first argument: raw idea, task.md entry or plan.md entry
# Exit: 0 = entry resolved (key=value lines), 1 = not a task.md/plan.md reference → idea mode,
#       2 = reference to an existing feature that cannot be resumed by devflow.auto (reason printed)
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage: resolve-entry.sh <argument> [--beautify]
<argument>: path or link to devflow/features/NNN_slug/task.md or plan.md — relative, absolute,
file:// URL, or a web link (GitHub/GitLab blob) whose path ends in devflow/features/NNN_slug/(task|plan).md.
Prints on success:
  mode=task|plan  feature=NNN_slug  dir=devflow/features/NNN_slug
  task_status=…  plan_status=…|none  markers=<n>  branch=…  app=…|none
  from=plan|implement|beautify|test|ship|pr  until=pr
--beautify: an `implemented` plan resumes at beautify instead of test.
Exit 1 → treat the argument as a raw idea. Exit 2 → stop before arming (reason on stdout).
USAGE
}

[ $# -gt 0 ] || { usage >&2; exit 1; }
case "$1" in -h|--help) usage; exit 0 ;; esac
ARG="$1"; shift
BEAUTIFY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --beautify) BEAUTIFY=1; shift ;;
    *) echo "ERROR: unknown option '$1'" >&2; exit 1 ;;
  esac
done

# Normalize: strip file:// and URL query/fragment, decode %20, keep the devflow/features/... tail
ref="$ARG"
ref="${ref#file://}"
ref="${ref%%\?*}"; ref="${ref%%#*}"
ref=$(printf '%s' "$ref" | sed 's/%20/ /g')
case "$ref" in
  *task.md|*plan.md) ;;
  *) exit 1 ;;
esac
tail=$(printf '%s' "$ref" | sed -nE 's#^.*(devflow/features/[0-9]{3}_[^/]+/(task|plan)\.md)$#\1#p')
[ -n "$tail" ] || { echo "reason=not under devflow/features/NNN_slug/ — not a DevFlow feature file"; exit 2; }

root=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$root"
file="$tail"
dir="${file%/*}"
feature="${dir##*/}"
kind="${file##*/}"; kind="${kind%.md}"

[ -f "$dir/task.md" ] || { echo "reason=$dir/task.md not found in this checkout (pull or switch to the branch that has it)"; exit 2; }
[ "$kind" = task ] || [ -f "$dir/plan.md" ] || { echo "reason=$dir/plan.md not found"; exit 2; }

field() { sed -nE "s/^\*\*$1:\*\*[[:space:]]*//p" "$2" 2>/dev/null | head -1 | sed -E 's/[[:space:]]+$//'; }

task_status=$(field Status "$dir/task.md")
markers=$(grep -c '\[NEEDS CLARIFICATION' "$dir/task.md" || true)
branch=$(field Branch "$dir/task.md")
app=$(field App "$dir/task.md")
plan_status=none
if [ -f "$dir/plan.md" ]; then
  plan_status=$(field Status "$dir/plan.md")
  pb=$(field Branch "$dir/plan.md"); [ -n "$pb" ] && branch="$pb"
  pa=$(field App "$dir/plan.md"); [ -n "$pa" ] && app="$pa"
fi
[ -n "$branch" ] || { echo "reason=$dir/task.md has no **Branch:** header"; exit 2; }
[ "$task_status" != "done" ] || { echo "reason=$feature already delivered (task.md Status done)"; exit 2; }

mode="$kind"
# A task.md entry whose plan already exists continues from the plan (devflow-plan refuses a plan past ready)
[ "$plan_status" != none ] && mode=plan

if [ "$mode" = task ]; then
  case "$task_status" in draft|clarified) ;; *) echo "reason=task.md Status '$task_status' — expected draft"; exit 2 ;; esac
  from=plan
else
  case "$plan_status" in
    ready|implementing) from=implement ;;
    implemented) if [ "$BEAUTIFY" -eq 1 ]; then from="beautify"; else from="test"; fi ;;
    beautified) from="test" ;;
    tested) from=ship ;;
    shipped) from="pr" ;;
    pr-opened) echo "reason=$feature already has an open PR (plan.md Status pr-opened)"; exit 2 ;;
    blocked) echo "reason=$feature is blocked — run devflow.resume first"; exit 2 ;;
    *) echo "reason=plan.md Status '${plan_status:-missing}' is not a pipeline status — run devflow.resume"; exit 2 ;;
  esac
fi

printf 'mode=%s\nfeature=%s\ndir=%s\ntask_status=%s\nplan_status=%s\nmarkers=%s\nbranch=%s\napp=%s\nfrom=%s\nuntil=pr\n' \
  "$mode" "$feature" "$dir" "$task_status" "$plan_status" "$markers" "$branch" "${app:-none}" "$from"
