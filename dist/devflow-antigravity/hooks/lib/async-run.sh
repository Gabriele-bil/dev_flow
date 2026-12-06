#!/usr/bin/env bash
# async-run.sh — Emulate Claude Code async hooks on Antigravity (ADR 0025).
# Reads stdin to a temp file, launches the hook command detached with a bounded
# timeout, closes stdout/stderr pipes, and returns immediately so the host never blocks.
# The wrapped hook's stdout is discarded, so it cannot answer the host directly;
# context and notices still reach the model because lib/emit.sh queues them in
# .devflow-observe-state.json (pending_agy_*) on PreToolUse/PostToolUse/Stop and
# hooks/pre-invocation.sh flushes the queue on the next PreInvocation.
# Usage: bash hooks/lib/async-run.sh <timeout_secs> <command_string>

TIMEOUT_SECS="${1:-10}"
CMD="${2:-}"
[ -n "$CMD" ] || exit 0
case "$TIMEOUT_SECS" in ''|*[!0-9]*) TIMEOUT_SECS=10 ;; esac

TMP_IN=$(mktemp "${TMPDIR:-/tmp}/devflow-async.XXXXXX" 2>/dev/null) || exit 0
cat > "$TMP_IN" 2>/dev/null || true

(
  RUN_CMD="$CMD"
  TO_BIN=$(command -v timeout || command -v gtimeout || true)
  if [ -n "$TO_BIN" ] && [ "$TIMEOUT_SECS" -gt 0 ] 2>/dev/null; then
    "$TO_BIN" -k 2 "$TIMEOUT_SECS" sh -c "$RUN_CMD" < "$TMP_IN" >/dev/null 2>&1 || true
  elif [ "$TIMEOUT_SECS" -gt 0 ] 2>/dev/null; then
    sh -c "$RUN_CMD" < "$TMP_IN" >/dev/null 2>&1 &
    CHILD_PID=$!
    ( sleep "$TIMEOUT_SECS" 2>/dev/null && kill "$CHILD_PID" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    WD_PID=$!
    wait "$CHILD_PID" 2>/dev/null || true
    kill "$WD_PID" 2>/dev/null || true
  else
    sh -c "$RUN_CMD" < "$TMP_IN" >/dev/null 2>&1 || true
  fi
  rm -f "$TMP_IN" 2>/dev/null || true
) </dev/null >/dev/null 2>&1 &

exit 0
