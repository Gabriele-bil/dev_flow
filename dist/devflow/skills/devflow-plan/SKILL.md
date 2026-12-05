---
name: plan
description: Transforms DevFlow task into file-oriented implementation plan or revises an existing plan from review findings (--revise). Use when user runs devflow.plan, creates plan.md, or revises a plan after review.
argument-hint: "[optional-task-path] [--revise <findings>]"
disable-model-invocation: true
effort: high
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.plan

## Quick Start

Run `/devflow:plan [optional task path] [--revise <findings>]`. No path → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask); writes or revises `plan.md` in same feature dir.

## Purpose

Turn structured task into detailed implementation plan. Read required docs, output file-oriented plan for `devflow.implement`. Second DevFlow step.

## Planning discipline (read-only until `plan.md` is written)

Until `plan.md` written and saved: no code/test/asset changes. Read `task.md`, `constitution.md`, `REGISTRY.md`, sources, MCP docs as needed.

Deliverable: `plan.md` only.

## Vertical slicing (mandatory for plans with > 5 files)

For plans >5 files: define ≥2 vertical slice increments in **Architecture decisions** — each slice is one end-to-end user-visible increment (not a layer). Group **File List** entries under slice headings. Optionally annotate each slice heading `(deps: ...)` with prerequisite slice numbers (`references/plan-template.md` → **Slice dependency annotations**) to support ordered resume, scoped re-implementation after `devflow.backprop`, and parallel slice execution; omit when strictly sequential.
Example: Slice 1 (data contract + shell) → Slice 2 (state + data flow) → Slice 3 (full UI + i18n).

For plans with ≤5 files, slicing is optional — note in Overview if sequential layer ordering is clearer. Do **not** rewrite subtask/use case wording; **Traceability** must map **each original use case / subtask** to file path(s).

## Dependency ordering (reflect in File List)

Order **File list** bottom-up per `constitution.md` and the adapter plan step file (`steps/plan.md`) → **Dependency ordering**. `constitution.md` wins for layout; adapter wins for stack tooling. Deviations for vertical slices → note in **Architecture decisions**.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **reuse-first** — always check `REGISTRY.md` and shared folders before planning new components; reuse or extend over duplicate

## When NOT to Use

- No `task.md` exists for the feature — run `devflow.task` first
- The `task.md` is still in `draft` status with unresolved questions — finalize the task first
- A `plan.md` already exists with status `ready` and no task subtasks have changed — re-run only with `--revise` or if the plan needs updating

## Input contract

Before proceeding, verify:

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

Before Step 1:

1. Read `constitution.md` in full.
2. Extract each `MUST` / `MUST NOT` rule.
3. Evaluate each against the planned approach.
4. Violation → **Constitution Violation Report**:

| Rule | Violation | Required Fix |
|------|-----------|--------------|
| ...  | ...       | ...          |

**Severity:**

- **Critical violations** → stop before Step 1.
- **Required violations** → document in Open questions; stop before Step 5 (Write plan file).

Both severities stop unconditionally — **never bypassed, run mode or not**.

### Step 1 - Read docs

Always read:

- `constitution.md` (architecture rules, conventions, stack)
- `REGISTRY.md` (existing patterns and shared utilities)
- `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` (clean code, SOLID rules)
- `docs/adr/` (if present) — inspect referenced ADRs or `docs/adr/README.md` to ensure planned architecture respects accepted decisions

Then apply the **Technology skills** table in the active `ADAPTER.md`: load each listed `${CLAUDE_PLUGIN_ROOT}/adapters/.../SKILL.md` when its trigger matches the feature (DB, UI, forms, etc.).

**Exploration (planning research):** structural questions about existing code (who calls X, where is Y, blast radius) → index-first per `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`: one semantic query when code-index MCP available; trust results, no re-grep. grep/Read only for what index does not cover.

### Step 2 - MCP usage

Follow the **MCP** section of the active `ADAPTER.md` (tooling order and when to add optional servers).

### Step 3 - Reuse audit (mandatory before analysis)

Before planning any file:

1. **Read `REGISTRY.md`** in full — note every shared component, widget, utility, and pattern relevant to this feature.
2. **Scan the project's shared folder** (e.g. `lib/shared/`, `src/shared/`, `components/shared/`) — list components that partially or fully cover any UI need in this feature.
3. **Decide for each candidate:** reuse as-is / extend / parameterise / create new. Document the decision under **Architecture decisions** in `plan.md`.
4. **Plan new shared components:** if this feature introduces a UI pattern generic enough for reuse elsewhere, list it under its shared path in the **File List** from the start — not as an afterthought.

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
- ADR alignment: verify architecture complies with decisions in `docs/adr/`; record in Architecture decisions
- **Prior art & cascades:** prior art models shape, not content (check copied settings line-by-line; docs/ADRs outrank prior art); trace deleted symbols' last-users transitively (keep tests for surviving behavior); on renames/moves, grep docs, `AGENTS.md`/`CLAUDE.md`, CI, build scripts, and config across all case/separator variants and list every hit
- **Live-state & release compatibility:** for staged migrations/backfills/swaps, walk every stop point (step, abort, timeout, re-run) and residual state; for separately deployed parts (BE/FE, callers, schema/code), prefer backward-compatible additions with old defaults or state release order in **Architecture decisions**
- **Overlapping work:** read-only check of open PRs (`gh pr list --search "<path>"` when `gh` available) and active branches touching planned paths; note overlaps in the entry (`references/plan-anti-patterns.md` → **Planning Guardrails**)

