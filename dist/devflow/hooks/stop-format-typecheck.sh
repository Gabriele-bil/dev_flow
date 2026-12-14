#!/bin/bash
# Stop hook: runs format/lint/analyze from devflow/config.md ## Commands on
# files accumulated in .devflow-changed-files.tmp (ADR 0024 — missing key = skip).
# Registered with asyncRewake (ADR 0047): it runs in the background after the
# turn ends and wakes Claude only when a check reports issues (lib/emit.sh
# df_rewake: body on stderr, exit 2); a clean run says nothing. Antigravity
# registers it synchronously and gets the report as a notice (df_notify).
# Silent when a run is armed (run-mode steps verify themselves) or when the
# skills already stamped lint/analyze on this exact tree (scripts/verify-stamp.sh).
# Bounded by timeout/gtimeout 60 per command and the 90 s hook timeout,
# and skipped entirely in run mode or when the verify stamp is fresh.

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0

WORKSPACE_ROOT="$DF_WORKSPACE"
TMP_FILE="${DEVFLOW_CHANGED_FILES_TMP:-$WORKSPACE_ROOT/.devflow-changed-files.tmp}"

[[ -f "$TMP_FILE" && -s "$TMP_FILE" ]] || exit 0

CHANGED_FILES=()
df_lock "$TMP_FILE" || exit 0
while IFS= read -r line || [[ -n "$line" ]]; do
  [[ -z "$line" ]] && continue
  line="$(df_rel_path "$line")"
  case "$line" in
    devflow/*|.devflow-*) continue ;;
  esac
  [[ -f "$WORKSPACE_ROOT/$line" ]] && CHANGED_FILES+=("$line")
done < "$TMP_FILE"
rm -f "$TMP_FILE"
df_unlock "$TMP_FILE"
[[ ${#CHANGED_FILES[@]} -eq 0 ]] && exit 0

[[ -f "$WORKSPACE_ROOT/.devflow-run.json" ]] && exit 0
STAMP_SH="$HOOK_DIR/../scripts/verify-stamp.sh"
[[ -f "$STAMP_SH" ]] && bash "$STAMP_SH" check >/dev/null 2>&1 && exit 0

if command -v timeout >/dev/null 2>&1; then
  TIMEOUT=(timeout 60)
elif command -v gtimeout >/dev/null 2>&1; then
  TIMEOUT=(gtimeout 60)
else
  TIMEOUT=()
fi

MAX_OUTPUT_CHARS="${DEVFLOW_TYPECHECK_MAX_CHARS:-2500}"
HEAD_LINES="${DEVFLOW_TYPECHECK_HEAD:-20}"
TAIL_LINES="${DEVFLOW_TYPECHECK_TAIL:-15}"

HOOK_MANAGER_COVERS_LINT=0
HOOK_MANAGER_COVERS_TYPECHECK=0
if [[ -z "${DEVFLOW_FORCE_TYPECHECK:-}" ]]; then
  HOOK_MGR_FILES=()
  [[ -f "$WORKSPACE_ROOT/.husky/pre-commit" ]] && HOOK_MGR_FILES+=("$WORKSPACE_ROOT/.husky/pre-commit")
  [[ -f "$WORKSPACE_ROOT/lefthook.yml" ]] && HOOK_MGR_FILES+=("$WORKSPACE_ROOT/lefthook.yml")
  [[ -f "$WORKSPACE_ROOT/.lefthook.yml" ]] && HOOK_MGR_FILES+=("$WORKSPACE_ROOT/.lefthook.yml")

  for f in "${HOOK_MGR_FILES[@]}"; do
    grep -qE 'lint|format' "$f" 2>/dev/null && HOOK_MANAGER_COVERS_LINT=1
    grep -qE 'tsc|typecheck|analyze' "$f" 2>/dev/null && HOOK_MANAGER_COVERS_TYPECHECK=1
  done
fi

run_cmd() {
  local label="$1"
  shift
  local output
  output=$(${TIMEOUT[@]+"${TIMEOUT[@]}"} "$@" 2>&1)
  local exit_code=$?
  if [[ $exit_code -eq 0 ]]; then
    printf '✓ %s: ok\n' "$label"
  else
    local chars=${#output}
    if [[ "$chars" -gt "$MAX_OUTPUT_CHARS" ]]; then
      local total
      total=$(printf '%s\n' "$output" | wc -l | tr -d ' ')
      output=$(printf '%s\n' "$output" | awk -v head="$HEAD_LINES" -v tail="$TAIL_LINES" -v total="$total" '
        NR <= head || NR > total - tail { print; next }
      ')
      output="${output}
  … [output truncated, ${chars} chars raw] …"
    fi
    printf '⚠ %s issues:\n%s\n' "$label" "$output"
  fi
  return 0
}

matches_any_glob() {
  local name="$1" globs="$2" g
  [ -z "$globs" ] && return 0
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

run_key_for_group() {
  local key="$1" app="$2" cwd="$3"
  local cmd_str
  cmd_str=$(df_config_cmd "$key" "$app" 2>/dev/null || true)
  [[ -n "$cmd_str" ]] || return 0

  if [[ ( "$key" == "format" || "$key" == "lint" ) && $HOOK_MANAGER_COVERS_LINT -eq 1 ]]; then
    printf '⏭ %s: already covered by pre-commit hook manager, skipping\n' "$cmd_str"
    return 0
  fi
  if [[ "$key" == "analyze" && $HOOK_MANAGER_COVERS_TYPECHECK -eq 1 ]]; then
    printf '⏭ %s: already covered by pre-commit hook manager, skipping\n' "$cmd_str"
    return 0
  fi

  local raw_tokens=() args=() tok globs="" matched=() f bn
  read -r -a raw_tokens <<< "$cmd_str"
  [[ ${#raw_tokens[@]} -gt 0 ]] || return 0
  command -v "${raw_tokens[0]}" >/dev/null 2>&1 || return 0

  for tok in "${raw_tokens[@]}"; do
    case "$tok" in
      "{files}")
        for f in "${GROUP_FILES[@]}"; do matched+=("$WORKSPACE_ROOT/$f"); done
        [[ ${#matched[@]} -eq 0 ]] && return 0
        args+=("${matched[@]}")
        ;;
      "{files:"*"}")
        globs="${tok#\{files:}"
        globs="${globs%\}}"
        for f in "${GROUP_FILES[@]}"; do
          bn="${f##*/}"
          matches_any_glob "$bn" "$globs" && matched+=("$WORKSPACE_ROOT/$f")
        done
        [[ ${#matched[@]} -eq 0 ]] && return 0
        args+=("${matched[@]}")
        ;;
      *)
        args+=("$tok")
        ;;
    esac
  done

  (
    cd "$cwd" || exit 0
    run_cmd "$cmd_str" "${args[@]}" || true
  )
}

run_checks_for_app() {
  local app="$1" cwd="$2"
  run_key_for_group "format" "$app" "$cwd"
  run_key_for_group "lint" "$app" "$cwd"
  run_key_for_group "analyze" "$app" "$cwd"
}

REPORT=""
APPS_LIST=$(df_config_apps 2>/dev/null || true)
if [[ -n "$APPS_LIST" ]]; then
  while IFS='|' read -r app_name app_path; do
    [[ -n "$app_name" && -n "$app_path" ]] || continue
    GROUP_FILES=()
    for f in "${CHANGED_FILES[@]}"; do
      case "$f" in
        "$app_path"/*) GROUP_FILES+=("$f") ;;
      esac
    done
    [[ ${#GROUP_FILES[@]} -eq 0 ]] && continue

    APP_REPORT=$(run_checks_for_app "$app_name" "$WORKSPACE_ROOT/$app_path")
    [[ -n "$APP_REPORT" ]] && REPORT="${REPORT}[${app_name}]
${APP_REPORT}
"
  done <<< "$APPS_LIST"
else
  GROUP_FILES=("${CHANGED_FILES[@]}")
  REPORT=$(run_checks_for_app "" "$WORKSPACE_ROOT")
fi

if printf '%s' "$REPORT" | grep -q '⚠'; then
  df_rewake "devflow format/typecheck found issues in the files you changed — fix them (or tell the user why not):
$REPORT" && exit 2
fi
exit 0
