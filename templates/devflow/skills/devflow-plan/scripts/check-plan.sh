#!/usr/bin/env bash
# check-plan.sh — Deterministic structural lint for plan.md
# Exit: 0 = ok, 1 = violations found, 2 = usage/file error
set -euo pipefail
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: check-plan.sh [--fix] <path/to/plan.md>
Checks: Complexity in frontmatter, every active AC from sibling task.md in ## Traceability,
every File List path exists or is marked new/create, slices declared when File List > 5 files,
and every [route: light] entry (or entry of a [route: light] slice) has the 4-part brief
(Change, Contract, Test, Out of scope) with a backticked test file or command in Test.
--fix: an incomplete light brief is promoted to [route: mid] in place (model-selection.md:
light needs the full brief); the promotion is printed and no longer counts as a violation.
Exit: 0 = clean, 1 = violations, 2 = usage error
EOF
}

FIX=0
if [[ "${1:-}" == "--fix" ]]; then FIX=1; shift; fi
if [[ $# -eq 0 || "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  usage
  [ $# -eq 0 ] && exit 2 || exit 0
fi

PLAN="$1"
[ -f "$PLAN" ] || { echo "ERROR: file not found: $PLAN" >&2; exit 2; }
PLAN_DIR=$(dirname "$PLAN")
TASK="$PLAN_DIR/task.md"

VIOLATIONS=0
report() {
  echo "$PLAN:$1: $2"
  VIOLATIONS=$((VIOLATIONS + 1))
}

# 1. **Complexity:** in header
if ! grep -qE '^\*\*Complexity:\*\*[[:space:]]*[0-9]+.*\((quick|standard|thorough)\)' "$PLAN"; then
  report 1 "missing '**Complexity:** N (quick|standard|thorough)' in header"
fi

# 1b. **Architecture impact** declared (none or affected ARCHITECTURE.md sections)
if ! grep -qiE '^## Architecture impact|\*\*Architecture impact:\*\*' "$PLAN"; then
  report 1 "missing '## Architecture impact' section (declare 'none' or affected ARCHITECTURE.md sections)"
fi

# 2. Check all active AC-N from task.md appear in ## Traceability
if [ -f "$TASK" ]; then
  TRACE=$(awk '/^## Traceability/{on=1; next} on && /^## /{exit} on{print}' "$PLAN")
  while IFS= read -r ac; do
    [ -n "$ac" ] || continue
    if ! grep -qE "\b${ac}\b" <<< "$TRACE"; then
      report 1 "missing $ac from task.md in ## Traceability"
    fi
  done < <(grep -E '^- \[[ x~]\] \*\*AC-[0-9]+' "$TASK" | grep -vE '\[(wont|retired)\]' | grep -oE 'AC-[0-9]+' | sort -u || true)
fi

# 2b. Test plan & AC tag coverage (ADR 0033)
COMPLEXITY_PROFILE=$(grep -m1 '^\*\*Complexity:\*\*' "$PLAN" 2>/dev/null | sed -nE 's/.*\((quick|standard|thorough)[^)]*\).*/\1/p' || true)
HAS_TEST_PLAN=0
grep -qE '^## Test plan([[:space:]]|$)' "$PLAN" && HAS_TEST_PLAN=1
HAS_TAGGED_AC=0
if [ -f "$TASK" ] && grep -qE '^- \[[ x~]\] \*\*AC-[0-9]+.*\[(e2e|api|unit)\]' "$TASK"; then
  HAS_TAGGED_AC=1
fi
if [ "$COMPLEXITY_PROFILE" = "standard" ] || [ "$COMPLEXITY_PROFILE" = "thorough" ] || [ "$HAS_TAGGED_AC" -eq 1 ] || [ "$HAS_TEST_PLAN" -eq 1 ]; then
  if [ "$HAS_TEST_PLAN" -eq 0 ]; then
    report 1 "missing '## Test plan' section (required for standard/thorough or tagged ACs)"
  elif [ -f "$TASK" ]; then
    TEST_PLAN=$(awk '/^## Test plan/{on=1; next} on && /^## /{exit} on{print}' "$PLAN")
    while IFS= read -r ac_line; do
      [ -n "$ac_line" ] || continue
      ac=$(printf '%s' "$ac_line" | grep -oE 'AC-[0-9]+' | head -1)
      [ -n "$ac" ] || continue
      ac_rows=$(printf '%s\n' "$TEST_PLAN" | grep -E "\b${ac}\b" || true)
      if [ -z "$ac_rows" ]; then
        report 1 "missing $ac in ## Test plan"
      elif grep -qF '[e2e]' <<< "$ac_line" && ! grep -qiE '\be2e\b' <<< "$ac_rows"; then
        report 1 "$ac is tagged [e2e] in task.md but ## Test plan has no e2e-level row for it"
      elif grep -qF '[api]' <<< "$ac_line" && ! grep -qiE '\b(api|integration|e2e)\b' <<< "$ac_rows"; then
        report 1 "$ac is tagged [api] in task.md but ## Test plan has no api/integration/e2e row for it"
      fi
    done < <(grep -E '^- \[[ x~]\] \*\*AC-[0-9]+' "$TASK" | grep -vE '\[(wont|retired)\]' || true)
  fi
fi

# 3. File List entries: path exists or marked new/create; slices declared when >5 entries
FILE_COUNT=0
SLICE_COUNT=$(grep -cE '^\*\*Slice [0-9]+' "$PLAN" 2>/dev/null || true)
SLICE_COUNT=$(printf '%s' "$SLICE_COUNT" | tr -d '[:space:]')
while IFS= read -r entry; do
  [ -n "$entry" ] || continue
  FILE_COUNT=$((FILE_COUNT + 1))
  lnum=${entry%%:*}
  rest=${entry#*:}
  fpath=$(printf '%s' "$rest" | grep -oE '`[^`]+`' | head -1 | tr -d '`' || true)
  if [ -n "$fpath" ] && [ ! -e "$fpath" ]; then
    if ! grep -qiE '\b(new|create)\b' <<< "$rest"; then
      report "$lnum" "File List path '$fpath' does not exist and is not marked new/create"
    fi
  fi
done < <(grep -nE '^### [0-9]+\.' "$PLAN" || true)

if [ "$FILE_COUNT" -eq 0 ]; then
  report 1 "File List has 0 numbered entries (### 001. ...)"
elif [ "$FILE_COUNT" -gt 5 ] && [ "${SLICE_COUNT:-0}" -eq 0 ]; then
  report 1 "File List has $FILE_COUNT files (>5) without vertical '**Slice N — ...**' headings"
fi

# 4. [route: light] needs the full 4-part brief + an exact test (model-selection.md, Q4)
# An entry is light when its own heading says so, or its slice heading does and
# the entry sets no route of its own. Prints "<line>\t<entry>\t<missing parts>".
LIGHT_GAPS=$(awk '
  function flush() {
    if (entry != "" && light) {
      miss = ""
      if (!c) miss = miss " Change"
      if (!k) miss = miss " Contract"
      if (!t) miss = miss " Test"
      else if (!tcmd) miss = miss " Test(exact file/command)"
      if (!o) miss = miss " Out-of-scope"
      if (miss != "") printf "%d\t%s\t%s\n", eline, entry, substr(miss, 2)
    }
    entry = ""; light = 0; c = k = t = tcmd = o = 0
  }
  /^## / { flush(); inlist = ($0 ~ /^## (File List|Files)/); slice_light = 0; next }
  /^\*\*Slice [0-9]+/ { flush(); slice_light = ($0 ~ /\[route:[[:space:]]*light\]/); next }
  /^### [0-9]+\./ {
    flush()
    entry = $0; eline = NR
    if ($0 ~ /\[route:[[:space:]]*light\]/) light = 1
    else if ($0 ~ /\[route:/) light = 0
    else light = slice_light
    next
  }
  entry != "" && /^[[:space:]]*- \*\*Change:\*\*/        { c = 1 }
  entry != "" && /^[[:space:]]*- \*\*Contract:\*\*/      { k = 1 }
  entry != "" && /^[[:space:]]*- \*\*Test:\*\*/          { t = 1; if ($0 ~ /`[^`]+`/) tcmd = 1 }
  entry != "" && /^[[:space:]]*- \*\*Out of scope:\*\*/  { o = 1 }
  END { flush() }
' "$PLAN")
if [ -n "$LIGHT_GAPS" ]; then
  while IFS=$'\t' read -r lnum entry missing; do
    [ -n "$lnum" ] || continue
    if [ "$FIX" -eq 1 ]; then
      if grep -q '\[route:[[:space:]]*light\]' <<< "$entry"; then
        sed -i.bak "${lnum}s/\[route:[[:space:]]*light\]/[route: mid]/" "$PLAN" && rm -f "$PLAN.bak"
      else
        sed -i.bak "${lnum}s/\$/ [route: mid]/" "$PLAN" && rm -f "$PLAN.bak"
      fi
      echo "$PLAN:$lnum: [route: light] brief incomplete (missing: $missing) — promoted to [route: mid]"
    else
      report "$lnum" "[route: light] entry lacks 4-part brief (missing: $missing) — complete it or route it mid (check-plan.sh --fix)"
    fi
  done <<< "$LIGHT_GAPS"
fi

[ "$VIOLATIONS" -eq 0 ] && exit 0 || exit 1
