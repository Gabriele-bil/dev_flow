#!/bin/bash
# post-bash-output-filter.sh — PostToolUse(Bash) hook: compress verbose command output.
# Recognizes adapter command classes (flutter/dart, pnpm/npm/yarn/ng, git diff|log)
# plus generic dev-tool classes (pytest, go, cargo, gradle/mvn, docker build|compose,
# tsc, eslint, jest, vitest). Extend without editing this script:
# DEVFLOW_FILTER_EXTRA=<ERE> — extra command-class regex, ORed with the built-in set.
# Output over threshold → head + all error/warning lines + tail, emitted via
# hookSpecificOutput.updatedToolOutput as a Bash-shaped object
# {stdout, stderr, interrupted, isImage} (a bare string is ignored by Claude
# Code). Cap 10k chars. Claude Code only: Antigravity has no output rewrite.
# Not applicable / under threshold → exit 0 silently (original output kept).
# Savings telemetry: each filtered command appends one JSONL line to
# .devflow-metrics/filter-stats.jsonl (DEVFLOW_FILTER_STATS=<path> overrides, =off disables).
# Read by devflow.status → "Filter savings" line.
# Structured test-summary: for pytest/jest/vitest/flutter-test/go-test/cargo-test/
# ng-test commands, best-effort parses the framework's own pass/fail summary line
# and overwrites .devflow-test-summary.json (latest run wins — not a JSONL log;
# DEVFLOW_TEST_SUMMARY=<path> overrides, =off disables). Runs independent of the
# threshold check above (a short "all passed" run still gets recorded). Read by
# devflow.test Step 3-6 as a structured signal instead of re-deriving pass/fail
# counts from raw scrollback.
# Control tags: output of ANY command that contains <system-reminder> (e.g. a
# file or web page planted to pose as a harness message) is always rewritten
# with the tag escaped (DF_JQ_NEUTRALIZE in lib/payload.sh), filtered or not.

# ── Thresholds (single place — override via env) ─────────────────────────────
THRESHOLD_CHARS="${DEVFLOW_FILTER_THRESHOLD:-2000}"  # below this: no filtering
HEAD_LINES="${DEVFLOW_FILTER_HEAD:-15}"              # always keep first N lines
TAIL_LINES="${DEVFLOW_FILTER_TAIL:-10}"              # always keep last N lines
MAX_SIGNAL_LINES="${DEVFLOW_FILTER_SIGNALS:-40}"     # cap on kept error/warning lines
MAX_OUTPUT_CHARS=9000                                # hard cap: updatedToolOutput limit is 10000

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"

df_read_input || exit 0
[ "$DF_HOST" = "claude" ] || exit 0
[ "$DF_TOOL" = "shell" ] || exit 0
RAW="$DF_RAW"
CMD="$DF_CMD"

