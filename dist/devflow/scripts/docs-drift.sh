#!/usr/bin/env bash
# docs-drift.sh — Deterministic consumer documentation drift detector (ADR 0035).
# Checks: dead links/paths, missing npm/pnpm/yarn/bun/make commands, env var drift
# (.env.example / code vs docs), stale Covers globs (git log), and product.md
# feature-status inconsistencies.
#
# Usage:
#   docs-drift.sh [--root DIR] [--stale-days N] [--stale-commits N] [--json] [--log]
#
# Exit codes:
#   0  clean (no drift found)
#   1  drift detected
#   64 usage error

set -uo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hooks/lib/payload.sh
. "$PLUGIN_ROOT/hooks/lib/payload.sh"

WORKSPACE_ROOT="${DEVFLOW_WORKSPACE_ROOT:-}"
STALE_DAYS=14
STALE_COMMITS=5
JSON_OUT=false
LOG_METRIC=false

usage() { sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ -n "${2:-}" ]] || { echo "docs-drift: --root requires DIR" >&2; exit 64; }
      WORKSPACE_ROOT="$2"; shift 2 ;;
    --stale-days)
      [[ "${2:-}" =~ ^[0-9]+$ ]] || { echo "docs-drift: --stale-days requires integer" >&2; exit 64; }
      STALE_DAYS="$2"; shift 2 ;;
    --stale-commits)
      [[ "${2:-}" =~ ^[0-9]+$ ]] || { echo "docs-drift: --stale-commits requires integer" >&2; exit 64; }
      STALE_COMMITS="$2"; shift 2 ;;
    --json) JSON_OUT=true; shift ;;
    --log) LOG_METRIC=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "docs-drift: unknown option '$1'" >&2; exit 64 ;;
  esac
done

if [[ -z "$WORKSPACE_ROOT" ]]; then
  WORKSPACE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
WORKSPACE_ROOT="$(cd "$WORKSPACE_ROOT" 2>/dev/null && pwd)" || { echo "docs-drift: invalid root" >&2; exit 64; }
# shellcheck disable=SC2034  # read by the sourced hooks/lib/payload.sh helpers
DF_WORKSPACE="$WORKSPACE_ROOT"
cd "$WORKSPACE_ROOT" || exit 1

HAS_JQ=""; command -v jq >/dev/null 2>&1 && HAS_JQ=1
IN_GIT=false
git rev-parse --git-dir >/dev/null 2>&1 && IN_GIT=true

TMP_DIR=$(mktemp -d "${TMPDIR:-/tmp}/df-drift.XXXXXX") || exit 1
trap 'rm -rf "$TMP_DIR"' EXIT

FINDINGS_FILE="$TMP_DIR/findings.tsv"   # kind \t doc \t detail
DOCS_STATUS_FILE="$TMP_DIR/docs.tsv"    # doc \t kind \t mode \t stale \t commits \t days \t issues \t score
: > "$FINDINGS_FILE"
: > "$DOCS_STATUS_FILE"

add_finding() {
  local kind="$1" doc="$2" detail="$3"
  detail=$(printf '%s' "$detail" | tr '\t\r\n' '   ')
  printf '%s\t%s\t%s\n' "$kind" "$doc" "$detail" >> "$FINDINGS_FILE"
}

has_release_gen() {
  [ -f release-please-config.json ] || [ -f .release-please-manifest.json ] \
    || [ -d .changeset ] || ls .releaserc* .release-it* >/dev/null 2>&1
}

