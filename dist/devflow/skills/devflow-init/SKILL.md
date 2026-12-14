---
name: init
description: "Bootstraps greenfield projects end-to-end: conducts a multi-phase interview, scaffolds evergreen workspaces (Nx, Angular, Next.js, Flutter, NestJS), generates plugin context and ADR-001, and writes an ordered multi-task roadmap with inter-task dependencies. Use when user runs devflow.init or starts a brand-new project from scratch."
argument-hint: "[optional-project-name-or-brief] [--mcp]"
disable-model-invocation: true
effort: high
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.init

**Arguments:** `$ARGUMENTS` — empty → start the interview (project name/brief asked there).

## Quick Start

Run `/devflow:init [optional-project-name-or-brief] [--mcp]`.

- Emits upfront long-process notice and runs 3-phase interview (Product → Topology/Stack → Conventions)
- Optionally scaffolds evergreen technology files (Nx, Angular, Next.js, Flutter, NestJS) via live registry lookup + `@latest` CLIs
- Writes DevFlow context (`AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md`), `ADR-001`, `devflow/plans/project-blueprint.md`, and ordered `devflow/features/[NNN]_[slug]/task.md` (`001..NNN`) on `main`

## Purpose

Bootstrap greenfield software projects end-to-end: structured discovery interview, initial ADR, live-verified technology workspace scaffolding, DevFlow context setup, and topological multi-task roadmap generation. Zero-to-roadmap entry point preceding `devflow.plan`.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Repository already has `AGENTS.md`, `devflow/context/constitution.md`, and active features — use `devflow.task` or `devflow.blueprint` for new work, or `devflow.setup` to refresh context files
- Exploring a single feature's technical trade-offs inside an existing app — use `devflow.discover`
- Adding one standalone feature idea and shipping straight to PR — use `devflow.task` or `devflow.auto`
- Resuming an interrupted session — use `devflow.resume`

## Input contract

Before proceeding, verify:

- [ ] Target directory is accessible and writable (current working directory or parent of `<project-slug>/`)
- [ ] No active `.devflow-run.json` from a crashed autonomous session (if present, confirm cleanup or route `devflow.resume`)
- [ ] If target directory already contains `devflow/context/constitution.md`, legacy `constitution.md` <!-- legacy-ok -->, or `devflow/features/`, ask user whether to run DevFlow-only roadmap/context initialization or stop and route to `devflow.setup` / `devflow.task`

If any item fails → stop, report which check failed, do not write files.

## Workflow

### Step 0 — Upfront Long-Process Notice & Pre-Flight

Credentials + prefill: `${CLAUDE_PLUGIN_ROOT}/references/customizer.md`.

1. Immediately display `assets/banner.txt` before asking questions.

2. Parse `$ARGUMENTS` for optional project name/brief and `--mcp` flag.
3. Ask target directory mode via `AskUserQuestion` (create `<project-slug>/` subfolder vs initialize in current directory) and whether to run **full technology file scaffolding** (Nx, Angular, Next.js, Flutter, NestJS) in addition to DevFlow plugin files.

### Step 1 — Multi-Phase Structured Interview

Execute the 3-phase interview per `references/interview-protocol.md`:

- Ask via `AskUserQuestion` — independent questions batched (1–4 per call), dependent ones after their answer (2–4 options, first option prefixed `(Recommended)` with 1-sentence technical rationale).
- **Phase A (Product & Scope):** Project name/slug, domain, target personas (real human/external actors, never technical roles), primary outcome, complete feature inventory (core + secondary flows), async/edge expectations, and UI brand/tone (D14).
- **Phase B (Architecture, Workspace & Technology Stack):**
  - Workspace topology: Single-app vs Monorepo (explicitly supporting **Nx workspace** orchestration alongside standard multi-app folders).
  - Stack per app: **Angular**, **Next.js**, **Flutter**, **NestJS** (+ **Nx** when selected).
  - Technology scaffolding confirmation: generate live config/entry files (`nx.json`, `project.json`, `angular.json`, `next.config.ts`, `nest-cli.json`, `pubspec.yaml`, `analysis_options.yaml`, `tsconfig.base.json`, `eslint.config.mjs`, entrypoints, layer folders) vs DevFlow-only files.
  - Architectural drivers across the 6 discovery axes (`${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`): data/DB (`Supabase`, `PostgreSQL`, none), auth, state, observability (`Sentry`), scale.
- **Phase C (Conventions & Quality):** Layering rules, naming/import conventions, UI component library per UI app (D14), test coverage threshold, `--mcp` client target (if requested).

