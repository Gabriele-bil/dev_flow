#!/usr/bin/env bash
# docs-index.sh — Generate and validate recursive README.md indexes under devflow/
# Usage: bash docs-index.sh [--check] [--root DIR] [TARGET_DIR]
# Exit 0: generated/updated cleanly (or --check passed)
# Exit 1: --check failed (missing frontmatter/backlink, missing README.md, stale index, or missing app docs)
# Exit 64: usage error
set -uo pipefail
export LC_ALL=C

CHECK_MODE=false
WORKSPACE_ROOT="${DEVFLOW_WORKSPACE_ROOT:-}"
TARGET_ARG=""

usage() {
  cat <<'EOF'
Usage: docs-index.sh [--check] [--root DIR] [TARGET_DIR]

Recursively generates or checks README.md indexes under devflow/ from YAML
frontmatter (summary, read_when, updated). Preserves user notes outside
<!-- devflow-managed:start:index --> ... <!-- devflow-managed:end:index -->.

Options:
  --check       Validate frontmatter, backlinks, subdir indexes, and app docs (no writes)
  --root DIR    Workspace root (default: git top-level or pwd)
  -h, --help    Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --check) CHECK_MODE=true; shift ;;
    --root)
      [[ -n "${2:-}" ]] || { echo "docs-index: --root requires a directory" >&2; exit 64; }
      WORKSPACE_ROOT="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "docs-index: unknown option '$1'" >&2; exit 64 ;;
    *)
      [[ -z "$TARGET_ARG" ]] || { echo "docs-index: unexpected extra argument '$1'" >&2; exit 64; }
      TARGET_ARG="$1"; shift ;;
  esac
done

if [[ -z "$WORKSPACE_ROOT" ]]; then
  WORKSPACE_ROOT="$(git rev-parse --show-toplevel 2>/dev/null || pwd)"
fi
WORKSPACE_ROOT="$(cd "$WORKSPACE_ROOT" 2>/dev/null && pwd)" || { echo "docs-index: invalid root" >&2; exit 1; }

DEVFLOW_DIR="$WORKSPACE_ROOT/devflow"
if [[ ! -d "$DEVFLOW_DIR" ]]; then
  if [[ "$CHECK_MODE" == true ]]; then
    echo "docs-index: devflow/ directory not found in $WORKSPACE_ROOT" >&2
    exit 1
  fi
  exit 0
fi

ERRORS=0
UPDATED=0

err() {
  echo "✗ $1" >&2
  ERRORS=$((ERRORS + 1))
}

# Estimate tokens: words * 1.33 rounded to nearest integer
est_tokens() {
  local f="$1"
  [[ -f "$f" ]] || { echo "0"; return; }
  awk '{ w += NF } END { printf "%d", int(w * 1.33 + 0.5) }' "$f"
}