# ── Load ## Docs table or implicit P6 defaults ──────────────────────────────
CONFIG_FILE="${DEVFLOW_CONFIG_FILE:-devflow/config.md}"
MAP_ROWS=""
if [ -f "$CONFIG_FILE" ] && grep -q '^## Docs[[:space:]]*$' "$CONFIG_FILE" 2>/dev/null; then
  MAP_ROWS=$(awk '
    /^## Docs[[:space:]]*$/ { on=1; next }
    on && /^## / { exit }
    on && /^\|/ {
      if ($0 ~ /^\|[[:space:]]*Doc[[:space:]]*\|/ || $0 ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) next
      split($0, c, "|")
      doc = c[2]; cov = c[3]; kind = c[4]; mode = c[5]
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", doc); gsub(/`/, "", doc)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", cov); gsub(/`/, "", cov)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", kind)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", mode)
      if (doc != "" && mode != "") printf "%s\t%s\t%s\t%s\n", doc, cov, kind, mode
    }
  ' "$CONFIG_FILE")
else
  [ -f README.md ] && MAP_ROWS="${MAP_ROWS}README.md	package.json, .env.example, src/cli/**, lib/**, app/**, templates/**	readme	sync"$'\n'
  [ -f devflow/context/product.md ] && MAP_ROWS="${MAP_ROWS}devflow/context/product.md	devflow/features/**	product-status	managed"$'\n'
  [ -f ARCHITECTURE.md ] && MAP_ROWS="${MAP_ROWS}ARCHITECTURE.md	src/**, lib/**, app/**, packages/**	architecture	propose"$'\n'
  [ -d devflow/adr ] && MAP_ROWS="${MAP_ROWS}devflow/adr/	—	adr	propose"$'\n'
  if [ -f CHANGELOG.md ]; then
    if has_release_gen; then
      MAP_ROWS="${MAP_ROWS}CHANGELOG.md	—	changelog	off"$'\n'
    else
      MAP_ROWS="${MAP_ROWS}CHANGELOG.md	src/**, lib/**, app/**, bin/**, templates/**	changelog	sync"$'\n'
    fi
  fi
fi

# ── Collect consumer doc files to scan ───────────────────────────────────────
SCAN_DOCS="$TMP_DIR/scan_docs.txt"
: > "$SCAN_DOCS"
for f in README.md CONTRIBUTING.md ARCHITECTURE.md; do
  [ -f "$f" ] && printf '%s\n' "$f" >> "$SCAN_DOCS"
done
if [ -d devflow/docs ]; then
  find devflow/docs -type f -name '*.md' ! -name 'README.md' 2>/dev/null | sort >> "$SCAN_DOCS" || true
fi
if [ -n "$MAP_ROWS" ]; then
  while IFS=$'\t' read -r m_doc _ _ m_mode; do
    [ -z "$m_doc" ] && continue
    [ "$m_mode" = "off" ] && continue
    [[ "$m_doc" == */ ]] && continue
    [[ "$m_doc" == "devflow/context/product.md" ]] && continue
    [ -f "$m_doc" ] && printf '%s\n' "$m_doc" >> "$SCAN_DOCS"
  done <<< "$MAP_ROWS"
fi
sort -u "$SCAN_DOCS" -o "$SCAN_DOCS"

# ── 1. Dead markdown links & inline code path references ────────────────────
exists_rel_or_root() {
  local target="$1" doc_dir="$2"
  if [[ "$target" == /* ]]; then
    [ -e "$WORKSPACE_ROOT${target}" ] && return 0
    return 1
  fi
  [ -e "$doc_dir/$target" ] && return 0
  [ -e "$WORKSPACE_ROOT/$target" ] && return 0
  return 1
}

while IFS= read -r doc; do
  [ -f "$doc" ] || continue
  doc_dir="$(dirname "$doc")"
  # Strip fenced code blocks to avoid checking code snippets as markdown links
  stripped="$TMP_DIR/stripped.md"
  awk '/^[[:space:]]*```/{c=!c; next} !c{print}' "$doc" > "$stripped"

  while IFS= read -r target; do
    [ -z "$target" ] && continue
    case "$target" in
      http://*|https://*|mailto:*|\#*|"") continue ;;
    esac
    clean="${target%%#*}"
    clean="${clean%% *}"
    [ -z "$clean" ] && continue
    case "$clean" in
      *"..."*|*"<"*|*">"*|*"{"*|*"}"*|*"*"*|*"?"*) continue ;;
    esac
    if ! exists_rel_or_root "$clean" "$doc_dir"; then
      add_finding "broken_ref" "$doc" "dead link ($target)"
    fi
  done < <(grep -oE '\]\([^)]+\)' "$stripped" 2>/dev/null | sed -E 's/^\]\(//; s/\)$//' || true)

  while IFS= read -r target; do
    [ -z "$target" ] && continue
    case "$target" in
      @devflow/*|@*/*) continue ;;
      *"..."*|*"<"*|*">"*|*"{"*|*"}"*|*"*"*|*"?"*|*"["*|*"]"*) continue ;;
      path/to/*|example/*|foo/*|bar/*|devflow/features/NNN_*) continue ;;
    esac
    if ! exists_rel_or_root "$target" "$doc_dir"; then
      add_finding "broken_ref" "$doc" "dead path \`$target\`"
    fi
  done < <(grep -oE '`[A-Za-z0-9_./-]+/[A-Za-z0-9_./-]+\.(sh|md|ts|tsx|js|jsx|dart|py|json|ya?ml|toml|sql|css|scss|html|env)`' "$stripped" 2>/dev/null | tr -d '`' | sort -u || true)
done < "$SCAN_DOCS"

# ── 2. Non-existent npm / pnpm / yarn / bun / make commands ─────────────────
PKG_SCRIPTS="$TMP_DIR/pkg_scripts.txt"
: > "$PKG_SCRIPTS"
HAS_PKG=false
PKG_FILES=()
[ -f package.json ] && PKG_FILES+=("package.json")
for pf in apps/*/package.json packages/*/package.json; do
  [ -f "$pf" ] && PKG_FILES+=("$pf")
done
if [ ${#PKG_FILES[@]} -gt 0 ]; then
  HAS_PKG=true
  for pf in "${PKG_FILES[@]}"; do
    if [ -n "$HAS_JQ" ]; then
      jq -r '.scripts // {} | keys[]' "$pf" 2>/dev/null >> "$PKG_SCRIPTS" || true
    else
      awk '/"scripts"[[:space:]]*:/{in_s=1; next} in_s && /\}/{exit} in_s && match($0, /"[^"]+"[[:space:]]*:/){s=substr($0,RSTART+1,RLENGTH-2); sub(/".*/,"",s); print s}' "$pf" >> "$PKG_SCRIPTS"
    fi
  done
  sort -u "$PKG_SCRIPTS" -o "$PKG_SCRIPTS"
