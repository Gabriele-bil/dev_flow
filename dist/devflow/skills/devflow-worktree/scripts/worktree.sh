#!/usr/bin/env bash
# worktree.sh — Manage isolated git worktrees with port offsets and overlap checks
# Usage: bash worktree.sh <create|list|remove> [feature-name] [options]
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
DEVFLOW_STATE="${DEVFLOW_STATE:-$PLUGIN_ROOT/scripts/devflow-state.sh}"
WT_FILE="${DEVFLOW_WORKTREES_FILE:-.devflow-worktrees.json}"

usage() {
  cat <<'EOF'
Usage: worktree.sh <create|list|remove> [feature-name] [options]

Subcommands:
  list                                 List active DevFlow worktrees
  create [feature] [--app A] [--base-port N] [--type feat]
                                       Create worktree, assign port offset, check overlaps
  remove <feature> [--force]           Remove worktree and its .devflow-worktrees.json entry
  -h, --help                           Show this help
EOF
}

if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  exit 0
fi

command -v git >/dev/null 2>&1 || { echo "ERROR: git not installed" >&2; exit 2; }
command -v jq >/dev/null 2>&1 || { echo "ERROR: jq not installed. Run: brew install jq" >&2; exit 2; }

SUBCMD="$1"
shift

ensure_wt_file() {
  [ -f "$WT_FILE" ] || printf '{"worktrees":[]}\n' > "$WT_FILE"
}

default_base_port() {
  local adapter="$1"
  case "$adapter" in
    nextjs|nestjs) echo 3000 ;;
    angular)       echo 4200 ;;
    flutter)       echo 8080 ;;
    threejs)       echo 5173 ;;
    *)             echo 0 ;;
  esac
}

