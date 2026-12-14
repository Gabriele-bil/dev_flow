#!/bin/bash
# devflow ADR integrity validator
# Checks docs/adr/NNNN-*.md headers, status enum, pending-with-Implementation
# rule, bidirectional supersede links, Enforced-by paths, section order (template:
# Context, Options considered, [Alternatives tried], Decision, Consequences,
# [Implementation]), and docs/adr/README.md sync.
# DEVFLOW_ADR_DIR=<dir> validates another ADR folder (tests).
# Usage: bash templates/devflow/scripts/validate-adrs.sh
# Exit 0: all checks pass
# Exit 1: one or more ADR validation errors found

set -u

PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"
ADR_DIR="${DEVFLOW_ADR_DIR:-$REPO_ROOT/docs/adr}"
README="$ADR_DIR/README.md"

if [[ ! -d "$ADR_DIR" ]]; then
  echo "ERROR: docs/adr/ directory not found at $ADR_DIR" >&2
  exit 1
fi

if [[ ! -f "$README" ]]; then
  echo "ERROR: docs/adr/README.md not found" >&2
  exit 1
fi

ERRORS=0
CHECKED=0

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

get_field() {
  local file="$1" field="$2"
  local line
  line=$(grep -m1 -E "^- \*\*${field}:\*\*" "$file" || true)
  if [[ -z "$line" ]]; then
    return 1
  fi
  line="${line#- \*\*${field}:\*\* }"
  line="${line#- \*\*${field}:\*\*}"
  trim "$line"
}

exists_path() {
  local target="$1"
  [[ -e "$REPO_ROOT/$target" ]] && return 0
  [[ -e "$PLUGIN_ROOT/$target" ]] && return 0
  return 1
}

ADR_FILES=()
while IFS= read -r f; do
  ADR_FILES+=("$f")
done < <(find "$ADR_DIR" -maxdepth 1 -name "[0-9][0-9][0-9][0-9]-*.md" | sort)

echo "Validating ${#ADR_FILES[@]} ADR file(s) in docs/adr/..."
echo ""

