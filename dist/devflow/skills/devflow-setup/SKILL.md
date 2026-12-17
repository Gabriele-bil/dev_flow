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

All generated sections use `<!-- devflow-managed:start:<section-id> -->...<!-- devflow-managed:end:<section-id> -->` markers. Never edit user content outside managed blocks unless `--force`.

## Branch references (read only when situation applies)

| Situation | Read |
| --- | --- |
| `.devflow-run.json` present, legacy files, or `devflow/config.md` lacks `**Layout version:** 3` | `references/migration.md` |
| User declares multiple apps (monorepo) — Steps 1–7d per-app rules, rendering, budgets | `references/monorepo.md` |
| Step 7 write: marker spec, exit 3 conflict, `--force`, `devflow/playbook.md` | `references/managed-blocks.md` |
| Step 7c dependency install | `references/dependency-install.md` |
| Interactive run: credential preflight table and prefill from connected knowledge sources (Slack, Notion, Confluence, tracker) before Step 1 | `${CLAUDE_PLUGIN_ROOT}/references/customizer.md` |
| `ARCHITECTURE.md` missing or `--force` | `references/architecture-generation.md` |

## Workflow

### Step 0 - Detect installation state & migrate legacy layout (D5, D6, D10)

1. `.devflow-run.json` present AND migration needed (see below) → **hard stop** (migration requires user confirmation; never in run mode).
2. Inspect state:
   - `devflow/config.md` has `**Layout version:** 3` → **Refresh mode** (managed sections only unless `--force`); skip migration.
   - Layout version missing/`< 3` OR legacy files (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `CLAUDE.md`, `GEMINI.md`, `.devflow/config.md`) exist → **Migration mode**: follow `references/migration.md` (confirm — declined → **STOP**; preview plan; move/rewrite/merge), then continue Steps 1–7d.
   - Neither → **Fresh install** (Steps 1–8).

### Step 1 - Resolve mode, apps, and adapter(s)

Ask: "Single app, or multiple apps in this repo (monorepo)?" (`AskUserQuestion`, two options). Monorepo → `references/monorepo.md` § Step 1 replaces 1–3 below; apply its per-step rules through Step 7d.

**Single app:**

1. Scan consumer project root to detect stack:
   - `pubspec.yaml` → `flutter`
   - `angular.json`, or `analog` / `@angular/core` in `package.json` → `angular`
   - `next.config.js` / `next.config.mjs` / `next.config.ts`, or `next` in `package.json` → `nextjs`
   - `nest-cli.json`, or `@nestjs/core` in `package.json` → `nestjs`
   - `three` in `package.json` and none of the above → `threejs` (then variant per `${CLAUDE_PLUGIN_ROOT}/adapters/threejs/steps/setup.md` → Setup: variant)
2. Undetectable → ask: "What stack are you using? (Available adapters: angular, flutter, nextjs, nestjs, threejs)" and wait.
3. Overwrite `@devflow/config.md` using `assets/config-template.md` § Single app, filling `## Commands` from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` → **Setup: config commands** (and optional P6 `## Risk policy` / `## Sessions` / `## Docs` defaults — `CHANGELOG.md` → `off` when release-please/`.changeset`/`.releaserc*` detected).

### Step 2 - Load contract and templates

1. Read adapter contract: `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/setup.md` (setup templates + dependencies).
2. Read `Setup dependencies` from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md`; extract JavaScript package list (runtime + dev where applicable), Flutter package list (`dependencies`, `dev_dependencies` if explicitly declared), optional adapter install notes. Missing → report setup contract error and stop.
3. Template directory: `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/templates/` (preferred), else `assets/` (fallback; report fallback in final response).
4. Read `AGENTS.template.md`, `ARCHITECTURE.template.md`, `REGISTRY.template.md`, `PRODUCT.template.md`, `CONSTITUTION.template.md`.

### Step 3 - Mandatory full questionnaire (always)

Before rendering any file, run the complete questionnaire in `references/questionnaire.md` (invoked by `devflow.init` with interview answers already collected → reuse those answers, do not re-ask). Never skip, even if values can be inferred.

### Step 3b - Codebase scan (optional, after questionnaire)

Pre-fill `pattern-N` and `naming-conventions` from live repo: follow `references/codebase-scan.md`.

### Step 3c - Architecture overview draft (`ARCHITECTURE.md`, D12/D13)

`ARCHITECTURE.md` missing or `--force` → follow `references/architecture-generation.md` (module map, `ARCHITECTURE.template.md` draft with `**Verified at:**`, user confirm, `bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh"`).

### Step 4 - Build placeholder map from answers + context

Sources: `references/placeholder-map.md` § Step 4 sources. **Precedence per field:** questionnaire answer (Step 3) > Step 3b scan > value in existing file (`devflow/context/constitution.md`, `devflow/context/product.md` — offered as `(Recommended)` option in Step 3, never silently kept over a different answer) > adapter defaults in `references/placeholder-map.md` (only for fields user left empty). Uninferable → literal `[TODO: fill]`.

### Step 5 - Placeholder map (required)

Resolve every field in `references/placeholder-map.md` before render, incl. dynamic `mcp-baseline` (universal baseline always; conditional infra like `supabase`/`postgres` ONLY when used). Collect ≥3 features globally: ask "List your key features (name, status, notes). Add as many as needed." — one table row per feature; `devflow.task` maintains it.

### Step 6 - Render token-lean content

Replace `{{...}}` placeholders. Never fork or edit template files.

- imperative short lines; no filler or empty emphasis (`crucial`, `robust`, `seamless`)
- preserve exact commands, paths, symbols from scan; `[TODO: fill]` over invented conventions
- never restate section headings in opening sentences; keep section count fixed to template