resolve_base_port() {
  local app="${1:-}" port="" adapter=""
  if [ -f "$DEVFLOW_STATE" ] && [ -f devflow/config.md ]; then
    port=$(bash "$DEVFLOW_STATE" config-cmd dev-port ${app:+"$app"} 2>/dev/null || true)
  fi
  if [[ "$port" =~ ^[0-9]+$ ]]; then
    echo "$port"
    return 0
  fi
  if [ -f devflow/config.md ]; then
    adapter=$(grep -m1 '^\*\*Adapter:\*\*' devflow/config.md 2>/dev/null | sed 's/^\*\*Adapter:\*\*[[:space:]]*//' | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
  fi
  default_base_port "$adapter"
}

case "$SUBCMD" in
  list)
    if [ ! -f "$WT_FILE" ] || [ "$(jq '.worktrees | length' "$WT_FILE" 2>/dev/null || echo 0)" -eq 0 ]; then
      echo "No active worktrees."
      exit 0
    fi
    printf '%-34s  %-28s  %-20s  %-6s  %-6s  %s\n' "PATH" "BRANCH" "FEATURE" "OFFSET" "PORT" "CREATED"
    jq -r '.worktrees[] | [.path, .branch, .feature, (.port_offset|tostring), (.assigned_port|tostring), .created] | @tsv' "$WT_FILE" \
      | while IFS=$'\t' read -r p b f o ap c; do
          printf '%-34s  %-28s  %-20s  %-6s  %-6s  %s\n' "$p" "$b" "$f" "$o" "$ap" "$c"
        done
    ;;

  create)
    FEATURE_ARG="" APP="" BASE_PORT_ARG="" BRANCH_TYPE="feat"
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --app) APP="$2"; shift 2 ;;
        --base-port) BASE_PORT_ARG="$2"; shift 2 ;;
        --type) BRANCH_TYPE="$2"; shift 2 ;;
        -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
        *) FEATURE_ARG="$1"; shift ;;
      esac
    done

    git rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR: not a git repository" >&2; exit 1; }
    REPO_ROOT=$(git rev-parse --show-toplevel)
    REPO_NAME=$(basename "$REPO_ROOT")

    FEATURE=""
    if [ -n "$FEATURE_ARG" ] && [ -d "devflow/features/$FEATURE_ARG" ]; then
      FEATURE="$FEATURE_ARG"
    elif [ -f "$DEVFLOW_STATE" ]; then
      FEATURE=$(bash "$DEVFLOW_STATE" resolve "$FEATURE_ARG" 2>/dev/null || true)
    fi
    [ -n "$FEATURE" ] || FEATURE="$FEATURE_ARG"
    [ -n "$FEATURE" ] || { echo "ERROR: no feature resolved" >&2; exit 1; }

    # Strip NNN_ prefix for folder name if needed, keep full FEATURE for registry
    WT_SLUG="$FEATURE"
    BRANCH=""
    if [ -f "devflow/features/$FEATURE/task.md" ]; then
      BRANCH=$(grep -m1 '^\*\*Branch:\*\*' "devflow/features/$FEATURE/task.md" 2>/dev/null | sed 's/^\*\*Branch:\*\*[[:space:]]*//' | tr -d '\r' | sed 's/[[:space:]]*$//' || true)
    fi
    [ -n "$BRANCH" ] || BRANCH="${BRANCH_TYPE}/${FEATURE}"

    ensure_wt_file
    if jq -e --arg f "$FEATURE" '.worktrees[] | select(.feature == $f)' "$WT_FILE" >/dev/null 2>&1; then
      echo "ERROR: worktree already exists for feature $FEATURE" >&2
      exit 1
    fi
    if git worktree list --porcelain | grep -qF "branch refs/heads/$BRANCH"; then
      echo "ERROR: branch $BRANCH is already checked out in another worktree" >&2
      exit 1
    fi

    # File List overlap warning against active worktree features
    if [ -f "devflow/features/$FEATURE/plan.md" ]; then
      NEW_FILES=$(grep -E '^### [0-9]+\.' "devflow/features/$FEATURE/plan.md" 2>/dev/null | grep -oE '`[^`]+`' | tr -d '`' | sort -u || true)
      if [ -n "$NEW_FILES" ]; then
        while IFS= read -r other; do
          [ -n "$other" ] || continue
          OPLAN="devflow/features/$other/plan.md"
          [ -f "$OPLAN" ] || continue
          OFILES=$(grep -E '^### [0-9]+\.' "$OPLAN" 2>/dev/null | grep -oE '`[^`]+`' | tr -d '`' | sort -u || true)
          COMMON=$(comm -12 <(printf '%s\n' "$NEW_FILES") <(printf '%s\n' "$OFILES") || true)
          if [ -n "$COMMON" ]; then
            echo "WARN: file overlap with worktree $other: $(printf '%s' "$COMMON" | tr '\n' ' ')" >&2
          fi
        done < <(jq -r '.worktrees[].feature' "$WT_FILE" 2>/dev/null || true)
      fi
    fi

    OFFSET=0
    while jq -e --argjson o "$OFFSET" '.worktrees[] | select(.port_offset == $o)' "$WT_FILE" >/dev/null 2>&1; do
      OFFSET=$((OFFSET + 10))
    done

    BASE_PORT="${BASE_PORT_ARG:-$(resolve_base_port "$APP")}"
    ASSIGNED_PORT=0
    if [ "${BASE_PORT:-0}" -gt 0 ]; then
      ASSIGNED_PORT=$((BASE_PORT + OFFSET))
    fi

    WT_PATH="../${REPO_NAME}-worktrees/${WT_SLUG}"
    mkdir -p "$(dirname "$WT_PATH")"
    if git rev-parse --verify "$BRANCH" >/dev/null 2>&1; then
      git worktree add "$WT_PATH" "$BRANCH" >/dev/null
    else
      git worktree add "$WT_PATH" -b "$BRANCH" >/dev/null
    fi

    CREATED=$(date -u +"%Y-%m-%dT%H:%M:%SZ")
    TMP=$(mktemp "${WT_FILE}.XXXXXX")
    jq --arg f "$FEATURE" --arg b "$BRANCH" --arg p "$WT_PATH" \
       --argjson o "$OFFSET" --argjson ap "$ASSIGNED_PORT" --arg c "$CREATED" \
       '.worktrees += [{feature: $f, branch: $b, path: $p, port_offset: $o, assigned_port: $ap, created: $c}]' \
       "$WT_FILE" > "$TMP" && mv "$TMP" "$WT_FILE"

    echo "✅ Worktree created: $WT_PATH"
    echo "Branch: $BRANCH"
    if [ "$ASSIGNED_PORT" -gt 0 ]; then
      echo "Dev-server port: $ASSIGNED_PORT (base $BASE_PORT + offset $OFFSET)"
    fi
    ;;

  remove)
    TARGET="" FORCE=""
    while [[ $# -gt 0 ]]; do
      case "$1" in
        --force) FORCE="--force"; shift ;;
        -*) echo "ERROR: unknown option $1" >&2; exit 2 ;;
        *) TARGET="$1"; shift ;;
      esac
    done
    [ -n "$TARGET" ] || { echo "ERROR: remove requires <feature-name>" >&2; exit 2; }
    [ -f "$WT_FILE" ] || { echo "ERROR: no $WT_FILE found" >&2; exit 1; }

    WT_PATH=$(jq -r --arg t "$TARGET" '.worktrees[] | select(.feature == $t or .path == $t) | .path' "$WT_FILE" | head -1)
    [ -n "$WT_PATH" ] || { echo "ERROR: worktree not found for $TARGET" >&2; exit 1; }

    git worktree remove "$WT_PATH" ${FORCE:+"$FORCE"} >/dev/null
    TMP=$(mktemp "${WT_FILE}.XXXXXX")
    jq --arg t "$TARGET" '.worktrees = [.worktrees[] | select(.feature != $t and .path != $t)]' "$WT_FILE" > "$TMP" && mv "$TMP" "$WT_FILE"
    echo "Removed worktree $WT_PATH ($TARGET)."
    ;;

  *)
    echo "ERROR: unknown subcommand '$SUBCMD'" >&2
    usage >&2
    exit 2
    ;;
esac
