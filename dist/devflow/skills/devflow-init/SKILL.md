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

- Emits upfront long-process notice and runs phased interview (Product → Topology/Stack → Architecture → Conventions)
- Optionally scaffolds evergreen technology files (Nx, Angular, Next.js, Flutter, NestJS) via live registry lookup + `@latest` CLIs
- Writes DevFlow context, `README.md`, `ADR-001`, `devflow/plans/project-blueprint.md`, ordered `devflow/features/[NNN]_[slug]/task.md` (`001..NNN`) — committed on `main` in phases (scaffold → [Makefile] → context → roadmap)

## Purpose

Bootstrap greenfield projects end-to-end: interview, ADR-001, live-verified scaffolding, DevFlow context, topological roadmap. Zero-to-roadmap entry point before `devflow.plan`.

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

1. Display `assets/banner.txt` before any question.
2. Parse `$ARGUMENTS` for optional project name/brief and `--mcp` flag.
3. Ask target directory (`<project-slug>/` subfolder vs current directory) and **full technology scaffolding** vs DevFlow-only files (`references/interview-protocol.md` Q0.1–Q0.2).

### Step 1 — Multi-Phase Structured Interview

Run the interview per `references/interview-protocol.md`: `AskUserQuestion`, independent questions batched (1–4 per call), dependent ones after their answer, 2–4 options, first `(Recommended)` with 1-sentence technical rationale.

- **Phase A (Product & Scope):** name/slug, domain, personas (human/external actors only), primary outcome, full feature inventory, async/edge expectations, UI brand/tone (D14).
- **Phase A2 (UI page inventory — UI adapters only):** per `references/pages-inventory.md` — confirm derived pages/screens interactively (add/remove/rename), then per page confirm pre-filled information (data, sections, loading/empty/error) and actions (CTAs, forms, navigation, filters, mutations, permissions).
- **Phase B (Topology & Stack):** single-app vs monorepo (**Nx** or multi-folder); stack per app (**Angular**, **Next.js**, **Flutter**, **NestJS**); technology scaffolding vs DevFlow-only files.
- **Phase B2 (Architecture interview):** AR.1–AR.6 per `references/architecture-interview.md` — pattern (e.g. feature-first Clean vs layer-first vs modular), state, data/persistence/auth, routing, module/app boundaries, non-functional drivers (`${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`); 2–4 options, `(Recommended)` = adapter baseline, real trade-offs; off-baseline choices recorded as deviations.
- **Phase C (Conventions & Quality):** layering/imports (pre-filled from AR.1), naming, UI component library per UI app (D14), test coverage gate, `--mcp` client target.

### Step 2 — Evergreen Technology Scaffolding (Always Up-to-Date Guarantee)

Execute directory initialization and optional technology scaffolding per `references/scaffolding-matrix.md`:

1. **Workspace & Git init:** from the project root, run the commands in `references/scaffolding-matrix.md` §2 (Nx: run the §3.A workspace generator first, from the parent directory — it creates the project root — then run §2 inside it) — create `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `devflow/context/`, initialize git `main` if absent, append the DevFlow runtime ignores to `.gitignore`, then `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/init-commit.sh" snapshot` (pre-existing paths never committed; skip after Nx — `references/commit-plan.md` §1).
2. **If technology scaffolding is enabled** — Always Up-to-Date rule, `references/scaffolding-matrix.md` §1 (live lookup via `context7` / stack MCP + `npm view`; zero hardcoded versions; no legacy schemas such as `.eslintrc.json`, NgModules, Pages Router):
   - **CLI generator:** `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/scaffold.sh" --stack <angular|nextjs|nestjs|flutter> --name <app-name> [--nx]` (`--dry-run` prints) — official non-interactive `@latest` CLIs in Bash, so lint/tsconfig/`analysis_options.yaml` never hit `pre-config-protect.sh`.
   - **Layers, barrels, stack extras:** per `references/scaffolding-matrix.md` §3 (TypeScript `index.ts` / `public-api.ts`; Flutter feature-first `_[folder_name].dart`, never `index.dart`; Flutter `Makefile`), matching Phase B2 AR.1.
   - **Adapter setup dependencies:** `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md` → `Setup dependencies` per app, latest compatible (`pnpm add <pkg>@latest` / `flutter pub add` + `flutter pub upgrade --major-versions`); verify clean static analysis.
