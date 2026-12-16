#!/bin/bash
# devflow skill validator
# Checks all SKILL.md files for required structure.
# Usage: bash templates/devflow/scripts/validate-skills.sh [--strict] [--base <git-ref>]
# Exit 0: all ok (or only warnings)
# Exit 1: one or more SKILL.md (or changed agent under --base) failed validation

STRICT=false
BASE_REF=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --strict) STRICT=true; shift ;;
    --base)
      if [[ -z "${2:-}" ]]; then
        echo "ERROR: --base requires a git ref" >&2
        exit 1
      fi
      BASE_REF="$2"; shift 2 ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      exit 1 ;;
  esac
done

if [[ -n "$BASE_REF" ]] && ! git rev-parse --verify --quiet "$BASE_REF^{commit}" >/dev/null 2>&1; then
  echo "ERROR: --base ref '$BASE_REF' is not a valid git commit" >&2
  exit 1
fi

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
REPO_ROOT="$(git -C "$PLUGIN_ROOT" rev-parse --show-toplevel 2>/dev/null || echo "")"

check_base_regression() {
  local file="$1" rel="$2" is_agent="$3"
  [[ -n "$BASE_REF" && -n "$REPO_ROOT" ]] || return 0
  local repo_path="${file#"$REPO_ROOT"/}"
  git -C "$REPO_ROOT" cat-file -e "$BASE_REF:$repo_path" 2>/dev/null || return 0
  local old_content new_content old_body new_body
  old_content=$(git -C "$REPO_ROOT" show "$BASE_REF:$repo_path" 2>/dev/null) || return 0
  new_content=$(cat "$file")
  [[ "$old_content" == "$new_content" ]] && return 0

  old_body=$(printf '%s\n' "$old_content" | awk '/^---/{c++; if(c==2){body=1; next}} body{print}')
  new_body=$(printf '%s\n' "$new_content" | awk '/^---/{c++; if(c==2){body=1; next}} body{print}')
  local old_len=${#old_body} new_len=${#new_body}
  if [[ $old_len -ge 200 && $new_len -lt $((old_len / 3)) ]]; then
    FILE_ERRORS+=("regression vs $BASE_REF: body shrunk below 1/3 ($new_len < $((old_len / 3)) chars)")
  fi

  if printf '%s' "$old_content" | grep -qF '$ARGUMENTS' && ! printf '%s' "$new_content" | grep -qF '$ARGUMENTS'; then
    FILE_ERRORS+=("regression vs $BASE_REF: lost \$ARGUMENTS placeholder")
  fi

  local ref ref_path
  while IFS= read -r ref; do
    ref=$(printf '%s' "$ref" | sed 's/[.,:;)]*$//')
    [[ -z "$ref" ]] && continue
    ref_path="${ref#@devflow/}"
    [[ "$ref_path" == *"..."* ]] && continue
    if [[ -e "$PLUGIN_ROOT/$ref_path" ]] && ! printf '%s' "$new_content" | grep -qF "$ref"; then
      FILE_ERRORS+=("regression vs $BASE_REF: lost still-valid reference $ref")
    fi
  done < <(printf '%s\n' "$old_content" | grep -Eo '@devflow/[A-Za-z0-9/_.-]+' | sort -u)

  local sec req_secs=()
  if [[ "$is_agent" == "1" ]]; then
    req_secs=("## Tool constraints" "## Core Principles" "## I/O Reference")
  elif echo "$rel" | grep -q "^adapters/"; then
    req_secs=("## Purpose" "## When NOT to Use" "## I/O Reference")
  else
    req_secs=("## Purpose" "## Core Principles" "## When NOT to Use" "## I/O Reference" "## Anti-Patterns")
  fi
  for sec in "${req_secs[@]}"; do
    if printf '%s\n' "$old_content" | grep -qF "$sec" && ! printf '%s\n' "$new_content" | grep -qF "$sec"; then
      FILE_ERRORS+=("regression vs $BASE_REF: dropped required section \"$sec\"")
    fi
  done
}

SKILL_FILES=()
while IFS= read -r f; do
  SKILL_FILES+=("$f")
done < <(find "$PLUGIN_ROOT" -name "SKILL.md" | sort)

TOTAL=${#SKILL_FILES[@]}
OK=0
ERRORS=0
WARNINGS=0

# Valid devflow.<verb> targets: every core skill dir
# (devflow-<name> -> devflow.<name>) — skills are the only entry point
VALID_VERBS=$(ls "$PLUGIN_ROOT/skills" 2>/dev/null | sed -E 's/^devflow-/devflow./' | sort -u)

echo "Validating $TOTAL skill files..."
echo ""

for FILE in "${SKILL_FILES[@]}"; do
  # Relative path for display
  REL="${FILE#"$PLUGIN_ROOT/"}"

  FILE_ERRORS=()
  FILE_WARNINGS=()
  NAME_VALUE=""

  # ── skip-validation check ────────────────────────────────────────────────────
  if grep -qE '^skip-validation:[[:space:]]*true' "$FILE"; then
    echo "✓ $REL (skip-validation)"
    OK=$((OK + 1))
    continue
  fi

  # ── Frontmatter check ────────────────────────────────────────────────────────
  FIRST_LINE=$(head -1 "$FILE")
  if [[ "$FIRST_LINE" != "---" ]]; then
    FILE_ERRORS+=("missing YAML frontmatter (file must start with ---)")
  else
    # Extract frontmatter block (between first and second ---)
    FRONTMATTER=$(awk '/^---/{count++; if(count==2) exit; next} count==1' "$FILE")

    # Validate YAML syntax with real parser
    if command -v ruby >/dev/null 2>&1; then
      if ! echo "$FRONTMATTER" | ruby -ryaml -e 'YAML.safe_load(STDIN.read)' >/dev/null 2>&1; then
        YAML_ERR=$(echo "$FRONTMATTER" | ruby -ryaml -e 'YAML.safe_load(STDIN.read)' 2>&1 | head -1)
        FILE_ERRORS+=("invalid YAML syntax in frontmatter: $YAML_ERR")
      fi
    elif python3 -c "import yaml" >/dev/null 2>&1; then
      if ! echo "$FRONTMATTER" | python3 -c "import sys, yaml; yaml.safe_load(sys.stdin)" >/dev/null 2>&1; then
        YAML_ERR=$(echo "$FRONTMATTER" | python3 -c "import sys, yaml; yaml.safe_load(sys.stdin)" 2>&1 | head -1)
        FILE_ERRORS+=("invalid YAML syntax in frontmatter: $YAML_ERR")
      fi
    fi

    # name: must be present and non-empty
    NAME_LINE=$(echo "$FRONTMATTER" | grep -E '^name:')
    if [[ -z "$NAME_LINE" ]]; then
      FILE_ERRORS+=("frontmatter missing required field: name")
    else
      NAME_VALUE=$(echo "$NAME_LINE" | sed 's/^name:[[:space:]]*//' | tr -d '"'"'")
      if [[ -z "$NAME_VALUE" ]]; then
        FILE_ERRORS+=("frontmatter field 'name' is empty")
      elif ! echo "$NAME_VALUE" | grep -qE '^[a-z][a-z0-9-]*$'; then
        FILE_ERRORS+=("frontmatter field 'name' is not kebab-case: $NAME_VALUE")
      fi
    fi

    # description: must be present and non-empty
    DESC_LINE=$(echo "$FRONTMATTER" | grep -E '^description:')
    if [[ -z "$DESC_LINE" ]]; then
      FILE_ERRORS+=("frontmatter missing required field: description")
    else
      DESC_VALUE=$(echo "$DESC_LINE" | sed 's/^description:[[:space:]]*//')
      if [[ -z "$DESC_VALUE" ]]; then
        FILE_ERRORS+=("frontmatter field 'description' is empty")
      else
        DESC_PLAIN=$(printf '%s' "$DESC_VALUE" | sed -E "s/^[\"']//; s/[\"']$//")
        if echo "$DESC_PLAIN" | grep -qE '^(Use|I|You|We)[[:space:]]'; then
          FILE_ERRORS+=("style: description must be in third person (starts with Use/I/You/We)")
        elif echo "$DESC_PLAIN" | grep -qE '^(Manage|Display|Rewrite|Enforce|Audit|Create|Generate|Run|Write|Implement|Build|Define|Load|Configure|Structure|Compare|Design|Shape|Handle|Tune|Secure|Organize|Optimize|Test|Style|Polish|Fast-track|Diagnose|Execute|Deliver|Transform|Resume|Show|Track|Guide|Turn|Bootstrap|Backpropagate)[[:space:]]'; then
          FILE_ERRORS+=("style: description must be in third person (imperative opening verb)")
        fi
        if [[ "$STRICT" == true ]]; then
          DESC_LEN=${#DESC_VALUE}
          if [[ $DESC_LEN -lt 40 ]]; then
            FILE_WARNINGS+=("style: description is $DESC_LEN chars (<40) — likely too generic to trigger reliably")
          fi
          if ! echo "$DESC_VALUE" | grep -qiE 'use when|when the user|when [a-z]+ing|when a |when this|triggers? (on|when|for)'; then
            FILE_WARNINGS+=("style: description missing explicit trigger condition (expected phrasing like 'Use when ...')")
          fi
          FIRST_WORD=$(printf '%s' "$DESC_PLAIN" | awk '{print $1}' | sed -E 's/[,:;]+$//')
          if [[ -n "$FIRST_WORD" ]] && ! printf '%s' "$FIRST_WORD" | grep -qE 's$'; then
            FILE_WARNINGS+=("style: description opening word '$FIRST_WORD' does not end in -s (possible non-third-person or noun phrase)")
          fi
        fi
      fi
    fi

    # ── Agent Skills spec limits (agentskills.io; skill-creator quick_validate) ──
    # name ≤ 64 and equal to the skill folder; description ≤ 1024 chars without
    # < or > (the full value, folded/literal blocks included); frontmatter keys
    # limited to the spec plus the Claude Code keys DevFlow uses, so a typo
    # (disable-model-invokation) fails instead of being silently ignored.
    if [[ -n "${NAME_VALUE:-}" ]]; then
      [[ ${#NAME_VALUE} -gt 64 ]] && FILE_ERRORS+=("frontmatter 'name' is ${#NAME_VALUE} chars (spec max 64)")
      SKILL_DIR=$(basename "$(dirname "$FILE")")
      [[ "$NAME_VALUE" != "$SKILL_DIR" ]] && FILE_ERRORS+=("frontmatter 'name' ($NAME_VALUE) differs from its folder ($SKILL_DIR)")
    fi
    DESC_FULL=$(printf '%s\n' "$FRONTMATTER" | awk '
      /^description:/ {
        v = $0; sub(/^description:[[:space:]]*/, "", v)
        if (v ~ /^[>|][-+]?[[:space:]]*$/) { blk = 1; next }
        print v; exit
      }
      blk && /^[[:space:]]+/ { l = $0; sub(/^[[:space:]]+/, "", l); out = out (out == "" ? "" : " ") l; next }
      blk { exit }
      END { if (blk) print out }' | sed -E "s/^[\"']//; s/[\"']$//")
    if [[ -n "$DESC_FULL" ]]; then
      [[ ${#DESC_FULL} -gt 1024 ]] && FILE_ERRORS+=("frontmatter 'description' is ${#DESC_FULL} chars (spec max 1024)")
      [[ "$DESC_FULL" == *"<"* || "$DESC_FULL" == *">"* ]] && FILE_ERRORS+=("frontmatter 'description' contains < or > (not allowed by the Agent Skills spec)")
    fi
    ALLOWED_KEYS=" name description license allowed-tools metadata compatibility argument-hint arguments when_to_use paths shell disable-model-invocation user-invocable disallowed-tools model effort context agent background hooks skip-validation "
    while IFS= read -r key; do
      [[ -n "$key" ]] || continue
      [[ "$ALLOWED_KEYS" == *" $key "* ]] || FILE_ERRORS+=("frontmatter key '$key' is not an Agent Skills or Claude Code skill key (typo?) — allowed:$ALLOWED_KEYS")
    done < <(printf '%s\n' "$FRONTMATTER" | sed -nE 's/^([A-Za-z0-9_-]+):.*/\1/p')
  fi

  # ── Connector contract (references/connectors.md) ─────────────────────────────
  # A skill that names a ~~category must say what it does without it and with it.
  while IFS= read -r CAT; do
    [[ -z "$CAT" ]] && continue
    grep -qF "**Standalone:**" "$FILE" || FILE_ERRORS+=("uses $CAT but has no **Standalone:** line (references/connectors.md → Skill contract)")
    grep -qF "**If $CAT connected:**" "$FILE" || FILE_ERRORS+=("uses $CAT but has no **If $CAT connected:** line (references/connectors.md → Skill contract)")
  done < <(grep -v '^\*\*If ~~' "$FILE" | grep -oE '~~(tracker|vcs|chat|monitoring)' | sort -u)

  # ── Required sections check ──────────────────────────────────────────────────
  # Adapter skills (adapters/*/skills/) use numbered-section reference format:
  # only ## I/O Reference is required. Core skills (skills/) require full set.
  if echo "$REL" | grep -q "^adapters/"; then
    # Adapter skill: Purpose, When NOT to Use (with the trigger clause), I/O Reference
    for SECTION in "## Purpose" "## When NOT to Use" "## I/O Reference"; do
      grep -qF "$SECTION" "$FILE" || FILE_ERRORS+=("missing section \"$SECTION\"")
    done
    if grep -qF "## When NOT to Use" "$FILE" && ! sed -n '/^## When NOT to Use/,/^## /p' "$FILE" | grep -q 'steps/implement.md'; then
      FILE_ERRORS+=("## When NOT to Use must say the skill does not apply when the file matches no row of steps/implement.md → skill load decision matrix")
    fi
  else
    # Core skill: require Purpose + Core Principles + I/O Reference; Workflow OR any Step heading
    for SECTION in "## Purpose" "## Core Principles" "## I/O Reference" "## Anti-Patterns"; do
      if ! grep -qF "$SECTION" "$FILE"; then
        FILE_ERRORS+=("missing section \"$SECTION\"")
      fi
    done
    # Accept "## Workflow" or any "## Step N" as workflow section
    if ! grep -qF "## Workflow" "$FILE" && ! grep -qE "^## Step [0-9]" "$FILE"; then
      FILE_ERRORS+=("missing workflow section (add \"## Workflow\" or numbered \"## Step N\" headings)")
    fi
    # When NOT to Use: warning only (some meta-skills intentionally omit it)
    if ! grep -qF "## When NOT to Use" "$FILE"; then
      FILE_WARNINGS+=("missing recommended section \"## When NOT to Use\"")
    fi
  fi

  # ── Style checks (--strict only) ─────────────────────────────────────────────
  if [[ "$STRICT" == true ]]; then
    # Core Principles: one Ethos line, never the four ETHOS.md bullets copied
    if [[ "$REL" == skills/*/SKILL.md ]]; then
      CP=$(sed -n '/^## Core Principles/,/^## [^C]/p' "$FILE")
      printf '%s' "$CP" | grep -q '^- \*\*Ethos\*\*' || FILE_ERRORS+=("## Core Principles must start with the one-line '- **Ethos** — …' reference (CONTRIBUTING.md)")
      printf '%s' "$CP" | grep -qE '^- \*\*(spec-first|traceability|vertical slices|token-lean)\*\*' && FILE_ERRORS+=("## Core Principles copies an ETHOS.md bullet — keep the one-line Ethos reference instead")
    fi
    # Core skills run in the main context: a model: switch there drops the
    # prompt cache (references/model-selection.md → Rules)
    if [[ "$REL" == skills/*/SKILL.md ]] && awk '/^---/{c++; if(c==2) exit; next} c==1' "$FILE" | grep -qE '^model:'; then
      FILE_ERRORS+=("core skill sets model: — main context runs on the session model; use effort, or a subagent (references/model-selection.md)")
    fi
    # Lines starting with "This section..." or "Note that..."
    if grep -qiE '^(This section|Note that)' "$FILE"; then
      MATCHES=$(grep -inE '^(This section|Note that)' "$FILE" | head -3 | cut -d: -f1 | paste -sd, -)
      FILE_WARNINGS+=("style: line(s) $MATCHES start with 'This section...' or 'Note that...' (caveman-compress violation)")
    fi

    # Empty sections: a ## heading followed immediately by another ## heading or EOF
    LINES=$(wc -l < "$FILE" | tr -d ' ')
    while IFS= read -r LINE_NUM_CONTENT; do
      LINE_NUM=$(echo "$LINE_NUM_CONTENT" | cut -d: -f1)
      HEADING=$(echo "$LINE_NUM_CONTENT" | cut -d: -f2-)
      NEXT_LINE_NUM=$((LINE_NUM + 1))
      if [[ $NEXT_LINE_NUM -gt $LINES ]]; then
        FILE_WARNINGS+=("style: empty section at end of file: $HEADING")
      else
        NEXT_CONTENT=$(sed -n "${NEXT_LINE_NUM}p" "$FILE")
        if [[ -z "$NEXT_CONTENT" ]]; then
          # Allow one blank line, check the line after
          NEXT_LINE_NUM=$((LINE_NUM + 2))
          NEXT_CONTENT=$(sed -n "${NEXT_LINE_NUM}p" "$FILE")
        fi
        if echo "$NEXT_CONTENT" | grep -qE '^## '; then
          FILE_WARNINGS+=("style: empty section: $HEADING")
        fi
      fi
    done < <(grep -nE '^## ' "$FILE")

    # Line-count check: adapter skills hard cap 100 lines (CONTRIBUTING.md rule)
    if echo "$REL" | grep -q "^adapters/" && [[ $LINES -gt 100 ]]; then
      FILE_ERRORS+=("adapter SKILL.md is $LINES lines (>100) — move detail to references/<topic>.md in the skill dir and link it from SKILL.md")
    fi

    # Line-count check: core skills over budget should extract to references/
    if ! echo "$REL" | grep -q "^adapters/" && [[ $LINES -gt 250 ]]; then
      FILE_WARNINGS+=("style: SKILL.md is $LINES lines (>250) — extract detail to references/<file>.md")
    fi

    # Byte-size check: Antigravity preloaded body cap is 24,000 bytes
    BODY_BYTES=$(awk '/^---/{c++; if(c==2){p=1; next}} p{print}' "$FILE" | wc -c | tr -d ' ')
    # Core skills load whole into the main context on every invocation (T1):
    # warn above 14 KB, fail above 20 KB, so the 24 KB Antigravity cap is a
    # margin, not a ceiling. Mode-specific branches belong in references/.
    if [[ "$BODY_BYTES" -ge 24000 ]]; then
      FILE_ERRORS+=("SKILL.md body is $BODY_BYTES bytes (>=24,000 byte Antigravity cap) — extract detail to references/")
    elif ! echo "$REL" | grep -q "^adapters/" && [[ "$BODY_BYTES" -gt 20000 ]]; then
      FILE_ERRORS+=("core SKILL.md body is $BODY_BYTES bytes (>20,000) — move mode-specific branches to references/ and route to them")
    elif ! echo "$REL" | grep -q "^adapters/" && [[ "$BODY_BYTES" -gt 14000 ]]; then
      FILE_WARNINGS+=("style: core SKILL.md body is $BODY_BYTES bytes (>14,000) — keep the happy path, route branches to references/")
    fi

    # Dead-reference check: every @devflow/<path> must resolve to a real file/dir
    while IFS= read -r REF; do
      [[ -z "$REF" ]] && continue
      REF_PATH="${REF#@devflow/}"
      [[ "$REF_PATH" == *"..."* ]] && continue
      if [[ "$REF_PATH" == */ ]]; then
        [[ -d "$PLUGIN_ROOT/$REF_PATH" ]] || FILE_ERRORS+=("dead reference: $REF (no such directory)")
      else
        [[ -f "$PLUGIN_ROOT/$REF_PATH" ]] || FILE_ERRORS+=("dead reference: $REF (no such file)")
      fi
    done < <(grep -Eo '@devflow/[A-Za-z0-9/_.-]+' "$FILE" | sort -u)

    # Dead-reference check: every bare devflow.<verb> mention must be a real command or skill
    while IFS= read -r VERB; do
      [[ -z "$VERB" ]] && continue
      echo "$VALID_VERBS" | grep -qxF "$VERB" || FILE_ERRORS+=("dead reference: $VERB (no matching command or skill)")
    done < <(grep -Eo 'devflow\.[a-z][a-z-]*' "$FILE" | sort -u)

    # Hardcoded-secret check (heuristic, warning only — avoid false-positive CI breaks)
    if grep -qEn "AKIA[0-9A-Z]{16}|sk-[A-Za-z0-9]{20,}|-----BEGIN [A-Z ]*PRIVATE KEY-----|(api[_-]?key|secret|password)[[:space:]]*[:=][[:space:]]*['\"][A-Za-z0-9_/+.=-]{16,}['\"]" "$FILE"; then
      FILE_WARNINGS+=("security: possible hardcoded secret — review before committing")
    fi

    # Clarity & Markdown checks: trailing empty table column on separator row (e.g. "|---|---| |")
    if grep -qE '^\|([[:space:]]*:?-+:[[:space:]]*\|)+[[:space:]]*\|[[:space:]]*$' "$FILE"; then
      FILE_WARNINGS+=("style: malformed markdown table (trailing empty column '| |' on separator row)")
    fi

    # Clarity & Language check: non-English (Italian) prose tokens in SKILL.md
    if grep -qiE '\b(solo i|vietato|avvolgili|causati|sposta|invece|per siti|genera più|dividi|dove sono nel|non fare così|intera page|invalido|non funziona|genitore|tabella tipi|silenzioso|istanza|definisci|correggi|estensioni|obbligatorio)\b' "$FILE"; then
      FILE_WARNINGS+=("style: non-English (Italian) text detected — all SKILL.md prose must be in English")
    fi

    # Clarity check: AI-slop model_lexis / stock closers (excluding lines that explicitly ban/flag them)
    SLOP_HITS=$(grep -inE '\b(delve|delves|delving|tapestry|testament|synergy|pivotal|transformative|seamlessly|leverages|leveraging|underscores|underscoring|in conclusion|to summarize|at the end of the day|it is worth noting|it goes without saying)\b' "$FILE" \
      | grep -ivE '(never|zero|no |avoid|forbid|flag|ban|booster|slop|anti-pattern|vague)' || true)
    if [[ -n "$SLOP_HITS" ]]; then
      FIRST_HIT=$(echo "$SLOP_HITS" | head -1)
      FILE_WARNINGS+=("clarity: model_lexis / stock phrase detected ($FIRST_HIT) — state concrete mechanism instead")
    fi

    # Clarity check: chatbot send-offs / assistant residue (Rule 16: Stop where the thought stops)
    if grep -qiE '\b(I hope this helps|let me know if you|feel free to|happy to help|Review the PR link above!)\b' "$FILE"; then
      FILE_WARNINGS+=("clarity: chatbot send-off / residue detected — stop where the thought stops")
    fi

    # ── Skill directory structure checks (--strict) ──────────────────────────────
    SKILL_DIR="$(dirname "$FILE")"
    SELF_SKILL="$(basename "$SKILL_DIR")"

    # 1. No empty directories inside skill dir
    while IFS= read -r EMPTY_DIR; do
      [[ -z "$EMPTY_DIR" ]] && continue
      FILE_ERRORS+=("empty directory inside skill: ${EMPTY_DIR#"$SKILL_DIR/"}")
    done < <(find "$SKILL_DIR" -mindepth 1 -type d -empty 2>/dev/null)

    # 2. No files in skill root other than SKILL.md
    while IFS= read -r ROOT_FILE; do
      [[ -z "$ROOT_FILE" ]] && continue
      FILE_ERRORS+=("unexpected file in skill root (move to references/ or assets/): $(basename "$ROOT_FILE")")
    done < <(find "$SKILL_DIR" -maxdepth 1 -type f ! -name "SKILL.md" 2>/dev/null)

    # 3. No *-template.* or *.template.* inside references/
    if [[ -d "$SKILL_DIR/references" ]]; then
      while IFS= read -r TPL_FILE; do
        [[ -z "$TPL_FILE" ]] && continue
        FILE_ERRORS+=("template file in references/ (move to assets/): ${TPL_FILE#"$SKILL_DIR/"}")
      done < <(find "$SKILL_DIR/references" -type f \( -name "*-template.*" -o -name "*.template.*" \) 2>/dev/null)
    fi

    # 4. No orphan files in references/, scripts/, assets/, and script contract checks
    for SUBDIR in references scripts assets; do
      if [[ -d "$SKILL_DIR/$SUBDIR" ]]; then
        while IFS= read -r ASSET_FILE; do
          [[ -z "$ASSET_FILE" ]] && continue
          ASSET_BASE="$(basename "$ASSET_FILE")"
          [[ "$SUBDIR" == "scripts" && "$ASSET_BASE" == test-*.sh ]] && continue
          if ! grep -qF "$ASSET_BASE" "$FILE"; then
            FILE_ERRORS+=("orphan file in ${SUBDIR}/ (not referenced in SKILL.md): ${SUBDIR}/${ASSET_BASE}")
          fi
          if [[ "$SUBDIR" == "scripts" && "$ASSET_BASE" == *.sh ]]; then
            [[ -x "$ASSET_FILE" ]] || FILE_ERRORS+=("script not executable (chmod +x): scripts/${ASSET_BASE}")
            if [[ "$ASSET_BASE" != "board.sh" && "$ASSET_BASE" != "doctor.sh" && "$ASSET_BASE" != "review-packet.sh" ]]; then
              grep -qE '^set -(euo|eu) pipefail' "$ASSET_FILE" || FILE_ERRORS+=("script missing 'set -euo pipefail': scripts/${ASSET_BASE}")
            fi
            if ! bash "$ASSET_FILE" --help >/dev/null 2>&1; then
              FILE_ERRORS+=("script fails '--help': scripts/${ASSET_BASE}")
            fi
          fi
        done < <(find "$SKILL_DIR/$SUBDIR" -type f 2>/dev/null | sort)
      fi
    done

    # 5. No inter-skill file reads (@devflow/skills/<other>/<non-SKILL.md>)
    for SCAN_MD in "$FILE" "$SKILL_DIR"/references/*.md; do
      [[ -f "$SCAN_MD" ]] || continue
      while IFS= read -r INTER_REF; do
        [[ -z "$INTER_REF" ]] && continue
        INTER_TAIL="${INTER_REF#@devflow/skills/}"
        TARGET_SKILL="${INTER_TAIL%%/*}"
        TARGET_SUB="${INTER_TAIL#*/}"
        if [[ "$TARGET_SKILL" != "$SELF_SKILL" && "$TARGET_SUB" != "SKILL.md" && "$TARGET_SUB" != *"..."* ]]; then
          FILE_ERRORS+=("inter-skill file read in $(basename "$SCAN_MD"): $INTER_REF (move shared file to plugin level)")
        fi
      done < <(grep -Eo '@devflow/skills/[A-Za-z0-9_-]+/[A-Za-z0-9_./*-]+' "$SCAN_MD" 2>/dev/null | sort -u)
    done
  fi

  # ── Third-person body check (no I/we/you/your outside code blocks and quotes) ─
  BAD_PRONOUN_HITS=$(awk '
    BEGIN { fm=0; code=0 }
    /^---[[:space:]]*$/ { fm++; next }
    fm < 2 { next }
    /^[[:space:]]*```/ { code = !code; next }
    code { next }
    /^[[:space:]]*>/ { next }
    {
      line = $0
      gsub(/`[^`]*`/, "", line)
      gsub(/"[^"]*"/, "", line)
      gsub(/I\/O/, "", line)
      gsub(/How-Might-We/, "", line)
      gsub(/I'\''d recommend/, "", line)
      if (line ~ /(^|[^A-Za-z0-9_])(I|we|We|you|You|your|Your)([^A-Za-z0-9_]|$)/) {
        print NR ":" $0
      }
    }
  ' "$FILE" | head -3)
  if [[ -n "$BAD_PRONOUN_HITS" ]]; then
    FIRST_PRONOUN_HIT=$(printf '%s\n' "$BAD_PRONOUN_HITS" | head -1)
    FILE_ERRORS+=("style: first/second person pronoun (I/we/you/your) in body ($FIRST_PRONOUN_HIT)")
  fi

  # ── Cross-file contract checks (ADR 0021 / 0022 / 0023) ──────────────────────
  if [[ "$REL" == "skills/devflow-auto/SKILL.md" ]]; then
    grep -q 'task-reviewer' "$FILE" || FILE_ERRORS+=("ADR 0022: devflow-auto must dispatch task-reviewer")
    grep -q 'plan-reviewer' "$FILE" || FILE_ERRORS+=("ADR 0022: devflow-auto must dispatch plan-reviewer")
    grep -q 'step boundaries' "$PLUGIN_ROOT/references/run-mode.md" || FILE_ERRORS+=("ADR 0021: references/run-mode.md must allow devflow.auto step-boundary commit/push")
    grep -q 'step-boundary' "$FILE" || FILE_ERRORS+=("ADR 0021: devflow-auto must document step-boundary commit/push")
    grep -q 'Working tree clean' "$PLUGIN_ROOT/skills/devflow-pr/SKILL.md" || FILE_ERRORS+=("ADR 0021: devflow-pr must handle clean tree (commit-if-dirty)")
    if grep -qE 'devflow\.auto.*task → plan' "$PLUGIN_ROOT/references/run-mode.md"; then
      FILE_ERRORS+=("ADR 0022: references/run-mode.md devflow.auto must split task and plan into separate step-runners")
    fi
  fi
  if [[ "$REL" == "skills/devflow-resume/SKILL.md" ]]; then
    grep -qE '^disallowed-tools:.*Write.*Edit' "$FILE" || FILE_ERRORS+=("ADR 0023: devflow-resume must keep disallowed-tools: Write, Edit")
    grep -q 'never executes inline\|never executes another skill inline\|Do \*\*not\*\* execute the next pipeline skill' "$FILE" || FILE_ERRORS+=("ADR 0023: devflow-resume must hand off command instead of executing skills inline")
    grep -q 'handoff consume' "$FILE" || FILE_ERRORS+=("ADR 0023/0031: devflow-resume must use devflow-state.sh handoff consume instead of deleting handoff.md")
    if grep -qE 'rm -f .*handoff\.md' "$FILE"; then
      FILE_ERRORS+=("ADR 0031: devflow-resume must not delete handoff.md with rm -f")
    fi
    grep -q 'handoff write' "$PLUGIN_ROOT/references/escalation-ladder.md" || FILE_ERRORS+=("ADR 0023: references/escalation-ladder.md Level 5 must persist stuck-report via handoff write")
  fi

  # ── Base-ref regression check (--base <git-ref>) ─────────────────────────────
  check_base_regression "$FILE" "$REL" "0"

  # ── Output for this file ─────────────────────────────────────────────────────
  if [[ ${#FILE_ERRORS[@]} -gt 0 ]]; then
    echo "✗ $REL"
    for ERR in "${FILE_ERRORS[@]}"; do
      echo "    ERROR: $ERR"
    done
    for WARN in "${FILE_WARNINGS[@]}"; do
      echo "    WARN: $WARN"
    done
    ERRORS=$((ERRORS + 1))
  elif [[ ${#FILE_WARNINGS[@]} -gt 0 ]]; then
    echo "⚠ $REL"
    for WARN in "${FILE_WARNINGS[@]}"; do
      echo "    WARN: $WARN"
    done
    WARNINGS=$((WARNINGS + 1))
  else
    echo "✓ $REL"
    OK=$((OK + 1))
  fi
done

# Also check changed agent files under --base <git-ref>
if [[ -n "$BASE_REF" && -d "$PLUGIN_ROOT/agents" ]]; then
  while IFS= read -r AFILE; do
    AREL="${AFILE#"$PLUGIN_ROOT/"}"
    FILE_ERRORS=()
    check_base_regression "$AFILE" "$AREL" "1"
    if [[ ${#FILE_ERRORS[@]} -gt 0 ]]; then
      echo "✗ $AREL"
      for ERR in "${FILE_ERRORS[@]}"; do
        echo "    ERROR: $ERR"
      done
      ERRORS=$((ERRORS + 1))
    fi
  done < <(find "$PLUGIN_ROOT/agents" -name "*.md" | sort)
fi

# Also check plugin-level references/ for *-template.* under --strict
if [[ "$STRICT" == true && -d "$PLUGIN_ROOT/references" ]]; then
  while IFS= read -r TPL_FILE; do
    [[ -z "$TPL_FILE" ]] && continue
    echo "✗ ${TPL_FILE#"$PLUGIN_ROOT/"}"
    echo "    ERROR: template file in plugin references/ (move to assets/)"
    ERRORS=$((ERRORS + 1))
  done < <(find "$PLUGIN_ROOT/references" -type f \( -name "*-template.*" -o -name "*.template.*" \) 2>/dev/null)
fi

echo ""
echo "Results: $OK ok, $ERRORS error(s), $WARNINGS warning(s)"

if [[ $ERRORS -gt 0 ]]; then
  exit 1
fi
exit 0
