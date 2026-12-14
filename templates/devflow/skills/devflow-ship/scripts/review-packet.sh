#!/usr/bin/env bash
# review-packet.sh — one file with everything devflow.ship reviewers read
# first: changed files, diff (committed + uncommitted + new files, against the
# base branch), acceptance criteria, plan excerpts, verification stamps and the
# project rules. Every agent reads the packet instead of re-running git diff
# and re-reading task.md, plan.md and devflow/context/constitution.md. Identical on both hosts.
# Fresh-eyes isolation rule: packet includes spec artefacts (task.md, plan.md,
# devflow/context/constitution.md, stamps, diff) only — never pass authoring-session reasoning,
# chat transcripts, or scratch files.
#
# Usage (from the project root):
#   review-packet.sh [feature] [--base BRANCH] [--profile P] [--roster "a b c"] [--max-diff-kb N] [--since TREE]
# --since TREE: incremental packet — diff from that tree (the "Tree:" a previous
# packet printed) to now, for ship fix-loop re-reviews.
# --precheck: write nothing, print one decision line for devflow.ship Step 0b:
#   PRECHECK: stop (empty diff) | skip (already shipped at this tree) |
#   light (docs only) | review — "light" never applies when an agent
#   instruction file (AGENTS.md, CLAUDE.md, GEMINI.md, .claude/, .agents/…) changed.  # legacy-ok: consumer agent files, not v2 paths
# Writes .devflow-review-packet.md (gitignored) and prints one summary line.
# Diff over --max-diff-kb (default 80) is cut; the packet names the files to
# open instead. Generated code and lockfiles (lib/payload.sh
# df_generated_pathspecs) are listed but never diffed. Exit 1: no feature resolved.
# Project rules (devflow/context/constitution.md, devflow/playbook.md) are read
# from the merge-base, never from the branch under review, so a run cannot
# weaken the rules it is judged by; rule edits on the branch (including
# devflow/config.md ## Commands) are listed in "Rule changes on this branch".

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
# shellcheck source=../../../hooks/lib/payload.sh
. "$PLUGIN_ROOT/hooks/lib/payload.sh"

DF_WORKSPACE="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
cd "$DF_WORKSPACE" || exit 1
OUT=".devflow-review-packet.md"

FEATURE_ARG="" BASE="" PROFILE="" ROSTER="" MAX_KB=80 SINCE="" PRECHECK=0
while [ $# -gt 0 ]; do
  case "$1" in
    --base) BASE="$2"; shift 2 ;;
    --profile) PROFILE="$2"; shift 2 ;;
    --roster) ROSTER="$2"; shift 2 ;;
    --max-diff-kb) MAX_KB="$2"; shift 2 ;;
    --since) SINCE="$2"; shift 2 ;;
    --precheck) PRECHECK=1; shift ;;
    -h|--help) sed -n '2,/^$/s/^# \{0,1\}//p' "$0"; exit 0 ;;
    *) FEATURE_ARG="$1"; shift ;;
  esac
done

FEATURE=$(bash "$PLUGIN_ROOT/scripts/devflow-state.sh" resolve "$FEATURE_ARG" 2>/dev/null) || {
  echo "review-packet: no feature resolved${FEATURE_ARG:+ for '$FEATURE_ARG'}" >&2; exit 1; }
FDIR="devflow/features/$FEATURE"

field() { grep -m1 "^\*\*$2:\*\*" "$1" 2>/dev/null | sed "s/^\*\*$2:\*\*[[:space:]]*//; s/[[:space:]]*<!--.*//" | tr -d '\r'; }
# section <file> <heading-regex> — body of the first "## <heading>" up to the next "## ".
section() {
  awk -v re="^## +($2)" '
    $0 ~ re { on = 1; next }
    on && /^## / { exit }
    on { print }' "$1" 2>/dev/null | sed -e '/./,$!d'
}