3. If any CLI generator or install command fails: halt immediately, report exact command and stderr, preserve completed artifacts on disk, do not claim scaffolding complete.
4. **Commit 1 (+1b):** `init-commit.sh scaffold --project <slug> --stack "<stacks>"`, then `init-commit.sh tooling` when a `Makefile` was rendered (`references/commit-plan.md` §2).

### Step 3 — DevFlow Plugin Context & Initial ADR Generation

1. **Run `devflow.setup`:** execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/SKILL.md` with Step 1 answers (skip its Step 3 questionnaire): `@devflow/config.md` (`**Layout version:** 3`), `AGENTS.md`, `devflow/context/{registry,constitution,product}.md` (frontmatter, backlink, `devflow-managed` markers), `devflow/playbook.md`, `.gitignore`, optional `--mcp` config (`${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`).
2. **Write Initial ADR:** `bash "${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh" devflow/adr` (`001` on fresh repos) → `devflow/adr/ADR-001-initial-architecture.md` from `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md` (frontmatter + backlink): multi-axis context, AR.1 options with real trade-offs, outcome + component layout, every Phase B2 record per `references/architecture-interview.md` §4; refresh `devflow/adr/README.md`. The same records fill `ARCHITECTURE.md` (3) and the `devflow/context/constitution.md` placeholders (`layer-order`, `import-conventions`, `key-decisions`) passed to `devflow.setup` (1).
3. **Write Initial Architecture:** Generate/update `ARCHITECTURE.md` (and `<app>/ARCHITECTURE.md` per declared app in monorepo) grounded in `ADR-001` and Step 2 scaffolded directories, stamp `**Verified at:** <short-sha> (<YYYY-MM-DD>)`, and validate via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh"`.
4. **UI design context (ADR 0030)** — adapter `**UI adapter:** yes` → `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (`devflow.init` row): `PRODUCT.md` (`/impeccable init` when interactive + available, else `owner: devflow`), `DESIGN.md` (`owner: devflow`, Phase A/C; monorepo root + per-UI-app `Extends:`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`) from adapter `UI-GUIDELINES.template.md`, `devflow/design/pages.md` from `assets/pages-template.md` (Phase A2); refresh indexes (`docs-index.sh`).
5. **Write `README.md`** from `assets/README-template.md` per `references/commit-plan.md` §3: description, features, stack, architecture, prerequisites, getting started, commands (`## Commands` + `Makefile` targets), DevFlow workflow guide; generator boilerplate replaced, a pre-existing README keeps user content outside the `readme` managed block.
6. **Commit 2:** `init-commit.sh context`.

### Step 4 — Full Project Task Decomposition, DAG Verification & Batch `task.md` Generation

Decompose project and generate all tasks on `main` per `references/roadmap-generation.md`:

