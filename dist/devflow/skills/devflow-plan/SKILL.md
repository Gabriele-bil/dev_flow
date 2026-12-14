---
name: plan
description: Transforms DevFlow task into file-oriented implementation plan or revises an existing plan from review findings (--revise). Use when user runs devflow.plan, creates plan.md, or revises a plan after review.
argument-hint: "[optional-task-path] [--revise <findings>]"
disable-model-invocation: true
effort: high
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.plan

## Quick Start

Run `/devflow:plan [optional task path] [--revise <findings>]`. No path → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask; never highest `NNN`); writes or revises `plan.md` in same feature dir.

## Purpose

Turn structured task into file-oriented implementation plan for `devflow.implement`. Second DevFlow step.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **reuse-first** — check `devflow/context/registry.md` + shared folders before planning new components; reuse/extend over duplicate
- **Planning discipline** — read-only until `plan.md` saved; deliverable `plan.md` (+ `data-model.md` when triggered)
- **Vertical slicing** — mandatory >5 files (≥2 slices, `(deps: ...)` per `assets/plan-template.md`); optional ≤5. Keep original Use Case/subtask wording in **Traceability**
- **Dependency ordering** — bottom-up per `devflow/context/constitution.md` + `steps/plan.md`; lock shared contracts first, parallelize leaf work. Full rules: `references/planning-rules.md`

## When to read what

| Situation | Read |
| --- | --- |
| `--revise <findings>`, or `.devflow-run.json` exists (run mode) | `references/revise-and-run-mode.md` |
| Monorepo (`**App:**`), `handoff.md` unconsumed, data-model trigger (4c), profile `thorough` (4d+ alternative drafts), UI files (4e), profile `standard`/`thorough` (4f) | `references/conditional-steps.md` → matching section |
| Step 4/4b rule details | `references/planning-rules.md` |

## When NOT to Use

- No `task.md` for the feature — run `devflow.task` first
- `task.md` still `draft` with unresolved questions — finalize task first
- `plan.md` already `ready` and no task subtasks changed — re-run only with `--revise` or if plan needs updating

## Input contract

Verify before proceeding:

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] `task.md` exists at `devflow/features/[NNN]_[feature-name]/task.md`
- [ ] `task.md` has non-empty goal section (`## Goal & Value` or `## Summary`) and functional requirements (`## Use Cases & Scenarios` or `## Subtasks`)
- [ ] `task.md` Status is `draft` (or legacy `clarified`) with no `[NEEDS CLARIFICATION: ...]` markers — markers left → stop, route back to `devflow.task`

Any item fails → stop, report which check failed, do not write `plan.md`. Resolved feature past `ready` without `--revise` → stop, report status (`--revise` → `references/revise-and-run-mode.md`).

## Workflow

### Step 0 - Resolve adapter + app

Resolve adapter, adapter root, app dir per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (monorepo `**App:**` rules: `references/conditional-steps.md`). Read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (technology skills, MCP) + `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/plan.md` (extra sections, dependency ordering, localization).

### Step 0b - Constitution Gate

Read `devflow/context/constitution.md` in full; evaluate every `MUST`/`MUST NOT` rule per `references/constitution-gate.md` (Critical → stop before Step 1; Required → Open questions, stop before Step 5; never bypassed).

### Step 1 - Read docs

Unconsumed `handoff.md` → read first (`references/conditional-steps.md` → **Session handoff entry**). Always read:

- `devflow/context/constitution.md`, `devflow/context/registry.md`
- `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md` if present) — boundaries, module deps, integrations
- `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` (clean code, SOLID)
- `devflow/adr/` (if present) — `devflow/adr/README.md` first (index-first), open referenced ADRs

Then load each `${CLAUDE_PLUGIN_ROOT}/adapters/.../SKILL.md` from active `ADAPTER.md` **Technology skills** table whose trigger matches (DB, UI, forms, etc.).