### Step 4b - Dependency pass & Contracts First

Verify **File list** order per Dependency ordering. **Contracts First:** migrations and shared contracts (types, schemas, state interfaces shared by ≥2 slices or `[P]` files) MUST sit in the first blocking slice (`deps: none`) before consumers; shared components before consumers. Never copy contracts across parallel slices. Never plan or cite `task.md` rows marked `[wont]` or `[retired]`. **Entry `001` is never discovery work** (for `fix/` features, `001` is the fail-first regression test).

**Scope fidelity & 4-Part Brief:** every **File List** entry must map to ≥1 **Traceability** row (no gold-plating, one concern per entry) and include the 4-part brief (`Change`, `Contract`, `Test`, `Out of scope`) per `references/plan-template.md`. Optionally tag slices/entries with `[route: light|mid|strong]` per `${CLAUDE_PLUGIN_ROOT}/references/model-selection.md` (`light` requires a complete 4-part brief and exact test target). Run or resolve-check cheap read-only `Test` commands (~1–2 min, no shared writes) while planning and rescope pre-existing failures (`references/plan-anti-patterns.md`).

### Step 4c - Data model extraction

**Trigger:** File List contains any of: migration file, DTO, domain model, schema file, new entity type.

If triggered:

1. Extract technology-agnostic entity definitions from `task.md`, architecture analysis, and any DB or schema notes accumulated in earlier steps.
2. Write `devflow/features/[NNN]_[feature-name]/data-model.md` per `references/data-model-template.md` (format + rules: technology-agnostic, one row per domain concept).

If not triggered: skip.

### Step 4d - Complexity score