1. **Decompose into vertical tasks (`001..NNN`):** Split feature inventory into INVEST-compliant vertical increments (`${CLAUDE_PLUGIN_ROOT}/references/invest-criteria.md`, `${CLAUDE_PLUGIN_ROOT}/references/story-splitting.md`). Place foundational shared contracts/schemas/auth in `001_<foundation-slug>`.
2. **Verify Dependency DAG:** Apply `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md` (zero circular dependencies; extract shared contract into `001` on cycles), assign explicit `Blockers` (`TASK-NNN` or `none`), `Unlocks` (`TASK-MMM` or `none`), `lane` ownership, and `[parallel-safe: yes|no]` (default `no`).
3. **Write master blueprint:** Write `devflow/plans/project-blueprint.md` from `assets/project-blueprint-template.md` and validate its DAG with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh" devflow/plans/project-blueprint.md`; UI → `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/check-page-coverage.sh"` exits 0 (every `P-NN` owned by a task).
4. **Batch-generate `task.md` on `main`** — never `git switch -c feat/...` here; `**Branch:** feat/[NNN]_[feature-name]` pre-filled (`devflow.implement` creates it). Ascending topological order, `devflow/features/[NNN]_[feature-name]/task.md` per `${CLAUDE_PLUGIN_ROOT}/assets/task-template.md`: `**ADRs:** devflow/adr/ADR-001-initial-architecture.md`, `**Blockers:**`, `**Unlocks:**`, Connextra story, Read/Write isolated `UC-1..UC-N` (UI: from `devflow/design/pages.md`, `references/roadmap-generation.md` §6), single-`When` Gherkin `AC-1..AC-N` with async states, Scope Boundaries, Assumptions & Risks.
5. **Populate `devflow/context/product.md`:** Fill the `devflow-managed:feature-status` table with all tasks `001..NNN` in topological order (`status: planned`, blocker notes, and `App` column in monorepo mode).
6. **State & indexes (after all writes):** `post-task-create.sh` moved the cache on each `task.md` write → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync 001`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"`.
7. **Commit 3:** `init-commit.sh roadmap`, then `init-commit.sh leftovers` (exit 1 → show paths, ask; never stage silently).

### Step 5 — Completion Summary & Handoff

Emit consolidated initialization report: project root, topology & stack(s), scaffolded apps + analysis verdict, generated context/ADR files, init commits (`git log --oneline` of commits 1–3), total tasks (`001..NNN`) + parallel-safe count in `devflow/plans/project-blueprint.md`, and next step (`/devflow:plan` — automatically resolves `001_<first-feature>`). Then delete `<project-root>/.devflow-init-answers.tmp` (the interview checkpoint, kept until this point so an interrupted run can resume).

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Leaving circular blockers between tasks (`002` ↔ `003`) | Deadlocks planning and implementation order | Extract shared contracts/types into foundation task `001` before consumers |
| Using legacy stack flags (`--no-standalone`, Pages router, `.eslintrc.json`) | Violates adapter rules and modern stack baselines | Follow `references/scaffolding-matrix.md` and live `context7` docs |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `references/interview-protocol.md`, `references/architecture-interview.md`, `references/pages-inventory.md`, `references/commit-plan.md`, `references/scaffolding-matrix.md`, `references/roadmap-generation.md`, `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/setup.md`, `${CLAUDE_PLUGIN_ROOT}/references/invest-criteria.md`, `${CLAUDE_PLUGIN_ROOT}/references/story-splitting.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`, `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md`, `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md`, `${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`, `${CLAUDE_PLUGIN_ROOT}/assets/task-template.md`, `assets/project-blueprint-template.md`, `assets/pages-template.md`, `assets/README-template.md`, `assets/banner.txt` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/scaffold.sh`, `${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/init-commit.sh` (snapshot, 4 phases, leftovers), `${CLAUDE_PLUGIN_ROOT}/skills/devflow-init/scripts/check-page-coverage.sh` (UI), `${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`sync`), `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh` |
| Executes | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-setup/SKILL.md` (Step 3 context generation) |
| Reads (conditional) | `references/anti-patterns.md` (when unsure / retry) |
| Writes | `<project-slug>/` technology scaffold (optional: Nx, Angular, Next.js, Flutter, NestJS), `.gitignore`, `README.md`, `@devflow/config.md`, `AGENTS.md`, `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`), `DESIGN.md`, `PRODUCT.md`, `devflow/design/ui-guidelines.md` (+ `apps/<app>.md`), `devflow/design/pages.md` (UI), `devflow/context/{registry,constitution,product}.md` |
| Writes | `devflow/adr/ADR-001-initial-architecture.md`, `devflow/adr/README.md`, `devflow/plans/project-blueprint.md`, `devflow/features/[NNN]_[feature-name]/task.md` (`001..NNN`), `devflow/**/README.md`, `.devflow-state.json` |
| Next step | `devflow.plan` (resolves `001_<first-feature>`) |
