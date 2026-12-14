#!/usr/bin/env bash
# open-pr.sh — Deterministic git commit, push, PR creation, and status finalization
# Usage: bash open-pr.sh <commit|push|open|finalize|clean-tree> [options]
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"

usage() {
  cat <<'EOF'
Usage: open-pr.sh <subcommand> [options]

Subcommands:
  commit --feature F --message MSG [--file P]... [--no-ship-check]
                                    Clean session files, stage expected paths, commit if dirty
  push [--branch B]                 Push current/named branch only if no remote or ahead
  open --base B --title T --body-file F
                                    Idempotent PR (GitHub, gh) or MR (GitLab, glab) creation
  host                              Print the ~~vcs host: github | gitlab | unknown
  number                            Print the open PR/MR number for the current branch (empty if none)
  labels --pr N [--add a,b] [--remove c,d]
                                    Add/remove labels on the PR/MR
  automerge --pr N [--method squash|merge|rebase]
                                    Native auto-merge (never a direct merge, ADR 0037)
  comment --pr N --body-file F      Post a comment on the PR/MR
  review-comment --pr N --file P --line L [--end-line E] --body-file F
                                    Inline finding on a diff line (GitHub review comment at
                                    HEAD; GitLab: MR note with a permalink to the line)
  finalize <feature> [--no-push]    Set plan pr-opened + task done, commit & push status update
  clean-tree                        Exit 0 if working tree clean, 1 with dirty list otherwise
  -h, --help                        Show this help
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

command -v git >/dev/null 2>&1 || { echo "ERROR: git not installed" >&2; exit 2; }

SUBCMD="$1"
shift

# ~~vcs helpers (vcs_host, need_cli) live at plugin level, shared with devflow-ship
# shellcheck source=../../../scripts/vcs.sh
VCS_SH="$PLUGIN_ROOT/scripts/vcs.sh"
eval "$(sed -n '/^vcs_host() {/,/^}/p; /^need_cli() {/,/^}/p' "$VCS_SH")"

case "$SUBCMD" in
  commit)
    FEATURE="" MESSAGE="" SKIP_SHIP=false
    FILES=()
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --feature) FEATURE="$2"; shift 2 ;;
        --message) MESSAGE="$2"; shift 2 ;;
        --file) FILES+=("$2"); shift 2 ;;
        --no-ship-check) SKIP_SHIP=true; shift ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    [ -n "$FEATURE" ] || FEATURE=$(bash "$DEVFLOW_STATE" resolve 2>/dev/null || true)
    [ -n "$FEATURE" ] || { echo "ERROR: feature not resolved" >&2; exit 1; }
    [ -n "$MESSAGE" ] || { echo "ERROR: commit requires --message" >&2; exit 2; }

    if [ "$SKIP_SHIP" = false ] && [ -f "$DEVFLOW_STATE" ]; then
      bash "$DEVFLOW_STATE" check-shipped "$FEATURE" >/dev/null
    fi

    FDIR="devflow/features/$FEATURE"
    rm -f "$FDIR/.checkpoint.json" "$FDIR/handoff.md" "$FDIR/.test-owned" "$FDIR/.test-barrier.paths" "$FDIR/.test-barrier.ts" ".devflow-docs-packet.md" ".devflow-test-brief.md"
    rm -rf "$FDIR/.handoffs"

    if [ -z "$(git status --porcelain --untracked-files=all)" ]; then
      echo "Working tree clean — skipping commit."
      exit 0
    fi

    # Stage feature dir + explicit files (never git add .)
    [ -d "$FDIR" ] && git add -- "$FDIR"
    if [ "${#FILES[@]}" -gt 0 ]; then
      for f in "${FILES[@]}"; do
        [ -e "$f" ] && git add -- "$f"
      done
    elif [ -f "$FDIR/plan.md" ]; then
      while IFS= read -r pf; do
        [ -n "$pf" ] && [ -e "$pf" ] && git add -- "$pf"
      done < <(grep -E '^### [0-9]+\.' "$FDIR/plan.md" 2>/dev/null | grep -oE '`[^`]+`' | tr -d '`' | sort -u || true)
    fi
    [ -f devflow/context/registry.md ] && { git diff --quiet -- devflow/context/registry.md 2>/dev/null || git add -- devflow/context/registry.md; }
    [ -f devflow/context/product.md ] && { git diff --quiet -- devflow/context/product.md 2>/dev/null || git add -- devflow/context/product.md; }
    [ -n "$(git status --porcelain -- devflow/playbook.md 2>/dev/null)" ] && git add -- devflow/playbook.md
    [ -n "$(git status --porcelain -- devflow/docs 2>/dev/null)" ] && git add -- devflow/docs
    if [ -f devflow/config.md ] && grep -q '^## Docs[[:space:]]*$' devflow/config.md 2>/dev/null; then
      while IFS= read -r _doc; do
        [ -n "$_doc" ] && [ -e "$_doc" ] && [ -n "$(git status --porcelain -- "$_doc" 2>/dev/null)" ] && git add -- "$_doc"
      done < <(awk '/^## Docs[[:space:]]*$/{on=1;next} on&&/^## /{exit} on&&/^\|/{if($0~/^\|[[:space:]]*Doc[[:space:]]*\|/||$0~/^\|[[:space:]]*---/)next; split($0,c,"|"); d=c[2]; m=c[5]; gsub(/^[[:space:]]+|[[:space:]]+$/,"",d); gsub(/`/,"",d); gsub(/^[[:space:]]+|[[:space:]]+$/,"",m); if(d!=""&&(m=="sync"||m=="managed")) print d}' devflow/config.md)
    fi

    if git diff --cached --quiet; then
      echo "ERROR: dirty expected files exist but nothing staged" >&2
      exit 1
    fi
    git commit -m "$MESSAGE"
    UNSTAGED=$(git status --porcelain --untracked-files=all)
    if [ -n "$UNSTAGED" ]; then
      echo "Left unstaged:"
      printf '%s\n' "$UNSTAGED"
    fi
    ;;

  push)
    BRANCH=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --branch) BRANCH="$2"; shift 2 ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    [ -n "$BRANCH" ] || BRANCH=$(git rev-parse --abbrev-ref HEAD)
    if ! git rev-parse --verify "origin/$BRANCH" >/dev/null 2>&1 || [ "$(git rev-list --count "origin/$BRANCH..HEAD")" -gt 0 ]; then
      git push -u origin "$BRANCH"
    else
      echo "Remote origin/$BRANCH is already up to date."
    fi
    ;;

  host|number|labels|automerge|comment|review-comment)
    exec bash "$VCS_SH" "$SUBCMD" "$@"
    ;;

  open)
    HOST=$(vcs_host); need_cli "$HOST"
    BASE="" TITLE="" BODY_FILE=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --base) BASE="$2"; shift 2 ;;
        --title) TITLE="$2"; shift 2 ;;
        --body-file) BODY_FILE="$2"; shift 2 ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    [ -n "$TITLE" ] || { echo "ERROR: open requires --title" >&2; exit 2; }
    [ -n "$BODY_FILE" ] && [ -f "$BODY_FILE" ] || { echo "ERROR: open requires existing --body-file" >&2; exit 2; }
    [ -n "$BASE" ] || BASE=$(bash "$DEVFLOW_STATE" base)

    if [ "$HOST" = gitlab ]; then
      BRANCH=$(git branch --show-current)
      EXISTING_URL=$(glab mr view "$BRANCH" -F json 2>/dev/null | jq -r '.web_url // empty' 2>/dev/null || true)
      if [ -n "$EXISTING_URL" ]; then echo "$EXISTING_URL"; exit 0; fi
      glab mr create --source-branch "$BRANCH" --target-branch "$BASE" --title "$TITLE" --description "$(cat "$BODY_FILE")" --yes
      exit 0
    fi
    EXISTING_URL=$(gh pr view --json url -q .url 2>/dev/null || true)
    if [ -n "$EXISTING_URL" ]; then
      echo "$EXISTING_URL"
      exit 0
    fi
    gh pr create --base "$BASE" --title "$TITLE" --body-file "$BODY_FILE"
    ;;

  finalize)
    FEATURE="" NO_PUSH=false
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --no-push) NO_PUSH=true; shift ;;
        -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
        *) FEATURE="$1"; shift ;;
      esac
    done
    [ -n "$FEATURE" ] || FEATURE=$(bash "$DEVFLOW_STATE" resolve 2>/dev/null || true)
    [ -n "$FEATURE" ] || { echo "ERROR: feature not resolved" >&2; exit 1; }

    bash "$DEVFLOW_STATE" set plan pr-opened "$FEATURE"
    bash "$DEVFLOW_STATE" set task "done" "$FEATURE"
    bash "$DEVFLOW_STATE" product-status "$FEATURE" implemented >/dev/null 2>&1 || true

    FDIR="devflow/features/$FEATURE"
    [ -f "$FDIR/plan.md" ] && git add -- "$FDIR/plan.md"
    [ -f "$FDIR/task.md" ] && git add -- "$FDIR/task.md"
    [ -f devflow/context/registry.md ] && ! git diff --quiet -- devflow/context/registry.md 2>/dev/null && git add -- devflow/context/registry.md
    [ -f devflow/context/product.md ] && ! git diff --quiet -- devflow/context/product.md 2>/dev/null && git add -- devflow/context/product.md
    if [ -f devflow/board/board-data.js ]; then
      git add -- devflow/board/board-data.js devflow/board/board-data.json 2>/dev/null || true
    fi

    if ! git diff --cached --quiet; then
      git commit -m "chore: update task and plan status to pr-opened"
      if [ "$NO_PUSH" = false ]; then
        BRANCH=$(git rev-parse --abbrev-ref HEAD)
        git push origin "$BRANCH"
      fi
    fi
    echo "Finalized $FEATURE (pr-opened / done)."
    ;;

  clean-tree)
    DIRTY=$(git status --porcelain --untracked-files=all)
    if [ -z "$DIRTY" ]; then
      echo "Working tree clean."
      exit 0
    fi
    echo "Dirty files remain:"
    printf '%s\n' "$DIRTY"
    exit 1
    ;;

  *)
    echo "ERROR: unknown subcommand '$SUBCMD'" >&2
    usage >&2
    exit 2
    ;;
esac
