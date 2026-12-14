#!/bin/bash
# pre-fetch-cache.sh — PreToolUse(WebFetch) hook: serve cached response on HTTP 304.
# Cache lives at .devflow-fetch-cache/<sha256(url)-32hex>.json, written by
# post-fetch-cache.sh. Freshness is delegated to the origin via conditional
# request (If-None-Match / If-Modified-Since); a 304 is the only cache-hit
# signal — no TTL. Entries without an ETag or Last-Modified are never served
# (can't revalidate).
#
# Cache hit: denies the live fetch (lib/emit.sh df_deny) with the cached body
# as the reason, so the model reads it in place of a live fetch. Cache miss, stale, or any
# missing dependency: silent exit 0 — fetch proceeds normally.
# Deliberately synchronous (exception to the async-I/O hook rule): it must be
# able to deny the fetch, so the conditional HEAD is capped with --max-time 5.
#
# Network: sends one conditional HEAD request (curl -sI) to the fetched URL
# when a cache entry exists. Disclosed in the plugin description and README;
# DEVFLOW_FETCH_CACHE=off turns the cache (and every curl) off.
#
# Dependencies: jq, curl, shasum (or sha256sum).

HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"
. "$HOOK_DIR/lib/emit.sh"

df_read_input || exit 0
[ "${DEVFLOW_FETCH_CACHE:-on}" = "off" ] && exit 0
command -v curl >/dev/null 2>&1 || exit 0
command -v shasum >/dev/null 2>&1 || command -v sha256sum >/dev/null 2>&1 || exit 0

[ "$DF_TOOL" = "fetch" ] || exit 0
URL="$DF_URL"
[ -z "$URL" ] && exit 0

hash_key() {
  if command -v shasum >/dev/null 2>&1; then
    printf '%s' "$1" | shasum -a 256 | cut -c1-32
  else
    printf '%s' "$1" | sha256sum | cut -c1-32
  fi
}

emit_fetch_cache() {
  local hit="$1" status="$2" age_sec="$3" ts row
  ts=$(date -u +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null || echo "")
  row=$(jq -cn --arg ts "$ts" --argjson hit "$hit" --arg status "$status" --argjson age_sec "$age_sec" \
    '{ts:$ts, hit:$hit, status:$status, age_sec:$age_sec}' 2>/dev/null || true)
  [ -n "$row" ] && df_metric fetch-cache "$row" 2>/dev/null || true
}

WORKSPACE_ROOT="$DF_WORKSPACE"
# Per-user cache (P2-6): the same URL is the same page in every project, so
# Claude Code's per-plugin data dir holds it when available; else the workspace.
if [ -n "${DEVFLOW_FETCH_CACHE_DIR:-}" ]; then CACHE_DIR="$DEVFLOW_FETCH_CACHE_DIR"
elif [ -n "${CLAUDE_PLUGIN_DATA:-}" ]; then CACHE_DIR="$CLAUDE_PLUGIN_DATA/fetch-cache"
else CACHE_DIR="$WORKSPACE_ROOT/.devflow-fetch-cache"; fi
CACHE_FILE="$CACHE_DIR/$(hash_key "$URL").json"
if [ ! -f "$CACHE_FILE" ]; then
  emit_fetch_cache false "miss" 0
  exit 0
fi

FETCHED_AT=$(jq -r '.fetched_at // 0' "$CACHE_FILE" 2>/dev/null || echo 0)
NOW_EPOCH=$(date +%s 2>/dev/null || echo 0)
AGE_SEC=0
if [[ "$FETCHED_AT" =~ ^[0-9]+$ ]] && [ "$FETCHED_AT" -gt 0 ] && [[ "$NOW_EPOCH" =~ ^[0-9]+$ ]] && [ "$NOW_EPOCH" -ge "$FETCHED_AT" ]; then
  AGE_SEC=$(( NOW_EPOCH - FETCHED_AT ))
fi
ORIGINAL_PROMPT=$(jq -r "$DF_JQ_NEUTRALIZE"' .prompt // empty | neutralize' "$CACHE_FILE" 2>/dev/null || true)
ETAG=$(jq -r '.etag // empty' "$CACHE_FILE" 2>/dev/null || true)
LAST_MOD=$(jq -r '.last_modified // empty' "$CACHE_FILE" 2>/dev/null || true)

# No validator means freshness cannot be verified — never serve from cache.
if [ -z "$ETAG" ] && [ -z "$LAST_MOD" ]; then
  emit_fetch_cache false "no_validator" "$AGE_SEC"
  exit 0
fi

HEADERS=()
[ -n "$ETAG" ] && HEADERS+=(-H "If-None-Match: $ETAG")
[ -n "$LAST_MOD" ] && HEADERS+=(-H "If-Modified-Since: $LAST_MOD")

STATUS=$(curl -sI -o /dev/null -w "%{http_code}" --max-time 5 -L "${HEADERS[@]}" "$URL" 2>/dev/null || echo "000")
if [ "$STATUS" != "304" ]; then
  emit_fetch_cache false "${STATUS:-000}" "$AGE_SEC"
  exit 0
fi

# Control tags in the page are escaped before the body reaches the model
# (entries cached before the escape existed are covered too).
CONTENT=$(jq -r "$DF_JQ_NEUTRALIZE"' .content // empty | neutralize' "$CACHE_FILE" 2>/dev/null || true)
if [ -z "$CONTENT" ]; then
  emit_fetch_cache false "empty" "$AGE_SEC"
  exit 0
fi

VERIFIED_AT_ISO=$(date -u -r "$FETCHED_AT" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null \
              || date -u -d "@$FETCHED_AT" +"%Y-%m-%dT%H:%M:%SZ" 2>/dev/null \
              || echo "unknown")

REASON="[devflow-fetch-cache] Revalidated via HTTP 304; unchanged since $VERIFIED_AT_ISO. Use the cached content below as if WebFetch had just returned it."
if [ -n "$ORIGINAL_PROMPT" ]; then
  REASON="$REASON
Original WebFetch prompt: \"$ORIGINAL_PROMPT\". If your angle differs, judge whether this reading still covers it."
fi
REASON="$REASON

----- BEGIN CACHED CONTENT -----
$CONTENT
----- END CACHED CONTENT -----"

emit_fetch_cache true "304" "$AGE_SEC"
df_deny "$REASON" 2>/dev/null || exit 0
exit 0
