# Multi-Phase Interview Protocol (`devflow.init`)

Used by `devflow.init` Step 1 — structured elicitation protocol to capture product scope, workspace topology, stack choices, architecture decisions, scaffolding mode, and engineering conventions before touching the filesystem.

Order: Pre-flight → Phase A (product) → **Phase A2 (UI page inventory, `references/pages-inventory.md`; UI adapters only — right after Phase A when the brief fixes the stack, else after QB.2)** → Phase B (topology + stack) → **Phase B2 (architecture interview, `references/architecture-interview.md`)** → Phase C (conventions).

---

## Elicitation Rules

1. **Batch independent questions, chain dependent ones:** questions whose answers do not change each other go in one `AskUserQuestion` / `ask_question` call (1–4 per call — one round-trip instead of four). A question whose options depend on an earlier answer waits for that answer.
2. **Bounded options with recommendation first:** Offer 2–4 distinct options per question. Prefix the first option with `(Recommended)` followed by a 1-sentence technical rationale grounded in the user's brief.
3. **Adaptive skipping:** If `$ARGUMENTS` or an attached brief already specifies an answer unambiguously (e.g., "Build a Next.js + NestJS Nx monorepo for a clinic booking SaaS"), confirm the extracted parameters in a compact summary and ask only the remaining unresolved questions.
4. **Incremental persistence:** After completing Phase A, each Phase A2 batch, Phase B, Phase B2 and Phase C, persist collected answers into `<project-root>/.devflow-init-answers.tmp` (deleted at Step 5 completion and ignored by `.gitignore`) so an interrupted session can resume without re-asking completed phases.

---

## Pre-Flight Questions (Step 0)

### Q0.1 — Target Directory
- **Question:** Where should the project be initialized?
- **Options:**
  - `(Recommended) Create new folder ./<project-slug>/` — isolates the new git repository and workspace cleanly from parent files
  - `Initialize in current working directory (.)` — use when already inside the dedicated empty repository folder

### Q0.2 — Technology File Scaffolding Mode
- **Question:** Should `devflow.init` scaffold live technology project files and install stack packages in addition to DevFlow specs?
- **Options:**
  - `(Recommended) Full Bootstrap (Tech Stack + DevFlow Context + All Tasks)` — runs `@latest` stack CLI generators (Nx, Angular, Next.js, Flutter, NestJS), creates architectural layer folders/barrels, and installs adapter dependencies
  - `DevFlow Specs & Context Only` — creates `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md`, `ADR-001`, `project-blueprint.md`, and all `task.md` files without running stack CLI generators

---

## Phase A — Product & Scope Discovery

Goal: extract complete functional inventory and actors to drive `devflow/context/product.md` and `001..NNN` task decomposition.

### QA.1 — Project Identity & Core Domain
- Collect or confirm `project-name` (`kebab-case` slug, e.g. `acme-commerce`), `product-domain` (1-2 sentences), and `primary-outcome` (measurable user/business value).

### QA.2 — Target Personas & External Actors
- **Question:** Who are the primary user personas and external actors interacting with the system?
- **Rule:** Must be real human roles (e.g., `Customer`, `Store Admin`, `Dispatcher`) or external systems (`Stripe Webhook`, `OAuth Provider`) — never technical roles (`Frontend Developer`, `Database`).
- Offer 2–4 domain-tailored persona sets via `AskUserQuestion` / `ask_question` based on the project brief.

### QA.3 — Feature Inventory (Core + Secondary + Admin/Ops Flows)
- Present a proposed list of 4–10 vertical product features inferred from the brief and ask the user to confirm, add, or trim features.
- Ensure coverage of:
  1. Foundation / authentication / tenant or user onboarding
  2. Primary read/discovery flows (lists, dashboards, search, detail views)
  3. Primary write/mutation flows (creation, booking, checkout, state transitions)
  4. Secondary management, notifications, or settings flows