# Extract YAML frontmatter field from line 1..closing ---
fm_field() {
  local f="$1" key="$2"
  [[ -f "$f" ]] || return 0
  awk -v k="$key" '
    NR == 1 && $0 !~ /^---[[:space:]]*$/ { exit }
    NR == 1 { fm = 1; next }
    fm && $0 ~ /^---[[:space:]]*$/ { exit }
    fm {
      if (match($0, "^" k ":[[:space:]]*")) {
        val = substr($0, RLENGTH + 1)
        sub(/[[:space:]]+#.*$/, "", val)
        gsub(/^["'\'']|["'\'']$/, "", val)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", val)
        print val
        exit
      }
    }
  ' "$f"
}

# Escape pipe characters for Markdown table cells
md_cell() {
  printf '%s' "$1" | tr '\r\n' '  ' | sed -E 's/\|/\\|/g; s/^[[:space:]]+//; s/[[:space:]]+$//'
}

# Validate frontmatter + backlink for a doc under devflow/
# Args: $1=file, $2=require_backlink (true|false)
check_doc_contract() {
  local f="$1" req_back="${2:-true}" rel
  rel="${f#"$WORKSPACE_ROOT/"}"
  local first_line
  first_line=$(head -1 "$f" 2>/dev/null || true)
  if [[ ! "$first_line" =~ ^---[[:space:]]*$ ]]; then
    err "$rel: missing YAML frontmatter (must start with ---)"
    return 1
  fi
  local has_close
  has_close=$(awk 'NR>1 && /^---[[:space:]]*$/{print "1"; exit}' "$f")
  if [[ -z "$has_close" ]]; then
    err "$rel: unclosed YAML frontmatter"
    return 1
  fi
  local summary read_when updated
  summary=$(fm_field "$f" "summary")
  read_when=$(fm_field "$f" "read_when")
  updated=$(fm_field "$f" "updated")
  [[ -n "$summary" ]] || err "$rel: frontmatter missing 'summary'"
  [[ -n "$read_when" ]] || err "$rel: frontmatter missing 'read_when'"
  [[ -n "$updated" ]] || err "$rel: frontmatter missing 'updated'"

  if [[ "$req_back" == true ]]; then
    if ! awk '
      NR==1 && /^---[[:space:]]*$/ { fm=1; next }
      fm && /^---[[:space:]]*$/ { fm=0; after=1; next }
      after && /^[[:space:]]*$/ { next }
      after {
        if ($0 ~ /^>[[:space:]]*(Index|Indice):[[:space:]]*\[.*\]\(.*README\.md\)/) { ok=1 }
        exit
      }
      END { exit (ok ? 0 : 1) }
    ' "$f"; then
      err "$rel: missing index backlink (> Index: [<dir>/README.md](README.md)) after frontmatter"
    fi
  fi
}

# Extract **Key:** value from markdown
extract_bold_field() {
  local f="$1" key="$2"
  [[ -f "$f" ]] || return 0
  awk -v k="$key" '
    $0 ~ "^(\\*\\*" k ":\\*\\*|- \\*\\*" k ":\\*\\*)" {
      sub(".*\\*\\*" k ":\\*\\*[[:space:]]*", "")
      sub(/<!--.*-->/, "")
      gsub(/^[[:space:]\*`]+|[[:space:]\*`]+$/, "")
      print
      exit
    }
  ' "$f" 2>/dev/null
}

# Parse devflow/config.md mode and apps
# Outputs lines: "<app>|<path>|<adapter>" when monorepo, or empty if single-app
CONFIG_FILE="$DEVFLOW_DIR/config.md"
CONFIG_ADAPTER=""
CONFIG_MODE="single"
MONOREPO_APPS=()

if [[ -f "$CONFIG_FILE" ]]; then
  CONFIG_ADAPTER=$(extract_bold_field "$CONFIG_FILE" "Adapter" | tr '[:upper:]' '[:lower:]')
  if grep -qE '^## Apps' "$CONFIG_FILE" 2>/dev/null; then
    CONFIG_MODE="monorepo"
    while IFS='|' read -r _ c_app c_path c_ad _; do
      c_app=$(printf '%s' "$c_app" | sed -E 's/^[[:space:]`]+|[[:space:]`]+$//g')
      c_path=$(printf '%s' "$c_path" | sed -E 's/^[[:space:]`]+|[[:space:]`]+$//g; s#^\./##; s#/$##')
      c_ad=$(printf '%s' "$c_ad" | sed -E 's/^[[:space:]`]+|[[:space:]`]+$//g' | tr '[:upper:]' '[:lower:]')
      [[ -z "$c_app" || "$c_app" == "App" || "$c_app" == ---* ]] && continue
      MONOREPO_APPS+=("${c_app}|${c_path}|${c_ad}")
    done < <(awk '/^## Apps/{f=1;next} /^## /{f=0} f && /^\|/' "$CONFIG_FILE")
  fi
fi

is_ui_adapter() {
  case "$1" in
    angular|nextjs|flutter) return 0 ;;
    *) return 1 ;;
  esac
}

