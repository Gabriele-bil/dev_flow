---
name: test
description: "Writes and runs unit and integration tests through the adapter's test targets, with bounded retries. Use when the user runs devflow.test, validates a feature after beautify, or reaches the fifth pipeline step."
argument-hint: "[optional-plan-path] [--changed <files>]"
disable-model-invocation: true
effort: medium
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.test

## Quick Start

Run `/devflow:test [optional plan path]`.

- If an argument is passed, use it as the `plan.md` path
- If no argument is passed, resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)

## Purpose

Write/run tests for current feature per active adapter **Test** section (unit/integration targets per adapter). Fifth DevFlow step.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Adapter analyze/typecheck still reports errors — tests meaningless until code compiles clean
- Neither `devflow.implement` nor `devflow.beautify` has run for this feature — no code to test
- Testing pre-existing feature not modified in this DevFlow run — open separate task

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (checked via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `devflow.implement` (and optionally `devflow.beautify`) has run for this feature
- [ ] `plan.md` exists at `devflow/features/[NNN]_[feature-name]/plan.md`
- [ ] ACs unchanged since plan ready: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" ac-check [NNN]` (exit 2 → stop: `devflow.backprop` or `devflow.plan --revise` first; ADR 0045)
- [ ] Analyze clean: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run analyze -- <adapter analyze cmd>` exits 0 (skipped while beautify's stamp is fresh)

If any item fails → stop, report which check failed, do not write test files.

## Input

Files from `devflow.implement` + `devflow.beautify` + `plan.md` (feature resolved per Quick Start).

## Workflow

### Step 0 - Resolve adapter

Resolve adapter, adapter root, app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (monorepo: `plan.md` `**App:**`). Read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/test.md` — placement, frameworks, coverage expectations, shell commands; follow exactly (monorepo: run test commands from resolved app's working directory).

### Step 1 - Read docs

Read before writing tests:

- `devflow/features/[NNN]_[feature-name]/handoff.md` (if unconsumed `**Consumed:** —`, read first, load `## Read first`, honor `## Carry forward`, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`; on chat pause follow `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`)
- `devflow/context/constitution.md` — test naming, placement, layering rules
- `devflow/context/registry.md` — existing test helpers, fixtures, mocks to reuse

### Step 2 - Scope

**Depth profile:** read `**Complexity:**` from `plan.md` (per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`; missing → `standard`). `quick` → happy path + 1 regression case per AC; skip exhaustive error-path matrix. `standard` → happy path + ≥1 error path per public surface. `thorough` → standard + edge cases per `${CLAUDE_PLUGIN_ROOT}/references/testing-patterns.md`.

Test only files of current feature — no tests for shared/core or pre-existing code unless modified in this DevFlow run.

### Step 2b - Coverage gap check

**Beyonce Rule:** if behavior matters enough to keep, it deserves a test. No "too simple to test" exceptions.

Before writing tests, enumerate coverage gaps:

1. List public functions, classes, state methods in feature files (implement summary)
2. For each: happy-path case + ≥1 error/edge case exists or will be written?
3. Name every public surface with no coverage — never silently skip. Verify AC coverage with `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-test/scripts/ac-coverage.sh" "devflow/features/[NNN]_[feature-name]/task.md"`.

Report gap inventory before writing tests. Coverage threshold: `devflow/context/constitution.md` `Test gate: … coverage <N>%` line (`devflow.init` QC.2) when present, else adapter `test-coverage-threshold`; flag any surface dropping feature below it.

**Run mode** (`.devflow-run.json` present): no inventory in output. Only surfaces left without a test go to `verification.md` → `## Coverage gaps` (one line each: `symbol` — `file` — reason).

### Step 3 through 6 - Author and run tests (`test-author`, ADR 0034)

1. **Build specification-only brief:** run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" [NNN]` → writes `.devflow-test-brief.md` (`task.md` ACs + `[e2e]`/`[api]`/`[unit]` tags, `## Test plan`, Slice 1 contracts & public signatures, UI selectors, test registry helpers — never implementation bodies or deviations).
2. **Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md`** (`sonnet`, `opus` on `thorough`, `haiku` only for `quick`/`light` unit subsets) reading `.devflow-test-brief.md`. Register every authored/modified test path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" register [NNN] <paths...>`. Host without subagents → write tests inline using ONLY `.devflow-test-brief.md` + Slice 1 contracts + test helpers (never open non-contract implementation bodies) and append `Mode: single context — test author not separated` to `verification.md`.
3. **Placement & Unit coverage** — mirror source layout + integration paths per adapter `steps/test.md`; assert observable outputs against ACs and contract boundaries (load referenced technology skills as needed).
4. **Integration & E2E tests (Smoke E2E gate, ADR 0033)** — follow `plan.md` `## Test plan`, Slice 1 contracts, `[e2e]`/`[api]` AC tags per adapter `steps/test.md`. Depth (`quick` optional / `standard` ≥1 smoke spec `UC-1` / `thorough` 1 per Use Case), stack targets, run-once policy and `devflow/test-quarantine.md` → read `references/e2e-policy.md` before writing any E2E spec.
5. **Execute** — exact adapter test-step commands through the stamp: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run test -- <cmd>` for the whole unit suite, `test:<scope>` for a subset (never reused as the full suite), `e2e[:<scope>]` for integration/E2E targets (monorepo: `--cwd`, `@<app>`). On `**Complexity:** thorough`, if `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" config-cmd mutation` returns a configured command, run feature-scoped mutation testing via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run mutation -- <cmd>` after detail tests pass (missing `mutation` key → skip per `P6`). Result line = passed/failed/skipped counts + log path; failure prints decisive lines. Full output stays in `.devflow-verify/<name>.log` — evidence of record. Run `TIMEOUT` (exit 124) → `references/failure-handling.md` → **Timeouts**.
6. **Arbitration of failing tests (ADR 0034):** `test-author` test fails on code vs test vs spec disagreement → implementer **never** rewrites `test-author` tests; arbitrate per `references/failure-handling.md` → **Arbitration** (`${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` for ambiguous cases, `test-brief.sh log --phase arbitration`).

**Output discipline:** retry loops and analysis runs follow `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` → **Derive, don't dump** — quote decisive failure lines from the log, report delta on re-runs. Step 7 reports the stamp lines, never pasted output.

**Failure handling** (unit/integration): max 3 attempts per failing test, `devflow-state.sh checkpoint --error` after each, then escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`; never mark a failing test as passing. Steps per attempt, Paired Control, context-pressure handoff (`${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md`) → read `references/failure-handling.md` on first failure.

### Step 6b - Goal-backward verification

Verify backwards from `task.md` ACs via `plan.md` **Traceability** (open the files it names in one batch of parallel reads) per `references/goal-backward-verification.md` and `${CLAUDE_PLUGIN_ROOT}/references/verification-levels.md` (L1–L4 per depth profile, `format` stamp fresh, `TREE=$(verify-stamp.sh tree)`, write `verification.md` with `**Tree:** $TREE`; `--changed <files>` carries over untouched rows). Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" audit [NNN]` and record `## Test independence` (the audit's `barrier_reads=<N>` line verbatim) + `test-brief.sh log` (`phase: detail` / `e2e`) in `verification.md`. Also confirm `ac-coverage.sh` exits 0 (or document gaps). Any **FAIL** verdict → do NOT set `tested`.

### Step 7 - Notify user

If tests pass AND `verification.md` **Result** is not FAIL: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan tested` (refuses a missing/FAIL `verification.md` or stale/missing `**Tree:**`). Unless `## Sessions` `handoff` is `off`/`pressure`, write boundary handoff (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.test --next devflow.ship --reason planned-boundary --body -`) and suggest `/clear` per `suggest_clear` (default `heavy` suggests `/clear` before ship).

Evidence = stamp result lines (counts + log path) as printed — never "all tests passed" from memory. Emit using `assets/report-template.md`.

No menu: ship is only next step (skipping it skips review gate; full suite already runs in `devflow.pr` Step 3). **Run mode** (`.devflow-run.json` present): control returns to the orchestrator (`devflow.run` stops at its `--until` boundary, or `devflow.auto` continues to `devflow.ship`).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Testing implementation internals | Test inputs → outputs; mock only system boundaries |
| 100% coverage with no assertions | Every test must assert at least one specific output |
| Flaky test fixed with `retry(3)` | Fix root cause; use deterministic setup |
| Manual-only testing | Automated tests required for PR checklist |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | files from `devflow.implement` / `devflow.beautify` summary |
| Reads | `devflow/features/[NNN]_[feature-name]/plan.md`, `devflow/features/[NNN]_[feature-name]/task.md` |
| Reads | `devflow/context/constitution.md`, `devflow/context/registry.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/test.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/verification-levels.md`, `references/goal-backward-verification.md` (Step 6b), `assets/report-template.md` (Step 7), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`, `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`, `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-test/scripts/ac-coverage.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh` (no subcommand = build brief, `register`, `audit`, `log`), `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` |
| Dispatches (conditional) | `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md` (Step 3–6), `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` (arbitration escalation) |
| Reads (conditional) | `.devflow-test-brief.md`, `.devflow-run.json` (existence — run-mode switch), `devflow/test-quarantine.md`; `references/e2e-policy.md` (E2E specs), `references/failure-handling.md` (failure / timeout / arbitration / context pressure), `references/anti-patterns.md` (when unsure / retry) |
| Reads (optional) | `${CLAUDE_PLUGIN_ROOT}/references/testing-patterns.md` — stack-agnostic patterns reference |
| Reads (optional) | `.devflow-test-summary.json` — structured pass/fail/skipped counts from the most recent recognized test-runner command (written by `post-bash-output-filter.sh`; cross-check only, not evidence of record) |
| Writes | Test output paths per the adapter test step file |
| Writes | `devflow/features/[NNN]_[feature-name]/verification.md` — per-AC verdict table; `## Coverage gaps` (run mode) |
| Writes | `devflow/features/[NNN]_[feature-name]/.checkpoint.json` — `errors_tried` on retry loops, via `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` |
| Writes (conditional) | `devflow/features/[NNN]_[feature-name]/handoff.md` — on context pressure (handoff-file.md); `devflow/test-quarantine.md` — E2E specs still failing after 3 fix attempts (`path \| reason \| date \| feature`) |
| Writes | `plan.md` — `**Status:** tested` (only when tests pass + verification has no FAIL) |
| Next step | `devflow.ship` |