for FILE in "${ADR_FILES[@]}"; do
  BASENAME="$(basename "$FILE")"
  NUM="${BASENAME%%-*}"
  FILE_ERRORS=()
  CHECKED=$((CHECKED + 1))

  # 1. Required header fields
  STATUS=""
  DATE=""
  AREA=""
  SUPERSEDES=""
  ENFORCED_BY=""

  STATUS=$(get_field "$FILE" "Status") || FILE_ERRORS+=("missing header field: Status")
  DATE=$(get_field "$FILE" "Date") || FILE_ERRORS+=("missing header field: Date")
  AREA=$(get_field "$FILE" "Area") || FILE_ERRORS+=("missing header field: Area")
  get_field "$FILE" "Deciders" >/dev/null || FILE_ERRORS+=("missing header field: Deciders")
  SUPERSEDES=$(get_field "$FILE" "Supersedes") || FILE_ERRORS+=("missing header field: Supersedes")
  get_field "$FILE" "Evidence" >/dev/null || FILE_ERRORS+=("missing header field: Evidence")
  ENFORCED_BY=$(get_field "$FILE" "Enforced by") || FILE_ERRORS+=("missing header field: Enforced by")

  # 2. Status enum
  if [[ -n "$STATUS" ]]; then
    if ! printf '%s' "$STATUS" | grep -qE '^(Proposed|Accepted|Accepted \(retroactive\)|Superseded by [0-9]{4}|Deprecated)$'; then
      FILE_ERRORS+=("invalid Status '$STATUS'")
    fi
  fi

  # 3. Date format
  if [[ -n "$DATE" ]]; then
    if ! printf '%s' "$DATE" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
      FILE_ERRORS+=("invalid Date '$DATE' (expected YYYY-MM-DD)")
    fi
  fi

  # 4. Area enum
  if [[ -n "$AREA" ]]; then
    if ! printf '%s' "$AREA" | grep -qE '^(foundation|state|hooks|adapters|build|autonomy|quality|telemetry|hosts|learning)$'; then
      FILE_ERRORS+=("invalid Area '$AREA'")
    fi
  fi

  # 5. Enforced by rule for Accepted / Accepted (retroactive)
  if [[ "$STATUS" == "Accepted" || "$STATUS" == "Accepted (retroactive)" ]]; then
    if [[ -z "$ENFORCED_BY" || "$ENFORCED_BY" == "—" ]]; then
      FILE_ERRORS+=("Accepted ADR has empty Enforced by")
    elif [[ "$ENFORCED_BY" == pending:* ]]; then
      if ! grep -qE '^## Implementation[[:space:]]*$' "$FILE"; then
        FILE_ERRORS+=("Enforced by is 'pending:' but '## Implementation' section is missing")
      fi
    else
      while IFS= read -r P; do
        [[ -z "$P" ]] && continue
        [[ "$P" == *"*"* ]] && continue
        exists_path "$P" || FILE_ERRORS+=("Enforced by path does not exist: $P")
      done < <(printf '%s\n' "$ENFORCED_BY" | grep -oE '(templates/devflow/|scripts/|hooks/|docs/|\.github/)[A-Za-z0-9_./-]+\.(sh|md|json|yml|yaml)' | sort -u)
    fi
  fi

  # 6. Bidirectional supersede links
  if [[ -n "$SUPERSEDES" && "$SUPERSEDES" != "—" ]]; then
    while IFS= read -r OLD_NUM; do
      [[ -z "$OLD_NUM" ]] && continue
      OLD_FILE=$(find "$ADR_DIR" -maxdepth 1 -name "${OLD_NUM}-*.md" | head -n 1)
      if [[ -z "$OLD_FILE" ]]; then
        FILE_ERRORS+=("Supersedes $OLD_NUM, but no ${OLD_NUM}-*.md file exists")
      else
        OLD_STATUS=$(get_field "$OLD_FILE" "Status" || true)
        if [[ "$OLD_STATUS" != "Superseded by $NUM" ]]; then
          FILE_ERRORS+=("Supersedes $OLD_NUM, but $(basename "$OLD_FILE") has Status '$OLD_STATUS' instead of 'Superseded by $NUM'")
        fi
      fi
    done < <(printf '%s\n' "$SUPERSEDES" | grep -oE '[0-9]{4}' | sort -u)
  fi

  if [[ "$STATUS" =~ ^Superseded\ by\ ([0-9]{4})$ ]]; then
    NEW_NUM="${BASH_REMATCH[1]}"
    NEW_FILE=$(find "$ADR_DIR" -maxdepth 1 -name "${NEW_NUM}-*.md" | head -n 1)
    if [[ -z "$NEW_FILE" ]]; then
      FILE_ERRORS+=("Status says Superseded by $NEW_NUM, but no ${NEW_NUM}-*.md file exists")
    else
      NEW_SUP=$(get_field "$NEW_FILE" "Supersedes" || true)
      if ! printf '%s' "$NEW_SUP" | grep -qE "(^|[^0-9])${NUM}([^0-9]|$)"; then
        FILE_ERRORS+=("Status says Superseded by $NEW_NUM, but $(basename "$NEW_FILE") Supersedes '$NEW_SUP' does not list $NUM")
      fi
    fi
  fi

  # 6b. Sections: only the template's, in its order; optional ones may be absent.
  #     "## Alternatives tried" (things built or run, then abandoned) must not be empty.
  SECTIONS=$(grep -E '^## ' "$FILE" | sed 's/^## //; s/[[:space:]]*$//')
  ORDER="Context|Options considered|Alternatives tried|Decision|Consequences|Implementation"
  LAST=-1
  while IFS= read -r SEC; do
    [[ -z "$SEC" ]] && continue
    POS=$(printf '%s\n' "$ORDER" | tr '|' '\n' | grep -nxF -- "$SEC" | cut -d: -f1)
    if [[ -z "$POS" ]]; then
      FILE_ERRORS+=("unknown section '## $SEC' (template: ${ORDER//|/, })")
    elif [[ "$POS" -le "$LAST" ]]; then
      FILE_ERRORS+=("section '## $SEC' out of template order (${ORDER//|/, })")
    else
      LAST=$POS
    fi
  done <<< "$SECTIONS"
  if grep -qE '^## Alternatives tried[[:space:]]*$' "$FILE"; then
    ALT_BODY=$(awk '/^## Alternatives tried[[:space:]]*$/{on=1; next} on && /^## /{exit} on && NF' "$FILE")
    [[ -z "$ALT_BODY" ]] && FILE_ERRORS+=("'## Alternatives tried' is empty — remove it or list what was tried")
  fi

  # 7. Index sync check (file -> README.md)
  README_ROW=$(grep -E "^\|[[:space:]]*\[${NUM}\]\(${BASENAME}\)" "$README" || true)
  if [[ -z "$README_ROW" ]]; then
    FILE_ERRORS+=("missing or mismatched entry in docs/adr/README.md for [${NUM}](${BASENAME})")
  elif [[ -n "$STATUS" ]]; then
    README_STATUS=$(printf '%s' "$README_ROW" | awk -F'|' '{print $4}')
    README_STATUS=$(trim "$README_STATUS")
    if [[ "$README_STATUS" != "$STATUS" ]]; then
      FILE_ERRORS+=("README.md status '$README_STATUS' differs from ADR status '$STATUS'")
    fi
  fi

  if [[ ${#FILE_ERRORS[@]} -gt 0 ]]; then
    echo "✗ docs/adr/$BASENAME"
    for ERR in "${FILE_ERRORS[@]}"; do
      echo "    ERROR: $ERR"
    done
    ERRORS=$((ERRORS + 1))
  else
    echo "✓ docs/adr/$BASENAME"
  fi
done

# 8. Reverse index check (README.md -> files)
while IFS= read -r LINKED_FILE; do
  [[ -z "$LINKED_FILE" ]] && continue
  if [[ ! -f "$ADR_DIR/$LINKED_FILE" ]]; then
    echo "✗ docs/adr/README.md"
    echo "    ERROR: index references missing ADR file: $LINKED_FILE"
    ERRORS=$((ERRORS + 1))
  fi
done < <(grep -oE '\[[0-9]{4}\]\(([0-9]{4}-[^)]+\.md)\)' "$README" | sed -E 's/^\[[0-9]{4}\]\(//; s/\)$//' | sort -u)

echo ""
echo "Results: checked $CHECKED ADR file(s), $ERRORS file(s) with errors"

if [[ $ERRORS -gt 0 ]]; then
  exit 1
fi
exit 0
