#!/usr/bin/env bash
# vcs.sh — ~~vcs primitives shared by devflow-pr and devflow-ship
# (references/connectors.md, ADR 0048): GitHub through gh, GitLab through glab.
# Usage: bash vcs.sh <host|number|labels|automerge|comment|review-comment> [options]
#   host                              github | gitlab | unknown (DEVFLOW_VCS → devflow/config.md
#                                     ## Connectors vcs → origin remote)
#   number                            open PR/MR number for the current branch (empty if none)
#   labels --pr N [--add a,b] [--remove c,d]
#   automerge --pr N [--method squash|merge|rebase]   native auto-merge only (ADR 0037)
#   comment --pr N --body-file F
#   review-comment --pr N --file P --line L [--end-line E] --body-file F
#                                     GitHub review comment at HEAD; GitLab MR note with permalink
set -euo pipefail
export LC_ALL=C

# vcs_host — ~~vcs (references/connectors.md): DEVFLOW_VCS, else devflow/config.md
# ## Connectors `vcs`, else the origin remote host.
vcs_host() {
  local v="${DEVFLOW_VCS:-}" url
  if [ -z "$v" ] && [ -f devflow/config.md ]; then
    v=$(awk '/^## Connectors/{on=1;next} on&&/^## /{exit} on&&/^\|[[:space:]]*vcs[[:space:]]*\|/{gsub(/[|` ]/,"",$0); sub(/^vcs/,""); print; exit}' devflow/config.md)
  fi
  case "$v" in github|gitlab) echo "$v"; return ;; esac
  url=$(git remote get-url origin 2>/dev/null || true)
  case "$url" in
    *github.com*|*github.*) echo github ;;
    *gitlab*) echo gitlab ;;
    *) if command -v glab >/dev/null 2>&1 && ! command -v gh >/dev/null 2>&1; then echo gitlab; elif [ -n "$url" ]; then echo github; else echo unknown; fi ;;
  esac
}
need_cli() {
  local h="$1"
  if [ "$h" = gitlab ]; then
    command -v glab >/dev/null 2>&1 || { echo "ERROR: glab CLI not installed. Install GitLab CLI (brew install glab)" >&2; exit 2; }
  else
    command -v gh >/dev/null 2>&1 || { echo "ERROR: gh CLI not installed. Install GitHub CLI (brew install gh)" >&2; exit 2; }
  fi
}

[ $# -gt 0 ] || { sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 2; }
SUBCMD="$1"; shift
case "$SUBCMD" in
  host)
    vcs_host
    ;;

  number)
    HOST=$(vcs_host); need_cli "$HOST"
    if [ "$HOST" = gitlab ]; then
      glab mr view "$(git branch --show-current)" -F json 2>/dev/null | jq -r '.iid // empty' 2>/dev/null || true
    else
      gh pr view --json number -q .number 2>/dev/null || true
    fi
    ;;

  review-comment)
    HOST=$(vcs_host); need_cli "$HOST"
    PR="" FILE="" LINE="" END="" BODY_FILE=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --pr) PR="$2"; shift 2 ;;
        --file) FILE="$2"; shift 2 ;;
        --line) LINE="$2"; shift 2 ;;
        --end-line) END="$2"; shift 2 ;;
        --body-file) BODY_FILE="$2"; shift 2 ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    [ -n "$PR" ] && [ -n "$FILE" ] && [[ "$LINE" =~ ^[0-9]+$ ]] && [ -f "$BODY_FILE" ] \
      || { echo "ERROR: review-comment requires --pr, --file, numeric --line and an existing --body-file" >&2; exit 2; }
    SHA=$(git rev-parse HEAD)
    if [ "$HOST" = gitlab ]; then
      URL=$(git remote get-url origin | sed -E 's#^git@([^:]+):#https://\1/#; s#\.git$##')
      { printf '**%s:%s%s** — %s/-/blob/%s/%s#L%s%s\n\n' "$FILE" "$LINE" "${END:+-$END}" "$URL" "$SHA" "$FILE" "$LINE" "${END:+-$END}"; cat "$BODY_FILE"; } > "$BODY_FILE.note"
      glab mr note "$PR" --message "$(cat "$BODY_FILE.note")"
      rm -f "$BODY_FILE.note"
    else
      ARGS=(-f "body=$(cat "$BODY_FILE")" -f "commit_id=$SHA" -f "path=$FILE" -F "line=${END:-$LINE}" -f side=RIGHT)
      [ -n "$END" ] && ARGS+=(-F "start_line=$LINE" -f start_side=RIGHT)
      gh api "repos/{owner}/{repo}/pulls/$PR/comments" "${ARGS[@]}" >/dev/null
    fi
    ;;

  labels|automerge|comment)
    HOST=$(vcs_host); need_cli "$HOST"
    PR="" ADD="" REMOVE="" METHOD="squash" BODY_FILE=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --pr) PR="$2"; shift 2 ;;
        --add) ADD="$2"; shift 2 ;;
        --remove) REMOVE="$2"; shift 2 ;;
        --method) METHOD="$2"; shift 2 ;;
        --body-file) BODY_FILE="$2"; shift 2 ;;
        *) echo "ERROR: unknown option $1" >&2; exit 2 ;;
      esac
    done
    [ -n "$PR" ] || { echo "ERROR: $SUBCMD requires --pr" >&2; exit 2; }
    case "$SUBCMD:$HOST" in
      labels:gitlab)
        [ -n "$ADD" ] && glab mr update "$PR" --label "$ADD"
        [ -n "$REMOVE" ] && glab mr update "$PR" --unlabel "$REMOVE"
        ;;
      labels:*)
        ARGS=()
        IFS=',' read -r -a A <<< "$ADD"; for l in ${A[@]+"${A[@]}"}; do [ -n "$l" ] && ARGS+=(--add-label "$l"); done
        IFS=',' read -r -a R <<< "$REMOVE"; for l in ${R[@]+"${R[@]}"}; do [ -n "$l" ] && ARGS+=(--remove-label "$l"); done
        [ ${#ARGS[@]} -gt 0 ] && gh pr edit "$PR" "${ARGS[@]}"
        ;;
      automerge:gitlab) glab mr merge "$PR" --auto-merge "--$METHOD" --yes ;;
      automerge:*) gh pr merge "$PR" --auto "--$METHOD" ;;
      comment:gitlab)
        [ -f "$BODY_FILE" ] || { echo "ERROR: comment requires --body-file" >&2; exit 2; }
        glab mr note "$PR" --message "$(cat "$BODY_FILE")" ;;
      comment:*)
        [ -f "$BODY_FILE" ] || { echo "ERROR: comment requires --body-file" >&2; exit 2; }
        gh pr comment "$PR" --body-file "$BODY_FILE" ;;
    esac
    ;;

  -h|--help) sed -n '2,/^set -euo/p' "$0" | sed '$d; s/^# \{0,1\}//' ;;
  *) echo "ERROR: unknown subcommand $SUBCMD" >&2; exit 2 ;;
esac