### Step 6b - Token budget check (after render, before write)

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/token-budget.sh" <AGENTS.md> <devflow/context/registry.md> <devflow/context/product.md> <devflow/context/constitution.md>` (AGENTS ≤ 225w/~300 tokens, REGISTRY ≤ 450w/~600, PRODUCT ≤ 525w/~700, CONSTITUTION ≤ 400w/~530). Over → trim: (1) long explanations → imperative fragments, (2) drop "This section..." / "Note that..." sentences, (3) dedupe skill paths. Log final word counts in Step 8.

### Step 7 - Write files & generate indexes

Targets: `AGENTS.md` (root), `devflow/context/{registry,product,constitution}.md`, `devflow/playbook.md`. Use `scripts/managed-blocks.sh` (`frontmatter` with `--backlink context/README.md` for `devflow/context/*.md`, then `replace`) unless `--force`; exact commands, exit-3 conflict, `--force`, and playbook rules in `references/managed-blocks.md`.

- missing file → create with frontmatter (inside `devflow/`) + fenced block (`product.md`, `constitution.md` always created)
- existing, no `--force` → replace only matching managed block; user content preserved byte-for-byte

Then generate and verify indexes (D9, D11):
```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"
bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh" --check
```

### Step 7b - Gitignore (runtime artifacts & doc tracking)

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/ensure-gitignore.sh" .` (ignores runtime state/metrics/handoffs/test markers; warns if `devflow/`, `*.md`, or root docs excluded). Optional P6: `devflow/risk-policy.json` missing → copy `${CLAUDE_PLUGIN_ROOT}/references/risk-policy.default.json` (`labels_enabled: true`, `automerge.mode: native` on `docs`/`tests`/`ui`, ADR 0040; propose `core_paths` from `CODEOWNERS` / code index if present).

### Step 7c - Install adapter setup dependencies (required)

After successful writes, install deps from adapter `Setup dependencies`, from consumer project root. Rules: `references/dependency-install.md`.

### Step 7d - Design context (UI adapters, ADR 0030)

`**UI adapter:** yes` → `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` per `references/design-context.md` (fallbacks `assets/DESIGN-PRODUCT.template.md`, `assets/DESIGN.template.md`, `UI-GUIDELINES.template.md`). Else skip.

### Step 8 - Notify user

Respond with `assets/notify-template.md`. Claude Code + adapter `ADAPTER.md` names a **Language server** plugin not yet installed → one line suggesting `/plugin install <it>`. Team plans `devflow.run`/`devflow.auto` → one line on `bash-allowlist` and Claude Code `sandbox.enabled` (`${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → Unattended shell). `--mcp` in `$ARGUMENTS` → emit ready-to-copy client MCP config JSON (Antigravity `mcp_config.json` or Claude Code `.mcp.json`) and offer to write it.

## Output quality checklist

- [ ] `AGENTS.md`, `devflow/context/{registry,product,constitution}.md` exist with valid frontmatter + backlink; `docs-index.sh --check` exits 0
- [ ] `ARCHITECTURE.md` has `**Verified at:**` SHA; `validate-mermaid.sh` exits 0
- [ ] UI apps: `PRODUCT.md`, `DESIGN.md`, `devflow/design/ui-guidelines.md`
- [ ] managed markers valid and paired; non-managed user content preserved (unless `--force`)
- [ ] adapter setup deps installed (or explicit skip reason reported)
- [ ] no filler; unresolved values and constitution `{{placeholder}}` tokens → `[TODO: fill]`
- [ ] constitution layer table ≥1 row per adapter layer
- [ ] `@devflow/config.md`: `**Layout version:** 3`, `## Commands` from `steps/setup.md`, single-app header complete
- [ ] monorepo: extra checks in `references/monorepo.md`

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Writing files inside `devflow/features/` | Write only to consumer root; `devflow/` is read-only. |
| Installing dependencies globally | Use project package manager (`pnpm add`, `flutter pub add`). |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `@devflow/config.md`, `${CLAUDE_PLUGIN_ROOT}/references/project-layout.md`, `${CLAUDE_PLUGIN_ROOT}/references/risk-policy.default.json`, `assets/config-template.md`, `assets/notify-template.md`, `assets/*.template.md` + `${CLAUDE_PLUGIN_ROOT}/assets/PLAYBOOK.template.md` (fallback), `references/{managed-blocks,questionnaire,placeholder-map,dependency-install,architecture-generation}.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/setup.md` (including `Setup dependencies`) — per declared app in monorepo mode |
| Reads (conditional) | `references/migration.md` (Step 0 detection + v2→v3 migration), `references/monorepo.md` (monorepo per-app rules), `references/design-context.md` (UI adapters), `references/codebase-scan.md` (Step 3b), `references/anti-patterns.md` (catalog — when unsure / retry) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/scripts/managed-blocks.sh` (`frontmatter`, `replace`, `check`), `scripts/token-budget.sh`, `scripts/ensure-gitignore.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh` |
| Writes | `AGENTS.md` (root), `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`), `DESIGN.md`, `PRODUCT.md` (fallback `owner: devflow`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`), `devflow/context/{registry,constitution,product}.md`, `devflow/playbook.md`, `devflow/**/README.md`, `devflow/docs/**`, `devflow/risk-policy.json` (optional), `@devflow/config.md` (`**Layout version:** 3`); `.gitignore` |
| Side effects | Installs adapter setup dependencies; UI adapters: installs `impeccable` (project scope) and runs `init`/`document` (`PRODUCT.md`, `DESIGN.md`) or DevFlow fallback |
| Next step | `devflow.task` |
