#!/bin/bash
# stop-debug-check.sh — Stop hook: scan modified files for debug output statements
# defined in devflow/config.md ## Commands (debug-pattern; ADR 0024 — missing = skip).
# Warns the user via systemMessage (lib/emit.sh df_notify) when debug prints are found.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0

MODIFIED_FILES=$(
  {
    git diff --name-only HEAD 2>/dev/null
    git diff --name-only --cached 2>/dev/null
  } | sort -u
) || true

[ -z "$MODIFIED_FILES" ] && exit 0

matches_any_glob() {
  local name="$1" globs="$2" g
  [ -z "$globs" ] || [ "$globs" = "*" ] && return 0
  local IFS=','
  for g in $globs; do
    g="${g#"${g%%[![:space:]]*}"}"
    g="${g%"${g##*[![:space:]]}"}"
    [ -z "$g" ] && continue
    # shellcheck disable=SC2254
    case "$name" in $g) return 0 ;; esac
  done
  return 1
}

check_spec() {
  local spec="$1" files="$2" prefix="$3"
  local warnings="" entry pat globs result count filepath bn matches
  local IFS=';'
  for entry in $spec; do
    entry="${entry#"${entry%%[![:space:]]*}"}"
    entry="${entry%"${entry##*[![:space:]]}"}"
    [ -z "$entry" ] && continue
    case "$entry" in
      *:*.[A-Za-z0-9]*|*:*.*)
        pat="${entry%:*}"
        globs="${entry##*:}"
        ;;
      *)
        pat="$entry"
        globs="*"
        ;;
    esac
    result=""
    count=0
    while IFS= read -r filepath; do
      [ -z "$filepath" ] && continue
      case "$filepath" in
        devflow/*) continue ;;
      esac
      bn="${filepath##*/}"
      matches_any_glob "$bn" "$globs" || continue
      [ -f "$filepath" ] || continue
      count=$((count + 1))
      [ "$count" -gt 10 ] && break
      matches=$(grep -nE "$pat" "$filepath" 2>/dev/null) || true
      if [ -n "$matches" ]; then
        result="${result}  ${filepath}:"$'\n'"$(printf '%s\n' "$matches" | sed 's/^/    /')"$'\n'
      fi
    done <<< "$files"
    if [ -n "$result" ]; then
      warnings="${warnings}${prefix}pattern '${pat}' found:"$'\n'"${result}"
    fi
  done
  printf '%s' "$warnings"
}

WARNINGS=""
APPS_LIST=$(df_config_apps 2>/dev/null || true)
if [ -n "$APPS_LIST" ]; then
  while IFS='|' read -r app_name app_path; do
    [ -n "$app_name" ] && [ -n "$app_path" ] || continue
    SPEC=$(df_config_cmd "debug-pattern" "$app_name" 2>/dev/null || true)
    [ -n "$SPEC" ] || continue
    APP_FILES=$(printf '%s\n' "$MODIFIED_FILES" | awk -v p="${app_path}/" 'index($0, p) == 1')
    [ -n "$APP_FILES" ] || continue
    WARNINGS="${WARNINGS}$(check_spec "$SPEC" "$APP_FILES" "[$app_name] ")"
  done <<< "$APPS_LIST"
else
  SPEC=$(df_config_cmd "debug-pattern" 2>/dev/null || true)
  [ -n "$SPEC" ] && WARNINGS=$(check_spec "$SPEC" "$MODIFIED_FILES" "")
fi

if [ -n "$WARNINGS" ]; then
  df_notify "⚠️  DEBUG OUTPUT DETECTED in modified files:
${WARNINGS}Consider removing debug statements before committing."
fi

exit 0
