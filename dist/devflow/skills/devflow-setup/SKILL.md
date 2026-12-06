---
name: setup
description: "Generates or updates AGENTS.md and devflow/context/{registry,constitution,product}.md from adapter templates using a questionnaire, or atomically migrates legacy v2 layouts to v3. Use when running devflow.setup after install, when upgrading layout version, or when the adapter, stack or product context changes."
argument-hint: "[--force] [--mcp]"
disable-model-invocation: true
effort: medium
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.setup

**Arguments:** `$ARGUMENTS` — empty → run without `--force`/`--mcp` (managed sections only).

## Purpose

Create or refresh global AI context files (`AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md`), generate `devflow/` indexes, or migrate a legacy v2 layout to v3 (`${CLAUDE_PLUGIN_ROOT}/references/project-layout.md`).

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- No adapter supported by devflow is detected and user cannot identify the stack — resolve adapter choice first
- `devflow.setup` already ran and only a specific managed section needs updating — pass `--force` and edit directly instead of re-running the full questionnaire (command is standalone, pre-pipeline)

## Input

- Optional `$ARGUMENTS`: `--force` (overwrite full files), `--mcp` (emit client-specific MCP configuration block per `${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`)

## Managed block format (required)

All generated sections use `<!-- devflow-managed:start:<section-id> -->...<!-- devflow-managed:end:<section-id> -->` markers (spec and conflict rules in `references/managed-blocks.md`). Never edit user content outside managed blocks unless `--force` is set.

## Workflow

### Step 0 - Detect installation state & migrate legacy layout (D5, D6, D10)

1. Check `.devflow-run.json`: if present AND legacy files exist (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `CLAUDE.md`, `GEMINI.md`, `.devflow/config.md`) OR `devflow/config.md` lacks `**Layout version:** 3` → **hard stop** (migration requires user confirmation; never run in run mode).
2. Inspect state:
   - `devflow/config.md` exists with `**Layout version:** 3` → **Refresh mode** (managed sections only unless `--force`); skip migration.
   - `devflow/config.md` lacks `**Layout version:** 3` (or `< 3`) OR legacy files exist (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `.devflow/config.md`, `CLAUDE.md`, `GEMINI.md`) → **Migration mode**! Follow `references/migration.md`: ask user confirmation (declined → **STOP**), preview full move/delete/summary plan (D10), run `git mv` + link rewriting + `CLAUDE.md`/`GEMINI.md` merge/`git rm` + user docs → `devflow/docs/` + `managed-blocks.sh frontmatter`, then continue Steps 1–7d (skipping questions already answered by migrated files; asking all new/missing questions).
   - Neither exists → **Fresh install** (Steps 1–8).

### Step 1 - Resolve mode, apps, and adapter(s)

1. Ask the user: "Single app, or multiple apps in this repo (monorepo)?" (`AskUserQuestion`, two options).

**Single app** (unchanged from pre-monorepo behavior):

1. Scan the consumer project root to detect the stack:
   - If `pubspec.yaml` exists, adapter is `flutter`.
   - If `angular.json` exists, or `analog` / `@angular/core` are in `package.json`, adapter is `angular`.
   - If `next.config.js`, `next.config.mjs`, or `next.config.ts` exists, or `next` is in `package.json`, adapter is `nextjs`.
   - If `nest-cli.json` exists, or `@nestjs/core` is in `package.json`, adapter is `nestjs`.
2. If the stack cannot be detected automatically, ask the user: "What stack are you using? (Available adapters: angular, flutter, nextjs, nestjs)" and wait for their choice.
3. Overwrite `@devflow/config.md` using `assets/config-template.md` § Single app, filling `## Commands` from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` → **Setup: config commands** (and optional P6 `## Risk policy` / `## Sessions` / `## Docs` defaults — setting `CHANGELOG.md` to `off` when release-please/`.changeset`/`.releaserc*` is detected).

**Monorepo:**

