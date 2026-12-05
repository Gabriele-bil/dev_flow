---
name: discover
description: "Guides architectural discovery for greenfield applications or complex features, compares technical options, and records or supersedes ADRs (`--supersede ADR-NNN`). Use when exploring architecture choices, evaluating trade-offs, contradicting an accepted ADR, or before devflow.setup or devflow.task."
argument-hint: "[--app <name>] [--feature <slug>] [--supersede ADR-NNN] [topic-or-scope]"
effort: high
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.discover

**Arguments:** `$ARGUMENTS` — empty → ask the user which architectural choice or feature to explore.

## Purpose

Interactive architectural discovery for greenfield applications or complex features. Analyzes problems across six architectural axes, asks targeted context questions, compares technical options, and records decisions in `devflow/adr/ADR-NNN-[title].md`.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Architecture already decided and documented in `devflow/context/constitution.md` or existing ADR — go to `devflow.task` or `devflow.plan`
- Feature is small or standard extension following established codebase patterns without architectural unknowns — go to `devflow.task`
- Fixing a bug or regression in existing code — use `devflow.backprop` or `devflow.hotfix`
- Task is written and needs clarification on user requirements, not architecture — use `devflow.task` (Step 4 clarification)

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` absent (greenfield) OR has `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] Free text argument, user prompt, or attached file provides topic or scope to explore
- [ ] Monorepo: if `devflow/config.md` declares `## Apps`, target app resolved (`--app <name>` or asked)
- [ ] Project directory accessible to inspect existing code (for feature mode) or write `devflow/adr/`

## Workflow

### Step 1 — Detect discovery mode

1. Check project root and flags:
   - `--supersede ADR-NNN`: locate `devflow/adr/ADR-NNN-*.md` (stop if missing), read its Context and Decision Outcome to capture what changed, and preserve `NNN` to mark superseded in Step 6.
   - No `devflow/context/constitution.md` / `devflow/context/product.md`, or user prompt indicates new project ("create app", "new project", "choose stack") → **Greenfield App Mode**.
   - `devflow/context/constitution.md` or `devflow/context/product.md` exists, or `--feature <slug>` / `--supersede` passed → **Feature Architecture Mode**.
2. Monorepo check: read `@devflow/config.md`. If `## Apps` table present:
   - Validate `--app <name>` against table or prompt user with `AskUserQuestion`.
   - Scope architecture analysis to resolved app.

### Step 2 — Multi-axis problem analysis

Analyze the problem across six core architectural axes defined in `${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`:

1. **Scope & Boundaries:** Core problem, primary actors, key user flows, edge cases, out-of-scope boundaries.
2. **Scale & Performance:** Concurrency, throughput, read/write ratio, latency budgets, real-time vs batch.
3. **Data & Consistency:** Entity relationships, persistence engine, ACID vs eventual consistency, state ownership.
4. **Integration Surface:** Touched services/modules, external APIs, protocols, breaking changes, blast radius.
5. **Security & Resilience:** Auth/authz, tenant isolation, failure modes, retries, fallback strategy.
6. **Operations & DX:** Team familiarity, operational burden, local development ergonomics, observability.

