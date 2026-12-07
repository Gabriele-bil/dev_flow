# Plan file template

Used by `devflow.plan` Step 5 — write `devflow/features/[NNN]_[feature-name]/plan.md` using this format.

```markdown
# Plan - [Feature Name]

**ID:** PLAN-[NNN]
**Task:** [link to task.md]
**App:** [name] <!-- omit entire line in single-app repos (no ## Apps table in devflow/config.md) -->
**ADRs:** [devflow/adr/ADR-NNN-...md or "none"] <!-- copied from task.md or resolved during planning -->
**Date:** [YYYY-MM-DD]
**Verified at:** [short-sha] ([YYYY-MM-DD])[, dirty tree] <!-- from git rev-parse --short HEAD at Step 5 -->
**Status:** ready
**Complexity:** [N] ([quick | standard | thorough])

---

## Overview

[3-5 sentences. What this feature does, how it fits the architecture,
and any non-obvious implementation decisions. If subtasks are layer-shaped,
state the vertical-slice execution order here.]

---

## Architecture decisions

- **ADR alignment:** [e.g. Aligned with ADR-001 (Chosen Option X), or "None / standard codebase patterns"]
- **Parallel waves:** [`devflow-state.sh waves` output, e.g. `1 → {2, 3} → 4` or `sequential (single slice)`]
- **[Decision title]**: [One-line rationale.]
- [2-5 bullets total; omit only if truly trivial]

---

## Architecture impact

[Required: `none` if internal to existing module, or list `ARCHITECTURE.md` / `<app>/ARCHITECTURE.md` file(s) and sections/boundaries added or modified — e.g. `ARCHITECTURE.md: Modules & Dependencies (new BillingWebhook module)`]

---

## Risks and mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| [Risk — seeded from task.md ## Assumptions & Risks] | High / Med / Low | [Concrete mitigation] |

[Use 2-4 rows for non-trivial work; one row acceptable for small plans.]

---

## Open questions

[Omit this entire section if `task.md` is `ready` and there are no planning blockers.]

- [ ] [Question — resolve before `devflow.implement` or update `task.md`.]

---

## Traceability

| Use Case / Subtask | Acceptance criteria | File(s) |
|---------------------|---------------------|---------|
| [UC-N title from task.md] | [AC-N: GIVEN ... WHEN ... THEN ... from task.md] | [file path(s)] |
| ... | ... | ... |

**"None left" acceptance criteria (removals, renames, sweeps):** When an AC asserts absence of a removed flag, renamed symbol/API, or deprecated term, its **Acceptance criteria** cell must include: (1) exact whole-word search command covering every case/separator variant (`camelCase`, `snake_case`, `kebab-case`, `SCREAMING_SNAKE`), (2) allow-list of legitimate hits (changelogs, migrations, historical ADRs), and (3) non-empty hits found on default branch today (seen failing at plan time; 0 hits today → widen search; still 0 → record that nothing remains to remove).


---

## Test plan

| AC | Level | Case | Test file | Selectors / Contract |
| --- | --- | --- | --- | --- |
| AC-1 | e2e | [primary user flow] | [`e2e/feature.spec.ts`] | `data-testid` / accessible role / Flutter `Key` |
| AC-2 | unit | [domain rule / edge case] | [`src/feature.spec.ts`] | [input → output contract] |

<!-- Every active AC from task.md needs ≥1 row; [e2e] ACs need an e2e row; Slice 1 declares stable UI selectors (data-testid / ARIA role / Key) and API contracts (METHOD /route, status codes). -->

---

## File List

Ordered by implementation sequence. Each file must be implemented
in this order to respect dependencies.

**Batch hints (optional):** Before the first `###` of a dependency group, add one line:
`**Batch:** S | M | L` (S ≈ 1-2 files, M ≈ 3-5, L ≈ 6+). For `L`, add `— split across `devflow.implement` sessions if needed`.

**Parallelism markers (optional):** Mark parallelizable leaf files with a `[P]` prefix on the entry line. A file is `[P]`-eligible only when: (1) no other `[P]` file in the same batch touches it, and (2) it does not modify shared contracts, migrations, or state-management contracts. `[P]` coexists with `[pending]`/`[done]` — `[P]` = parallelism potential, status markers = completion state. Do not mark files that touch shared contracts, migrations, or state-management contracts.

**Slice dependency annotations:** Mandatory when File List has ≥2 slices (single-slice or ≤5-file plans may omit; missing `deps:` defaults to sequential chain). Head each slice group with:
`**Slice N — [name]** (deps: none | N, M) [route: light | mid | strong]`.
`deps:` lists slice numbers that must be `[done]` before this slice starts. Parallel (non-ancestor) slices MUST have disjoint File List paths (`devflow-state.sh lint plan` enforces this); shared barrels, routers, DI registrations, or localization catalogs go either in `Slice 1` or in a final integration slice depending on all producers (`deps: 2, 3`). Prefer slice orderings whose first slice leaves the app exercisable by hand; under the first hands-on slice heading, add `*Try it:* <screen to open | command to run | endpoint to hit>`.

**Contracts First rule:** Shared contracts (types, interfaces, DTOs, DB schemas, state contracts) shared across ≥2 slices or `[P]` files MUST sit in `Slice 1` (`deps: none`). Parallel slices/files consume contracts via `--after` / `deps:` and never copy or redeclare another slice's contract.