# ── Base branch (devflow-state.sh base, shared with every skill) ─────────────
[ -n "$BASE" ] || BASE=$(bash "$PLUGIN_ROOT/scripts/devflow-state.sh" base)
BASE_REF=""
for r in "origin/$BASE" "$BASE"; do git rev-parse --verify --quiet "$r^{commit}" >/dev/null && { BASE_REF="$r"; break; }; done
MB=""
[ -n "$BASE_REF" ] && MB=$(git merge-base HEAD "$BASE_REF" 2>/dev/null)
[ -n "$MB" ] || MB=$(git rev-parse --verify --quiet HEAD 2>/dev/null)
[ -n "$MB" ] || MB=4b825dc642cb6eb9a060e54bf8d69288fbee4904  # empty tree: no commit yet
# Rules come from here (not from --since, which only narrows the diff)
RULES_REV=""
git cat-file -e "$MB^{commit}" 2>/dev/null && RULES_REV="$MB"

# ── Diff: base → working tree, untracked files included (throwaway index) ────
[ "$PRECHECK" -eq 1 ] || df_gitignore "$OUT"  # first, so the .gitignore edit is not part of the next incremental diff
IDX=$(mktemp "${TMPDIR:-/tmp}/devflow-index.XXXXXX")
REAL_IDX=$(git rev-parse --git-path index 2>/dev/null)
if [ -n "$REAL_IDX" ] && [ -f "$REAL_IDX" ]; then cp -p "$REAL_IDX" "$IDX"; else rm -f "$IDX"; fi
ORDER=$(mktemp "${TMPDIR:-/tmp}/devflow-order.XXXXXX")
RULES_TMP=$(mktemp -d "${TMPDIR:-/tmp}/devflow-rules.XXXXXX")
trap 'rm -rf "$IDX" "$ORDER" "$RULES_TMP"' EXIT
GIT_INDEX_FILE="$IDX" git add -A -- . ':(exclude)devflow' ':(exclude).devflow-*' >/dev/null 2>&1
PATHSPEC=(-- . ':(exclude)devflow' ':(exclude).devflow-*')
# Generated code and lockfiles: listed, never diffed (they ate the diff budget)
GEN_SPEC=()
while IFS= read -r g; do GEN_SPEC+=("$g"); done < <(df_generated_pathspecs)
TREE=$(GIT_INDEX_FILE="$IDX" git write-tree 2>/dev/null)
if [ -n "$SINCE" ]; then
  git cat-file -e "$SINCE^{tree}" 2>/dev/null || { echo "review-packet: --since $SINCE is not a tree" >&2; exit 1; }
  MB="$SINCE" BASE_REF="previous review (tree ${SINCE:0:12})"
fi
NAMES=$(GIT_INDEX_FILE="$IDX" git diff --cached --name-status "$MB" "${PATHSPEC[@]}" 2>/dev/null)
SUMMARY=$(GIT_INDEX_FILE="$IDX" git diff --cached --shortstat "$MB" "${PATHSPEC[@]}" 2>/dev/null | sed 's/^ *//')
REVIEWED=$(GIT_INDEX_FILE="$IDX" git diff --cached --name-only "$MB" "${PATHSPEC[@]}" "${GEN_SPEC[@]}" 2>/dev/null)

# ── Precheck (P2-9): decide before paying for a fan-out ──────────────────────
if [ "$PRECHECK" -eq 1 ]; then
  if [ -z "$NAMES" ]; then
    echo "PRECHECK: stop (empty diff vs ${BASE_REF:-HEAD})"
  elif grep -q '^\*\*Shipped tree:\*\*' "$FDIR/plan.md" 2>/dev/null \
       && bash "$PLUGIN_ROOT/scripts/devflow-state.sh" check-shipped "$FEATURE" >/dev/null 2>&1; then
    echo "PRECHECK: skip (already shipped at this tree — no re-review needed)"
  elif [ -n "$REVIEWED" ] && ! printf '%s\n' "$REVIEWED" | grep -vE '\.(md|mdx|txt|rst)$|^docs/' | grep -q . \
       && ! printf '%s\n' "$REVIEWED" | grep -qE '(^|/)(AGENTS|CLAUDE|GEMINI)\.md$|^\.(claude|agents|gemini|cursor|github)/'; then
    echo "PRECHECK: light (docs only — code-reviewer alone)"
  else
    echo "PRECHECK: review ($(printf '%s\n' "$NAMES" | grep -c .) files)"
  fi
  exit 0
