#!/usr/bin/env bash
# create-adapter.sh — Scaffolds a new compliant DevFlow adapter skeleton
# Usage: bash scripts/create-adapter.sh <adapter-name> [--ui]
#   --ui  UI adapter: writes **UI adapter:** yes and templates/UI-GUIDELINES.template.md
#         (default: **UI adapter:** no, backend/CLI stack)
# Example: bash scripts/create-adapter.sh fastapi
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
ADAPTERS_DIR="$ROOT_DIR/templates/devflow/adapters"

usage() {
  echo "Usage: bash scripts/create-adapter.sh <adapter-name> [--ui]"
  echo "Example: bash scripts/create-adapter.sh fastapi"
}

RAW_NAME=""
UI_ADAPTER="no"
for ARG in "$@"; do
  case "$ARG" in
    --ui) UI_ADAPTER="yes" ;;
    -h|--help) usage; exit 0 ;;
    -*) echo "ERROR: unknown option: $ARG"; usage; exit 1 ;;
    *) [[ -z "$RAW_NAME" ]] || { echo "ERROR: only one adapter name allowed"; exit 1; }; RAW_NAME="$ARG" ;;
  esac
done

if [[ -z "$RAW_NAME" ]]; then
  usage
  exit 1
fi

NAME="$(echo "$RAW_NAME" | tr '[:upper:]' '[:lower:]')"

if [[ ! "$NAME" =~ ^[a-z0-9-]+$ ]]; then
  echo "ERROR: adapter name must contain only lowercase letters, digits, and hyphens (got: $NAME)"
  exit 1
fi

TARGET_DIR="$ADAPTERS_DIR/$NAME"

if [[ -d "$TARGET_DIR" ]]; then
  echo "ERROR: adapter directory already exists at $TARGET_DIR"
  exit 1
fi

echo "Scaffolding new DevFlow adapter: '$NAME'..."

mkdir -p "$TARGET_DIR/steps"
mkdir -p "$TARGET_DIR/templates"
mkdir -p "$TARGET_DIR/skills/$NAME-architecture"

UI_TMPL_LINE=""
[[ "$UI_ADAPTER" == "yes" ]] && UI_TMPL_LINE="- \`@devflow/adapters/$NAME/templates/UI-GUIDELINES.template.md\`"

CAP_NAME="$(tr '[:lower:]' '[:upper:]' <<< "${NAME:0:1}")${NAME:1}"

# ── 1. ADAPTER.md ─────────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/ADAPTER.md"
# $CAP_NAME adapter (DevFlow)

**Verified against:** sdk:$NAME@0.0 ($(date +%Y-%m-%d)) <!-- placeholder (sdk: is not checked): replace with the real npm packages, pub:<name>@x.y for pub.dev, sdk:<name>@x.y for SDKs -->

**UI adapter:** $UI_ADAPTER

