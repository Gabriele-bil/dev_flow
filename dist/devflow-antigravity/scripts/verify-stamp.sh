#!/usr/bin/env bash
# verify-stamp.sh — run each verification once per state of the code, on both
# hosts. A passing run is stamped with the hash of the working tree (tracked +
# untracked files, minus devflow/ and .devflow-* runtime files); the same check
# on the same tree is skipped instead of re-run by the next pipeline step.
#
# Usage (from the project root):
#   verify-stamp.sh run <name> [--cwd DIR] [--log FILE] [--force] [--timeout SECS] [--stall SECS] [--input FILE]... -- <command> [args...]
#       fresh pass on this tree → prints "fresh … skipped", exit 0
#       --input (repeatable): key freshness on the content of these files
#       instead of the whole tree — a passing run stays fresh until one of
#       them changes (used for e2e specs: run once, re-run only when edited)
#       otherwise runs the command (full output → log), prints one result line
#       (+ decisive lines on failure), stamps it, exits with the command's code
#       --timeout: kill the run after SECS (exit 124, stamped "timeout"). Default
#       900 for e2e* (a desktop/device run that waits on focus or a dialog
#       hangs until killed), 1800 otherwise; DEVFLOW_VERIFY_TIMEOUT overrides
#       the default, 0 disables it.
#       --stall: kill the run after SECS with no log growth (exit 124, stamped
#       "stalled"). Default 300 for e2e*, 0 (disabled) otherwise;
#       DEVFLOW_VERIFY_STALL overrides the default, 0 disables it.
#   verify-stamp.sh check [name]   exit 0 when <name> passed on the current tree ('test*':
#                                  every stamp starting with test, at least one); no
#                                  name: a lint/analyze stamp is on this tree and every
#                                  stamp on this tree passed (used by the Stop hook)
#   verify-stamp.sh show [--relevant]
#                                  one line per stamped check (fresh/stale, result, counts);
#                                  --relevant: unscoped checks plus scoped ones on this tree
#                                  (stale :<scope> stamps of earlier slices/features hidden)
#   verify-stamp.sh prune          drop stale :<scope> stamps and their logs
#   verify-stamp.sh tree           current tree hash
#
# <name>: format | lint | analyze | codegen | test | e2e | build, optionally
# :<scope> for a subset (test:auth — never reused as the full "test") and
# @<app> in a monorepo (analyze@web). Default log: .devflow-verify/<name>.log
# Exit 64: usage error. Not a git repository → checks always run, never stamped.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$SCRIPT_DIR/../hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1
STAMP_FILE="${DEVFLOW_VERIFY_FILE:-.devflow-verify.json}"
LOG_DIR=".devflow-verify"
NAME_RE='^(format|lint|analyze|codegen|test|e2e|build)(:[a-z0-9_-]+)?(@[A-Za-z0-9_.-]+)?$'
HAS_JQ=""; command -v jq >/dev/null 2>&1 && HAS_JQ=1

usage() { printf 'verify-stamp: %s\n' "$1" >&2; exit 64; }

# tree_hash — hash of the working tree through a throwaway index (the real
# index and the working tree are never touched).
tree_hash() {
  git rev-parse --git-dir >/dev/null 2>&1 || return 1
  local idx real
  idx=$(mktemp "${TMPDIR:-/tmp}/devflow-index.XXXXXX") || return 1
  real=$(git rev-parse --git-path index)
  # cp -p keeps the index mtime, so git re-hashes racily clean entries
  [ -f "$real" ] && cp -p "$real" "$idx" || rm -f "$idx"
  GIT_INDEX_FILE="$idx" git add -A -- . ':(exclude)devflow' ':(exclude).devflow-*' ':(exclude)ARCHITECTURE.md' ':(glob,exclude)**/ARCHITECTURE.md' >/dev/null 2>&1 \
    && GIT_INDEX_FILE="$idx" git write-tree 2>/dev/null
  local rc=$?
  rm -f "$idx"
  return $rc
}