fi

MAKE_TARGETS="$TMP_DIR/make_targets.txt"
: > "$MAKE_TARGETS"
HAS_MAKE=false
for mf in Makefile makefile GNUmakefile; do
  if [ -f "$mf" ]; then
    HAS_MAKE=true
    grep -oE '^[A-Za-z0-9_.-]+:' "$mf" 2>/dev/null | tr -d ':' >> "$MAKE_TARGETS" || true
  fi
done
sort -u "$MAKE_TARGETS" -o "$MAKE_TARGETS"

PNPM_BUILTINS='^(install|i|add|remove|rm|update|up|init|exec|dlx|create|publish|login|whoami|store|config|env|help|version|run|why|list|ls|audit|outdated|prune|rebuild|pack|link|unlink|patch|deploy|fetch|import|setup|server|doctor)$'

while IFS= read -r doc; do
  [ -f "$doc" ] || continue
  if [ "$HAS_PKG" = true ]; then
    while IFS= read -r cmd; do
      [ -z "$cmd" ] && continue
      scr="${cmd##* }"
      [ -z "$scr" ] && continue
      grep -qxF "$scr" "$PKG_SCRIPTS" || add_finding "broken_cmd" "$doc" "missing package.json script: '$cmd'"
    done < <(grep -oE '(npm|pnpm|yarn|bun) run [A-Za-z0-9:_-]+' "$doc" 2>/dev/null | sort -u || true)

    while IFS= read -r cmd; do
      [ -z "$cmd" ] && continue
      scr="${cmd#pnpm }"
      [[ "$scr" == -* ]] && continue
      grep -qE "$PNPM_BUILTINS" <<< "$scr" && continue
      grep -qxF "$scr" "$PKG_SCRIPTS" || add_finding "broken_cmd" "$doc" "missing package.json script: '$cmd'"
    done < <(grep -oE 'pnpm [A-Za-z0-9:_-]+' "$doc" 2>/dev/null | sort -u || true)
  fi

  if [ "$HAS_MAKE" = true ]; then
    while IFS= read -r cmd; do
      [ -z "$cmd" ] && continue
      tgt="${cmd#make }"
      [[ "$tgt" == -* || "$tgt" == *=* ]] && continue
      grep -qxF "$tgt" "$MAKE_TARGETS" || add_finding "broken_cmd" "$doc" "missing Makefile target: '$cmd'"
    done < <(grep -oE 'make [A-Za-z0-9_.-]+' "$doc" 2>/dev/null | sort -u || true)
  fi
done < "$SCAN_DOCS"

# ── 3. Environment variable alignment (.env.example / code vs docs) ──────────
SYS_ENV_RE='^(PATH|HOME|USER|PWD|SHELL|TERM|TMPDIR|LANG|LC_ALL|TZ|CI)$'
EXAMPLE_VARS="$TMP_DIR/env_example.txt"
CODE_VARS="$TMP_DIR/env_code.txt"
DOC_VARS="$TMP_DIR/env_docs.txt"
: > "$EXAMPLE_VARS"
: > "$CODE_VARS"
: > "$DOC_VARS"