# emit_neutralized — original Bash output with control tags escaped, shape kept.
emit_neutralized() {
  printf '%s' "$RAW" | jq "$DF_JQ_NEUTRALIZE"' (.tool_response // .tool_result // "") as $r | {
    hookSpecificOutput: {
      hookEventName: "PostToolUse",
      updatedToolOutput: {
        stdout: ((if ($r | type) == "string" then $r
                  elif ($r | type) == "object" then ($r.stdout // $r.output // "")
                  else "" end) | neutralize),
        stderr: ((($r | objects | .stderr) // "") | neutralize),
        interrupted: (($r | objects | .interrupted) // false),
        isImage: false
      }
    }
  }' 2>/dev/null
}
HAS_TAG=0
df_has_control_tag "$RAW" && HAS_TAG=1

if [ -z "$CMD" ]; then
  [ "$HAS_TAG" -eq 1 ] && emit_neutralized
  exit 0
fi

# Command classes: adapter Implement/Test/PR commands + git diff/log + generic dev tools.
# Keyed to ADAPTER.md commands: flutter analyze|test|build, dart format|analyze|test,
# pnpm|npm|yarn [run] lint|test|build, ng lint|test|build.
# Generic: pytest, go test|build|vet, cargo test|build|check|clippy, gradle/gradlew/mvn,
# docker build|compose, tsc, eslint, jest, vitest (bare names also match npx/python -m forms).
CLASS_RE='(^|[;&|[:space:]])(flutter[[:space:]]+(test|analyze|build)|dart[[:space:]]+(format|analyze|test)|(pnpm|npm|yarn)([[:space:]]+run)?[[:space:]]+(lint|test|build)|ng[[:space:]]+(lint|test|build)|nx[[:space:]]+(affected|run-many|run|test|lint|build)|git[[:space:]]+(diff|log)|pytest|go[[:space:]]+(test|build|vet)|cargo[[:space:]]+(test|build|check|clippy)|(\./)?gradlew|gradle|mvn|docker[[:space:]]+(build|compose)|tsc|eslint|jest|vitest)([[:space:]]|$)'
MATCHED=0
printf '%s' "$CMD" | grep -qE "$CLASS_RE" && MATCHED=1
if [ "$MATCHED" -eq 0 ] && [ -n "${DEVFLOW_FILTER_EXTRA:-}" ]; then
  printf '%s' "$CMD" | grep -qE "$DEVFLOW_FILTER_EXTRA" 2>/dev/null && MATCHED=1
fi
if [ "$MATCHED" -eq 0 ]; then
  [ "$HAS_TAG" -eq 1 ] && emit_neutralized
  exit 0
fi

# Tool output may be a plain string or an object ({stdout, stderr, ...}).
OUTPUT=$(printf '%s' "$RAW" | jq -r '
  (.tool_response // .tool_result // "") as $r |
  if ($r | type) == "string" then $r
  elif ($r | type) == "object" then
    ([$r.stdout?, $r.stderr?, $r.output?]
     | map(select(. != null and . != "")) | join("\n"))
  else "" end' 2>/dev/null)
if [ -z "$OUTPUT" ]; then
  [ "$HAS_TAG" -eq 1 ] && emit_neutralized
  exit 0
fi

# ── Structured test-summary extraction (runs regardless of threshold) ────────
SUMMARY_FILE="${DEVFLOW_TEST_SUMMARY:-$DF_WORKSPACE/.devflow-test-summary.json}"
if [ "$SUMMARY_FILE" != "off" ]; then
  T_FRAMEWORK="" T_PASSED="" T_FAILED="" T_SKIPPED="" T_TOTALS="" T_TOTAL="" T_EXECUTED=""

  if printf '%s' "$CMD" | grep -qE '(^|[[:space:]])pytest([[:space:]]|$)|python[[:space:]]+-m[[:space:]]+pytest'; then
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E '=+.*(passed|failed|error)' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="pytest"
      T_PASSED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ passed'  | grep -oE '[0-9]+' | head -1)
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ failed'  | grep -oE '[0-9]+' | head -1)
      T_SKIPPED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ skipped' | grep -oE '[0-9]+' | head -1)
    fi
  elif printf '%s' "$CMD" | grep -qE 'vitest'; then
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E '^ *Tests +' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="vitest"
      T_PASSED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ passed' | grep -oE '[0-9]+' | head -1)
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ failed' | grep -oE '[0-9]+' | head -1)
      T_SKIPPED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ skipped' | grep -oE '[0-9]+' | head -1)
    fi
  elif printf '%s' "$CMD" | grep -qE 'jest'; then
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E '^Tests:' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="jest"
      T_PASSED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ passed' | grep -oE '[0-9]+' | head -1)
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ failed' | grep -oE '[0-9]+' | head -1)
      T_SKIPPED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ skipped' | grep -oE '[0-9]+' | head -1)
    fi
  elif printf '%s' "$CMD" | grep -qE '(^|[[:space:]])flutter[[:space:]]+test'; then
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -oE '\+[0-9]+( -[0-9]+)?' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="flutter_test"
      T_PASSED=$(printf '%s' "$T_LINE" | grep -oE '^\+[0-9]+' | grep -oE '[0-9]+')
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE ' -[0-9]+' | grep -oE '[0-9]+')
    fi
  elif printf '%s' "$CMD" | grep -qE '(^|[[:space:]])go[[:space:]]+(test|vet)'; then
    T_OK=$(printf '%s\n' "$OUTPUT" | grep -cE '^ok[[:space:]]' 2>/dev/null; true)
    T_FAIL=$(printf '%s\n' "$OUTPUT" | grep -cE '^FAIL[[:space:]]' 2>/dev/null; true)
    if [ "${T_OK:-0}" -gt 0 ] || [ "${T_FAIL:-0}" -gt 0 ]; then
      T_FRAMEWORK="go_test"
      T_PASSED="${T_OK:-0}"
      T_FAILED="${T_FAIL:-0}"
    fi
  elif printf '%s' "$CMD" | grep -qE '(^|[[:space:]])cargo[[:space:]]+test'; then
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E '^test result:' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="cargo_test"
      T_PASSED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ passed' | grep -oE '[0-9]+' | head -1)
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ failed' | grep -oE '[0-9]+' | head -1)
    fi
  elif printf '%s' "$CMD" | grep -qE '(^|[[:space:]])nx[[:space:]]+(affected|run-many|run|test)'; then
    # Nx aggregates projects: count projects, not test cases (each project's
    # own runner summary is in the output above the NX footer)
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E 'Successfully ran target|Ran target' | tail -1)
    if [ -n "$T_LINE" ]; then
      T_FRAMEWORK="nx"
      T_TOTAL=$(printf '%s' "$T_LINE" | grep -oE 'for [0-9]+ project' | grep -oE '[0-9]+' | head -1)
      if printf '%s' "$T_LINE" | grep -q 'Successfully ran target'; then
        T_PASSED="$T_TOTAL"; T_FAILED=0
      else
        T_PASSED=$(printf '%s\n' "$OUTPUT" | grep -oE '[0-9]+/[0-9]+ succeeded' | tail -1 | cut -d/ -f1)
        T_FAILED=$(printf '%s\n' "$OUTPUT" | grep -oE '[0-9]+/[0-9]+ targets? failed' | tail -1 | cut -d/ -f1)
        [ -z "$T_FAILED" ] && [ -n "$T_TOTAL" ] && [ -n "$T_PASSED" ] && T_FAILED=$(( T_TOTAL - T_PASSED ))
      fi
    fi
  elif printf '%s' "$CMD" | grep -qE '(^|[[:space:]])(ng[[:space:]]+test|karma[[:space:]]+start)' \
       || printf '%s\n' "$OUTPUT" | grep -qE 'Executed [0-9]+ of [0-9]+.*(SUCCESS|FAILED)'; then
    # Karma/Jasmine: "TOTAL: N FAILED, M SUCCESS" when the reporter prints it, else the last progress line
    T_TOTALS=$(printf '%s\n' "$OUTPUT" | grep -E '^TOTAL: ' | tail -1)
    if [ -n "$T_TOTALS" ]; then
      T_FRAMEWORK="karma"
      T_FAILED=$(printf '%s' "$T_TOTALS" | grep -oE '[0-9]+ FAILED' | grep -oE '[0-9]+'); [ -z "$T_FAILED" ] && T_FAILED=0
      T_PASSED=$(printf '%s' "$T_TOTALS" | grep -oE '[0-9]+ SUCCESS' | grep -oE '[0-9]+'); [ -z "$T_PASSED" ] && T_PASSED=0
    fi
    T_LINE=$(printf '%s\n' "$OUTPUT" | grep -E 'Executed [0-9]+ of [0-9]+' | tail -1)
    if [ -z "$T_TOTALS" ] && [ -n "$T_LINE" ]; then
      T_FRAMEWORK="karma"
      T_EXECUTED=$(printf '%s' "$T_LINE" | grep -oE 'Executed [0-9]+' | grep -oE '[0-9]+')
      T_TOTAL=$(printf '%s' "$T_LINE" | grep -oE 'of [0-9]+' | grep -oE '[0-9]+')
      T_FAILED=$(printf '%s' "$T_LINE" | grep -oE '[0-9]+ FAILED' | grep -oE '[0-9]+' | head -1)
      [ -z "$T_FAILED" ] && T_FAILED=0
      [ -n "$T_EXECUTED" ] && T_PASSED=$(( T_EXECUTED - T_FAILED ))
      [ -n "$T_TOTAL" ] && [ -n "$T_EXECUTED" ] && T_SKIPPED=$(( T_TOTAL - T_EXECUTED ))
    fi
  fi

  if [ -n "$T_FRAMEWORK" ] && { [ -n "$T_PASSED" ] || [ -n "$T_FAILED" ]; } && command -v jq >/dev/null 2>&1; then
    [ -z "$T_PASSED" ]  && T_PASSED=0
    [ -z "$T_FAILED" ]  && T_FAILED=0
    [ -z "$T_SKIPPED" ] && T_SKIPPED=0
    jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || true)" \
      --arg framework "$T_FRAMEWORK" --arg cmd "$(printf '%s' "$CMD" | tr '\n' ' ' | head -c 120)" \
      --argjson passed "$T_PASSED" --argjson failed "$T_FAILED" --argjson skipped "$T_SKIPPED" \
      '{ts:$ts, framework:$framework, cmd:$cmd, passed:$passed, failed:$failed, skipped:$skipped}' \
      > "$SUMMARY_FILE" 2>/dev/null || true
    [ -z "${DEVFLOW_TEST_SUMMARY:-}" ] && df_gitignore ".devflow-test-summary.json"
  fi
fi

CHARS=${#OUTPUT}
if [ "$CHARS" -le "$THRESHOLD_CHARS" ]; then
  [ "$HAS_TAG" -eq 1 ] && emit_neutralized
  exit 0
fi

TOTAL=$(printf '%s\n' "$OUTPUT" | wc -l | tr -d ' ')

FILTERED=$(printf '%s\n' "$OUTPUT" | awk \
  -v head="$HEAD_LINES" -v tail="$TAIL_LINES" -v total="$TOTAL" -v maxsig="$MAX_SIGNAL_LINES" '
  BEGIN { sig = 0; skipped = 0 }
  {
    keep = 0
    if (NR <= head) keep = 1
    else if (NR > total - tail) keep = 1
    else if ($0 ~ /[Ee]rror|ERROR|[Ww]arning|WARN|FAIL|[Ff]ailed|✗|✘|[Ee]xception/ && sig < maxsig) { keep = 1; sig++ }
    if (keep) {
      if (skipped > 0) { printf("  … [%d lines skipped] …\n", skipped); skipped = 0 }
      print
    } else skipped++
  }
  END { if (skipped > 0) printf("  … [%d lines skipped] …\n", skipped) }')

KEPT=$(printf '%s\n' "$FILTERED" | grep -cv '^  … \[' 2>/dev/null; true)
KEPT=$(printf '%s' "$KEPT" | tr -d '[:space:]')
[ -z "$KEPT" ] && KEPT=0

# Reserve room for the marker line, then append it (never truncated away).
FILTERED=$(printf '%s' "$FILTERED" | head -c $((MAX_OUTPUT_CHARS - 120)))
RESULT="$FILTERED
[devflow-filter] kept $KEPT of $TOTAL lines ($CHARS chars raw)"

# ── Savings telemetry (one JSONL line per filtered command) ──────────────────
STATS_FILE="${DEVFLOW_FILTER_STATS:-}"
if [ "$STATS_FILE" != "off" ]; then
  CMD_HEAD=$(printf '%s' "$CMD" | tr '\n' ' ' | head -c 60)
  ENTRY=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || true)" \
    --arg session "$DF_SESSION" --arg cmd "$CMD_HEAD" \
    --argjson raw "$CHARS" --argjson kept "${#RESULT}" \
    --argjson raw_lines "$TOTAL" --argjson kept_lines "$KEPT" \
    '{ts:$ts,session:$session,cmd:$cmd,raw_chars:$raw,kept_chars:$kept,raw_lines:$raw_lines,kept_lines:$kept_lines}
     | with_entries(select(.value != ""))' 2>/dev/null) || true
  if [ -n "$STATS_FILE" ]; then
    df_rotate "$STATS_FILE"
    [ -n "$ENTRY" ] && df_append "$STATS_FILE" "$ENTRY"
  else
    df_metric filter-stats "$ENTRY"
  fi
fi

# Bash-shaped replacement: filtered text in stdout, interrupted carried over.
printf '%s' "$RAW" | jq --arg out "$RESULT" "$DF_JQ_NEUTRALIZE"'{
  hookSpecificOutput: {
    hookEventName: "PostToolUse",
    updatedToolOutput: {
      stdout: ($out | neutralize),
      stderr: "",
      interrupted: ((.tool_response | objects | .interrupted) // false),
      isImage: false
    }
  }
}'
exit 0