# Apply or check managed block in a README.md file
# Args: $1=readme_path, $2=managed_body (without start/end markers)
apply_managed_index() {
  local readme="$1" body="$2" rel
  rel="${readme#"$WORKSPACE_ROOT/"}"
  local start_m="<!-- devflow-managed:start:index -->"
  local end_m="<!-- devflow-managed:end:index -->"
  local block
  block=$(printf '%s\n%s\n%s' "$start_m" "$body" "$end_m")

  if [[ ! -f "$readme" ]]; then
    if [[ "$CHECK_MODE" == true ]]; then
      err "$rel: missing index file"
      return 1
    fi
    {
      printf '%s\n\n' "$block"
      printf '%s\n' '<!-- User notes below this line are preserved across index regeneration. -->'
    } > "$readme"
    UPDATED=$((UPDATED + 1))
    return 0
  fi

  local has_start has_end
  has_start=$(grep -cF "$start_m" "$readme" 2>/dev/null || true)
  has_end=$(grep -cF "$end_m" "$readme" 2>/dev/null || true)

  local tmp blk_tmp
  tmp=$(mktemp)
  blk_tmp=$(mktemp)
  printf '%s\n' "$block" > "$blk_tmp"
  if [[ "$has_start" -ge 1 && "$has_end" -ge 1 ]]; then
    awk -v s="$start_m" -v e="$end_m" -v bf="$blk_tmp" '
      BEGIN { in_blk = 0; replaced = 0 }
      $0 == s && !replaced {
        while ((getline line < bf) > 0) print line
        close(bf)
        in_blk = 1; replaced = 1; next
      }
      in_blk && $0 == e { in_blk = 0; next }
      !in_blk { print }
    ' "$readme" > "$tmp"
  else
    {
      cat "$blk_tmp"
      printf '\n'
      cat "$readme"
    } > "$tmp"
  fi
  rm -f "$blk_tmp"

  if cmp -s "$readme" "$tmp"; then
    rm -f "$tmp"
    return 0
  fi

  if [[ "$CHECK_MODE" == true ]]; then
    rm -f "$tmp"
    err "$rel: index is out of date (run docs-index.sh to regenerate)"
    return 1
  fi

  mv "$tmp" "$readme"
  UPDATED=$((UPDATED + 1))
  return 0
}

# Section label lookup for devflow/ root index
root_section_meta() {
  local name="$1"
  case "$name" in
    context)      printf 'Core engineering rules, pattern registry, and product domain spec|Every feature planning or implementation step' ;;
    architecture) printf 'System and per-app architecture diagrams index|Planning, reviewing, or cross-app changes' ;;
    design)       printf 'Design system (DESIGN.md), design brief (PRODUCT.md), and UI guidelines|UI tasks ([ui] in plan)' ;;
    adr)          printf 'Architecture Decision Records index|Before architecture changes or planning' ;;
    docs)         printf 'Project documentation, runbooks, and guides|When task touches documented subsystem or operations' ;;
    ideas)        printf 'Brainstormed feature and product idea briefs|Starting a new task from brainstorm' ;;
    plans)        printf 'Multi-PR blueprints and high-level plans|Multi-feature or multi-PR work' ;;
    mockups)      printf 'Clickable UI mockups and their per-page behaviour specs|Implementing a mocked page for real' ;;
    features)     printf 'Active and completed feature specs, plans, and verifications|Checking pipeline status or feature history' ;;
    *)            printf '%s documentation|When task touches %s' "$name" "$name" ;;
  esac
}