**Exploration:** structural questions (who calls X, where is Y, blast radius, prior art, cascades) → index-first per `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`: one semantic query when code-index MCP available; trust results, no re-grep. No index and more than a couple of lookups → one delegated read-only subagent returning a ≤ 60-line map (`token-economy.md` → Delegated exploration); open only the lines it names.

### Step 2 - MCP usage

Follow **MCP** section of active `ADAPTER.md`.

### Step 3 - Reuse audit (mandatory)

1. Read `devflow/context/registry.md` in full — note every relevant shared component, widget, utility, pattern.
2. Scan shared folder (`lib/shared/`, `src/shared/`, `components/shared/`) — list components covering any UI need.
3. Per candidate: reuse as-is / extend / parameterise / create new → record under **Architecture decisions**.
4. New generic UI pattern → list under its shared path in **File List** from start.
5. **AI playbook (ADR 0036):** `devflow/playbook.md` exists → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" query --paths <target folders> --step plan --max 5 --feature [NNN]`; add active rules to **Architecture decisions** (cite `[playbook:AP-NNN]`).

> **Rule:** New component only when no shared one covers ≥70% of need; extend first.

### Step 4 - Analysis

- `UC-N` in `task.md` → new files vs existing changes
- BDD `AC-N (UC-N)`: Given → setup/contracts, When → handlers/controllers, Then → UI updates/assertions
- Async states: loading skeletons, disabled inputs (anti-double-submit), error boundaries → planned files
- Read vs Write isolation: query/view components planned apart from mutation handlers
- Seed **Risks and mitigations** from `task.md` `## Assumptions & Risks` (concrete boundary checks)
- Applicable adapter `steps/plan.md` bullets; edge cases, error states, DB/external edits
- ADR alignment vs `devflow/adr/` + `ARCHITECTURE.md` boundaries; record `## Architecture impact` (`none` or affected sections)
- Trade-offs, prior art & cascades, live-state/release compatibility, overlapping work → `references/planning-rules.md` → **Step 4**

### Step 4b - Dependency pass & Contracts First

Verify **File list** order per Dependency ordering. Contracts/migrations in first blocking slice (`deps: none`); `## Test plan` covers every active AC; every entry maps to Traceability + carries 4-part brief (`Change`, `Contract`, `Test`, `Out of scope`). Full rules: `references/planning-rules.md` → **Step 4b**.

### Step 4c - Data model (conditional)

Migration/DTO/domain model/schema/new entity in File List → `references/conditional-steps.md` → **Step 4c**.

### Step 4d - Complexity score

Score per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`: 5 signals (files touched, task type, judgment, cross-component surface, novelty), each 0–4, sum 0–20 → `0–6 quick`, `7–13 standard`, `14–20 thorough`. Floor: auth/payments/security boundaries/migrations/user-input handling → min `standard`. Record in `plan.md` frontmatter `**Complexity:** N (profile)` (read by `devflow.beautify`, `devflow.test`, `devflow.ship`). Profile `thorough` → two alternative drafts before 4e/4f: `references/conditional-steps.md` → **Step 4d+**.

### Step 4e - Design system (conditional)

UI files (`angular`, `nextjs`, `flutter`) → `references/conditional-steps.md` → **Step 4e** (stops if `DESIGN.md`/ui-guidelines missing). Backend-only → skip.

### Step 4f - Lead review (conditional)

Profile `standard`/`thorough`, interactive → dispatch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` with draft in `<draft_plan>` per `references/conditional-steps.md` → **Step 4f**. `quick` or run mode → skip.

### Step 5 - Write plan file

Create `devflow/features/[NNN]_[feature-name]/plan.md` from `assets/plan-template.md` (`--revise` → amend per `references/revise-and-run-mode.md`). Then:

1. `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-plan/scripts/check-plan.sh" "devflow/features/[NNN]_[feature-name]/plan.md"` (`[route: light]` without full brief fails → complete it or `--fix` routes `mid`)
2. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [NNN]` (exit 2 blocks `ready`)
3. Record `**Parallel waves:**` under `## Architecture decisions` from `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN]`
4. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [NNN]`

Header: `**App:**` verbatim from `task.md` when present (else omit line); `**Verified at:** <short-sha> (<YYYY-MM-DD>)[, dirty tree]` from `git rev-parse --short HEAD` (`, dirty tree` when `git status --porcelain` non-empty outside `devflow/`).

Format: adapter sections follow adapter plan step layout exactly; English; caveman-compress. Antigravity interactive: optionally mirror summary via `ArtifactMetadata` (`UserFacing: true`, `RequestFeedback: true`) for `/artifact` review.

### Step 5b - Consistency check (optional)

Read-only cross-check of `task.md` + `plan.md` + `devflow/context/constitution.md` + ADRs per `references/consistency-check.md`; log `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" gate [NNN] --gate consistency --verdict pass|fail --findings <N>`. Interactive: ask `Run consistency check before implement? (Recommended for standard/thorough)` — yes → run, report; Critical/Required → fix `plan.md` (or `task.md`), re-run failing passes. Run mode: always run (`references/revise-and-run-mode.md`).

### Step 6 - Notify user

Every item the plan deliberately leaves out (out of scope, waiting on a dependency, not doable now) → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/follow-ups.sh" add --from plan --feature [NNN]_[feature-name] --title … --what … --why … --deferred <out-of-scope|missing-dependency|impossible>` (ADR 0049) — never only in the chat.

Unless `## Sessions` `handoff` is `off`/`pressure`: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.plan --next devflow.implement --reason planned-boundary --body -` (`${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md`). Respond per `assets/notify-template.md` (`/devflow:implement`, `/clear` per `suggest_clear` — default `heavy` recommends `/clear` here).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Open questions with Status `ready` | Leave open; escalate to user; never guess |
| Architecture decisions made during implement | All decisions in `plan.md` before implement |
| No implementation checkpoints on long plans | ≥2 checkpoints for plans >5 files |

Full catalog — read when unsure, or before retrying after failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` |
| Reads (adapter) | `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` + `steps/plan.md`; technology skills per ADAPTER table |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md` (4d), `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` (Step 1) |
| Reads (conditional) | `references/planning-rules.md` (4/4b), `references/constitution-gate.md` (0b), `references/conditional-steps.md` (monorepo, handoff, 4c/4e/4f), `references/revise-and-run-mode.md` (`--revise`, run mode), `references/consistency-check.md` (5b), `references/anti-patterns.md`; `assets/data-model-template.md` (4c), `assets/notify-template.md` (6) |
| Reads (conditional) | `${CLAUDE_PLUGIN_ROOT}/references/lead-review.md`, `${CLAUDE_PLUGIN_ROOT}/references/untrusted-content.md` (4f); `${CLAUDE_PLUGIN_ROOT}/references/model-selection.md` (`[route:]`); `${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md`; `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`; `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (4e) |
| Reads (conditional) | `ARCHITECTURE.md`, `<app>/ARCHITECTURE.md`; `devflow/adr/`; `devflow/playbook.md`; `.devflow-run.json` (existence); `DESIGN.md`, `<app>/DESIGN.md`, `devflow/design/ui-guidelines.md` / `apps/<app>.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-plan/scripts/check-plan.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `set`, `lint`, `waves`, `gate`, `sync`, `handoff`), `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh` (`query`, if playbook exists) |
| Writes | `devflow/features/[NNN]_[feature-name]/plan.md`, `.devflow-state.json` (merge), `handoff.md` (boundary) |
| Writes (conditional) | `data-model.md` (4c); `plan.md` `## Decision flags` (run mode) |
| Dispatches (conditional) | `plan-reviewer` (`${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md`), `finding-validator` (`${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md`) — 4f, `standard`/`thorough`, interactive only |
| Next step | `devflow.implement` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