1. Loop: ask for one app's name (kebab-case) + path (relative, e.g. `apps/web/`) at a time; after each, ask "add another app?" — repeat until user stops. Require ≥2 declared apps (1 app → fall back to single-app flow). Apps are **declared explicitly by the user** — never auto-scan the repo tree or infer apps from folder names.
2. For each declared app, run the single-app detection heuristic scoped to that app's directory (e.g. `<path>/pubspec.yaml`); if undetectable, ask the user for that app's stack.
3. Overwrite `@devflow/config.md` using `assets/config-template.md` § Monorepo, filling `## Commands` (`### <app>`) per declared app from its `steps/setup.md` → **Setup: config commands**.

**Both modes — build adapter contract paths:**
`${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) and `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` (setup templates + dependencies). Monorepo builds a list of `(app, adapter, adapter_root)` tuples and repeats Steps 2–7c per app unless noted.

### Step 2 - Load contract and templates

Monorepo: repeat this step once per declared app, using that app's own adapter.

1. Read adapter contract files (core + setup step file).
2. Read `Setup dependencies` section from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` and extract:
   - JavaScript package list (runtime + dev where applicable)
   - Flutter package list (`dependencies`, `dev_dependencies` if explicitly declared)
   - Optional adapter notes for setup installs
3. Resolve template directory in this order:
   - `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/templates/` (preferred)
   - `assets/` (fallback: `AGENTS.template.md`, `REGISTRY.template.md`, `PRODUCT.template.md`, `CONSTITUTION.template.md`)
4. Read all templates from chosen directory:
   - `AGENTS.template.md`
   - `ARCHITECTURE.template.md`
   - `REGISTRY.template.md`
   - `PRODUCT.template.md`
   - `CONSTITUTION.template.md`

If preferred directory missing, report fallback in final response.
If `Setup dependencies` is missing in adapter contract, report this as a setup contract error and stop.

### Step 3 - Mandatory full questionnaire (always)

Before rendering any file, run the complete questionnaire in `references/questionnaire.md` (when invoked by `devflow.init` with interview answers already collected, reuse those answers instead of re-asking). Do not skip this step even if values can be inferred.

### Step 3b - Codebase scan (optional, run after questionnaire)

After collecting questionnaire answers, scan the live repo to ground `devflow/context/registry.md` in real patterns. Single-app: scan root = `.`. Monorepo: repeat this scan once per declared app, scan root = that app's Path — producing separate `pattern-1/2` and `naming-conventions` values per app instead of one global set.

1. Run `Glob` on the adapter's primary feature directory relative to the scan root (e.g. `lib/features/*/` for Flutter, `src/app/*/` for Angular, `app/*/` or `src/app/*/` for Next.js) to enumerate existing feature/page folders
2. Sample 2-3 existing file names from each folder to infer naming conventions in use
3. For each observed pattern, extract: name, trigger condition (`when`), and example file path

Use these observations to pre-fill `pattern-1`, `pattern-2` (and optionally `pattern-3`) in the placeholder map before rendering — replacing any questionnaire `[TODO: fill]` values for patterns with real examples from the repo.

Sample 5-10 existing source files under the scan root to infer `naming-conventions`:

- Extract file naming pattern (snake_case.dart, kebab-case.ts, PascalCase.tsx, etc.)
- Extract class and top-level function naming from file headers
- Pre-fill `naming-conventions` placeholder if a consistent pattern is found; otherwise leave `[TODO: fill]`