# Generate index for devflow/ root
process_devflow_root() {
  local dir="$DEVFLOW_DIR"
  local rows=""
  if [[ -f "$dir/config.md" ]]; then
    local tok
    tok=$(est_tokens "$dir/config.md")
    rows="${rows}| [config.md](config.md) | DevFlow workspace configuration (adapter, apps, commands, layout version) | Resolving mode, adapter, apps, or commands | ${tok} |"$'\n'
  fi

  local f base sum rw tok
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || continue
    base=$(basename "$f")
    [[ "$base" == "README.md" || "$base" == "config.md" || "$base" == "docs-audit.md" || "$base" == "test-quarantine.md" ]] && continue
    check_doc_contract "$f" true || true
    sum=$(md_cell "$(fm_field "$f" "summary")")
    rw=$(md_cell "$(fm_field "$f" "read_when")")
    tok=$(est_tokens "$f")
    rows="${rows}| [${base}](${base}) | ${sum:-—} | ${rw:-—} | ${tok} |"$'\n'
  done

  local sub subname meta desc when
  for sub in "$dir"/*/; do
    [[ -d "$sub" ]] || continue
    subname=$(basename "$sub")
    [[ "$subname" == "board" ]] && continue
    if [[ ! -f "$sub/README.md" && "$CHECK_MODE" == true ]]; then
      err "devflow/${subname}/: missing README.md index"
    fi
    meta=$(root_section_meta "$subname")
    desc="${meta%%|*}"
    when="${meta#*|}"
    tok=$(est_tokens "$sub/README.md")
    rows="${rows}| [${subname}/README.md](${subname}/README.md) | ${desc} | ${when} | ${tok} |"$'\n'
  done

  local body
  body="# DevFlow — Documentation Index"$'\n'$'\n'
  body="${body}> Note: \`PRODUCT.md\` (repo/app root) is the design brief (brand, audience, platform); \`devflow/context/product.md\` is the DevFlow product domain spec."$'\n'$'\n'
  body="${body}| Entry | Summary | Read when | ~Tokens |"$'\n'
  body="${body}| --- | --- | --- | --- |"$'\n'
  body="${body}${rows%$'\n'}"
  apply_managed_index "$dir/README.md" "$body"
}

# Generate index for devflow/features/
process_features_dir() {
  local dir="$DEVFLOW_DIR/features"
  [[ -d "$dir" ]] || return 0
  local state_file="$WORKSPACE_ROOT/.devflow-state.json"
  local active_feat=""
  if [[ -f "$state_file" ]] && command -v jq >/dev/null 2>&1; then
    active_feat=$(jq -r '.feature // .active_feature // empty' "$state_file" 2>/dev/null || true)
  fi

  local rows="" fdir slug taskf planf title st app branch marker
  for fdir in "$dir"/*/; do
    [[ -d "$fdir" ]] || continue
    slug=$(basename "$fdir")
    taskf="$fdir/task.md"
    planf="$fdir/plan.md"
    [[ -f "$taskf" || -f "$planf" ]] || continue
    title=$(awk '/^# /{sub(/^#[[:space:]]+(Task[[:space:]]*-[[:space:]]*|Plan[[:space:]]*-[[:space:]]*)?/, ""); gsub(/\|/, "\\|"); print; exit}' "$taskf" 2>/dev/null || true)
    [[ -n "$title" ]] || title=$(awk '/^# /{sub(/^#[[:space:]]+(Task[[:space:]]*-[[:space:]]*|Plan[[:space:]]*-[[:space:]]*)?/, ""); gsub(/\|/, "\\|"); print; exit}' "$planf" 2>/dev/null || true)
    [[ -n "$title" ]] || title="$slug"
    st=""
    [[ -f "$planf" ]] && st=$(extract_bold_field "$planf" "Status")
    [[ -n "$st" ]] || st=$(extract_bold_field "$taskf" "Status")
    [[ -n "$st" ]] || st="draft"
    app=""
    [[ -f "$planf" ]] && app=$(extract_bold_field "$planf" "App")
    [[ -n "$app" ]] || app=$(extract_bold_field "$taskf" "App")
    [[ -n "$app" ]] || app="—"
    branch=$(extract_bold_field "$taskf" "Branch")
    [[ -n "$branch" ]] || branch="feat/${slug}"
    marker=""
    [[ "$slug" == "$active_feat" ]] && marker=" *(active)*"
    local target="${slug}/task.md"
    [[ -f "$planf" ]] && target="${slug}/plan.md"
    rows="${rows}| [${slug}](${target})${marker} | $(md_cell "$title") | $(md_cell "$st") | $(md_cell "$app") | \`$(md_cell "$branch")\` |"$'\n'
  done

  local body
  body="# Features — Index"$'\n'$'\n'
  body="${body}| Feature | Title | Status | App | Branch |"$'\n'
  body="${body}| --- | --- | --- | --- | --- |"$'\n'
  if [[ -n "$rows" ]]; then
    body="${body}${rows%$'\n'}"
  else
    body="${body}| — | No features created yet | — | — | — |"
  fi
  apply_managed_index "$dir/README.md" "$body"
}