### QA.4 — Async, Offline & Edge Expectations
- **Question:** What are the primary UX, async, and resilience expectations across user flows?
- **Options:**
  - `(Recommended) Standard Web/Mobile Async` — skeleton loading states, disabled submit controls during in-flight mutations, inline retry on error, and explicit empty-state fallbacks
  - `Optimistic UI + Real-time Streams` — instant local state updates with rollback on failure plus live WebSocket/Supabase/SSE subscriptions
  - `Offline-First + Background Sync` — local cache persistence with queued mutation replay when connectivity returns

### QA.5 — Brand Direction & Visual Tone (D14 — UI projects/apps only)
- **Question:** What brand voice and visual tone best represent this product (`DESIGN.md` / `PRODUCT.md` seed)?
- **Options:**
  - `(Recommended) Clean Editorial / Focused` — restrained palette, clear hierarchy, high scannability for everyday task completion
  - `Crisp Technical / Dense` — compact spacing, tabular precision, high information density for power users
  - `Warm & Approachable` — softer surfaces, friendly copy tone, welcoming onboarding
  - `Bold & Expressive` — distinctive brand accent, high contrast display typography
- Optionally capture preferred primary hex accent or `default`; stored for DevFlow fallback `DESIGN.md` when `impeccable document` has no code to scan yet.

### QA.6 — UI Page Inventory (Phase A2 — UI apps only)
- Run `references/pages-inventory.md`: Round 1 confirms the derived page/screen list (add, remove, rename until confirmed); Round 2 confirms, per page, pre-filled **information** (sections, fields, lists, metrics, loading/empty/error states) and **actions** (CTAs, forms + validation, navigations, filters, mutations, permissions per persona). Result → `devflow/design/pages.md`; feeds AR.4 routing and Step 4 `UC-*` / `AC-*`.

---

## Phase B — Architecture, Workspace Topology & Technology Stack

Goal: resolve single-app vs monorepo/Nx topology, stack adapters per app, and the 6 architectural discovery axes (`@devflow/references/discovery-axes.md`).

### QB.1 — Workspace Topology
- **Question:** What workspace structure fits this project?
- **Options:**
  - `(Recommended when 1 deployable) Single-App Repository` — single application at repository root with direct adapter commands
  - `(Recommended when web + API or multi-client) Nx Integrated/Package-Based Monorepo` — `nx.json` workspace orchestrating multiple apps (`apps/<name>/`) and shared libraries (`libs/` or `packages/`) with task caching and dependency graph boundaries
  - `Standard Multi-App Monorepo (pnpm workspaces / multi-folder)` — explicit `apps/<name>/` directories registered in `@devflow/config.md` without Nx orchestration

### QB.2 — Technology Stack Selection (Asked once for single-app; once per declared app in Monorepo/Nx)
- **Question:** Which technology stack adapter should power `<app-name>`?
- **Options:**
  - `Next.js (nextjs)` — App Router, React Server Components, Server Actions, Zustand, Tailwind CSS + shadcn/ui, Jest + RTL + Playwright
  - `Angular (angular)` — Standalone components, Signals + NgRx Signal Store, Tailwind CSS, Transloco, Vitest + Playwright
  - `Flutter (flutter)` — Flutter (latest stable), `material_ui`, Riverpod 3 codegen + Hooks, freezed/json_serializable, slang i18n, Supabase/REST, widget + integration_test/Maestro
  - `NestJS (nestjs)` — Modular DI architecture, TypeORM/PostgreSQL, class-validator + Swagger OpenAPI, Passport JWT, Jest + Supertest
  - `three.js (threejs)` — Standalone 3D web app on Vite + TypeScript, `vanilla` or React Three Fiber variant, WebGL default (WebGPU + TSL by plan), Zustand, Rapier physics on demand, Vitest + Playwright screenshots. three.js inside a Next.js or Angular app → pick that adapter (it loads `common-threejs`)