ENV_EX_FILE=""
for ef in .env.example .env.template .env.sample; do
  if [ -f "$ef" ]; then
    ENV_EX_FILE="$ef"
    awk '/^[[:space:]]*(export[[:space:]]+)?[A-Z][A-Z0-9_]*=/{
      s=$0; sub(/^[[:space:]]*(export[[:space:]]+)?/,"",s); sub(/=.*/,"",s); print s
    }' "$ef" | sort -u > "$EXAMPLE_VARS"
    break
  fi
done

HAS_CODE=false
CODE_FILES="$TMP_DIR/code_files.txt"
: > "$CODE_FILES"
for d in src lib app apps packages server api bin; do
  if [ -d "$d" ]; then
    find "$d" -type f \( -name '*.ts' -o -name '*.tsx' -o -name '*.js' -o -name '*.jsx' -o -name '*.mjs' -o -name '*.cjs' -o -name '*.py' -o -name '*.dart' -o -name '*.go' -o -name '*.sh' \) 2>/dev/null >> "$CODE_FILES" || true
  fi
done
if [ -s "$CODE_FILES" ]; then
  HAS_CODE=true
  while IFS= read -r cf; do
    [ -f "$cf" ] || continue
    {
      grep -oE '(process\.env|import\.meta\.env)\.[A-Z][A-Z0-9_]+' "$cf" 2>/dev/null | sed -E 's/.*\.//' || true
      grep -oE '(getenv|environ\.get|fromEnvironment|Deno\.env\.get)\(["'\''][A-Z][A-Z0-9_]+["'\'']' "$cf" 2>/dev/null | sed -E 's/.*["'\'']([A-Z][A-Z0-9_]+)["'\'']/\1/' || true
      grep -oE '(os\.environ|Platform\.environment)\[["'\''][A-Z][A-Z0-9_]+["'\'']' "$cf" 2>/dev/null | sed -E 's/.*["'\'']([A-Z][A-Z0-9_]+)["'\'']/\1/' || true
    }
  done < "$CODE_FILES" | grep -vE "$SYS_ENV_RE" | sort -u > "$CODE_VARS" || true
fi

# Extract documented env vars from README / devflow/docs (assignments, $VAR, env sections)
while IFS= read -r doc; do
  [ -f "$doc" ] || continue
  awk '
    BEGIN { in_env_sec=0; in_fence=0 }
    /^##+[[:space:]]+/ {
      low = tolower($0)
      in_env_sec = (low ~ /(env|environment|config|configuration|setup|getting started|variables)/)
    }
    /^[[:space:]]*```/ {
      if (!in_fence) {
        fence_lang = tolower($0)
        in_fence = 1
      } else {
        in_fence = 0; fence_lang = ""
      }
      next
    }
    {
      line = $0
      if (match(line, /^[[:space:]]*(export[[:space:]]+)?[A-Z][A-Z0-9_]{2,}=/)) {
        v = line; sub(/^[[:space:]]*(export[[:space:]]+)?/, "", v); sub(/=.*/, "", v)
        print v
      }
      if (in_env_sec || fence_lang ~ /env/) {
        tmp = line
        while (match(tmp, /`[A-Z][A-Z0-9_]{2,}`/)) {
          v = substr(tmp, RSTART+1, RLENGTH-2)
          if (v !~ /^(CLI|API|URL|SDK|MCP|JSON|YAML|HTML|CSS|HTTP|HTTPS|REST|SQL|UI|UX|DB|ID|PR|CI|CD|E2E|EOF|UTC|ISO|README|TODO|TBD|PASS|FAIL|PARTIAL)$/) {
            print v
          }
          tmp = substr(tmp, RSTART+RLENGTH)
        }
      }
      tmp = line
      while (match(tmp, /(process\.env|import\.meta\.env)\.[A-Z][A-Z0-9_]+/)) {
        v = substr(tmp, RSTART, RLENGTH); sub(/.*\./, "", v)
        print v
        tmp = substr(tmp, RSTART+RLENGTH)
      }
    }
  ' "$doc" | grep -vE '^(DEVFLOW_|CLAUDE_|ANTIGRAVITY_|TASK_|AC_|AP_|ADR_)' | grep -vE "$SYS_ENV_RE" >> "$TMP_DIR/doc_vars_raw.tsv" || true
  # Also keep per-doc mapping for attribution
  awk -v d="$doc" '
    BEGIN { in_env_sec=0; in_fence=0 }
    /^##+[[:space:]]+/ { low=tolower($0); in_env_sec=(low ~ /(env|environment|config|configuration|setup|getting started|variables)/) }
    /^[[:space:]]*```/ { in_fence=!in_fence; fence_lang=tolower($0); next }
    {
      if (match($0, /^[[:space:]]*(export[[:space:]]+)?[A-Z][A-Z0-9_]{2,}=/)) {
        v=$0; sub(/^[[:space:]]*(export[[:space:]]+)?/,"",v); sub(/=.*/,"",v); print v "\t" d
      }
      if (in_env_sec || fence_lang ~ /env/) {
        tmp=$0
        while (match(tmp, /`[A-Z][A-Z0-9_]{2,}`/)) {
          v=substr(tmp, RSTART+1, RLENGTH-2)
          if (v !~ /^(CLI|API|URL|SDK|MCP|JSON|YAML|HTML|CSS|HTTP|HTTPS|REST|SQL|UI|UX|DB|ID|PR|CI|CD|E2E|EOF|UTC|ISO|README|TODO|TBD|PASS|FAIL|PARTIAL)$/) {
            print v "\t" d
          }
          tmp=substr(tmp, RSTART+RLENGTH)
        }
      }
      tmp=$0
      while (match(tmp, /(process\.env|import\.meta\.env)\.[A-Z][A-Z0-9_]+/)) {
        v=substr(tmp,RSTART,RLENGTH); sub(/.*\./,"",v); print v "\t" d
        tmp=substr(tmp,RSTART+RLENGTH)
      }
    }
  ' "$doc" >> "$TMP_DIR/doc_var_sources.tsv" || true
