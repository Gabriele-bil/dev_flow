#!/usr/bin/env bash
# init-commit.sh — Phase-scoped commits on main for devflow.init (ADR 0051)
# Exit: 0 = committed or nothing to commit, 1 = git commit failed (hook), 2 = usage / precondition error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'USAGE'
Usage:
  init-commit.sh snapshot
  init-commit.sh leftovers
  init-commit.sh <scaffold|tooling|context|roadmap> [--project <name>] [--stack <list>] [--message <msg>] [--dry-run]

snapshot   record paths already dirty/untracked before devflow.init (.devflow-init-baseline.tmp);
           every later phase leaves them alone
leftovers  list changed paths no phase committed (exit 1 when any) — run after roadmap
scaffold   stack CLI output: sources, configs, lockfiles, .gitignore, layer folders/barrels
tooling    Makefile(s) rendered by the adapter
context    AGENTS.md, README.md, ARCHITECTURE.md, DESIGN.md, PRODUCT.md (+ per app), .mcp.json,
           .impeccable/, devflow/ (config, context, adr, design, playbook, docs, indexes) except plans/ and features/
roadmap    devflow/plans/, devflow/features/, devflow/context/product.md, devflow/design/pages.md,
           devflow/**/README.md

Every phase also takes a dirty .gitignore. Stages only the phase's paths (never `git add .`), never runtime files (.devflow-*, *.tmp), never
the snapshot set. Commits on main only; never --no-verify. Prints: committed <phase>: <sha> (<n> files)
USAGE
}

BASELINE=".devflow-init-baseline.tmp"
die() { echo "ERROR: $1" >&2; exit "${2:-2}"; }

[ $# -gt 0 ] || { usage >&2; exit 2; }
case "$1" in -h|--help) usage; exit 0 ;; esac
PHASE="$1"; shift
PROJECT="project" STACK="" MSG="" DRY_RUN=0
while [ $# -gt 0 ]; do
  case "$1" in
    --project) PROJECT="${2:-}"; shift 2 ;;
    --stack) STACK="${2:-}"; shift 2 ;;
    --message) MSG="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    *) die "unknown option '$1'" ;;
  esac
done

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || die "not inside a git repository (run scaffolding-matrix.md §2 first)"
cd "$(git rev-parse --show-toplevel)"

# Changed paths (untracked expanded, ignored excluded), one per line; renames → new path
changed_paths() {
  git status --porcelain --untracked-files=all | sed -E 's/^.. //; s/^"(.*)"$/\1/; s/^.* -> //'
}

if [ "$PHASE" = "snapshot" ]; then
  changed_paths > "$BASELINE"
  echo "snapshot: $(grep -c . "$BASELINE" || true) pre-existing path(s) excluded from init commits"
  exit 0
fi

is_runtime() {
  case "$1" in
    .devflow-*|*/.devflow-*|*.tmp) return 0 ;;
  esac
  return 1
}

in_baseline() { [ -f "$BASELINE" ] && grep -qxF -- "$1" "$BASELINE"; }

if [ "$PHASE" = "leftovers" ]; then
  left=0
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    is_runtime "$f" && continue
    in_baseline "$f" && continue
    echo "uncommitted: $f"; left=$((left + 1))
  done < <(changed_paths)
  [ "$left" -eq 0 ] && { echo "leftovers: none"; exit 0; }
  echo "leftovers: $left path(s)"; exit 1
fi

case "$PHASE" in scaffold|tooling|context|roadmap) ;; *) die "unknown phase '$PHASE'" ;; esac

branch=$(git symbolic-ref --short -q HEAD || true)
[ "$branch" = "main" ] || die "init commits go to main (current: ${branch:-detached}) — switch or ask the user"
git diff --cached --quiet 2>/dev/null || die "index already has staged changes — commit or unstage them first"

phase_of() {
  case "$1" in
    devflow/plans/*|devflow/features/*|devflow/context/product.md|devflow/design/pages.md) echo roadmap ;;
    devflow/README.md|devflow/*/README.md) echo roadmap ;;
    devflow/*|AGENTS.md|README.md|ARCHITECTURE.md|DESIGN.md|PRODUCT.md|.mcp.json|.impeccable/*) echo context ;;
    */ARCHITECTURE.md|*/DESIGN.md|*/PRODUCT.md) echo context ;;
    Makefile|*/Makefile) echo tooling ;;
    *) echo scaffold ;;
  esac
}

# Context commit owns the indexes it wrote; roadmap re-stages them only if they changed again.
owns() {
  local want="$1" path="$2" p
  [ "$path" = ".gitignore" ] && return 0
  p=$(phase_of "$path")
  if [ "$want" = context ] && [ "$p" = roadmap ]; then
    case "$path" in devflow/README.md|devflow/context/README.md|devflow/adr/README.md|devflow/design/README.md|devflow/docs/README.md|devflow/architecture/README.md) return 0 ;; esac
  fi
  [ "$p" = "$want" ]
}

FILES=()
while IFS= read -r f; do
  [ -n "$f" ] || continue
  is_runtime "$f" && continue
  in_baseline "$f" && continue
  owns "$PHASE" "$f" && FILES+=("$f")
done < <(changed_paths)

if [ ${#FILES[@]} -eq 0 ]; then
  echo "nothing to commit ($PHASE)"
  exit 0
fi

if [ -z "$MSG" ]; then
  case "$PHASE" in
    scaffold) MSG="chore(init): scaffold ${PROJECT} workspace${STACK:+ ($STACK)}" ;;
    tooling)  MSG="build(init): add project Makefile" ;;
    context)  MSG="docs(init): add DevFlow context, ADR-001, architecture and README" ;;
    roadmap)  MSG="docs(init): add project blueprint and task roadmap" ;;
  esac
fi

if [ "$DRY_RUN" -eq 1 ]; then
  echo "would commit ($PHASE): $MSG"
  printf '  %s\n' "${FILES[@]}"
  exit 0
fi

git add -A -- "${FILES[@]}"
if ! git commit -q -m "$MSG"; then
  git reset -q -- "${FILES[@]}" 2>/dev/null || true
  die "git commit failed for phase $PHASE (pre-commit hook?) — fix the reported problem, never --no-verify" 1
fi
echo "committed $PHASE: $(git rev-parse --short HEAD) (${#FILES[@]} files)"