### Step 2 — Evergreen Technology Scaffolding (Always Up-to-Date Guarantee)

Execute directory initialization and optional technology scaffolding per `references/scaffolding-matrix.md`:

1. **Workspace & Git init:** from the project root, run the commands in `references/scaffolding-matrix.md` §2 (Nx: run the §3.A workspace generator first, from the parent directory — it creates the project root — then run §2 inside it) — create `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `devflow/context/`, initialize git `main` if absent, and append the DevFlow runtime ignores to `.gitignore`.
2. **If technology scaffolding is enabled, enforce the Always Up-to-Date rule:**
   - **CLI generator:** run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/scaffold.sh" --stack <angular|nextjs|nestjs|flutter> --name <app-name> [--nx]` (prints the command with `--dry-run`; executes the non-interactive `@latest` generator otherwise).
   - **Zero hardcoded stale versions:** Never write static templates with outdated package versions or legacy config schemas (e.g. no `.eslintrc.json`, no Angular NgModules, no Next.js Pages router).
   - **Live version & config resolution:** Query `context7` MCP (or stack MCPs: `dart`, `angular-cli`, `next-devtools`) and live registries (`npm view <pkg> version`, `flutter pub outdated`) to confirm current latest stable conventions before generating files.
   - **Official `@latest` CLI execution & hook safety:** Run non-interactive `@latest` CLI generators (`npx create-nx-workspace@latest`, `npx @angular/cli@latest new`, `npx create-next-app@latest`, `npx @nestjs/cli@latest new`, `flutter create`) in Bash so linter/compiler configs (`tsconfig*.json`, `eslint.config.mjs`, `analysis_options.yaml`) are created by official CLIs without triggering `pre-config-protect.sh` blocks.
   - **Architectural layers & barrels:** Create layer directories (`domain/`, `data/`, `ui/`, `core/`, `shared/`, `app/`) and barrel files (`index.ts`, `index.dart`, `public-api.ts`) matching `devflow/context/constitution.md`.
   - **Adapter setup dependencies:** Install packages from `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` (`Setup dependencies`) per app using latest compatible versions (`pnpm add <pkg>@latest` / `flutter pub add` + `flutter pub upgrade --major-versions`) and verify clean static analysis.
3. If any CLI generator or install command fails: halt immediately, report exact command and stderr, preserve completed artifacts on disk, do not claim scaffolding complete.

### Step 3 — DevFlow Plugin Context & Initial ADR Generation