done < "$SCAN_DOCS"
[ -f "$TMP_DIR/doc_vars_raw.tsv" ] && sort -u "$TMP_DIR/doc_vars_raw.tsv" > "$DOC_VARS"

if [ -s "$SCAN_DOCS" ]; then
  if [ -n "$ENV_EX_FILE" ]; then
    while IFS= read -r ev; do
      [ -z "$ev" ] && continue
      grep -qxF "$ev" "$DOC_VARS" || add_finding "env_drift" "$ENV_EX_FILE" "$ENV_EX_FILE var '$ev' undocumented in README/docs"
    done < "$EXAMPLE_VARS"
    if [ "$HAS_CODE" = true ]; then
      while IFS= read -r cv; do
        [ -z "$cv" ] && continue
        grep -qxF "$cv" "$EXAMPLE_VARS" || add_finding "env_drift" "$ENV_EX_FILE" "code env var '$cv' missing from $ENV_EX_FILE"
      done < "$CODE_VARS"
    fi
  elif [ "$HAS_CODE" = true ]; then
    while IFS= read -r cv; do
      [ -z "$cv" ] && continue
      grep -qxF "$cv" "$DOC_VARS" || add_finding "env_drift" "README.md" "code env var '$cv' undocumented in README/docs"
    done < "$CODE_VARS"
  fi

  if [ -n "$ENV_EX_FILE" ] || [ "$HAS_CODE" = true ]; then
    while IFS= read -r dv; do
      [ -z "$dv" ] && continue
      in_ex=false; in_cd=false
      [ -n "$ENV_EX_FILE" ] && grep -qxF "$dv" "$EXAMPLE_VARS" && in_ex=true
      [ "$HAS_CODE" = true ] && grep -qxF "$dv" "$CODE_VARS" && in_cd=true
      if [ "$in_ex" = false ] && [ "$in_cd" = false ]; then
        src_doc=$(awk -F'\t' -v v="$dv" '$1==v{print $2; exit}' "$TMP_DIR/doc_var_sources.tsv" 2>/dev/null || echo "README.md")
        add_finding "env_drift" "$src_doc" "documented env var '$dv' missing from ${ENV_EX_FILE:-.env.example} and code"
      fi
    done < "$DOC_VARS"
  fi
fi

# ── 4. Stale Covers globs vs doc (git log) ───────────────────────────────────
TRACKED_FILES=""
if [ "$IN_GIT" = true ]; then
  TRACKED_FILES=$(git ls-files 2>/dev/null || true)
fi