**Testability contract (Slice 1, ADR 0033):** When `task.md` contains `[e2e]` or `[api]` ACs, `Slice 1` MUST declare stable UI selectors (`data-testid` or accessible role + name for Web; `Key(...)` / `Semantics` label for Flutter) and API contracts (`METHOD /route`, request/response shapes, status codes) so tests never depend on implementation internals.

**Fail-first regression rule (`fix/` features):** When the feature branch type is `fix/`, `### 001.` MUST be the regression test. Its `Test` bullet must specify running the test before any production fix and observing it fail **on its assertion** (a compile, import, or fixture error is not a failure seen), recording the failure line; a test that cannot fail on its assertion blocks before any fix.

**Subtask model routing (`[route: light | mid | strong]`, optional):** Tag slices or individual file entries with the cheapest model tier capable of building them (`${DEVFLOW_PLUGIN_ROOT}/references/model-selection.md`). Entries tagged `[route: light]` MUST include all 4 brief lines below (`Change`, `Contract`, `Test`, `Out of scope`); omit `[route: ...]` to use the default step model.

**4-Part File Brief (recommended for `standard`/`thorough` and mandatory for `[route: light]`):**
Under each `### [NNN].` heading, write four compact bullets so a cold agent can implement and verify the file without guessing:
- **Change:** concrete behavior added/modified (1-2 lines)
- **Contract:** exported symbols/signatures or consumed shared types
- **Test:** exact test file + assertion that proves this file's change
- **Out of scope:** files, layers, or dependencies this entry must not touch

**Slice 1 — [name]** (deps: none) [route: strong]
*Try it:* [screen to open, command to run, or endpoint to hit once Slice 1 is done]

### [NNN]. `[path/to/file.ext]` - [create | modify] [pending]
- **Change:** [what this file does and why it exists]
- **Contract:** [exported/consumed types or signatures]
- **Test:** [`path/to/test.ext` — what assertion pins this change]
- **Out of scope:** [every other file; no new dependencies]

### [NNN]. [P] `[path/to/file.ext]` - [create | modify] [pending] [route: light]
- **Change:** [`[P]` eligible for parallel implementation; mechanical wiring]
- **Contract:** [consumes Slice 1 contract]
- **Test:** [`path/to/test.ext` — expected output]
- **Out of scope:** [shared contracts, unrelated modules]
...

---

## Implementation checkpoints

[For trivial 1-2 file plans, omit this section or use a single checkpoint.]

- **After [milestone / batch]:** use verification commands from `ADAPTER.md` (e.g. analyze / test); add short manual smoke if relevant
- [2-4 checkpoints for larger plans]

---

## Adapter-specific sections

After **Implementation checkpoints**, append **every extra plan section** required by the active `ADAPTER.md` (see its heading **Plan: extra sections and templates**). Use the exact headings and table formats from that file. Omit adapter sections only when `ADAPTER.md` says they do not apply.

---

## Edge Cases & Error Handling

- **[Scenario]**: [how it is handled]
- **[Scenario]**: [how it is handled]

---

## Pre-implement checklist

- [ ] Constitution Gate passed (Step 0b) — no Critical violations
- [ ] Every `task.md` use case / subtask appears in **Traceability** with its acceptance criterion
- [ ] `## Test plan` covers every active AC (`[e2e]` ACs have an `e2e` row) and `Slice 1` declares UI selectors / API contracts for `[e2e]`/`[api]` ACs
- [ ] Every **File List** entry maps to ≥1 **Traceability** row — no orphan/gold-plated files
- [ ] **File list** order respects **Dependency ordering** (and any stated exceptions)
- [ ] All **adapter-specific sections** from `ADAPTER.md` are present or correctly omitted per adapter rules (e.g. i18n keys for UI)
- [ ] **Implementation checkpoints** are actionable (commands per `ADAPTER.md` — analyze / tests / smoke)
- [ ] **Open questions** are empty or resolved if **Status** is `ready`
- [ ] Existing shared components checked; no duplication of a component already in `shared/`
- [ ] New reusable components identified in this plan are listed under their `shared/` path in the **File List**
- [ ] Consistency check (Step 5b) run or skipped by user — no open Critical findings
- [ ] If feature touches persistent entities → `data-model.md` exists and is non-empty
- [ ] `**Complexity:**` recorded per `references/complexity-scoring.md` — profile floor applied (auth/migrations/input → minimum `standard`)

<!-- Sections below are appended later by pipeline skills — never written by devflow.plan:
## Deviations        — devflow.implement Step 7b / escalation Level 3: `[file]`: [planned] → [actual] — [reason]
## Decision flags    — run mode only, format per ${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md
## Registry promotions — devflow.ship Step 5: `- <instinct id>: <pattern name>`; devflow/context/registry.md written by devflow.pr Step 6 (outside the verified tree)
-->
```

Format rules:

- Adapter-specific sections: follow `ADAPTER.md` layout exactly (optional/required blocks, localization/data rules).
- Language: English. All written documents must be in English regardless of conversation language.
- Compression: caveman-compress — drop articles/filler/hedging; keep technical terms/paths/commands exact.
