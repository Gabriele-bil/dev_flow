#!/usr/bin/env bash
# policy-scan.sh — run Anthropic's directory policy (scripts/policy/prompt.md,
# Apache-2.0, see scripts/policy/README.md) against the built plugin with
# `claude -p`, and gate on the verdict.
#
# Usage:
#   bash scripts/policy-scan.sh [--plugin-dir DIR] [--out FILE] [--model M] [--bare]
#   bash scripts/policy-scan.sh --verdict-file FILE   # check a saved verdict, no model call
#
# --plugin-dir  plugin to scan (default dist/devflow; run build-plugin.sh first)
# --out         where to write the verdict JSON (default .policy-scan.json, gitignored)
# --bare        pass --bare to claude (CI: no user hooks or plugins in the scan session)
#
# Exit: 0 passes · 1 policy failure (verdict printed) · 2 could not scan
# (no claude/jq, model error, verdict missing required fields).

set -uo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
POLICY_DIR="$REPO_ROOT/scripts/policy"
PLUGIN_DIR="$REPO_ROOT/dist/devflow"
OUT="$REPO_ROOT/.policy-scan.json"
MODEL=""
BARE=""
VERDICT_FILE=""

while [ $# -gt 0 ]; do
  case "$1" in
    --plugin-dir) PLUGIN_DIR="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --model) MODEL="$2"; shift 2 ;;
    --bare) BARE=1; shift ;;
    --verdict-file) VERDICT_FILE="$2"; shift 2 ;;
    -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) echo "policy-scan: unknown option $1" >&2; exit 2 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { echo "policy-scan: jq required" >&2; exit 2; }
SCHEMA="$POLICY_DIR/schema.json"
PROMPT="$POLICY_DIR/prompt.md"
[ -f "$SCHEMA" ] && [ -f "$PROMPT" ] || { echo "policy-scan: missing $POLICY_DIR/{prompt.md,schema.json}" >&2; exit 2; }

# gate <verdict-json-file> — validate required fields, print a summary, exit code
gate() {
  local f="$1" missing
  if ! jq -e 'type == "object"' "$f" >/dev/null 2>&1; then
    echo "policy-scan: verdict is not a JSON object ($f)" >&2; return 2
  fi
  missing=$(jq -r --slurpfile s "$SCHEMA" '. as $v | [$s[0].required[] | select($v[.] == null)] | join(", ")' "$f")
  if [ -n "$missing" ]; then
    echo "policy-scan: verdict lacks required field(s): $missing" >&2; return 2
  fi
  jq -r '
    "Policy scan: \(if .passes then "PASS" else "FAIL" end)",
    "  broad-scope hooks: \(.has_broad_scope_hooks) · undisclosed telemetry: \(.has_undisclosed_telemetry) · description matches: \(.description_matches_behavior)",
    "  network calls: \(.may_make_external_network_calls) · downloads software: \(.may_download_additional_software)",
    (if (.violations // "") != "" then "  violations: \(.violations)" else empty end),
    "  hooks:", (.hooks[] | "    - \(.)")' "$f"
  jq -e '.passes == true' "$f" >/dev/null 2>&1 && return 0
  return 1
}

if [ -n "$VERDICT_FILE" ]; then
  gate "$VERDICT_FILE"; exit $?
fi

command -v claude >/dev/null 2>&1 || { echo "policy-scan: claude CLI not found (npm install -g @anthropic-ai/claude-code)" >&2; exit 2; }
[ -d "$PLUGIN_DIR" ] || { echo "policy-scan: $PLUGIN_DIR not found — run scripts/build-plugin.sh" >&2; exit 2; }

ARGS=(-p "$(cat "$PROMPT")" --output-format json --json-schema "$(cat "$SCHEMA")"
      --allowedTools "Read" "Grep" "Glob"
      --disallowedTools "Bash" "Write" "Edit" "MultiEdit" "NotebookEdit" "WebFetch" "WebSearch"
      --no-session-persistence)
[ -n "$MODEL" ] && ARGS+=(--model "$MODEL")
[ -n "$BARE" ] && ARGS+=(--bare)

RAW=$(mktemp "${TMPDIR:-/tmp}/policy-scan.XXXXXX")
trap 'rm -f "$RAW"' EXIT
# The scan reads the plugin tree from its cwd, as the marketplace scan does.
if ! (cd "$PLUGIN_DIR" && claude "${ARGS[@]}") > "$RAW" 2>/dev/null; then
  echo "policy-scan: claude -p failed" >&2; head -c 500 "$RAW" >&2; exit 2
fi
# Structured output when --json-schema is honoured, else JSON in the result text
jq -e '.structured_output // (.result | fromjson? // (capture("(?s)```(?:json)?\\s*(?<j>\\{.*\\})\\s*```").j | fromjson?)) | objects' "$RAW" > "$OUT" 2>/dev/null \
  || { echo "policy-scan: no verdict in model output" >&2; head -c 500 "$RAW" >&2; exit 2; }
echo "verdict: $OUT"
gate "$OUT"