Score feature per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`: 5 signals (files touched, task type, judgment, cross-component surface, novelty), each 0–4, sum 0–20 → profile (`0–6 quick`, `7–13 standard`, `14–20 thorough`). Apply profile floor: auth/payments/security boundaries/migrations/user-input handling → minimum `standard`. Record in `plan.md` frontmatter: `**Complexity:** N (profile)`. Read by `devflow.beautify`, `devflow.test`, `devflow.ship` to scale rigor.

### Step 4e - Design system detection (conditional)

**Trigger:** feature has UI files AND (`DESIGN.md` (or `docs/design.md`) exists in consumer root OR impeccable design skill available per `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` → **Availability**).

If triggered:

1. Tag each UI **File List** entry `[ui]`.
2. Note under **Architecture decisions:** `- **Design system:** [DESIGN.md tokens | impeccable | impeccable + DESIGN.md] — [ui] entries designed/constrained by it`.

Read by `devflow.implement` (routes `[ui]` batches to impeccable, else loads DESIGN.md) and `devflow.beautify` (UI axis checks token compliance). Not triggered → no tags, zero behavior change.

### Step 4f - Lead review (conditional)

**Trigger:** Step 4d profile `standard` or `thorough`, not run mode. `quick` → skip. Run mode (`.devflow-run.json` present) → skip: plan runs inside a step-runner, which cannot dispatch subagents; Step 5b covers it.

1. Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` once (Claude Code: Agent, `subagent_type: "devflow:plan-reviewer"`, `model: opus` on `thorough`; Antigravity: `invoke_subagent`, subagent `plan-reviewer`) with: mode `plan`, full draft `plan.md` inline, `task.md` path, Complexity profile.
2. `LGTM` → Step 5 (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" gate [NNN] --gate plan-review --verdict lgtm --findings 0`). Any `critical` / `major` → challenge pass: dispatch `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` (mode `plan`, draft + numbered `critical`/`major` list). `DISCARDED` → drop and list in Step 6 notify with reason. `CONFIRMED (proven)` → fix draft (never override a documented deliberate decision on opinion alone). `CONFIRMED (suspected)` → ask user (`AskUserQuestion`). `minor` → fix inline, no re-dispatch. Log `gate [NNN] --gate plan-review --verdict issues --findings <confirmed>`.
3. Max two rounds. If draft changed for a confirmed finding, re-dispatch `plan-reviewer` with the new draft only (never earlier findings; a re-raised finding matching a discarded one keeps its outcome unless it cites new evidence). Critical/major left after round two → record under **Open questions**, ask user before Step 5.

### Step 5 - Write plan file

Create `devflow/features/[NNN]_[feature-name]/plan.md` using the template in `references/plan-template.md`. With `--revise`: update `plan.md` in place (amend **Architecture decisions**, **Traceability**, **File List** for findings), flip touched `[done]` File List entries back to `[pending]`, keep prior `## Deviations` and `## Decision flags` history, append dated revision entry to `## Deviations`, and set/increment `**Plan reworks:** N` in header (`verification.md` invalidated mechanically by tree hash). Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [NNN]` after writing — exit 2 blocks `ready` status (fix findings first); then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [NNN]` refreshes state cache. Sections in order: Overview, Architecture decisions, Risks and mitigations, Open questions, Traceability, File List, Implementation checkpoints, Adapter-specific sections, Edge Cases & Error Handling, Pre-implement checklist.

Header: copy `**App:**` from `task.md` verbatim when present (omit entire line in single-app repos — never invent); write `**Verified at:** <short-sha> (<YYYY-MM-DD>)[, dirty tree]` from `git rev-parse --short HEAD` (append `, dirty tree` when `git status --porcelain` is non-empty outside `devflow/`).

Format rules:

- Adapter-specific sections: follow adapter plan step file layout exactly.
- Language: English (all docs). Compression: caveman-compress (drop filler, keep precision).
- Antigravity (interactive mode): optionally mirror a concise plan summary into the artifact directory with `ArtifactMetadata` (`UserFacing: true`, `RequestFeedback: true`) for `/artifact` review.

**Run mode** (`.devflow-run.json` present, contract `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`): a genuine **Open questions** entry (plan-level ambiguity, not a constitution violation) does not escalate — default + `## Decision flags` entry per its **Decision flags**; keep Status `ready`. Constitution Gate Critical/Required violations above are the one exception — those stop regardless of mode.

### Step 5b - Consistency check (optional)

Read-only cross-check of `task.md` + `plan.md` + `constitution.md` + ADRs — passes, severity, report: `references/consistency-check.md` (log result via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" gate [NNN] --gate consistency --verdict pass|fail --findings <N>`).
- Interactive: ask `Run consistency check before implement? (Recommended for standard/thorough)`. Yes → run, report; Critical/Required → fix `plan.md` (or `task.md`), re-run failing passes. No → skip.
- Run mode (`devflow.auto`): always run. Critical → stop (major discrepancy); Required → fix `plan.md` or waiver in `## Decision flags`.

### Step 6 - Notify user

Respond with:

```text
✅ Plan created: devflow/features/[NNN]_[feature-name]/plan.md

[Feature summary in 1-2 lines]
[N] files to create, [M] files to modify

Continue to implementation (fresh context recommended for standard/thorough):
  Reset session (/clear or new chat) → /devflow:implement
  or in this session:                → /devflow:implement
```

## Parallelization (multi-session / multi-agent)

- **Usually sequential:** Schema/migration changes, shared state-contract changes, wide router changes.
- **Often parallelizable once contracts exist:** Focused leaf tests, copy/content-only updates, isolated components/modules that do not change shared contracts.
- **Rule:** Lock shared types/contracts first; then parallelize leaf work.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Open questions with Status `ready` | Leave open; escalate to user; never guess |
| Architecture decisions made during implement | All decisions in `plan.md` before implement |
| No implementation checkpoints on long plans | ≥2 checkpoints for plans >5 files |

Full catalog — read when unsure, or before retrying after a failed contract: `references/plan-anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md` |
| Reads | `constitution.md`, `REGISTRY.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` |
| Reads (adapter) | `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/plan.md`; technology skills per ADAPTER table |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md` (Step 4d — score + profile) |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` (Step 1 — index-first exploration) |
| Reads (conditional) | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-plan/references/plan-anti-patterns.md` (when unsure / retry); `references/data-model-template.md` (Step 4c); `references/consistency-check.md` (Step 5b) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `lint`, `gate`, `sync`) |
| Writes | `devflow/features/[NNN]_[feature-name]/plan.md`, `.devflow-state.json` (merge) |
| Writes (conditional) | `plan.md` `## Decision flags` (run mode — resolved Open questions) |
| Reads (conditional) | `docs/adr/` (if present — active ADRs referenced in `task.md`); `.devflow-run.json` (existence — run-mode switch, `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`) |
| Reads (conditional) | `DESIGN.md` / `docs/design.md`, `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` (Step 4e — design source + UI tagging) |
| Writes (optional) | `devflow/features/[NNN]_[feature-name]/data-model.md` (Step 4c — triggered when feature touches persistent entities) |
| Dispatches (conditional) | `plan-reviewer`, `finding-validator` (Step 4f — `standard`/`thorough`, interactive only) |
| Next step | `devflow.implement` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