# counts <log> — "N passed · N failed · N skipped" from common test runners.
counts() {
  local tail_out p f s line
  tail_out=$(tail -n 60 "$1" 2>/dev/null)
  line=$(printf '%s\n' "$tail_out" | grep -E '\+[0-9]+( ~[0-9]+)?( -[0-9]+)?: (All tests passed|Some tests failed)' | tail -1)
  if [ -n "$line" ]; then  # flutter test
    p=$(printf '%s' "$line" | sed -E 's/.*\+([0-9]+).*/\1/')
    f=$(printf '%s' "$line" | grep -oE ' -[0-9]+' | tr -dc '0-9')
    s=$(printf '%s' "$line" | grep -oE ' ~[0-9]+' | tr -dc '0-9')
  else
    line=$(printf '%s\n' "$tail_out" | grep -E '[0-9]+ (passed|failed)' | grep -iE 'test|passed|failed' | tail -1)
    [ -n "$line" ] || return 0
    p=$(printf '%s' "$line" | grep -oE '[0-9]+ passed' | tail -1 | tr -dc '0-9')
    f=$(printf '%s' "$line" | grep -oE '[0-9]+ failed' | tail -1 | tr -dc '0-9')
    s=$(printf '%s' "$line" | grep -oE '[0-9]+ (skipped|pending|todo)' | tail -1 | tr -dc '0-9')
  fi
  printf '%s passed · %s failed · %s skipped' "${p:-0}" "${f:-0}" "${s:-0}"
}

# inputs_hash <file>... — one hash over the listed files' contents (missing → "missing")
inputs_hash() {
  local f
  for f in "$@"; do
    if [ -f "$f" ]; then printf '%s %s\n' "$f" "$(git hash-object -- "$f" 2>/dev/null || cksum < "$f")"
    else printf '%s missing\n' "$f"; fi
  done | git hash-object --stdin 2>/dev/null || { for f in "$@"; do cat -- "$f" 2>/dev/null; done | cksum | tr -d ' '; }
}

stamp_get() { [ -n "$HAS_JQ" ] && [ -s "$STAMP_FILE" ] && jq -r --arg n "$1" ".checks[\$n].$2 // empty" "$STAMP_FILE" 2>/dev/null; }

# run_limited <secs> <stall_secs> <reason_file> <log> <cmd...> — run in a
# subshell, output → log; after <secs> (0 = no limit) or <stall_secs> without log
# growth (0 = disabled), the whole process group is killed and 124 returned.
run_limited() {
  local secs="$1" stall="$2" reason_file="$3" log="$4"; shift 4
  if [ "$secs" -le 0 ] 2>/dev/null && [ "$stall" -le 0 ] 2>/dev/null; then
    "$@" > "$log" 2>&1; return
  fi
  if [ "$stall" -le 0 ] 2>/dev/null; then
    local to; to=$(command -v timeout || command -v gtimeout)
    if [ -n "$to" ]; then
      "$to" -k 10 "$secs" "$@" > "$log" 2>&1
      local trc=$?
      [ $trc -eq 124 ] && printf 'timeout' > "$reason_file"
      return $trc
    fi
  fi
  # Watchdog loop (job control gives the command its own process group)
  local pid wd rc start=$SECONDS
  set -m
  "$@" > "$log" 2>&1 &
  pid=$!
  set +m
  (
    local last_size=0 cur_size=0 last_growth=$SECONDS
    [ -f "$log" ] && last_size=$(wc -c < "$log" 2>/dev/null | tr -d ' ')
    while kill -0 "$pid" 2>/dev/null; do
      sleep 1
      kill -0 "$pid" 2>/dev/null || break
      if [ "$secs" -gt 0 ] 2>/dev/null && [ $((SECONDS - start)) -ge "$secs" ]; then
        printf 'timeout' > "$reason_file"
        kill -TERM -- "-$pid" 2>/dev/null; sleep 2; kill -KILL -- "-$pid" 2>/dev/null
        break
      fi
      if [ "$stall" -gt 0 ] 2>/dev/null; then
        cur_size=$(wc -c < "$log" 2>/dev/null | tr -d ' ')
        cur_size="${cur_size:-0}"
        if [ "$cur_size" != "$last_size" ]; then
          last_size="$cur_size"
          last_growth=$SECONDS
        elif [ $((SECONDS - last_growth)) -ge "$stall" ]; then
          printf 'stalled' > "$reason_file"
          kill -TERM -- "-$pid" 2>/dev/null; sleep 2; kill -KILL -- "-$pid" 2>/dev/null
          break
        fi
      fi
    done
  ) >/dev/null 2>&1 &
  wd=$!
  { wait "$pid"; rc=$?; } 2>/dev/null  # no "Terminated" job notice
  kill "$wd" 2>/dev/null; wait "$wd" 2>/dev/null
  if [ -s "$reason_file" ]; then rc=124; fi
  return $rc
}

ago() {
  local at now_s
  at=$(jq -rn --arg t "$1" '$t | fromdateiso8601? // empty' 2>/dev/null)
  [ -n "$at" ] || return 0
  now_s=$(date -u +%s)
  if [ $((now_s - at)) -lt 120 ]; then echo "$((now_s - at))s ago"; else echo "$(((now_s - at) / 60))m ago"; fi
}