Read existing project context (`devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, adapter rules) and inspect code modules to identify established patterns and high-ambiguity axes.

### Step 3 — Interactive context-gathering Q&A loop

Formulate prioritized, high-impact questions targeting the most critical or ambiguous axes identified in Step 2:

1. Cap question queue at **≤5 questions** — keep only high-impact architectural forks.
2. Ask with `AskUserQuestion` — independent axes batched in one call (1–4), an axis that depends on an earlier answer after it:
   - State the architectural axis and concrete operational consequence.
   - Provide a **recommended answer** with concise technical rationale.
   - Offer bounded, distinct multiple-choice options when possible.
3. Synthesize user answers into confirmed **Decision Drivers & Constraints** (preserving user-stated constraints vs inferred assumptions) before drafting options.

### Step 4 — Formulate 2–3 architectural options

Generate 2–3 distinct, viable options grounded in confirmed decision drivers (no strawman options) using `references/option-comparison.md` (concrete mechanisms, technologies, 4-axis trade-off matrix, Pros/Cons/Real Ceiling).

### Step 5 — Interactive architecture selection

1. Present comparative options and trade-off matrix to user.
2. Recommend best option with concise technical rationale grounded in confirmed decision drivers.
3. Ask user to choose or adjust using `AskUserQuestion` tool (or chat prompt).
4. If minor sub-decisions remain (e.g. storage engine, auth provider), resolve with maximum 2 concise follow-up questions.
5. Confirm agreed architectural direction before writing files.

### Step 6 — Write Architecture Decision Record (ADR)

1. Determine ADR number (`MMM`): run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh" devflow/adr` (`001` if empty, else `max + 1` zero-padded).
2. Create directory `devflow/adr/` if missing.
3. Choose template by scope:
   - **Feature Architecture** → `assets/adr-template-lite.md`
   - **Greenfield System Architecture / Major Refactor** → `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md`
4. Write `devflow/adr/ADR-[MMM]-[title-slug].md` with YAML frontmatter (`summary`, `read_when`, `updated`, `owner: devflow`), backlink `> Index: [adr/README.md](README.md)`, and **`**Status:** Proposed`** initially (`**Supersedes:** ADR-NNN` when `--supersede ADR-NNN`, else `—`).
5. Lifecycle transition:
   - **Interactive:** ask user with `AskUserQuestion` to confirm adopting `ADR-MMM` now. On explicit confirmation, set `**Status:** Accepted`; if deferred, keep `**Status:** Proposed`.
   - **Run mode (`.devflow-run.json` present):** keep `**Status:** Proposed` and record a `## Decision flags` entry (`Proposed ADR-MMM awaiting human review`).
6. On `--supersede ADR-NNN`: update `devflow/adr/ADR-NNN-*.md` `**Status:**` to `Superseded by ADR-MMM` (with clickable/relative reference if needed).
7. Refresh `devflow/adr/README.md` index via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh" devflow/adr`.
8. **Architecture sync (conditional):** when `Status` is `Accepted` and `Scope` is Greenfield System Architecture, Major Refactor, or introduces/changes module boundaries or external integrations, update root `ARCHITECTURE.md` (and affected `<app>/ARCHITECTURE.md`), refresh `**Verified at:** <short-sha> (<YYYY-MM-DD>)`, and validate via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh" ARCHITECTURE.md [<app>/ARCHITECTURE.md]`.

### Step 7 — Pipeline handoff

- **Greenfield App Mode:**
  - If chosen stack matches an adapter (Angular, Flutter, Next.js, NestJS), instruct user:
    "Baseline architecture recorded in `devflow/adr/ADR-[NNN]-[title-slug].md`. Run `/devflow:setup` to initialize project context and adapters."
- **Feature Architecture Mode:**
  - Instruct user:
    "Feature architecture recorded in `devflow/adr/ADR-[NNN]-[title-slug].md`. Run `/devflow:task [feature idea]` (referencing this ADR) to start implementation pipeline."

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Leaving ADR in draft without user decision | Unresolved decisions stall downstream pipeline | Run interactive Q&A loop to reach explicit Accepted status |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `ARCHITECTURE.md`, `devflow/config.md`, existing code modules |
| Reads (references) | `${CLAUDE_PLUGIN_ROOT}/references/discovery-axes.md`, `references/option-comparison.md`, `${CLAUDE_PLUGIN_ROOT}/assets/adr-template.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/next-adr-number.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/validate-mermaid.sh` |
| Reads (conditional) | `assets/adr-template-lite.md` (`Scope: Feature Architecture`); `devflow/adr/ADR-NNN-*.md` (`--supersede`); `.devflow-run.json`; `references/anti-patterns.md` (when unsure / retry) |
| Writes | `devflow/adr/ADR-[MMM]-[title-slug].md` (`Proposed`, or `Accepted` after confirmation), `devflow/adr/ADR-[NNN]-*.md` (`--supersede` → `Superseded by ADR-MMM`), `devflow/adr/README.md`, `ARCHITECTURE.md` / `<app>/ARCHITECTURE.md` (Accepted Greenfield/Major Refactor ADRs) |
| Leads to | `devflow.setup` (greenfield app) or `devflow.task` (feature) |