# Generate index for devflow/adr/
process_adr_dir() {
  local dir="$DEVFLOW_DIR/adr"
  [[ -d "$dir" ]] || return 0
  local rows="" f base aid ttl st dt scp tok
  for f in "$dir"/ADR-*.md; do
    [[ -f "$f" ]] || continue
    check_doc_contract "$f" true || true
    base=$(basename "$f")
    aid=$(printf '%s' "$base" | sed -nE 's/^(ADR-[0-9]{3,}).*/\1/p')
    [[ -n "$aid" ]] || aid="${base%.md}"
    ttl=$(awk '/^# /{sub(/^# (ADR-[0-9]{3,}:[[:space:]]*)?/, ""); print; exit}' "$f" 2>/dev/null)
    [[ -n "$ttl" ]] || ttl="${base%.md}"
    st=$(extract_bold_field "$f" "Status")
    [[ -n "$st" ]] || st="—"
    dt=$(extract_bold_field "$f" "Date")
    [[ -n "$dt" ]] || dt="—"
    scp=$(extract_bold_field "$f" "Scope")
    [[ -n "$scp" ]] || scp="—"
    tok=$(est_tokens "$f")
    rows="${rows}| [${aid}](${base}) | $(md_cell "$ttl") | $(md_cell "$st") | $(md_cell "$dt") | $(md_cell "$scp") | ${tok} |"$'\n'
  done

  # Also index any non-ADR markdown files if present in devflow/adr/
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || continue
    base=$(basename "$f")
    [[ "$base" == "README.md" || "$base" == ADR-*.md ]] && continue
    check_doc_contract "$f" true || true
    local sum
    sum=$(md_cell "$(fm_field "$f" "summary")")
    tok=$(est_tokens "$f")
    rows="${rows}| [${base}](${base}) | ${sum:-$base} | — | — | — | ${tok} |"$'\n'
  done

  local body
  body="# Architecture Decision Records — Index"$'\n'$'\n'
  body="${body}| ADR | Title | Status | Date | Scope | ~Tokens |"$'\n'
  body="${body}| --- | --- | --- | --- | --- | --- |"$'\n'
  if [[ -n "$rows" ]]; then
    body="${body}${rows%$'\n'}"
  else
    body="${body}| — | No ADRs recorded yet | — | — | — | 0 |"
  fi
  apply_managed_index "$dir/README.md" "$body"
}

