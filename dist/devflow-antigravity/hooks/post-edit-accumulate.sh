#!/bin/bash
# PostToolUse hook: accumulates modified file paths into .devflow-changed-files.tmp
# Triggered after file write/edit tools (both hosts; see lib/payload.sh DF_TOOL).
# Also triggers board.sh --sync --quiet when a DevFlow artifact or state file
# is modified and devflow/board/index.html exists.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
SCRIPT_DIR="$HOOK_DIR"

df_read_input || exit 0
df_is_edit || exit 0

FILE_PATH="$DF_FILE"
[[ -z "$FILE_PATH" ]] && exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
TMP_FILE="${DEVFLOW_CHANGED_FILES_TMP:-$WORKSPACE_ROOT/.devflow-changed-files.tmp}"

# Whole-line match: "a.ts" must not count as present because "data.ts" is
df_lock "$TMP_FILE" || exit 0
if [[ ! -f "$TMP_FILE" ]] || ! grep -qxF -- "$FILE_PATH" "$TMP_FILE" 2>/dev/null; then
  printf '%s\n' "$FILE_PATH" >> "$TMP_FILE"
fi
df_unlock "$TMP_FILE"
df_gitignore ".devflow-changed-files.tmp"

# Auto-sync DevFlow Board if a feature doc, blueprint, ADR, or state file changed
if [ -f "$WORKSPACE_ROOT/devflow/board/index.html" ]; then
  if echo "$FILE_PATH" | grep -qE '(devflow/features/|devflow/plans/|devflow/adr/|\.devflow-state\.json|\.devflow-metrics/)'; then
    BOARD_SH="$SCRIPT_DIR/../skills/devflow-board/scripts/board.sh"
    [ ! -f "$BOARD_SH" ] && BOARD_SH="$WORKSPACE_ROOT/templates/devflow/skills/devflow-board/scripts/board.sh"
    if [ -f "$BOARD_SH" ]; then
      (cd "$WORKSPACE_ROOT" && bash "$BOARD_SH" --sync --quiet >/dev/null 2>&1) || true
    fi
  fi
fi

# Auto-regenerate recursive devflow/ README.md indexes (async hook, doc 13 §2.2)
REL_PATH="${FILE_PATH#"$WORKSPACE_ROOT/"}"
DOCS_INDEX_SH="$SCRIPT_DIR/../scripts/docs-index.sh"
[ ! -f "$DOCS_INDEX_SH" ] && DOCS_INDEX_SH="$WORKSPACE_ROOT/templates/devflow/scripts/docs-index.sh"
if [ -f "$DOCS_INDEX_SH" ] && [ -d "$WORKSPACE_ROOT/devflow" ]; then
  IDX_TARGET=""
  case "$REL_PATH" in
    devflow/board/*|devflow/config.md|*/README.md|README.md) ;;
    devflow/features/*) IDX_TARGET="devflow/features" ;;
    devflow/*.md)  # case * also matches "/", so this covers nested docs
      IDX_TARGET=$(dirname "$REL_PATH")
      ;;
    ARCHITECTURE.md|*/ARCHITECTURE.md)
      [ -d "$WORKSPACE_ROOT/devflow/architecture" ] && IDX_TARGET="devflow/architecture"
      ;;
    DESIGN.md|*/DESIGN.md|PRODUCT.md|*/PRODUCT.md)
      [ -d "$WORKSPACE_ROOT/devflow/design" ] && IDX_TARGET="devflow/design"
      ;;
  esac
  if [ -n "$IDX_TARGET" ] && [ -d "$WORKSPACE_ROOT/$IDX_TARGET" ]; then
    bash "$DOCS_INDEX_SH" --root "$WORKSPACE_ROOT" "$IDX_TARGET" >/dev/null 2>&1 || true
  fi
fi

exit 0
