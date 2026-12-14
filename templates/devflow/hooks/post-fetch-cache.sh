#!/bin/bash
# post-fetch-cache.sh — PostToolUse(WebFetch) hook: cache response for pre-fetch-cache.sh.
# Stores body + prompt in .devflow-fetch-cache/<sha256(url)-32hex>.json, with
# ETag/Last-Modified captured via a HEAD request so the pre hook can
# revalidate on the next fetch. Entries without a validator are not cached
# (can't safely revalidate later).
#
# Network: sends one HEAD request (curl -sI -L) to the fetched URL to read its
# validators. Disclosed in the plugin description and README;
# DEVFLOW_FETCH_CACHE=off turns the cache (and every curl) off.
#
# Dependencies: jq, curl, shasum (or sha256sum).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"

df_read_input || exit 0
[ "${DEVFLOW_FETCH_CACHE:-on}" = "off" ] && exit 0
command -v curl >/dev/null 2>&1 || exit 0
command -v shasum >/dev/null 2>&1 || command -v sha256sum >/dev/null 2>&1 || exit 0

[ "$DF_TOOL" = "fetch" ] || exit 0
URL="$DF_URL"
[ -z "$URL" ] && exit 0
RAW="$DF_RAW"
PROMPT=$(printf '%s' "$RAW" | jq -r '.tool_input.prompt // .tool_use.input.prompt // empty' 2>/dev/null)

# tool_response may be a plain string or an object; WebFetch content commonly
# lives at .result, with .output/.text/.content/.body kept as defensive
# fallbacks in case the shape differs.
CONTENT=$(printf '%s' "$RAW" | jq -r '
  (.tool_response // .tool_result // "") as $r |
  if ($r | type) == "object" then
    ($r.result // $r.output // $r.text // $r.content // $r.body // empty)
  elif ($r | type) == "string" then $r
  else empty end' 2>/dev/null)
[ -z "$CONTENT" ] && exit 0

hash_key() {
  if command -v shasum >/dev/null 2>&1; then
    printf '%s' "$1" | shasum -a 256 | cut -c1-32
  else
    printf '%s' "$1" | sha256sum | cut -c1-32
  fi
}

WORKSPACE_ROOT="$DF_WORKSPACE"
# Per-user cache (P2-6): the same URL is the same page in every project, so
# Claude Code's per-plugin data dir holds it when available; else the workspace.
if [ -n "${DEVFLOW_FETCH_CACHE_DIR:-}" ]; then CACHE_DIR="$DEVFLOW_FETCH_CACHE_DIR"
elif [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then CACHE_DIR="$CLAUDE_PLUGIN_DATA/fetch-cache"
else CACHE_DIR="$WORKSPACE_ROOT/.devflow-fetch-cache"; fi
CACHE_FILE="$CACHE_DIR/$(hash_key "$URL").json"

# Capture validators from the origin, following redirects so they match what
# the agent actually talked to. Strip CR; keep only the final hop's headers
# (awk paragraph mode) so an intermediate redirect's ETag isn't picked up.
HEAD_OUT=$(curl -sI -L --max-time 5 "$URL" 2>/dev/null | tr -d '\r' || true)
FINAL_HEADERS=$(printf '%s' "$HEAD_OUT" | awk 'BEGIN{RS="";last=""}{last=$0}END{print last}')

extract_header() {
  local name="$1"
  printf '%s' "$FINAL_HEADERS" | awk -v h="$name" '
    BEGIN { FS = ":" }
    tolower($1) == tolower(h) {
      sub(/^[^:]*:[ \t]*/, "")
      sub(/[ \t]+$/, "")
      print
      exit
    }'
}

ETAG=$(extract_header "ETag")
LAST_MOD=$(extract_header "Last-Modified")

# No validator from the origin — cannot revalidate later, drop any stale entry.
if [ -z "$ETAG" ] && [ -z "$LAST_MOD" ]; then
  rm -f "$CACHE_FILE" 2>/dev/null || true
  exit 0
fi

mkdir -p "$CACHE_DIR" 2>/dev/null || exit 0
[ "$CACHE_DIR" = "$WORKSPACE_ROOT/.devflow-fetch-cache" ] && df_gitignore ".devflow-fetch-cache/"

NOW=$(date +%s)
TMP="${CACHE_FILE}.$$.tmp"
if jq -n \
  --arg url "$URL" \
  --arg prompt "$PROMPT" \
  --arg etag "$ETAG" \
  --arg last_modified "$LAST_MOD" \
  --arg content "$CONTENT" \
  --argjson fetched_at "$NOW" \
  "$DF_JQ_NEUTRALIZE"'{url:$url,prompt:$prompt,etag:$etag,last_modified:$last_modified,content:($content | neutralize),fetched_at:$fetched_at}' \
  > "$TMP" 2>/dev/null
then
  mv "$TMP" "$CACHE_FILE" 2>/dev/null || rm -f "$TMP" 2>/dev/null
else
  rm -f "$TMP" 2>/dev/null || true
fi

exit 0