*(Note: In Monorepo/Nx mode, loop to collect each app's `kebab-case` name, relative path e.g. `apps/web/`, `apps/api/`, `apps/mobile/`, and adapter. Require ≥2 apps for monorepo mode.)*

### QB.3 — Architecture interview (Phase B2)

Data/DB, auth, state, routing, module boundaries and non-functional drivers (incl. Sentry) are no longer a single question: run AR.1–AR.6 from `references/architecture-interview.md` (2–4 options per item, `(Recommended)` = adapter baseline, real trade-offs), then propagate per its §4 into `ADR-001`, `ARCHITECTURE.md` and `devflow/context/constitution.md`.

---

## Phase C — Engineering Conventions, Quality Gates & Run Mode Defaults

Goal: lock in `devflow/context/constitution.md` rules, `devflow/context/registry.md` baseline patterns, test thresholds, and optional MCP client output.

### QC.1 — Architectural Layering & Import Discipline
- **Derived from AR.1:** pre-fill layer order + import rule from the AR.1 choice and show them for confirmation; ask the options below only when AR.1 was `Custom` / off-baseline or the user rejects the pre-fill.
- **Question:** Confirm architectural layering and import boundary convention for the selected stack(s):
- **Options:**
  - `(Recommended) Adapter Standard Clean Layering` — uses DevFlow adapter defaults (`domain → data → riverpod → ui` for Flutter; `core → shared → pages` for Angular; `app → components → lib → actions` for Next.js; `modules → controllers → services → entities/repositories` for NestJS) with strict barrel exports (`index.ts` / `public-api.ts`; Flutter per-folder `_[folder_name].dart` — `_domain.dart`, `_data.dart`, `_providers.dart`, `_pages.dart`, `_widgets.dart`)
  - `Custom Layer Order` — user specifies custom directory names and dependency flow

### QC.2 — Verification & Test Coverage Threshold
- **Question:** What automated test and verification threshold should `devflow.test` and `devflow.ship` enforce?
- **Options:**
  - `(Recommended) Standard Gate (80% unit coverage + per-AC runtime/E2E verification)` — happy path + ≥1 error path per public surface
  - `Strict Thorough Gate (90% coverage + mandatory Playwright/Maestro E2E + opus ship reviewers)` — recommended for fintech, healthcare, or multi-tenant auth systems
  - `Quick MVP Gate (70% coverage + core AC verification)` — fast iteration for internal prototypes
- **Destination:** render the choice as a `Test gate: <Standard|Strict|Quick> — coverage <N>%` bullet in the constitution `key-decisions` placeholder (per app in monorepo). `devflow.test` Step 2b uses this coverage number over the adapter `test-coverage-threshold`; depth (E2E, reviewers) still follows the per-feature `**Complexity:**` profile.

### QC.3 — MCP Client Configuration (Asked if `--mcp` passed or user opts in)
- **Question:** Which AI coding host should receive generated MCP configuration?
- **Options:**
  - `(Recommended) All detected / Project-local (.mcp.json for Claude Code + Antigravity snippet)`
  - `Claude Code (.mcp.json)`
  - `Antigravity (~/.gemini/config/mcp_config.json snippet)`
  - `Skip MCP config generation`

### QC.4 — UI Component Library (D14 — per UI app: Angular, Next.js, Flutter; skip NestJS)
- Ask once per declared UI app after its adapter is resolved:
  - **Next.js (`nextjs`):** `(Recommended) shadcn/ui + Tailwind CSS` | `MUI / Chakra UI` | `Headless / Custom Tailwind`
  - **Angular (`angular`):** `(Recommended) Angular Material + CDK` | `PrimeNG` | `Angular ARIA + Custom CSS`
  - **Flutter (`flutter`):** `(Recommended) Material 3 ThemeData (material_ui)` | `Cupertino / Adaptive (cupertino_ui)` | `Custom Design System Theme`
- Recorded in `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) and `DESIGN.md` (`owner: devflow`).
