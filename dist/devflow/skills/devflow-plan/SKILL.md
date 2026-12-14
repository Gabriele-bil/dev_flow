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

Run `/devflow:plan [optional task path] [--revise <findings>]`. No path → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask); writes or revises `plan.md` in same feature dir.

## Purpose

Turn structured task into detailed implementation plan. Read required docs, output file-oriented plan for `devflow.implement`. Second DevFlow step.

## Planning rules

- **Planning discipline:** read-only until `plan.md` saved; deliverable `plan.md` (+ `data-model.md` when triggered).
- **Vertical slicing:** mandatory for plans >5 files (≥2 slices, `(deps: ...)` per `assets/plan-template.md`); optional ≤5 files. Keep original Use Case/subtask wording in **Traceability**.
- **Dependency ordering & parallelization:** bottom-up per `devflow/context/constitution.md` + `steps/plan.md`; lock shared contracts first, parallelize leaf work. Full rules: `references/planning-rules.md`.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **reuse-first** — always check `devflow/context/registry.md` and shared folders before planning new components; reuse or extend over duplicate

## When NOT to Use

- No `task.md` exists for the feature — run `devflow.task` first
- The `task.md` is still in `draft` status with unresolved questions — finalize the task first
- A `plan.md` already exists with status `ready` and no task subtasks have changed — re-run only with `--revise` or if the plan needs updating

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] `task.md` exists at `devflow/features/[NNN]_[feature-name]/task.md`
- [ ] `task.md` has non-empty goal section (`## Goal & Value` or `## Summary`) and functional requirements (`## Use Cases & Scenarios` or `## Subtasks`)
- [ ] `task.md` Status is `draft` (or legacy `clarified`) with no `[NEEDS CLARIFICATION: ...]` markers — markers left → stop, route back to `devflow.task` to resolve them

If any item fails → stop, report which check failed, do not write `plan.md`.

## Input

Path: `devflow/features/[NNN]_[feature-name]/task.md` — no arg → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask) (never highest `NNN`). Resolved feature past `ready` without `--revise` → stop, report status. With `--revise <findings>` (re-entry from `devflow.ship` or mid-implement reset): confirm reset with user, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan ready [NNN]` when `plan.md` Status ∈ `implemented | beautified | tested | shipped` (use `--force` if Status == `implementing`).

## Workflow

### Step 0 - Resolve adapter + app

1. Note `task.md`'s `**App:**` field if present (monorepo repos only).
2. Resolve adapter, adapter root, and app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`. `task.md` monorepo but missing `**App:**` → hard stop, ask user.
3. Read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core: technology skills, MCP) plus `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/plan.md` (plan extra sections, dependency ordering, localization).

### Step 0b - Constitution Gate

Read `devflow/context/constitution.md` in full and evaluate every `MUST`/`MUST NOT` rule per `references/constitution-gate.md` (Critical → stop before Step 1; Required → Open questions, stop before Step 5; never bypassed).

### Step 1 - Read docs

Always read:

- `devflow/context/constitution.md` (architecture rules, conventions, stack)
- `devflow/context/registry.md` (existing patterns and shared utilities)
- `ARCHITECTURE.md` (and `<app>/ARCHITECTURE.md` in monorepo, if present — boundaries, module dependencies, external integrations)
- `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` (clean code, SOLID rules)
- `devflow/adr/` (if present) — inspect `devflow/adr/README.md` first (index-first) and open referenced ADRs to ensure planned architecture respects accepted decisions

Then apply the **Technology skills** table in the active `ADAPTER.md`: load each listed `${CLAUDE_PLUGIN_ROOT}/adapters/.../SKILL.md` when its trigger matches the feature (DB, UI, forms, etc.).