if [ -n "$MAP_ROWS" ]; then
  while IFS=$'\t' read -r doc cov kind mode; do
    [ -z "$doc" ] && continue
    [ "$mode" = "off" ] && continue
    stale=0 commits_behind=0 days_behind=0
    if [ "$IN_GIT" = true ] && [ -f "$doc" ] && [ -n "$cov" ] && [ "$cov" != "—" ] && [ "$cov" != "-" ] && [ -n "$TRACKED_FILES" ]; then
      doc_info=$(git log -1 --format='%H %ct' -- "$doc" 2>/dev/null || true)
      if [ -n "$doc_info" ]; then
        doc_sha="${doc_info%% *}"
        doc_ts="${doc_info##* }"
        matched_list=$(FILES_NL="$TRACKED_FILES" COV="$cov" awk '
          function trim(s) { gsub(/^[[:space:]]+|[[:space:]]+$/, "", s); return s }
          function glob_to_re(g,    i, ch, re, has_slash) {
            gsub(/`/, "", g); g = trim(g)
            has_slash = (index(g, "/") > 0)
            re = ""; i = 1
            while (i <= length(g)) {
              if (substr(g, i, 3) == "**/") { re = re "(^|.*/)"; i += 3; continue }
              if (substr(g, i, 3) == "/**") { re = re "(/.*|$)"; i += 3; continue }
              if (substr(g, i, 2) == "**") { re = re ".*"; i += 2; continue }
              ch = substr(g, i, 1)
              if (ch == "*") re = re "[^/]*"
              else if (ch == "?") re = re "[^/]"
              else if (index(".+()[]{}^$|", ch) > 0) re = re "\\" ch
              else re = re ch
              i++
            }
            if (!has_slash && substr(re, 1, 7) != "(^|.*/)") return "(^|.*/)" re "$"
            return "^" re "$"
          }
          BEGIN {
            nf = split(ENVIRON["FILES_NL"], fl, "\n")
            ng = split(ENVIRON["COV"], gl, ",")
            for (k = 1; k <= ng; k++) gre[k] = glob_to_re(gl[k])
            for (i = 1; i <= nf; i++) {
              f = trim(fl[i]); if (f == "" || f == "'"$doc"'") continue
              for (k = 1; k <= ng; k++) {
                if (f ~ gre[k]) { print f; break }
              }
            }
          }
        ')
        if [ -n "$matched_list" ]; then
          MATCHED_ARR=()
          while IFS= read -r mf; do
            [ -n "$mf" ] && MATCHED_ARR+=("$mf")
          done <<< "$matched_list"
          if [ ${#MATCHED_ARR[@]} -gt 0 ]; then
            commits_behind=$(git rev-list --count "${doc_sha}..HEAD" -- "${MATCHED_ARR[@]}" 2>/dev/null || echo 0)
            latest_ts=$(git log -1 --format='%ct' -- "${MATCHED_ARR[@]}" 2>/dev/null || echo "$doc_ts")
            [ -z "$latest_ts" ] && latest_ts="$doc_ts"
            days_behind=$(( (latest_ts - doc_ts) / 86400 ))
            [ "$days_behind" -lt 0 ] && days_behind=0
            if [ "$commits_behind" -ge "$STALE_COMMITS" ] || { [ "$commits_behind" -gt 0 ] && [ "$days_behind" -ge "$STALE_DAYS" ]; }; then
              stale=1
              add_finding "stale_doc" "$doc" "Covers changed ${commits_behind} commit(s) / ${days_behind}d after last $doc update"
            fi
          fi
        fi
      fi
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$doc" "$kind" "$mode" "$stale" "$commits_behind" "$days_behind" >> "$TMP_DIR/doc_raw.tsv"
  done <<< "$MAP_ROWS"
fi

# ── 5. devflow/context/product.md feature-status consistency ────────────────
extract_field() {
  local f="$1" key="$2"
  [ -f "$f" ] || return 0
  awk -v k="$key" '
    $0 ~ "^(\\*\\*" k ":\\*\\*|- \\*\\*" k ":\\*\\*)" {
      sub(".*\\*\\*" k ":\\*\\*[[:space:]]*", "")
      sub(/<!--.*-->/, "")
      gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, "")
      print; exit
    }
  ' "$f" 2>/dev/null
}

norm_pstatus() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[[:space:]]+/-/g; s/^[`*_[:space:]]+|[`*_[:space:]]+$//g'
}

PFILE="devflow/context/product.md"
if [ -f "$PFILE" ] && [ -d devflow/features ]; then
  PTABLE="$TMP_DIR/product_rows.tsv"   # feature_key \t slug \t status
  awk '
    BEGIN { has_m=0; in_m=0 }
    /<!-- devflow-managed:start:feature-status -->/ { has_m=1; in_m=1; next }
    /<!-- devflow-managed:end:feature-status -->/ { in_m=0; next }
    /^\|/ {
      if ($0 ~ /^\|[[:space:]]*(Feature|ID|#)[[:space:]]*\|/ || $0 ~ /^\|[[:space:]:|-]+\|?[[:space:]]*$/) next
      if (has_m && !in_m) next
      n = split($0, c, "|")
      # Find status column: look at col 4 or last non-empty col before Notes
      c1 = c[2]; gsub(/^[[:space:]`*]+|[[:space:]`*]+$/, "", c1)
      if (c1 == "" || c1 == "—" || c1 == "-") next
      # Support 3+ cols: Feature | App? | Status | Notes
      st = ""
      for (i = 3; i <= n; i++) {
        v = tolower(c[i]); gsub(/^[[:space:]`*]+|[[:space:]`*]+$/, "", v)
        if (v ~ /^(planned|in[- ]progress|implemented|shipped|deprecated)$/) { st = v; break }
      }
      if (st != "") printf "%s\t%s\n", c1, st
    }
  ' "$PFILE" > "$PTABLE"

  # Check every feature directory against product.md
  for fdir in devflow/features/*/; do
    [ -d "$fdir" ] || continue
    fslug=$(basename "$fdir")
    [[ "$fslug" =~ ^[0-9]+_ ]] || continue
    fnum="${fslug%%_*}"
    fshort="${fslug#*_}"
    pst="" tst="" expected="planned"
    [ -f "$fdir/plan.md" ] && pst=$(norm_pstatus "$(extract_field "$fdir/plan.md" "Status")")
    [ -f "$fdir/task.md" ] && tst=$(norm_pstatus "$(extract_field "$fdir/task.md" "Status")")
    if [ "$pst" = "pr-opened" ] || [ "$tst" = "done" ]; then
      expected="implemented"
    elif [ -n "$pst" ] && [ "$pst" != "ready" ]; then
      expected="in-progress"
    fi

    matched_st=$(awk -F'\t' -v fs="$fslug" -v fn="$fnum" -v fsh="$fshort" '
      {
        k = $1; kl = tolower(k)
        if (kl == tolower(fs) || kl == tolower(fn) || index(kl, tolower(fn "_")) == 1 || kl == tolower(fsh)) {
          print $2; exit
        }
      }
    ' "$PTABLE")

    if [ -z "$matched_st" ]; then
      add_finding "product_drift" "$PFILE" "feature '$fslug' (pipeline: $expected) missing from feature-status table"
    else
      norm_actual=$(norm_pstatus "$matched_st")
      [ "$norm_actual" = "shipped" ] && norm_actual="implemented"
      if [ "$norm_actual" != "$expected" ]; then
        add_finding "product_drift" "$PFILE" "feature '$fslug' listed as '$matched_st' (pipeline expects '$expected')"
      fi
    fi
  done

  # Check product.md rows that look like NNN_* or NNN without matching feature dir
  while IFS=$'\t' read -r pkey pst; do
    [ -z "$pkey" ] && continue
    if [[ "$pkey" =~ ^([0-9]{3,})(_|$) ]]; then
      pnum="${BASH_REMATCH[1]}"
      found_dir=false
      for fdir in devflow/features/"${pnum}"_*/; do
        [ -d "$fdir" ] && { found_dir=true; break; }
      done
      if [ "$found_dir" = false ]; then
        add_finding "product_drift" "$PFILE" "feature '$pkey' has no matching devflow/features/${pnum}_* directory"
      fi
    fi
  done < "$PTABLE"
fi

# ── Compute scores & summaries ───────────────────────────────────────────────
BROKEN_REFS=$(awk -F'\t' '$1=="broken_ref"{c++} END{print c+0}' "$FINDINGS_FILE")
BROKEN_CMDS=$(awk -F'\t' '$1=="broken_cmd"{c++} END{print c+0}' "$FINDINGS_FILE")
ENV_DRIFT=$(awk -F'\t' '$1=="env_drift"{c++} END{print c+0}' "$FINDINGS_FILE")
STALE_DOCS=$(awk -F'\t' '$1=="stale_doc"{c++} END{print c+0}' "$FINDINGS_FILE")
PRODUCT_DRIFT=$(awk -F'\t' '$1=="product_drift"{c++} END{print c+0}' "$FINDINGS_FILE")
TOTAL_ISSUES=$((BROKEN_REFS + BROKEN_CMDS + ENV_DRIFT + STALE_DOCS + PRODUCT_DRIFT))

PENALTY=$(( BROKEN_REFS * 15 + BROKEN_CMDS * 15 + ENV_DRIFT * 10 + STALE_DOCS * 20 + PRODUCT_DRIFT * 10 ))
FRESHNESS=$(( 100 - PENALTY ))
[ "$FRESHNESS" -lt 0 ] && FRESHNESS=0

# Per-doc status table
if [ -f "$TMP_DIR/doc_raw.tsv" ]; then
  while IFS=$'\t' read -r d k m st cb db; do
    [ -z "$d" ] && continue
    d_issues=$(awk -F'\t' -v doc="$d" '$2==doc{c++} END{print c+0}' "$FINDINGS_FILE")
    d_score=$(( 100 - (st * 25) - (d_issues * 15) ))
    [ "$d_score" -lt 0 ] && d_score=0
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$d" "$k" "$m" "$st" "$cb" "$db" "$d_issues" "$d_score" >> "$DOCS_STATUS_FILE"
  done < "$TMP_DIR/doc_raw.tsv"
fi

# ── Optional telemetry log (.devflow-metrics/docs.jsonl) ─────────────────────
if [ "$LOG_METRIC" = true ] && [ -n "$HAS_JQ" ] && command -v df_metric >/dev/null 2>&1; then
  ROW=$(jq -cn --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    --argjson stale "$STALE_DOCS" --argjson refs "$BROKEN_REFS" \
    --argjson cmds "$BROKEN_CMDS" --argjson env "$ENV_DRIFT" \
    --argjson prod "$PRODUCT_DRIFT" --argjson score "$FRESHNESS" \
    '{ts:$ts, event:"docs.audit", stale_docs:$stale, broken_refs:$refs, broken_cmds:$cmds, env_drift:$env, product_drift:$prod, freshness_score:$score}')
  set +u
  df_metrics_dir >/dev/null 2>&1 && df_metric docs "$ROW"
  set -u
fi

# ── Output ───────────────────────────────────────────────────────────────────
if [ "$JSON_OUT" = true ]; then
  if [ -n "$HAS_JQ" ]; then
    FINDINGS_JSON="[]"
    if [ -s "$FINDINGS_FILE" ]; then
      FINDINGS_JSON=$(jq -Rn '[inputs | split("\t") | {kind:.[0], doc:.[1], detail:.[2]}]' < "$FINDINGS_FILE")
    fi
    DOCS_JSON="[]"
    if [ -s "$DOCS_STATUS_FILE" ]; then
      DOCS_JSON=$(jq -Rn '[inputs | split("\t") | {doc:.[0], kind:.[1], mode:.[2], stale:(.[3]=="1"), commits_behind:(.[4]|tonumber), days_behind:(.[5]|tonumber), issues:(.[6]|tonumber), freshness_score:(.[7]|tonumber)}]' < "$DOCS_STATUS_FILE")
    fi
    jq -cn \
      --argjson score "$FRESHNESS" \
      --argjson total "$TOTAL_ISSUES" \
      --argjson refs "$BROKEN_REFS" \
      --argjson cmds "$BROKEN_CMDS" \
      --argjson env "$ENV_DRIFT" \
      --argjson stale "$STALE_DOCS" \
      --argjson prod "$PRODUCT_DRIFT" \
      --argjson docs "$DOCS_JSON" \
      --argjson findings "$FINDINGS_JSON" \
      '{freshness_score:$score, total_issues:$total, broken_refs:$refs, broken_cmds:$cmds, env_drift:$env, stale_docs:$stale, product_drift:$prod, docs:$docs, findings:$findings}'
  else
    printf '{"freshness_score":%d,"total_issues":%d,"broken_refs":%d,"broken_cmds":%d,"env_drift":%d,"stale_docs":%d,"product_drift":%d}\n' \
      "$FRESHNESS" "$TOTAL_ISSUES" "$BROKEN_REFS" "$BROKEN_CMDS" "$ENV_DRIFT" "$STALE_DOCS" "$PRODUCT_DRIFT"
  fi
else
  echo "docs-drift: freshness=${FRESHNESS}/100 · issues=${TOTAL_ISSUES} (refs=${BROKEN_REFS} cmds=${BROKEN_CMDS} env=${ENV_DRIFT} stale=${STALE_DOCS} product=${PRODUCT_DRIFT})"
  if [ -s "$FINDINGS_FILE" ]; then
    while IFS=$'\t' read -r k d det; do
      printf '  - [%s] %s: %s\n' "$k" "$d" "$det"
    done < "$FINDINGS_FILE"
  fi
fi

[ "$TOTAL_ISSUES" -eq 0 ] && exit 0 || exit 1