cmd_run() {
  local name="$1" cwd="." log="" force="" limit="" stall="" inputs=()
  shift || usage "run <name> -- <command>"
  printf '%s' "$name" | grep -qE "$NAME_RE" || usage "invalid check name '$name' — use format|lint|analyze|codegen|test|e2e|build, plus :<scope> for a subset and @<app> in a monorepo"
  while [ $# -gt 0 ]; do
    case "$1" in
      --cwd) cwd="$2"; shift 2 ;;
      --log) log="$2"; shift 2 ;;
      --force) force=1; shift ;;
      --timeout) limit="$2"; shift 2 ;;
      --stall) stall="$2"; shift 2 ;;
      --input) inputs+=("$2"); shift 2 ;;
      --) shift; break ;;
      *) usage "unknown option '$1' (the command goes after --)" ;;
    esac
  done
  [ $# -gt 0 ] || usage "missing command after --"
  [ -d "$cwd" ] || usage "--cwd $cwd: no such directory"
  if [ -z "$limit" ]; then
    case "$name" in e2e*) limit="${DEVFLOW_VERIFY_TIMEOUT:-900}" ;; *) limit="${DEVFLOW_VERIFY_TIMEOUT:-1800}" ;; esac
  fi
  if [ -z "$stall" ]; then
    case "$name" in e2e*) stall="${DEVFLOW_VERIFY_STALL:-300}" ;; *) stall="${DEVFLOW_VERIFY_STALL:-0}" ;; esac
  fi
  [[ "$limit" =~ ^[0-9]+$ ]] || usage "--timeout $limit: seconds expected"
  [[ "$stall" =~ ^[0-9]+$ ]] || usage "--stall $stall: seconds expected"
  [ -n "$log" ] || log="$LOG_DIR/$(printf '%s' "$name" | tr ':@' '__').log"
  mkdir -p "$(dirname "$log")"

  # .gitignore first: editing it after stamping would make the stamp stale
  [ -n "$HAS_JQ" ] && { df_gitignore "$STAMP_FILE" "$LOG_DIR/"; df_metrics_dir >/dev/null 2>&1 || true; }
  local tree ihash="" inputs_json="null"
  tree=$(tree_hash)
  if [ ${#inputs[@]} -gt 0 ]; then
    ihash=$(cd "$cwd" && inputs_hash "${inputs[@]}")
    [ -n "$HAS_JQ" ] && inputs_json=$(printf '%s\n' "${inputs[@]}" | jq -R . | jq -cs .)
    if [ -z "$force" ] && [ -n "$ihash" ] && [ "$(stamp_get "$name" status)" = pass ] \
       && [ "$(stamp_get "$name" inputs_hash)" = "$ihash" ] && [ "$(stamp_get "$name" cwd)" = "$cwd" ]; then
      local c; c=$(stamp_get "$name" counts)
      echo "✓ $name: fresh — passed $(ago "$(stamp_get "$name" at)"), inputs unchanged${c:+ ($c)}, skipped"
      return 0
    fi
  elif [ -z "$force" ] && [ -n "$tree" ] && [ "$(stamp_get "$name" status)" = pass ] \
     && [ "$(stamp_get "$name" tree)" = "$tree" ] && [ "$(stamp_get "$name" cwd)" = "$cwd" ]; then
    local c; c=$(stamp_get "$name" counts)
    echo "✓ $name: fresh — passed $(ago "$(stamp_get "$name" at)") on this tree${c:+ ($c)}, skipped"
    return 0
  fi

  local start=$SECONDS start_ms end_ms dur_ms rc secs c status reason="" reason_file
  start_ms=$(df_now_ms 2>/dev/null || echo 0)
  local abs_log; case "$log" in /*) abs_log="$log" ;; *) abs_log="$PWD/$log" ;; esac
  reason_file=$(mktemp "${TMPDIR:-/tmp}/devflow-reason.XXXXXX") || usage "mktemp failed"
  ( cd "$cwd" && run_limited "$limit" "$stall" "$reason_file" "$abs_log" "$@" )
  rc=$?
  end_ms=$(df_now_ms 2>/dev/null || echo 0)
  dur_ms=0
  if [ "$end_ms" -ge "$start_ms" ] 2>/dev/null; then dur_ms=$((end_ms - start_ms)); fi
  reason=$(cat "$reason_file" 2>/dev/null || true)
  rm -f "$reason_file"
  secs=$((SECONDS - start))
  case "$name" in test*|e2e*) c=$(counts "$log") ;; *) c="" ;; esac
  if [ $rc -eq 0 ]; then
    status="pass"
  elif [ $rc -eq 124 ] && [ "$reason" = "stalled" ]; then
    status="stalled"
  elif [ $rc -eq 124 ] && [ "$limit" -gt 0 ] && [ "$secs" -ge "$limit" ]; then
    status="timeout"
  else
    status="fail"
  fi

  if [ -n "$HAS_JQ" ]; then
    local now_at check_kind stalled_b="false" p_cnt="null" f_cnt="null" s_cnt="null" chk_row
    now_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    tree=$(tree_hash)  # after the run: formatters and codegen change files
    [ ${#inputs[@]} -gt 0 ] && ihash=$(cd "$cwd" && inputs_hash "${inputs[@]}")  # after the run, like tree
    df_json_update "$STAMP_FILE" '.checks[$n] = ({status: $s, exit: $rc, tree: $t, cwd: $cwd, cmd: $cmd, at: $at, secs: $secs, counts: $c, log: $log}
        + (if $inp != null then {inputs: $inp, inputs_hash: $ih} else {} end))' \
      --arg n "$name" --arg s "$status" --argjson rc "$rc" --arg t "$tree" --arg cwd "$cwd" --arg cmd "$*" \
      --arg at "$now_at" --argjson secs "$secs" --arg c "$c" --arg log "$log" \
      --argjson inp "$inputs_json" --arg ih "$ihash"
    check_kind="${name%%[:@]*}"
    [ "$status" = "stalled" ] && stalled_b="true"
    if [ -n "$c" ]; then
      p_cnt=$(printf '%s' "$c" | sed -nE 's/^([0-9]+) passed.*/\1/p')
      f_cnt=$(printf '%s' "$c" | sed -nE 's/.* · ([0-9]+) failed.*/\1/p')
      s_cnt=$(printf '%s' "$c" | sed -nE 's/.* · ([0-9]+) skipped.*/\1/p')
      [ -n "$p_cnt" ] || p_cnt="null"
      [ -n "$f_cnt" ] || f_cnt="null"
      [ -n "$s_cnt" ] || s_cnt="null"
    fi
    if command -v df_metric >/dev/null 2>&1; then
      chk_row=$(jq -cn \
        --arg ts "$now_at" --arg chk "$check_kind" --arg nm "$name" --arg st "$status" \
        --argjson rc "$rc" --argjson ms "$dur_ms" --argjson stalled "$stalled_b" \
        --argjson passed "$p_cnt" --argjson failed "$f_cnt" --argjson skipped "$s_cnt" \
        --arg tree "$tree" \
        '{ts:$ts, check:$chk, name:$nm, status:$st, exit_code:$rc, duration_ms:$ms, stalled:$stalled,
          passed:$passed, failed:$failed, skipped:$skipped, tree:(if $tree != "" then $tree else null end)}
         | with_entries(select(.value != null))' 2>/dev/null) || true
      [ -n "$chk_row" ] && df_metric checks "$chk_row"
    fi
  fi

  if [ $rc -eq 0 ]; then
    echo "✓ $name: pass (${secs}s)${c:+ · $c} · log: $log"
  else
    if [ "$status" = stalled ]; then
      echo "✗ $name: STALLED (${stall}s with no output, ${secs}s total)${c:+ · $c} · log: $log"
      echo "  no log growth for ${stall}s — check the last lines below, then re-run (--stall N to allow longer, 0 to disable)"
    elif [ "$status" = timeout ]; then
      echo "✗ $name: TIMEOUT after ${limit}s — killed${c:+ · $c} · log: $log"
      echo "  a run that waits on window focus, a device or a dialog hangs until killed — check the log tail, then re-run (--timeout N to allow longer)"
    else
      echo "✗ $name: FAIL exit $rc (${secs}s)${c:+ · $c} · log: $log"
    fi
    local total; total=$(wc -l < "$log" | tr -d ' ')
    if [ "$total" -le 40 ]; then cat "$log"
    else head -n 15 "$log"; echo "  … $((total - 40)) lines in $log …"; tail -n 25 "$log"; fi
  fi
  return $rc
}

cmd_check() {
  local name="$1" tree
  [ -n "$HAS_JQ" ] && [ -s "$STAMP_FILE" ] || { echo "no stamps"; return 1; }
  tree=$(tree_hash) || { echo "not a git repository"; return 1; }
  case "$name" in
    *\*)
      local prefix="${name%\*}" bad
      bad=$(jq -r --arg p "$prefix" --arg t "$tree" '[(.checks // {}) | to_entries[] | select(.key | startswith($p))]
        | if length == 0 then "none stamped" else map(select(.value.inputs_hash == null and (.value.status != "pass" or .value.tree != $t)) | .key) | join(", ") end' "$STAMP_FILE")
      local k
      while IFS= read -r k; do
        [ -n "$k" ] || continue
        cmd_check "$k" >/dev/null || bad="${bad:+$bad, }$k"
      done < <(jq -r --arg p "$prefix" '(.checks // {}) | to_entries[] | select((.key | startswith($p)) and .value.inputs_hash != null) | .key' "$STAMP_FILE")
      if [ -z "$bad" ]; then echo "✓ $name: fresh pass"; return 0; fi
      echo "✗ $name: ${bad} (not a fresh pass)"; return 1
      ;;
  esac
  if [ -n "$name" ]; then
    if [ -n "$(stamp_get "$name" inputs_hash)" ]; then
      local ifiles=() cur
      while IFS= read -r l; do [ -n "$l" ] && ifiles+=("$l"); done < <(jq -r --arg n "$name" '.checks[$n].inputs[]?' "$STAMP_FILE")
      cur=$(cd "$(stamp_get "$name" cwd)" 2>/dev/null && inputs_hash "${ifiles[@]}")
      if [ "$(stamp_get "$name" status)" = pass ] && [ "$(stamp_get "$name" inputs_hash)" = "$cur" ]; then
        echo "✓ $name: fresh pass (inputs unchanged)"; return 0
      fi
      echo "✗ $name: $( [ "$(stamp_get "$name" inputs_hash)" = "$cur" ] && echo failed || echo stale)"
      return 1
    fi
    if [ "$(stamp_get "$name" status)" = pass ] && [ "$(stamp_get "$name" tree)" = "$tree" ]; then
      echo "✓ $name: fresh pass"; return 0
    fi
    echo "✗ $name: $( [ -z "$(stamp_get "$name" status)" ] && echo missing || { [ "$(stamp_get "$name" tree)" = "$tree" ] && echo failed || echo stale; })"
    return 1
  fi
  jq -e --arg t "$tree" '[(.checks // {}) | to_entries[] | select(.value.tree == $t)]
    | any(.key | test("^(lint|analyze)")) and all(.value.status == "pass")' "$STAMP_FILE" >/dev/null 2>&1 \
    && { echo "✓ lint/analyze and every other check on this tree passed"; return 0; }
  echo "✗ no passing stamp set for this tree"; return 1
}

cmd_show() {
  [ -n "$HAS_JQ" ] && [ -s "$STAMP_FILE" ] || { echo "no stamps"; return 0; }
  local tree relevant=false; tree=$(tree_hash)
  [ "${1:-}" = "--relevant" ] && relevant=true
  jq -r --arg t "$tree" --argjson rel "$relevant" '.checks | to_entries[]
    | select(($rel | not) or (.key | contains(":") | not) or .value.tree == $t) |
    "\(if .value.status == "pass" then "✓" else "✗" end) \(.key): \(.value.status) · \(if .value.tree == $t then "fresh" else "stale" end)\(if (.value.counts // "") != "" then " · " + .value.counts else "" end) · \(.value.at)"' "$STAMP_FILE"
}

cmd_prune() {
  [ -n "$HAS_JQ" ] && [ -s "$STAMP_FILE" ] || { echo "no stamps"; return 0; }
  local tree stale n; tree=$(tree_hash)
  stale=$(jq -r --arg t "$tree" '.checks | to_entries[] | select((.key | contains(":")) and .value.tree != $t) | "\(.key)\t\(.value.log // "")"' "$STAMP_FILE")
  n=$(printf '%s' "$stale" | grep -c . || true)
  [ "$n" -gt 0 ] || { echo "nothing to prune"; return 0; }
  printf '%s\n' "$stale" | cut -f2 | while IFS= read -r l; do
    case "$l" in "$LOG_DIR"/*) rm -f "$l" ;; esac
  done
  df_json_update "$STAMP_FILE" '.checks |= with_entries(select((.key | contains(":") | not) or .value.tree == $t))' --arg t "$tree"
  echo "pruned $n stale scoped stamp(s)"
}

case "$1" in
  run) shift; cmd_run "$@" ;;
  check) cmd_check "$2" ;;
  show) cmd_show "${2:-}" ;;
  prune) cmd_prune ;;
  tree) tree_hash || exit 1 ;;
  ""|-h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0" ;;
  *) usage "unknown command '$1' (see --help)" ;;
esac