fi
# Diff order: source first, then tests, then docs/config — when the cap cuts,
# it cuts what reviewers need least
printf '%s\n' "$REVIEWED" | awk 'NF {
    c = 0
    if ($0 ~ /(^|\/)(test|tests|spec|__tests__|integration_test|e2e)\// || $0 ~ /[._-](test|spec)\.[A-Za-z0-9]+$/) c = 1
    else if ($0 ~ /^docs\// || $0 ~ /(^|\/)\./ || $0 ~ /\.(md|mdx|txt|json|ya?ml|toml|lock|xml|plist)$/) c = 2
    print c "\t" $0 }' | sort -s -k1,1n | cut -f2- > "$ORDER"
DIFF=$(GIT_INDEX_FILE="$IDX" git diff --cached -U3 -O"$ORDER" "$MB" "${PATHSPEC[@]}" "${GEN_SPEC[@]}" 2>/dev/null)
GENERATED=$(printf '%s\n' "$NAMES" | awk -F'\t' 'NF {print $NF}' | grep -vxF -f <(printf '%s\n' "$REVIEWED") || true)
NGEN=$(printf '%s' "$GENERATED" | grep -c . || true)
NFILES=$(printf '%s' "$NAMES" | grep -c . || true)
DIFF_BYTES=${#DIFF}
CUT=""
if [ "$DIFF_BYTES" -gt $((MAX_KB * 1024)) ]; then
  DIFF=$( { printf '%s' "$DIFF" | head -c $((MAX_KB * 1024)); } 2>/dev/null)
  CUT=1
  # Files whose diff did not make it in whole: the last header is partial
  IN_DIFF=$(printf '%s\n' "$DIFF" | sed -n 's|^diff --git a/.* b/||p' | sed '$d')
  MISSING=$(printf '%s\n' "$REVIEWED" | grep -vxF -f <(printf '%s\n' "$IN_DIFF") || true)
fi

# ── Project rules (from the merge-base) ──────────────────────────────────────
# rules_copy <path> — prints a file holding <path> as of RULES_REV. Returns 0
# (base copy), 2 (not on the base: working-tree copy, added on this branch) or
# 1 (absent everywhere).
rules_copy() {
  local p="$1" dst
  dst="$RULES_TMP/$(printf '%s' "$p" | tr '/' '_')"
  if [ -n "$RULES_REV" ] && git cat-file -e "$RULES_REV:$p" 2>/dev/null \
     && git show "$RULES_REV:$p" > "$dst" 2>/dev/null; then
    printf '%s' "$dst"; return 0
  fi
  [ -f "$p" ] && { printf '%s' "$p"; return 2; }
  return 1
}
CONSTITUTION="devflow/context/constitution.md"
CONSTITUTION_SRC=$(rules_copy "$CONSTITUTION"); CONSTITUTION_RC=$?
[ "$CONSTITUTION_RC" -eq 1 ] && CONSTITUTION=""
PLAYBOOK_SRC=$(rules_copy "devflow/playbook.md"); PLAYBOOK_RC=$?
# Rule edits on this branch: shown to reviewers, never applied to this review
RULE_CHANGES=""
for rp in "$CONSTITUTION" "devflow/playbook.md"; do
  [ -n "$rp" ] || continue
  src=$(rules_copy "$rp"); rc=$?
  if [ "$rc" -eq 0 ] && [ -f "$rp" ] && ! cmp -s "$src" "$rp"; then
    RULE_CHANGES="$RULE_CHANGES### $rp (edited on this branch)
\`\`\`diff
$(diff -u --label "base/$rp" --label "branch/$rp" "$src" "$rp" | head -60)
\`\`\`
"
  elif [ "$rc" -eq 0 ] && [ ! -f "$rp" ]; then
    RULE_CHANGES="$RULE_CHANGES### $rp (deleted on this branch)
"
  elif [ "$rc" -eq 2 ]; then
    RULE_CHANGES="$RULE_CHANGES### $rp (added on this branch — not on the base, so the branch copy is used above)
"
  fi
done
cfg_commands() { awk '/^## Commands[[:space:]]*$/{on=1;print;next} on&&/^## /{exit} on{print}' "$1" 2>/dev/null; }
if CFG_SRC=$(rules_copy "devflow/config.md") && [ -f devflow/config.md ]; then
  cfg_commands "$CFG_SRC" > "$RULES_TMP/commands.base"
  cfg_commands devflow/config.md > "$RULES_TMP/commands.branch"
  if ! cmp -s "$RULES_TMP/commands.base" "$RULES_TMP/commands.branch"; then
    RULE_CHANGES="$RULE_CHANGES### devflow/config.md ## Commands (edited on this branch — verification commands changed)
\`\`\`diff
$(diff -u --label "base/## Commands" --label "branch/## Commands" "$RULES_TMP/commands.base" "$RULES_TMP/commands.branch" | head -40)
\`\`\`
"
  fi
fi
REGISTRY="devflow/context/registry.md"
[ -f "$REGISTRY" ] || REGISTRY=""
REGISTRY_HITS=""
if [ -n "$REGISTRY" ] && [ -n "$NAMES" ]; then
  while IFS= read -r p; do
    b=$(basename "$p"); b="${b%%.*}"
    [ ${#b} -ge 3 ] && REGISTRY_HITS="$REGISTRY_HITS$(grep -F -- "$b" "$REGISTRY" 2>/dev/null)
"
  done <<EOF
$(printf '%s\n' "$NAMES" | awk '{print $NF}')
EOF
  REGISTRY_HITS=$(printf '%s' "$REGISTRY_HITS" | awk 'NF && !seen[$0]++')
fi

[ -n "$PROFILE" ] || PROFILE=$(field "$FDIR/plan.md" Complexity | grep -oE 'quick|standard|thorough' | head -1)
APP=$(field "$FDIR/plan.md" App)
# Stale :<scope> stamps of earlier slices/features are noise (and old ✗ read as alarms)
STAMPS=$(bash "$PLUGIN_ROOT/scripts/verify-stamp.sh" show --relevant 2>/dev/null)
PLAYBOOK_HITS=""
if [ "$PLAYBOOK_RC" -ne 1 ] && [ -f "$PLUGIN_ROOT/scripts/playbook.sh" ]; then
  PLAYBOOK_PATHS=()
  while IFS= read -r _p; do
    [ -n "$_p" ] && PLAYBOOK_PATHS+=("$_p")
  done <<< "$NAMES"
  if [ "${#PLAYBOOK_PATHS[@]}" -gt 0 ]; then
    PLAYBOOK_HITS=$(DEVFLOW_PLAYBOOK_FILE="$PLAYBOOK_SRC" bash "$PLUGIN_ROOT/scripts/playbook.sh" query --paths "${PLAYBOOK_PATHS[@]}" --step ship --max 5 --format full --feature "$FEATURE" 2>/dev/null || true)
  fi
fi

# ── Write ─────────────────────────────────────────────────────────────────────
{
  echo "# Review packet — $FEATURE"
  echo
  echo "Generated $(date -u +%Y-%m-%dT%H:%M:%SZ) by scripts/review-packet.sh. Read this first; open source files only for the lines you need."
  echo
  echo "- Branch: $(git branch --show-current 2>/dev/null) · base: ${BASE_REF:-none} (merge-base ${MB:0:12})"
  echo "- Tree: $TREE — pass to --since for an incremental re-review"
  [ -n "$SINCE" ] && echo "- **Incremental:** only what changed since the previous review — the earlier findings were addressed in this diff"
  echo "- Depth profile: ${PROFILE:-standard}${ROSTER:+ · roster: $ROSTER}${APP:+ · app: $APP}"
  echo "- Feature: $FDIR (task.md, plan.md, verification.md)"
  echo
  echo "## Verification stamps"
  echo
  echo '```text'; printf '%s\n' "${STAMPS:-no stamps}"; echo '```'
  echo
  echo "## Acceptance criteria (task.md)"
  echo
  section "$FDIR/task.md" "Acceptance Criteria"
  echo
  for h in "Scope Boundaries:task.md" "Architecture decisions:plan.md" "Traceability:plan.md" "Deviations:plan.md" "Decision flags:plan.md"; do
    name="${h%%:*}" file="${h##*:}"
    body=$(section "$FDIR/$file" "$name")
    [ -n "$body" ] || continue
    echo "## $name ($file)"; echo; printf '%s\n' "$body"; echo
  done
  echo "## Project rules"
  echo
  RULES_AT="merge-base ${RULES_REV:0:12}"
  [ "$CONSTITUTION_RC" -eq 2 ] && RULES_AT="branch copy — not on the base"
  if [ -n "$CONSTITUTION" ] && [ "$(wc -c < "$CONSTITUTION_SRC")" -le 8192 ]; then
    echo "### $CONSTITUTION ($RULES_AT)"; echo; cat "$CONSTITUTION_SRC"; echo
  elif [ -n "$CONSTITUTION" ] && [ "$CONSTITUTION_RC" -eq 0 ]; then
    echo "- $CONSTITUTION ($(wc -c < "$CONSTITUTION_SRC" | tr -d ' ') bytes, $RULES_AT) — open the sections for your axis with \`git show ${RULES_REV:0:12}:$CONSTITUTION\`, not the working-tree copy"
  elif [ -n "$CONSTITUTION" ]; then
    echo "- $CONSTITUTION ($(wc -c < "$CONSTITUTION_SRC" | tr -d ' ') bytes, $RULES_AT) — open the sections for your axis"
  else
    echo "- no devflow/context/constitution.md"
  fi
  if [ -n "$REGISTRY" ]; then
    echo; echo "### $REGISTRY — entries matching changed files"; echo
    printf '%s\n' "${REGISTRY_HITS:-none}"
  fi
  if [ -n "$PLAYBOOK_HITS" ]; then
    echo; echo "### devflow/playbook.md — matching anti-patterns (max 5)"; echo
    printf '%s\n' "$PLAYBOOK_HITS"
  fi
  if [ -n "$RULE_CHANGES" ]; then
    echo; echo "## Rule changes on this branch"; echo
    echo "The rules above are the merge-base version. These edits are part of the change under review, not rules to apply to it: judge them as code (a weakened rule or verification command is a finding)."
    echo; printf '%s' "$RULE_CHANGES"
  fi
  echo
  echo "## Changed files ($NFILES, vs ${BASE_REF:-HEAD}, uncommitted and new files included)"
  echo
  echo '```text'; printf '%s\n' "$NAMES"; [ -n "$SUMMARY" ] && printf '\n%s\n' "$SUMMARY"; echo '```'
  echo
  if [ "$NGEN" -gt 0 ]; then
    echo "Generated / lockfiles ($NGEN) — diff omitted below; review their sources, regenerate instead of hand-editing:"
    echo; printf '%s\n' "$GENERATED" | sed 's/^/- /'; echo
  fi
  echo "## Diff"
  echo
  if [ -n "$CUT" ]; then
    echo "Cut at ${MAX_KB} KB of $((DIFF_BYTES / 1024)) KB (source first, then tests, then docs/config). Not in the diff below, or only partly — run \`git diff $MB -- <file>\` (new files: read them):"
    echo; printf '%s\n' "$MISSING" | sed '/^$/d; s/^/- /'
    echo
  fi
  echo '```diff'; printf '%s\n' "$DIFF"; echo '```'
} > "$OUT"

echo "review packet: $OUT · $FEATURE · tree ${TREE:0:12} · $NFILES files · ${SUMMARY:-no changes} · diff $((DIFF_BYTES / 1024)) KB${CUT:+ (cut at ${MAX_KB} KB)} · $(wc -c < "$OUT" | tr -d ' ') bytes"