# Generate index for devflow/architecture/
process_architecture_dir() {
  local dir="$DEVFLOW_DIR/architecture"
  [[ -d "$dir" ]] || return 0
  local rows="" root_arch="$WORKSPACE_ROOT/ARCHITECTURE.md" sum rw tok

  if [[ -f "$root_arch" ]]; then
    sum=$(md_cell "$(fm_field "$root_arch" "summary")")
    rw=$(md_cell "$(fm_field "$root_arch" "read_when")")
    tok=$(est_tokens "$root_arch")
    rows="${rows}| [/ARCHITECTURE.md](../../ARCHITECTURE.md) | ${sum:-System architecture and cross-app topology} | ${rw:-Planning, reviewing, or cross-app changes} | ${tok} |"$'\n'
  elif [[ "$CHECK_MODE" == true ]]; then
    err "ARCHITECTURE.md: missing expected root architecture file"
  fi

  if [[ "$CONFIG_MODE" == "monorepo" && ${#MONOREPO_APPS[@]} -gt 0 ]]; then
    local entry app path ad app_arch
    for entry in "${MONOREPO_APPS[@]}"; do
      app="${entry%%|*}"
      path="${entry#*|}"
      ad="${path#*|}"
      path="${path%%|*}"
      app_arch="$WORKSPACE_ROOT/$path/ARCHITECTURE.md"
      if [[ -f "$app_arch" ]]; then
        sum=$(md_cell "$(fm_field "$app_arch" "summary")")
        rw=$(md_cell "$(fm_field "$app_arch" "read_when")")
        tok=$(est_tokens "$app_arch")
        rows="${rows}| [${path}/ARCHITECTURE.md](../../${path}/ARCHITECTURE.md) | ${sum:-Internal architecture of ${app}} | ${rw:-Feature with **App:** ${app}} | ${tok} |"$'\n'
      elif [[ "$CHECK_MODE" == true ]]; then
        err "${path}/ARCHITECTURE.md: missing expected architecture file for app '${app}'"
      fi
    done
  fi

  # Also list any local markdown files or subdirs inside devflow/architecture/
  local f base
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || continue
    base=$(basename "$f")
    [[ "$base" == "README.md" ]] && continue
    check_doc_contract "$f" true || true
    sum=$(md_cell "$(fm_field "$f" "summary")")
    rw=$(md_cell "$(fm_field "$f" "read_when")")
    tok=$(est_tokens "$f")
    rows="${rows}| [${base}](${base}) | ${sum:-—} | ${rw:-—} | ${tok} |"$'\n'
  done

  local body
  body="# Architecture — Index"$'\n'$'\n'
  body="${body}| File | Summary | Read when | ~Tokens |"$'\n'
  body="${body}| --- | --- | --- | --- |"$'\n'
  if [[ -n "$rows" ]]; then
    body="${body}${rows%$'\n'}"
  else
    body="${body}| — | No architecture documents generated yet | — | 0 |"
  fi
  apply_managed_index "$dir/README.md" "$body"
}

# Generate index for devflow/design/
process_design_dir() {
  local dir="$DEVFLOW_DIR/design"
  [[ -d "$dir" ]] || return 0
  local rows="" sum rw tok

  # Check if project has any UI adapter
  local has_ui=false
  if [[ "$CONFIG_MODE" == "monorepo" ]]; then
    local entry ad
    for entry in "${MONOREPO_APPS[@]}"; do
      ad="${entry##*|}"
      is_ui_adapter "$ad" && has_ui=true
    done
  elif is_ui_adapter "$CONFIG_ADAPTER"; then
    has_ui=true
  fi

  local root_design="$WORKSPACE_ROOT/DESIGN.md"
  local root_product="$WORKSPACE_ROOT/PRODUCT.md"
  if [[ -f "$root_design" ]]; then
    sum=$(md_cell "$(fm_field "$root_design" "summary")")
    rw=$(md_cell "$(fm_field "$root_design" "read_when")")
    tok=$(est_tokens "$root_design")
    rows="${rows}| [/DESIGN.md](../../DESIGN.md) | ${sum:-Visual design system: palette, typography, spacing, components} | ${rw:-UI tasks ([ui] in plan.md)} | ${tok} |"$'\n'
  elif [[ "$CHECK_MODE" == true && "$has_ui" == true ]]; then
    err "DESIGN.md: missing expected root design system file for UI adapter"
  fi

  if [[ -f "$root_product" ]]; then
    sum=$(md_cell "$(fm_field "$root_product" "summary")")
    rw=$(md_cell "$(fm_field "$root_product" "read_when")")
    tok=$(est_tokens "$root_product")
    rows="${rows}| [/PRODUCT.md](../../PRODUCT.md) | ${sum:-Design brief: brand, audience, platform (distinct from devflow/context/product.md)} | ${rw:-UI design or copy decisions ([ui])} | ${tok} |"$'\n'
  elif [[ "$CHECK_MODE" == true && "$has_ui" == true ]]; then
    err "PRODUCT.md: missing expected root design brief file for UI adapter"
  fi

  if [[ "$CONFIG_MODE" == "monorepo" && ${#MONOREPO_APPS[@]} -gt 0 ]]; then
    local entry app path ad app_design app_product
    for entry in "${MONOREPO_APPS[@]}"; do
      app="${entry%%|*}"
      path="${entry#*|}"
      ad="${path#*|}"
      path="${path%%|*}"
      is_ui_adapter "$ad" || continue
      app_design="$WORKSPACE_ROOT/$path/DESIGN.md"
      app_product="$WORKSPACE_ROOT/$path/PRODUCT.md"
      if [[ -f "$app_design" ]]; then
        sum=$(md_cell "$(fm_field "$app_design" "summary")")
        rw=$(md_cell "$(fm_field "$app_design" "read_when")")
        tok=$(est_tokens "$app_design")
        rows="${rows}| [${path}/DESIGN.md](../../${path}/DESIGN.md) | ${sum:-Visual design system for ${app}} | ${rw:-UI tasks with **App:** ${app}} | ${tok} |"$'\n'
      elif [[ "$CHECK_MODE" == true ]]; then
        err "${path}/DESIGN.md: missing expected design file for UI app '${app}'"
      fi
      if [[ -f "$app_product" ]]; then
        sum=$(md_cell "$(fm_field "$app_product" "summary")")
        rw=$(md_cell "$(fm_field "$app_product" "read_when")")
        tok=$(est_tokens "$app_product")
        rows="${rows}| [${path}/PRODUCT.md](../../${path}/PRODUCT.md) | ${sum:-Design brief for ${app}} | ${rw:-UI tasks with **App:** ${app}} | ${tok} |"$'\n'
      elif [[ "$CHECK_MODE" == true ]]; then
        err "${path}/PRODUCT.md: missing expected design brief for UI app '${app}'"
      fi
    done
  fi

  local f base
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || continue
    base=$(basename "$f")
    [[ "$base" == "README.md" ]] && continue
    check_doc_contract "$f" true || true
    sum=$(md_cell "$(fm_field "$f" "summary")")
    rw=$(md_cell "$(fm_field "$f" "read_when")")
    tok=$(est_tokens "$f")
    rows="${rows}| [${base}](${base}) | ${sum:-—} | ${rw:-—} | ${tok} |"$'\n'
  done

  local sub subname
  for sub in "$dir"/*/; do
    [[ -d "$sub" ]] || continue
    subname=$(basename "$sub")
    process_generic_dir "$sub"
    tok=$(est_tokens "$sub/README.md")
    rows="${rows}| [${subname}/README.md](${subname}/README.md) | Per-app UI implementation guidelines | UI tasks in monorepo app | ${tok} |"$'\n'
  done

  local body
  body="# Design — Index"$'\n'$'\n'
  body="${body}> Note: \`PRODUCT.md\` (design brief) is distinct from \`devflow/context/product.md\` (DevFlow product domain spec)."$'\n'$'\n'
  body="${body}| File | Summary | Read when | ~Tokens |"$'\n'
  body="${body}| --- | --- | --- | --- |"$'\n'
  if [[ -n "$rows" ]]; then
    body="${body}${rows%$'\n'}"
  else
    body="${body}| — | No design documents generated yet | — | 0 |"
  fi
  apply_managed_index "$dir/README.md" "$body"
}

# Generate index recursively for generic directories (context, docs, ideas, plans, custom subdirs)
process_generic_dir() {
  local dir="${1%/}"
  [[ -d "$dir" ]] || return 0
  local rel_dir="${dir#"$WORKSPACE_ROOT/"}"
  local title
  title=$(basename "$dir")

  local rows="" f base sum rw tok
  for f in "$dir"/*.md; do
    [[ -f "$f" ]] || continue
    base=$(basename "$f")
    [[ "$base" == "README.md" ]] && continue
    check_doc_contract "$f" true || true
    sum=$(md_cell "$(fm_field "$f" "summary")")
    rw=$(md_cell "$(fm_field "$f" "read_when")")
    tok=$(est_tokens "$f")
    rows="${rows}| [${base}](${base}) | ${sum:-—} | ${rw:-—} | ${tok} |"$'\n'
  done

  local sub subname sub_count
  for sub in "$dir"/*/; do
    [[ -d "$sub" ]] || continue
    subname=$(basename "$sub")
    # devflow.mockup html target: site/ holds code, not docs
    [[ "$subname" == "site" && "$rel_dir" == devflow/mockups/* ]] && continue
    process_generic_dir "$sub"
    sub_count=$(find "$sub" -maxdepth 1 -name '*.md' ! -name 'README.md' 2>/dev/null | wc -l | tr -d ' ')
    tok=$(est_tokens "$sub/README.md")
    rows="${rows}| [${subname}/README.md](${subname}/README.md) | Subdirectory index (${sub_count} doc(s)) | When task touches ${subname} | ${tok} |"$'\n'
  done

  local body
  body="# ${title} — Index"$'\n'$'\n'
  if [[ "$rel_dir" == "devflow/context" ]]; then
    body="${body}> Note: \`devflow/context/product.md\` is the DevFlow domain/feature spec; \`PRODUCT.md\` at root is the design brief."$'\n'$'\n'
  fi
  body="${body}| File | Summary | Read when | ~Tokens |"$'\n'
  body="${body}| --- | --- | --- | --- |"$'\n'
  if [[ -n "$rows" ]]; then
    body="${body}${rows%$'\n'}"
  else
    body="${body}| — | Empty section | — | 0 |"
  fi
  apply_managed_index "$dir/README.md" "$body"
}

dispatch_dir() {
  local d="${1%/}"
  case "$d" in
    "$DEVFLOW_DIR")
      process_devflow_root
      ;;
    "$DEVFLOW_DIR/features")
      process_features_dir
      ;;
    "$DEVFLOW_DIR/features/"*)
      process_features_dir
      ;;
    "$DEVFLOW_DIR/board"|"$DEVFLOW_DIR/board/"*)
      return 0
      ;;
    "$DEVFLOW_DIR/adr")
      process_adr_dir
      ;;
    "$DEVFLOW_DIR/architecture")
      process_architecture_dir
      ;;
    "$DEVFLOW_DIR/design")
      process_design_dir
      ;;
    *)
      process_generic_dir "$d"
      ;;
  esac
}

if [[ -z "$TARGET_ARG" ]]; then
  for sub in "$DEVFLOW_DIR"/*/; do
    [[ -d "$sub" ]] || continue
    dispatch_dir "${sub%/}"
  done
  process_devflow_root
else
  case "$TARGET_ARG" in
    /*) TARGET_ABS="$TARGET_ARG" ;;
    *)  TARGET_ABS="$WORKSPACE_ROOT/$TARGET_ARG" ;;
  esac
  TARGET_ABS="${TARGET_ABS%/}"
  if [[ ! -d "$TARGET_ABS" ]]; then
    echo "docs-index: target directory not found: $TARGET_ARG" >&2
    exit 1
  fi
  case "$TARGET_ABS" in
    "$DEVFLOW_DIR"|"$DEVFLOW_DIR"/*) ;;
    *) echo "docs-index: target must be inside devflow/: $TARGET_ARG" >&2; exit 64 ;;
  esac
  dispatch_dir "$TARGET_ABS"
  # Also refresh ancestor indexes up to devflow/
  CUR="$TARGET_ABS"
  while [[ "$CUR" != "$DEVFLOW_DIR" && "$CUR" == "$DEVFLOW_DIR"/* ]]; do
    CUR="$(dirname "$CUR")"
    dispatch_dir "$CUR"
  done
fi

if [[ "$CHECK_MODE" == true ]]; then
  if [[ $ERRORS -gt 0 ]]; then
    echo "docs-index --check: $ERRORS issue(s) found" >&2
    exit 1
  fi
  echo "✓ docs-index --check: all indexes and frontmatter valid"
  exit 0
fi

echo "✓ docs-index: updated $UPDATED index file(s)"
exit 0