**Session handoff entry (ADR 0031):** if `devflow/features/[NNN]_[feature-name]/handoff.md` exists with `**Consumed:** —`, read it first, load `## Read first` before other reads, honor `## Carry forward`, and run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`. On chat pause mid-step, follow `${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md` → **Boundary & user-pause protocol**.

**Exploration (planning research):** structural questions about existing code (who calls X, where is Y, blast radius) → index-first per `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`: one semantic query when code-index MCP available; trust results, no re-grep. grep/Read only for what index does not cover.

### Step 2 - MCP usage

Follow the **MCP** section of the active `ADAPTER.md` (tooling order and when to add optional servers).

### Step 3 - Reuse audit (mandatory before analysis)

Before planning any file:

1. **Read `devflow/context/registry.md`** in full — note every shared component, widget, utility, and pattern relevant to this feature.
2. **Scan the project's shared folder** (e.g. `lib/shared/`, `src/shared/`, `components/shared/`) — list components that partially or fully cover any UI need in this feature.
3. **Decide for each candidate:** reuse as-is / extend / parameterise / create new. Document the decision under **Architecture decisions** in `plan.md`.
4. **Plan new shared components:** if this feature introduces a UI pattern generic enough for reuse elsewhere, list it under its shared path in the **File List** from the start — not as an afterthought.
5. **Query AI playbook (ADR 0036):** if `devflow/playbook.md` exists, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" query --paths <target folders> --step plan --max 5 --feature [NNN]` and incorporate active rules into **Architecture decisions** (cite `[playbook:AP-NNN]`).

> **Rule:** New component only when no shared one covers ≥70% of the need; extend first.

### Step 4 - Analysis

Analyze:

- Which use cases (`UC-N`) in `task.md` require new files vs existing file changes
- BDD Gherkin scenarios (`AC-N (UC-N)`): map Given (setup/contracts), When (handlers/controllers), and Then (UI updates/assertions)
- Explicit async states: map loading skeletons, disabled inputs (anti-double-submit), and error boundaries to planned files
- Read vs Write isolation: preserve separation from `task.md` — plan query/view components independently from mutation handlers
- Seed **Risks and mitigations** table directly from `task.md` `## Assumptions & Risks` (convert into concrete boundary checks)
- Bullets in active adapter plan step file (`steps/plan.md`) applying to this feature (state, UI, DB, i18n, responsive layout)
- Edge cases, error states, and required DB/external-system edits
- Architectural trade-offs: state the concrete mechanism and strongest real limitation/trade-off for each decision (never empty boosters like `scalable` or `seamless`); when multiple viable designs exist, trigger `AskUserQuestion` checkpoint and recommend an external grilling skill (e.g. `/grill-me`, if installed) for deep review
- ADR alignment: verify architecture complies with decisions in `devflow/adr/` and declared module boundaries in `ARCHITECTURE.md`; record `## Architecture impact` (`none` or affected `ARCHITECTURE.md` sections)
- **Prior art & cascades:** prior art models shape, not content (check copied settings line-by-line; docs/ADRs outrank prior art); trace deleted symbols' last-users transitively (keep tests for surviving behavior); on renames/moves, grep docs, `AGENTS.md`, CI, build scripts, and config across all case/separator variants and list every hit
- **Live-state & release compatibility:** for staged migrations/backfills/swaps, walk every stop point (step, abort, timeout, re-run) and residual state; for separately deployed parts (BE/FE, callers, schema/code), prefer backward-compatible additions with old defaults or state release order in **Architecture decisions**
- **Overlapping work:** read-only check of open PRs (`gh pr list --search "<path>"` when `gh` available) and active branches touching planned paths; note overlaps in the entry (`references/anti-patterns.md` → **Planning Guardrails**)

### Step 4b - Dependency pass & Contracts First

Verify **File list** order per Dependency ordering. **Contracts First:** migrations and shared contracts (types, schemas, state interfaces shared by ≥2 slices or `[P]` files) MUST sit in the first blocking slice (`deps: none`) before consumers; shared components before consumers. Never copy contracts across parallel slices. Never plan or cite `task.md` rows marked `[wont]` or `[retired]`. **Entry `001` is never discovery work** (for `fix/` features, `001` is the fail-first regression test).

**Test plan & Testability contract (ADR 0033):** populate `## Test plan` covering every active AC from `task.md` (`[e2e]` ACs need an `e2e` row; `standard`: ≥1 primary-flow smoke E2E; `thorough`: 1 per UC). For `[e2e]`/`[api]` ACs, declare stable UI selectors (`data-testid` / accessible role+name / Flutter `Key`) and API contracts (`METHOD /route`, status codes) inside `Slice 1`.

**Scope fidelity & 4-Part Brief:** every **File List** entry must map to ≥1 **Traceability** row (no gold-plating, one concern per entry) and include the 4-part brief (`Change`, `Contract`, `Test`, `Out of scope`) per `assets/plan-template.md`. Optionally tag slices/entries with `[route: light|mid|strong]` per `${CLAUDE_PLUGIN_ROOT}/references/model-selection.md` (`light` requires a complete 4-part brief and exact test target). Run or resolve-check cheap read-only `Test` commands (~1–2 min, no shared writes) while planning and rescope pre-existing failures (`references/anti-patterns.md`).

### Step 4c - Data model extraction

**Trigger:** File List contains any of: migration file, DTO, domain model, schema file, new entity type.

If triggered:

1. Extract technology-agnostic entity definitions from `task.md`, architecture analysis, and any DB or schema notes accumulated in earlier steps.
2. Write `devflow/features/[NNN]_[feature-name]/data-model.md` per `assets/data-model-template.md` (format + rules: technology-agnostic, one row per domain concept).

If not triggered: skip.

### Step 4d - Complexity score

Score feature per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`: 5 signals (files touched, task type, judgment, cross-component surface, novelty), each 0–4, sum 0–20 → profile (`0–6 quick`, `7–13 standard`, `14–20 thorough`). Apply profile floor: auth/payments/security boundaries/migrations/user-input handling → minimum `standard`. Record in `plan.md` frontmatter: `**Complexity:** N (profile)`. Read by `devflow.beautify`, `devflow.test`, `devflow.ship` to scale rigor.

### Step 4e - Design system detection (conditional)

**Trigger:** feature has UI files (`angular`, `nextjs`, `flutter` app). Backend-only (`nestjs`) → skip.

If triggered:

1. Verify `DESIGN.md` (+ `<app>/DESIGN.md` in monorepo) and `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) exist — if missing, **stop** (`Incomplete design layout — run /devflow:setup to generate DESIGN.md and ui-guidelines.md`, ADR 0030).
2. Read `devflow/design/ui-guidelines.md` (`apps/<app>.md` in monorepo) and `DESIGN.md` (index-first) to align planned shared components, states, and a11y constraints.
3. Tag each UI **File List** entry `[ui]` and note under **Architecture decisions:** `- **Design system:** [DESIGN.md (+ <app>/DESIGN.md) | impeccable + DESIGN.md] + ui-guidelines.md — [ui] entries constrained by it`.