1. **Run `devflow.setup`:** Execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/SKILL.md` with the topology, stack(s), and conventions collected in Step 1 (skipping its Step 3 duplicate questionnaire) to write `@devflow/config.md` (`**Layout version:** 3`), `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md` (with frontmatter + backlink and `<!-- devflow-managed:start:<section-id> -->` / `<!-- devflow-managed:end:<section-id> -->` markers), `devflow/playbook.md`, `.gitignore`, and optional `--mcp` client config (`${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`).
2. **Write Initial ADR:** Resolve next ADR number with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh" devflow/adr` (returns `001` on fresh repos) and create `devflow/adr/ADR-001-initial-architecture.md` using `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md` (with YAML frontmatter + backlink, recording multi-axis context, 2–3 considered stack/topology options with real trade-offs, chosen architecture, and component layout) and refresh `devflow/adr/README.md` index.
3. **Write Initial Architecture:** Generate/update `ARCHITECTURE.md` (and `<app>/ARCHITECTURE.md` per declared app in monorepo) grounded in `ADR-001` and Step 2 scaffolded directories, stamp `**Verified at:** <short-sha> (<YYYY-MM-DD>)`, and validate via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh"`.
4. **Guarantee UI Design Context (ADR 0030):** When a selected adapter declares `**UI adapter:** yes` in its `ADAPTER.md`, follow `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (`devflow.init` row): run `/impeccable init` for `PRODUCT.md` when interactive+available (else DevFlow `DESIGN-PRODUCT.template.md` with `owner: devflow`), seed `DESIGN.md` (`owner: devflow`) from Phase A/C answers (single-app root; monorepo root + per-UI-app with `Extends:`), write `devflow/design/ui-guidelines.md` (or `devflow/design/apps/<app>.md`) from adapter `UI-GUIDELINES.template.md`, and refresh indexes via `docs-index.sh`.

### Step 4 — Full Project Task Decomposition, DAG Verification & Batch `task.md` Generation

Decompose project and generate all tasks on `main` per `references/roadmap-generation.md`:

1. **Decompose into vertical tasks (`001..NNN`):** Split feature inventory into INVEST-compliant vertical increments (`${CLAUDE_PLUGIN_ROOT}/references/invest-criteria.md`, `${CLAUDE_PLUGIN_ROOT}/references/story-splitting.md`). Place foundational shared contracts/schemas/auth in `001_<foundation-slug>`.
2. **Verify Dependency DAG:** Apply `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md` (zero circular dependencies; extract shared contract into `001` on cycles), assign explicit `Blockers` (`TASK-NNN` or `none`), `Unlocks` (`TASK-MMM` or `none`), `lane` ownership, and `[parallel-safe: yes|no]` (default `no`).
3. **Write master blueprint:** Write `devflow/plans/project-blueprint.md` from `assets/project-blueprint-template.md` and validate its DAG with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh" devflow/plans/project-blueprint.md`.
4. **Batch-generate `task.md` files on `main` (do NOT switch branches):**
   - Stay on `main` branch throughout Step 4. Never run `git switch -c feat/...` during batch task generation.
   - Pre-populate `**Branch:** feat/[NNN]_[feature-name]` in each `task.md` header (`devflow.implement` creates/switches to the branch when that task executes).
   - For every feature `001` through `NNN` in ascending topological order, write `devflow/features/[NNN]_[feature-name]/task.md` following `${CLAUDE_PLUGIN_ROOT}/assets/task-template.md`, including `**ADRs:** devflow/adr/ADR-001-initial-architecture.md`, `**Blockers:**`, `**Unlocks:**`, Connextra User Story, Read/Write isolated `UC-1..UC-N`, single-`When` BDD Gherkin `AC-1..AC-N` with explicit async states, Scope Boundaries, and Assumptions & Risks.
5. **Populate `devflow/context/product.md`:** Fill the `devflow-managed:feature-status` table with all tasks `001..NNN` in topological order (`status: planned`, blocker notes, and `App` column in monorepo mode).
6. **Final State & Index Initialization (MUST run after all writes):** `post-task-create.sh` updates `.devflow-state.json` on each `task.md` write, so point the cache back at the first feature once `NNN` finishes: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync 001` and regenerate recursive `devflow/` indexes via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"`.

### Step 5 — Completion Summary & Handoff

Emit consolidated initialization report: project root, topology & stack(s), scaffolded apps + analysis verdict, generated context/ADR files, total tasks (`001..NNN`) + parallel-safe count in `devflow/plans/project-blueprint.md`, and next step (`/devflow:plan` — automatically resolves `001_<first-feature>`). Then delete `<project-root>/.devflow-init-answers.tmp` (the interview checkpoint, kept until this point so an interrupted run can resume).

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Leaving circular blockers between tasks (`002` ↔ `003`) | Deadlocks planning and implementation order | Extract shared contracts/types into foundation task `001` before consumers |
| Using legacy stack flags (`--no-standalone`, Pages router, `.eslintrc.json`) | Violates adapter rules and modern stack baselines | Follow `references/scaffolding-matrix.md` and live `context7` docs |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `references/interview-protocol.md`, `references/scaffolding-matrix.md`, `references/roadmap-generation.md`, `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md`, `${CLAUDE_PLUGIN_ROOT}/references/invest-criteria.md`, `${CLAUDE_PLUGIN_ROOT}/references/story-splitting.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`, `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md`, `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md`, `${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`, `${CLAUDE_PLUGIN_ROOT}/assets/task-template.md`, `assets/project-blueprint-template.md`, `assets/banner.txt` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/scaffold.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`sync`), `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh` |
| Executes | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/SKILL.md` (Step 3 context generation) |
| Reads (conditional) | `references/anti-patterns.md` (when unsure / retry) |
| Writes | `<project-slug>/` technology scaffold (optional: Nx, Angular, Next.js, Flutter, NestJS), `.gitignore`, `@devflow/config.md`, `AGENTS.md`, `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`), `DESIGN.md`, `PRODUCT.md`, `devflow/design/ui-guidelines.md` (+ `apps/<app>.md`), `devflow/context/{registry,constitution,product}.md` |
| Writes | `devflow/adr/ADR-001-initial-architecture.md`, `devflow/adr/README.md`, `devflow/plans/project-blueprint.md`, `devflow/features/[NNN]_[feature-name]/task.md` (`001..NNN`), `devflow/**/README.md`, `.devflow-state.json` |
| Next step | `devflow.plan` (resolves `001_<first-feature>`) |