Single source of truth for $CAP_NAME behavior. Pipeline skills (\`devflow-plan\`, \`devflow-implement\`, \`devflow-beautify\`, \`devflow-test\`, \`devflow-pr\`) **must** read \`@devflow/config.md\`, resolve adapter, then load this core file **plus** the \`steps/<step>.md\` file for the active step (see **Step files** below). Do not load step files for other steps.

Baseline: **$CAP_NAME**. Keep output token-lean and imperative.

## Technology skills (load by feature type)

| When | Load |
| --- | --- |
| App structure, module boundaries, architectural layout | \`@devflow/adapters/$NAME/skills/$NAME-architecture/SKILL.md\` |

## MCP (when available)

- Required baseline for this adapter:
  - \`context7\`
  - \`sequential-thinking\` (MCP server: <https://github.com/modelcontextprotocol/servers/tree/main/src/sequentialthinking>)
- Conditional (only when used in project):
  - \`sentry\` (\`mcp.sentry.dev\` / \`getsentry/sentry-mcp\`) — error triage and stack traces

## Caveman response rules (mandatory)

Apply to narrative text in plans, updates, reviews, PR notes:

- Drop: articles, filler (\`just/really/basically/actually/simply\`), pleasantries, hedging.
- Keep: technical terms exact, code blocks unchanged.
- Prefer: \`fix\`, \`use\`, \`build\`, \`test\`. Pattern: \`[thing] [action] [reason]. [next step].\`

## Step files (load only the active step)

| Step | File | Contains |
| --- | --- | --- |
| setup | \`steps/setup.md\` | Setup templates + dependencies |
| plan | \`steps/plan.md\` | Plan extra sections and templates |
| implement | \`steps/implement.md\` | Skill load decision matrix, commands, checklist |
| beautify | \`steps/beautify.md\` | Beautify commands, review axes, accessibility checks |
| test | \`steps/test.md\` | Test layout, commands, coverage threshold, verify |
| pr | \`steps/pr.md\` | PR verification and body checklist |
EOF

# ── 2. steps/setup.md ─────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/setup.md"
# $CAP_NAME adapter — Setup step

Loaded by \`devflow-setup\` together with the adapter core (\`ADAPTER.md\`).

## Setup: templates

\`devflow.setup\` uses adapter templates first, then global fallback:

- \`@devflow/adapters/$NAME/templates/AGENTS.template.md\`
- \`@devflow/adapters/$NAME/templates/ARCHITECTURE.template.md\`
- \`@devflow/adapters/$NAME/templates/REGISTRY.template.md\`
- \`@devflow/adapters/$NAME/templates/CONSTITUTION.template.md\`
${UI_TMPL_LINE}

Template intent:

- \`AGENTS.template.md\`: short operational rules + "when you touch X → read skill Y" pointers; no \`@\`-imports (they would load every session).
- \`ARCHITECTURE.template.md\`: architecture overview, Mermaid diagram (~20 nodes max), boundaries.
- \`REGISTRY.template.md\`: compact pattern registry and core conventions.
- \`CONSTITUTION.template.md\`: architectural invariants and stack baseline.

Output must stay token-lean, imperative, filler-free.

## Setup: config commands

Default values written by \`devflow.setup\` into \`devflow/config.md\` → \`## Commands\` (read by the Stop and PreToolUse hooks). Replace the placeholders with the real $CAP_NAME commands; \`—\` disables a key.

| Key | Value |
| --- | --- |
| format | — |
| lint | — |
| analyze | — |
| test | — |
| debug-pattern | — |
| protected-configs | — |
| dev-port | \`3000\` |

## Setup dependencies

Dependencies below are authoritative for \`devflow.setup\` auto-install.

### $NAME-dependencies

- # Add runtime packages here

### $NAME-dev-dependencies

- # Add dev/test packages here
EOF

# ── 3. steps/plan.md ──────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/plan.md"
# $CAP_NAME adapter — Plan step

Loaded by \`devflow-plan\` together with the adapter core (\`ADAPTER.md\`).

## Plan: extra sections and templates

Include these in \`plan.md\` when applicable (after core sections from \`devflow-plan\`).

### Dependency ordering (layering)

Order the **File list** bottom-up by layer ownership:

1. Core configuration, types, and schemas
2. Database entities, migrations, and persistence layer
3. Service layer / business logic
4. Entry points (routes, controllers, CLI, UI)
5. Unit and integration tests
EOF

# ── 4. steps/implement.md ─────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/implement.md"
# $CAP_NAME adapter — Implement step

Loaded by \`devflow-implement\` together with the adapter core (\`ADAPTER.md\`).

## Implement: skill load decision matrix

When implementing files, load technology skills based on file path patterns:

| File path pattern | Load skill |
| --- | --- |
| \`**/*\` | \`$NAME-architecture\` |

Load only the skills triggered by the current batch's file paths. Do not load all skills preemptively.

## Implement: commands and checklist

### Format, lint, analyze, build

Run after substantive edits, in order:

\`\`\`bash
# Add format/lint/check commands here
\`\`\`

Retry failed steps up to **3** attempts each; then stop and report full output.

### Pre-handoff checklist (implement)

- [ ] Lint, analyze, build pass (or failures documented)
- [ ] Relevant $CAP_NAME skills loaded and applied for touched areas
- [ ] Architecture constraints verified against \`$NAME-architecture\`
EOF

# ── 5. steps/beautify.md ──────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/beautify.md"
# $CAP_NAME adapter — Beautify step

Loaded by \`devflow-beautify\` together with the adapter core (\`ADAPTER.md\`).

## Beautify: commands

Same as implement pipeline: format, lint, analyze.

### Beautify: $CAP_NAME-specific review axes

Apply core \`devflow-beautify\` axes, then evaluate touched code:

- Architectural boundaries and module separation
- Idiomatic language and framework conventions
- Clean error handling and logging discipline

### Beautify: accessibility checks

Apply accessibility checks relevant to this stack:

- UI stacks: WCAG 2.1 AA keyboard/screen reader/contrast compliance.
- API/Backend stacks: RFC 7807 problem details, clear status codes, OpenAPI schema parity.

### Beautify: performance profiling trigger

Profile only when the plan calls out performance or a **Critical**-severity hotspot is flagged:

- Avoid premature micro-optimizations. Profile before refactoring.
EOF

# ── 6. steps/test.md ──────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/test.md"
# $CAP_NAME adapter — Test step

Loaded by \`devflow-test\` (and \`devflow-backprop\` for test conventions) together with the adapter core (\`ADAPTER.md\`).

## Test: layout and commands

### Coverage threshold

\`test-coverage-threshold: 80\`

Any feature leaving public surfaces below this threshold must be called out explicitly in the Step 2b gap report.

### Placement

- Unit: colocated test files or mirrored \`tests/unit/\`.
- Integration: \`tests/integration/\` or \`tests/e2e/\`.

### Commands

\`\`\`bash
# Add test runner command here
\`\`\`

### Verify (runtime)

Level-4 goal-backward verification target (\`devflow.test\` Step 6b):

\`\`\`bash
# Add runtime verification command here
\`\`\`
EOF

# ── 7. steps/pr.md ────────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/steps/pr.md"
# $CAP_NAME adapter — PR step

Loaded by \`devflow-pr\` together with the adapter core (\`ADAPTER.md\`).

## PR: verification

Before push:

\`\`\`bash
# Add pre-push verification commands here
\`\`\`

### PR body checklist (copy into PR description)

- [ ] Lint passing
- [ ] Unit tests passing
- [ ] Integration tests passing
- [ ] Build passing
- [ ] \`$NAME-architecture\` constraints respected
- [ ] \`REGISTRY.md\` updated if new patterns were introduced
EOF

# ── 8. templates/ ─────────────────────────────────────────────────────────────
cat <<EOF > "$TARGET_DIR/templates/AGENTS.template.md"
# Project Rules ($CAP_NAME)

<!-- devflow-managed: agents -->
## Agent Operating Rules

- Required MCP baseline: {{mcp-baseline}}
- Architecture: see \`constitution.md\`
- Technology skills load by file path — see the adapter's \`steps/implement.md\` → skill load decision matrix (never @-import skills here: they would load in every session)
<!-- /devflow-managed: agents -->
EOF

cat <<EOF > "$TARGET_DIR/templates/ARCHITECTURE.template.md"
---
summary: $CAP_NAME architecture, modules, boundaries, and external services
read_when: Planning new modules, boundary changes, or ship reviews
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} ($CAP_NAME)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
\`\`\`mermaid
flowchart LR
  Entry["Entry points"] --> Features["Feature modules"]
  Features --> Domain["Domain logic"]
  Domain --> Data["Data access"]
  Data --> Ext["{{external-services}}"]
\`\`\`
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** {{entry-points}}
- **State & persistence:** {{persistence-and-external}}
- **Key ADRs:** \`devflow/adr/README.md\`
<!-- devflow-managed:end:arch-boundaries -->
EOF

cat <<EOF > "$TARGET_DIR/templates/REGISTRY.template.md"
# Pattern Registry ($CAP_NAME)

<!-- devflow-managed: registry -->
## Conventions & Patterns

Document shared project conventions here.
<!-- /devflow-managed: registry -->
EOF

cat <<EOF > "$TARGET_DIR/templates/PRODUCT.template.md"
# Product Overview ($CAP_NAME)

<!-- devflow-managed:start:product-overview -->
## Product Overview
- **Name:** {{project-name}}
- **Domain:** {{product-domain}}
- **Target Users:** {{target-users}}
- **Primary Outcome:** {{primary-outcome}}
<!-- devflow-managed:end:product-overview -->

<!-- devflow-managed:start:feature-status -->
## Feature Status
| Feature | Status | Notes |
| --- | --- | --- |
| {{feature-1-name}} | {{feature-1-status}} | {{feature-1-notes}} |
<!-- devflow-managed:end:feature-status -->
EOF

cat <<EOF > "$TARGET_DIR/templates/CONSTITUTION.template.md"
# Architecture Constitution ($CAP_NAME)

## Core Stack

- Framework: $CAP_NAME

## Architectural Principles

1. Modular boundaries
2. Spec-driven development
EOF

if [[ "$UI_ADAPTER" == "yes" ]]; then
cat <<EOF > "$TARGET_DIR/templates/UI-GUIDELINES.template.md"
---
summary: $CAP_NAME UI implementation rules connecting DESIGN.md tokens to code
read_when: Planning, implementing, or beautifying any [ui] file
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# UI Implementation Guidelines ($CAP_NAME)

All visual tokens (palette, typography, spacing, radii) live in \`/DESIGN.md\`. Never duplicate literal token values here.

## Code Binding & Component Library

- **Token location:** map \`/DESIGN.md\` tokens into the $CAP_NAME theme file — fill in the real path.
- **Shared library rule:** check \`devflow/context/registry.md\` before creating a new UI component.

## Mandatory Interaction States

- **Async states:** loading, empty, error (inline retry), disabled-during-submit.
- **Accessibility & i18n:** WCAG AA contrast, semantic labels, keyboard focus order, externalized strings.
EOF
fi

# ── 9. deprecated-apis.txt ────────────────────────────────────────────────────
printf '# Banned APIs for %s: <extended regex><TAB><use instead>. validate-adapters.sh greps every .md\n# of the adapter; a match is allowed only on a line that says removed / deprecated / instead.\n' "$CAP_NAME" > "$TARGET_DIR/deprecated-apis.txt"

# ── 10. skills/ ────────────────────────────────────────────────────────────────
mkdir -p \
  "$TARGET_DIR/skills/$NAME-architecture/references" \
  "$TARGET_DIR/skills/$NAME-architecture/scripts" \
  "$TARGET_DIR/skills/$NAME-architecture/assets"

cat <<EOF > "$TARGET_DIR/skills/$NAME-architecture/references/architecture-patterns.md"
# $CAP_NAME Architecture Patterns

Starter architectural patterns reference for $CAP_NAME applications. Fill in real module and dependency examples.
EOF

cat <<'EOF' > "$TARGET_DIR/skills/$NAME-architecture/assets/feature-tree.txt"
src/
└── features/
    └── __feature__/
EOF

cat <<EOF > "$TARGET_DIR/skills/$NAME-architecture/scripts/check-boundaries.sh"
#!/usr/bin/env bash
# check-boundaries.sh — Check $CAP_NAME module/layer boundaries
set -euo pipefail
export LC_ALL=C

usage() {
  echo "Usage: check-boundaries.sh [path ...]"
  echo "Placeholder architectural boundary linter for $CAP_NAME."
}

case "\${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

exit 0
EOF
chmod +x "$TARGET_DIR/skills/$NAME-architecture/scripts/check-boundaries.sh"

cat <<EOF > "$TARGET_DIR/skills/$NAME-architecture/SKILL.md"
---
name: $NAME-architecture
description: Defines app structure, folder layout, boundaries, and conventions for $CAP_NAME applications. Use when planning or implementing $CAP_NAME architectural boundaries.
---

# Skill: $NAME-architecture

## Purpose

Defines project structure, layer separation, and architectural boundaries for $CAP_NAME projects. Patterns: \`references/architecture-patterns.md\`. Layout: \`assets/feature-tree.txt\`.

## When NOT to Use

- File matches no row of \`steps/implement.md\` → skill load decision matrix
- Generic clean-code questions → \`common-clean-code\`

## Core Principles

- **layer-separation** — clear distinction between domain, data, and presentation/transport
- **single-responsibility** — one primary concern per file or module
- **token-lean** — caveman-compress: drop articles/hedging/filler; keep precision

## I/O Reference

| | |
| --- | --- |
| Reads | Existing folder tree, \`references/architecture-patterns.md\`, \`assets/feature-tree.txt\` |
| Runs | \`@devflow/adapters/$NAME/skills/$NAME-architecture/scripts/check-boundaries.sh\` |
| Writes | Scaffolding plan, file tree layout, module boundaries |

## Anti-Patterns

- Circular dependencies across modules
- Direct data access in controller/handler layers

## Workflow

1. Inspect project layout against \`assets/feature-tree.txt\` and \`references/architecture-patterns.md\`
2. Place new feature code within the designated layer
3. Verify boundaries with \`bash "@devflow/adapters/$NAME/skills/$NAME-architecture/scripts/check-boundaries.sh"\`
EOF

if ! grep -q "^    $NAME:" "$ROOT_DIR/templates/devflow/agent.yaml" 2>/dev/null; then
  awk -v name="$NAME" -v cap="$CAP_NAME" '
    /^    common:/ {
      printf "    %s:\n", name
      printf "      path: adapters/%s/ADAPTER.md\n", name
      printf "      steps:\n"
      printf "        - path: adapters/%s/steps/setup.md\n", name
      printf "        - path: adapters/%s/steps/plan.md\n", name
      printf "        - path: adapters/%s/steps/implement.md\n", name
      printf "        - path: adapters/%s/steps/beautify.md\n", name
      printf "        - path: adapters/%s/steps/test.md\n", name
      printf "        - path: adapters/%s/steps/pr.md\n", name
      printf "      skills:\n"
      printf "        - id: %s-architecture\n", name
      printf "          path: adapters/%s/skills/%s-architecture/SKILL.md\n", name, name
      printf "          description: >-\n"
      printf "            App structure, folder layout, boundaries, and conventions for %s applications.\n", cap
    }
    { print }
  ' "$ROOT_DIR/templates/devflow/agent.yaml" > "$ROOT_DIR/templates/devflow/agent.yaml.tmp" \
    && mv "$ROOT_DIR/templates/devflow/agent.yaml.tmp" "$ROOT_DIR/templates/devflow/agent.yaml"
fi

echo "✓ Adapter '$NAME' scaffolded at templates/devflow/adapters/$NAME"
echo ""
echo "Running schema audit..."
bash "$ROOT_DIR/templates/devflow/scripts/validate-adapters.sh"