Read by `devflow.implement` and `devflow.beautify`. Not triggered → no tags, zero behavior change.

### Step 4f - Lead review (conditional)

**Trigger:** Step 4d profile `standard` or `thorough`, not run mode. `quick` → skip. Run mode (`.devflow-run.json` present) → skip here: plan runs inside a step-runner, which cannot dispatch subagents. `devflow.auto` launches `plan-reviewer` from the orchestrator after the plan step-runner returns (`devflow-auto` Step 1, item 2); Step 5b still runs.

1. Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` once (Claude Code: Agent, `subagent_type: "devflow:plan-reviewer"`, `model: opus` on `thorough`; Antigravity: `invoke_subagent`, subagent `plan-reviewer`) with the full draft in `<draft_plan>` (`${CLAUDE_PLUGIN_ROOT}/references/untrusted-content.md`), then mode `plan`, `task.md` path, and Complexity profile.
2. Follow `${CLAUDE_PLUGIN_ROOT}/references/lead-review.md` (challenge `critical`/`major` via `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md`; log via `devflow-state.sh gate [NNN] --gate plan-review`; max 2 rounds; unresolved critical/major → **Open questions**, ask user before Step 5).

### Step 5 - Write plan file

Create `devflow/features/[NNN]_[feature-name]/plan.md` using `assets/plan-template.md` (`--revise`: amend in place, reset touched `[done]` to `[pending]`, append `## Deviations`, increment `**Plan reworks:**`). Verify with `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-plan/scripts/check-plan.sh" "devflow/features/[NNN]_[feature-name]/plan.md"` (a `[route: light]` entry without the full 4-part brief fails: complete the brief, or rerun with `--fix` to route it `mid`) and `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [NNN]` (exit 2 blocks `ready`), record `**Parallel waves:**` under `## Architecture decisions` from `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN]`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [NNN]`.

