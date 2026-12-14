---
name: blueprint
description: Transforms large objective into multi-PR blueprint with dependency graph and parallel-step detection. Use when feature requires 3+ PRs, spans sessions, or needs parallel workstreams.
argument-hint: "[objective or path-to-brief]"
effort: high
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.blueprint

## Quick Start

Run `/devflow:blueprint [objective or path to brief]`.

- If an argument is passed and it is a file path, read it as the objective brief
- If free text is passed, use it as the objective
- If no argument is passed, ask the user for the objective before proceeding
- Produce `devflow/plans/[slug]-blueprint.md` in the project root

## Purpose

Transform a large objective into a multi-PR blueprint. Output: dependency graph, parallel-step map, self-contained context brief per step, adversarial review gate. Complementary to `devflow.plan` (single-feature); replaces nothing.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **self-contained briefs** — every step contains enough context for a fresh agent with zero prior-session knowledge
- **explicit dependencies** — steps list their blockers; no implicit ordering
- **adversarial gate** — `plan-reviewer` (Opus) critiques the draft before it is finalised
- **parallel-first** — steps with no shared file or output dependencies are flagged as parallelizable

## When NOT to Use

- Objective fits a single PR or a single `devflow.plan` — use `devflow.task` + `devflow.plan` instead
- A blueprint already exists for this objective with status `approved` and no scope has changed
- Objective is still brainstorm-level with no concrete scope — run `devflow.brainstorm` first

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing or `< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] Objective is concrete enough to decompose into steps (not vague like "improve performance")
- [ ] `devflow/context/constitution.md` and `devflow/context/product.md` are readable (or at least one of them)

If objective is too vague → stop, ask one clarifying question, wait for answer.

## Workflow

### Step 1 — Read project context

Read in order:

| Source | Role |
| -------- | ------ |
| `devflow/context/product.md` | Domain, actors, implemented vs planned features |
| `devflow/context/constitution.md` | Stack, layering rules, conventions |
| `devflow/context/registry.md` | Shared patterns, existing modules |
| `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`) | System/app boundaries, data flow, integration points (if present) |
| `.devflow-state.json` (if present) | Current pipeline state, feature numbering |

### Step 2 — Decompose into steps

Break the objective into concrete, independently-mergeable steps (PRs or sessions). Each step must:

- Produce a testable, merge-ready increment (no half-baked states)
- Own a clearly bounded set of files
- Have a title of the form: `[NNN] Title` (three-digit prefix, sequential)

Rules:

- Minimum granularity: one logical unit of work (not one file)
- Maximum granularity: one PR reviewable in < 2 hours
- **Contracts first:** shared contracts (data shapes, DB schemas, exported API interfaces shared by ≥2 steps) get their own dedicated blocking step before any consumer step; nobody copies another lane's contract
- **Lane ownership:** assign each step a named **Lane** (`lane: <name>`) owning a bounded set of directories/files; concurrent steps must never own overlapping directories
- A step that only changes tests or docs is valid; name it explicitly as such

### Step 3 — Build dependency graph

Build the DAG and verify zero cycles per `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md`. For each step, list explicit **blockers** (`[NNN]` IDs) from:

- Shared files that would conflict if edited concurrently
- Logical output dependencies (e.g. step creates a type consumed by another)
- Migration / schema changes that must precede application code

Express dependencies as a table (`assets/blueprint-template.md`) and ASCII graph. After writing the blueprint, validate it deterministically with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh" "devflow/plans/[slug]-blueprint.md"`.

### Step 4 — Detect parallelizable steps

Apply `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md` (`parallel-safe` when blockers are merged/empty, zero overlapping files, zero shared-contract changes). Mark `[parallel-safe]` in the step list and summarize in **Parallel workstreams**.

### Step 5 — Write context briefs

For **each step**, produce a self-contained context brief with:

| Field | Content |
| ------- | --------- |
| **Objective** | One sentence: what this step achieves |
| **Why now** | Why this step comes before/after its neighbors |
| **State of codebase at start** | What already exists (from prior steps + current baseline); enough for a fresh agent |
| **Lane & Owned paths** | Named lane + directory/file globs this step owns; `Out of scope:` paths forbidden to touch |
| **Files to touch** | Paths with `create` / `modify` / `delete` labels |
| **Acceptance criteria** | 2-5 observable, falsifiable conditions + exact verification command |
| **Blockers** | Step IDs that must be merged first (empty = none) |
| **Parallel-safe & Route** | `yes` / `no` + brief reason · `[route: light \| mid \| strong]` |

The brief must be self-contained: a new agent handed only this section and the project codebase must be able to execute the step without reading prior steps.

### Step 6 — Adversarial review gate

Before writing the final file, dispatch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` (Claude Code: Agent, `subagent_type: "devflow:plan-reviewer"`, `model: opus`; Antigravity: `invoke_subagent`, subagent `plan-reviewer`, `Model: 'pro'`) with the **full draft blueprint** inline in `<draft_plan>` (`${CLAUDE_PLUGIN_ROOT}/references/untrusted-content.md`) and mode `blueprint`. It critiques dependencies, parallelization, brief completeness, scope, sequencing and naming, and returns `PLAN REVIEW: LGTM | ISSUES` with critical / major / minor issues.

Then:

- **LGTM** → proceed to Step 7
- **Critical / major issues found** → fix them (update steps, dependencies, briefs) and re-run adversarial review
- **Minor issues only** → apply fixes inline, no re-run required; document fixes in the blueprint's `## Review notes` section

Maximum two adversarial review rounds. If critical issues persist after two rounds, stop and surface to the user.

**Host without subagents:** run the review inline by following `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` (mode `blueprint`, same axes and `PLAN REVIEW:` output) in a separate pass over the finished draft, and record `Mode: single context — reviewer not separated` under `## Review notes`.

### Step 7 — Write blueprint file

Create `devflow/plans/[slug]-blueprint.md` in the project root using the template in `assets/blueprint-template.md` (include YAML frontmatter + backlink) with `**Status:** approved` — only a blueprint that passed Step 6 is approved. Later edits to steps, dependencies or briefs: set `**Status:** draft`, re-run Step 6 on the edited blueprint, then set `approved` again; then refresh the index with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh" devflow/plans`.

`[slug]` = kebab-case summary of the objective (e.g. `auth-refactor`, `billing-v2`).

### Step 8 — Notify user

Respond using `assets/notify-template.md`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Edit steps after adversarial review without re-marking `draft` | Review gate bypassed. Mark `draft` → re-run adversarial → re-approve. |
| Mark all steps `parallel-safe: yes` by default | Concurrent edits → conflicts. Default `no`; prove `yes` only when no shared files. |
| Two parallel-safe steps touch the same file / graph is straight line / missing transitive edges | Concurrent edits, wrong ordering, missed parallelism. Default `parallel-safe: no`; include all transitive deps; review straight-line graphs for parallel workstreams. |
| Step title is a layer ("add tests") not outcome increment | Layer-shaped → big-bang delivery. Reframe as increments. |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `.devflow-state.json`, `${CLAUDE_PLUGIN_ROOT}/references/dependency-dag.md`, `assets/blueprint-template.md`, `assets/notify-template.md` |
| Reads (conditional) | `references/anti-patterns.md` (when unsure / retry) |
| Dispatches | `plan-reviewer`, mode `blueprint`, `model: opus` (adversarial review, Step 6) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/check-dag.sh` |
| Writes | `devflow/plans/[slug]-blueprint.md` |
| Next step | `devflow.plan` per step, in dependency order |
| Related skills | `devflow-plan` (per-step planning), `devflow-task` (single-feature scoping) |