If the feature directory does not exist or is empty, skip feature scan and use questionnaire values or adapter defaults for all constitution fields (that app's, in monorepo mode).

### Step 3c - Architecture overview draft (`ARCHITECTURE.md`, D12/D13)

When `ARCHITECTURE.md` (or `<app>/ARCHITECTURE.md` in monorepo) is missing or `--force` passed: follow `references/architecture-generation.md` — map top-level modules via `code-review-graph` MCP (index-first) or Step 3b feature scan, draft root `ARCHITECTURE.md` (+ per-app `<app>/ARCHITECTURE.md` in monorepo) from `ARCHITECTURE.template.md` (<=20 Mermaid nodes, `**Verified at:** <short-sha> (<YYYY-MM-DD>)`), confirm draft with user (interactive), and validate via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh"`.

### Step 4 - Build placeholder map from answers + context

Build final values for template placeholders from:

| Source | Extract | Required |
| --- | --- | :---: |
| `devflow/context/constitution.md` | architecture/layering, naming, default commands | no |
| existing `devflow/context/product.md` | product/app hints for continuity | no |
| Adapter-defined project manifests (for example language/package manifests) | package/project name | no |
| `@devflow/config.md` | adapter id (single-app) or Apps table (monorepo) | yes |
| `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` + `steps/setup.md` | stack commands, key rules — per app in monorepo | yes |
| **Mandatory questionnaire answers** | all unresolved placeholders | yes |

**Precedence per field:** questionnaire answer (Step 3) > Step 3b codebase scan > value already in the existing file (`devflow/context/constitution.md`, `devflow/context/product.md` — offered as the `(Recommended)` option in Step 3, never silently kept over a different answer) > adapter defaults in `references/placeholder-map.md` (only for fields the user left empty).

If a value cannot be inferred, keep a literal placeholder token:
`[TODO: fill]`.

For constitution fields and the full required placeholder table, see `references/placeholder-map.md`.

### Step 5 - Placeholder map (required)

Collect and resolve every field in `references/placeholder-map.md` before render — adapter-scoped fields once per app in monorepo mode (§Step 3). Resolve `mcp-baseline` for `AGENTS.md` dynamically: include universal baseline (`context7`, `sequential-thinking`, `code-review-graph` code-index MCP — always listed, per `references/placeholder-map.md`) and stack core tools (`dart`, `angular-cli`, `next-devtools`, `openapi`, `playwright`), but add conditional infrastructure servers ONLY when used in the project (`supabase` only if project uses Supabase; `postgres` only if project uses PostgreSQL; omit both if not used). Collect at least 3 features globally, regardless of mode. Ask: "List your key features (name, status, notes). Add as many as needed." Add one table row per feature; monorepo adds an **App** column too, left blank at setup time (no features exist yet — `devflow.task` fills it). `devflow.task` will maintain this table as features progress.

### Step 6 - Render token-lean content

Render all files by replacing `{{...}}` placeholders. Template files themselves are never forked or edited for monorepo support — the same `AGENTS.template.md` / `REGISTRY.template.md` / `PRODUCT.template.md` / `CONSTITUTION.template.md` render in both modes; only what gets written into the rendered output differs, per the rules below (this is orchestration logic, kept in this skill, not in the templates).

Monorepo-specific rendering (single-app: skip this block, render exactly as before):

- **`AGENTS.md`**: replace the stack/adapter line with one pointer line — `**Apps:** see @devflow/config.md → Apps table` — never duplicate the Apps table here.
- **`devflow/context/registry.md`**: replace the `format-cmd`/`analyze-cmd`/`test-cmd` lines with one pointer line — `Per-app commands: see @devflow/config.md → Apps table + adapters/<adapter>/steps/*.md`. The **Patterns** table keeps one row per observed pattern but gains a leading **App** column (from Step 3b's per-app scan) since patterns genuinely differ per app.
- **`devflow/context/constitution.md`**: render one `<!-- devflow-managed:start:constitution-shared -->` block for cross-app rules (branch/commit conventions, engineering principles that don't vary by stack), then render the template **once per declared app** into its own `<!-- devflow-managed:start:constitution-<app-name> -->` block, headed `## App: <name> (<adapter>)`, using that app's placeholder values (layer table, naming, import conventions, key decisions). Do not merge apps into one block.
- **`devflow/context/product.md`**: Feature status table header gains an **App** column (left blank — see Step 5).

Token-efficiency & source-fidelity rules:

- imperative short lines; no filler or empty emphasis (`crucial`, `robust`, `seamless`)
- preserve exact commands, paths, and symbols from codebase scan; use `[TODO: fill]` over invented conventions
- never restate section headings in opening sentences
- keep section count fixed to template structure

Budget targets:

- `AGENTS.md`: under ~300 tokens
- `devflow/context/registry.md`: under ~600 tokens
- `devflow/context/product.md`: under ~700 tokens
- `devflow/context/constitution.md`: under ~530 tokens

### Step 6b - Token budget check (after render, before write)

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/token-budget.sh" <AGENTS.md> <devflow/context/registry.md> <devflow/context/product.md> <devflow/context/constitution.md>` (budgets: AGENTS ≤ 225w, REGISTRY ≤ 450w, PRODUCT ≤ 525w, CONSTITUTION ≤ 400w).

If over budget, trim in order: (1) replace long explanations with imperative fragments, (2) remove sentences starting with "This section..." or "Note that...", (3) deduplicate skill paths.

Monorepo: budgets apply to each rendered file as a whole (all apps combined) — `devflow/context/constitution.md`'s per-app blocks share the ~530-token/~400-word budget; trim the largest app block first if over. Log final word counts in Step 8.

### Step 7 - Write files & generate indexes

Targets: `AGENTS.md` (root) and `devflow/context/{registry,product,constitution}.md`. Use `scripts/managed-blocks.sh` (`frontmatter` for `devflow/context/*.md` with `--backlink context/README.md`, then `replace`) unless `--force` overwrites the full file:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh" frontmatter "devflow/context/constitution.md" "<summary>" "<read_when>" "<YYYY-MM-DD>" "devflow" --backlink "context/README.md"
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh" replace "<file>" "<section-id>" "<rendered-content-file>" --conflict-headings "<headings>"
```

- file missing: creates file with frontmatter (when inside `devflow/`) + fenced block (`devflow/context/product.md` and `devflow/context/constitution.md`: always create if missing)
- file exists, no `--force`: replaces only the matching `<!-- devflow-managed:start:<section-id> -->...<!-- devflow-managed:end:<section-id> -->` block, preserving user content byte-for-byte
- exit 3 (marker-less DevFlow-looking headings present): stop, list conflicts, ask user whether to replace with managed blocks (`--append` after confirmation) or abort — never duplicate sections (plugin `CONTRIBUTING.md` → **Managed-Section Discipline**)
- file exists + `--force`: overwrite full file (preserving frontmatter + backlink for `devflow/context/*.md`)
- `devflow/playbook.md` (ADR 0036): create from `${CLAUDE_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` if missing; if present, update only `<!-- devflow-managed:start:playbook-intro -->` (never overwrite `## Entries`, even on `--force`)

After writing, generate and verify recursive indexes (D9, D11):
```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"
bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh" --check
```

### Step 7b - Gitignore (runtime artifacts & doc tracking)

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/ensure-gitignore.sh" .` (ensures `.devflow-state.json`, `.devflow-metrics/`, `devflow/**/handoff.md`, `devflow/**/.handoffs/` and the test-author markers `devflow/**/.test-owned` / `.test-barrier.*` are listed in `.gitignore`, and warns if `devflow/`, `*.md`, or root docs are excluded). Optional PR risk policy (P6): if `devflow/risk-policy.json` is missing, copy `${CLAUDE_PLUGIN_ROOT}/references/risk-policy.default.json` (`labels_enabled: true`, `automerge.mode: native` on `docs`/`tests`/`ui`, ADR 0040; propose `core_paths` from `CODEOWNERS` / code index if present).

### Step 7c - Install adapter setup dependencies (required)

After successful file writes, install dependencies declared in the active adapter `Setup dependencies` section. Single-app: install from the consumer project root. Monorepo: install once per declared app, from that app's own directory (its own `package.json`/`pubspec.yaml` lives there, not at repo root). Full rules: `references/dependency-install.md`.

### Step 7d - Design context (UI adapters, ADR 0030)

UI adapter (`ADAPTER.md` → `**UI adapter:** yes` — single-app or each declared UI app in monorepo) → follow `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (`devflow.setup` row). Guarantee `PRODUCT.md` + `DESIGN.md` (root and `<app>/` in monorepo) via `/impeccable` when interactive+available, else DevFlow `assets/DESIGN-PRODUCT.template.md` / `assets/DESIGN.template.md` (`owner: devflow`, tokens deduced from code when present). Always write `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/templates/UI-GUIDELINES.template.md`, then re-run `docs-index.sh`. Never overwrite impeccable-owned files; skip design files when no selected adapter is a UI adapter.

### Step 8 - Notify user

Respond using the template in `assets/notify-template.md`. If `--mcp` in `$ARGUMENTS`: emit ready-to-copy client MCP config JSON (Antigravity `mcp_config.json` or Claude Code `.mcp.json`) and offer to write it.

## Output quality checklist

Before final response:

- [ ] all four context files exist (`AGENTS.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/context/constitution.md`)
- [ ] `devflow/context/*.md` carry valid frontmatter + backlink and `docs-index.sh --check` exits 0
- [ ] `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md` in monorepo) has `**Verified at:**` SHA and `validate-mermaid.sh` exits 0
- [ ] UI apps have `PRODUCT.md`, `DESIGN.md` (root + `<app>/`), and `devflow/design/ui-guidelines.md` (`apps/<app>.md`)
- [ ] managed markers are valid and paired
- [ ] non-managed user content preserved (unless `--force`)
- [ ] adapter setup dependencies installed (or explicit skip reason reported)
- [ ] no verbose filler added
- [ ] unresolved values listed as `[TODO: fill]`
- [ ] `devflow/context/constitution.md` layer table has at least one row per adapter layer (per declared app, in monorepo)
- [ ] all constitution `{{placeholder}}` tokens are resolved or marked `[TODO: fill]`
- [ ] `@devflow/config.md`: `**Layout version:** 3`, `## Commands` populated from `steps/setup.md`; monorepo Apps table ≥2 rows, distinct Path; single-app header complete

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Writing files inside `devflow/features/` | Write only to consumer root; `devflow/` is read-only. |
| Installing dependencies globally | Use project package manager (`pnpm add`, `flutter pub add`). |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `@devflow/config.md`, `${CLAUDE_PLUGIN_ROOT}/references/project-layout.md`, `${CLAUDE_PLUGIN_ROOT}/references/risk-policy.default.json`, `assets/config-template.md`, `assets/notify-template.md`, `assets/*.template.md` + `${CLAUDE_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` (fallback), `references/{managed-blocks,migration,questionnaire,placeholder-map,dependency-install,architecture-generation}.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/setup.md` (including `Setup dependencies`) — per declared app in monorepo mode |
| Reads (conditional) | `references/anti-patterns.md` (Anti-patterns catalog — when unsure / retry) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh` (`frontmatter`, `replace`, `check`), `scripts/token-budget.sh`, `scripts/ensure-gitignore.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh` |
| Writes | `AGENTS.md` (root), `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`), `DESIGN.md`, `PRODUCT.md` (fallback `owner: devflow`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`), `devflow/context/{registry,constitution,product}.md`, `devflow/playbook.md`, `devflow/**/README.md`, `devflow/docs/**`, `devflow/risk-policy.json` (optional), `@devflow/config.md` (`**Layout version:** 3`); `.gitignore` |
| Side effects | Installs adapter setup dependencies; UI adapters: installs `impeccable` (project scope) and runs `init`/`document` (`PRODUCT.md`, `DESIGN.md`) or DevFlow fallback |
| Next step | `devflow.task` |