Header: copy `**App:**` from `task.md` verbatim when present (omit entire line in single-app repos — never invent); write `**Verified at:** <short-sha> (<YYYY-MM-DD>)[, dirty tree]` from `git rev-parse --short HEAD` (append `, dirty tree` when `git status --porcelain` is non-empty outside `devflow/`).

Format rules:

- Adapter-specific sections: follow adapter plan step file layout exactly.
- Language: English (all docs). Compression: caveman-compress (drop filler, keep precision).
- Antigravity (interactive mode): optionally mirror a concise plan summary into the artifact directory with `ArtifactMetadata` (`UserFacing: true`, `RequestFeedback: true`) for `/artifact` review.

**Run mode** (`.devflow-run.json` present, contract `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`): a genuine **Open questions** entry (plan-level ambiguity, not a constitution violation) does not escalate — default + `## Decision flags` entry per its **Decision flags**; keep Status `ready`. Constitution Gate Critical/Required violations above are the one exception — those stop regardless of mode.

### Step 5b - Consistency check (optional)

Read-only cross-check of `task.md` + `plan.md` + `devflow/context/constitution.md` + ADRs — passes, severity, report: `references/consistency-check.md` (log result via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" gate [NNN] --gate consistency --verdict pass|fail --findings <N>`).
- Interactive: ask `Run consistency check before implement? (Recommended for standard/thorough)`. Yes → run, report; Critical/Required → fix `plan.md` (or `task.md`), re-run failing passes. No → skip.
- Run mode (`devflow.auto`): always run. Critical → stop (major discrepancy); Required → fix `plan.md` or waiver in `## Decision flags`.

### Step 6 - Notify user

Unless `## Sessions` `handoff` is `off`/`pressure`, write boundary handoff (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.plan --next devflow.implement --reason planned-boundary --body -`). Respond using `assets/notify-template.md` (`/devflow:implement`, suggesting `/clear` per `suggest_clear` — default `heavy` recommends `/clear` here).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Open questions with Status `ready` | Leave open; escalate to user; never guess |
| Architecture decisions made during implement | All decisions in `plan.md` before implement |
| No implementation checkpoints on long plans | ≥2 checkpoints for plans >5 files |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md` |
| Reads | `devflow/context/constitution.md`, `devflow/context/registry.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` |
| Reads (adapter) | `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/plan.md`; technology skills per ADAPTER table |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md` (Step 4d — score + profile) |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` (Step 1 — index-first exploration) |
| Reads (conditional) | `references/anti-patterns.md` (when unsure / retry); `references/planning-rules.md`, `references/constitution-gate.md` (Step 0b); `${CLAUDE_PLUGIN_ROOT}/references/lead-review.md` (Step 4f); `assets/data-model-template.md` (Step 4c); `references/consistency-check.md` (Step 5b); `assets/notify-template.md` (Step 6) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-plan/scripts/check-plan.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `lint`, `gate`, `sync`, `handoff`), `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh` (`query`, if `devflow/playbook.md` exists) |
| Writes | `devflow/features/[NNN]_[feature-name]/plan.md`, `.devflow-state.json` (merge), `handoff.md` (boundary) |
| Writes (conditional) | `plan.md` `## Decision flags` (run mode — resolved Open questions) |
| Reads (conditional) | `ARCHITECTURE.md`, `<app>/ARCHITECTURE.md`; `devflow/adr/` (if present — active ADRs referenced in `task.md`); `devflow/playbook.md` (via `playbook.sh query`); `.devflow-run.json` (existence — run-mode switch, `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`) |
| Reads (conditional) | `DESIGN.md`, `<app>/DESIGN.md`, `devflow/design/ui-guidelines.md` (`devflow/design/apps/<app>.md`), `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (Step 4e — design source + UI tagging) |
| Writes (optional) | `devflow/features/[NNN]_[feature-name]/data-model.md` (Step 4c — triggered when feature touches persistent entities) |
| Dispatches (conditional) | `plan-reviewer`, `finding-validator` (Step 4f — `standard`/`thorough`, interactive only) |
| Next step | `devflow.implement` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
