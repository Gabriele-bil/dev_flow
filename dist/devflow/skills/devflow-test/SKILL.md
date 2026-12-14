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

- The adapter’s analyze/typecheck command still reports errors — tests cannot be meaningful until the code compiles cleanly
- Neither `devflow.implement` nor `devflow.beautify` has run for this feature — there is no code to test
- The goal is to test a pre-existing feature not modified in this DevFlow run — open a separate task for that

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (checked via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `devflow.implement` (and optionally `devflow.beautify`) has run for this feature
- [ ] `plan.md` exists at `devflow/features/[NNN]_[feature-name]/plan.md`
- [ ] Analyze clean: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run analyze -- <adapter analyze cmd>` exits 0 (skipped while beautify's stamp is fresh)

If any item fails → stop, report which check failed, do not write test files.

## Input

Files from `devflow.implement` + `devflow.beautify` + `devflow/features/[NNN]_[feature-name]/plan.md` — if no arg, resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask).

## Workflow

### Step 0 - Resolve adapter

Resolve adapter, adapter root, and app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (reads `plan.md`'s `**App:**` field in monorepo mode). Then read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) plus `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/test.md`. The test step file defines placement, frameworks, coverage expectations, and shell commands — follow it exactly for this run (monorepo: run test commands from the resolved app's working directory).

### Step 1 - Read docs

Read before writing tests:

- `devflow/features/[NNN]_[feature-name]/handoff.md` (if unconsumed `**Consumed:** —`, read first, load `## Read first`, honor `## Carry forward`, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`; on chat pause follow `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`)
- `devflow/context/constitution.md` — test naming, file placement and layering rules the new tests must follow
- `devflow/context/registry.md` — existing test helpers, fixtures and mocks to reuse instead of re-creating

### Step 2 - Scope

**Depth profile:** read `**Complexity:**` from `plan.md` (per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`; missing → `standard`). `quick` → happy path + 1 regression case per AC; skip exhaustive error-path matrix. `standard` → happy path + ≥1 error path per public surface. `thorough` → standard + edge cases per `${CLAUDE_PLUGIN_ROOT}/references/testing-patterns.md`.

Test only files belonging to the current feature.

- Do not write tests for shared/core files or pre-existing code unless they were modified in this DevFlow run
- Keep test additions focused on files touched by current feature implementation

### Step 2b - Coverage gap check

**Beyonce Rule:** if behavior matters enough to keep, it deserves a test. No "too simple to test" exceptions.

Before writing any test, enumerate coverage gaps:

1. List all public functions, classes, and state methods in feature files from the implement summary
2. For each: note whether a happy-path test case and at least one error/edge-path case exist or will be written
3. Explicitly name any public surface with no test coverage — do not silently skip. Also verify AC test coverage with `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-test/scripts/ac-coverage.sh" "devflow/features/[NNN]_[feature-name]/task.md"`.

Report gap inventory before writing tests so user can see what will and will not be covered. Coverage threshold: `devflow/context/constitution.md` `Test gate: … coverage <N>%` line (written by `devflow.init` QC.2) when present, else the adapter's `test-coverage-threshold`; flag any public surface that would cause feature to fall below it.

**Run mode** (`.devflow-run.json` present): no inventory in output — nobody reads it. Only surfaces left without a test go to `verification.md` → `## Coverage gaps` (one line each: `symbol` — `file` — reason).

### Step 3 through 6 - Author and run tests (`test-author`, ADR 0034)

1. **Build specification-only brief:** run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" [NNN]` → writes `.devflow-test-brief.md` (`task.md` ACs + `[e2e]`/`[api]`/`[unit]` tags, `## Test plan`, Slice 1 contracts & public signatures, UI selectors, test registry helpers — never implementation bodies or deviations).
2. **Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md`** (`sonnet`, `opus` on `thorough`, `haiku` only for `quick`/`light` unit subsets) reading `.devflow-test-brief.md`. Register every authored/modified test path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" register [NNN] <paths...>`. Host without subagents → write tests inline using ONLY `.devflow-test-brief.md` + Slice 1 contracts + test helpers (never open non-contract implementation bodies) and append `Mode: single context — test author not separated` to `verification.md`.
3. **Placement & Unit coverage** — mirror source layout and integration paths per adapter `steps/test.md`; assert observable outputs against ACs and contract boundaries (load referenced technology skills when needed).
4. **Integration & E2E tests (Smoke E2E gate, ADR 0033)** — follow `plan.md` `## Test plan`, Slice 1 selector/API contracts, and `[e2e]`/`[api]` AC tags per active adapter `steps/test.md`:
   - `quick`: smoke E2E optional. `standard`: **≥1 smoke E2E spec** covering primary user flow (`UC-1`). `thorough`: **1 smoke E2E spec per active Use Case** (`UC-1..N`).
   - Web (`nextjs`, `angular`): Playwright spec (`e2e/*.spec.ts`) using `data-testid` / accessible roles. Backend (`nestjs`): Supertest (`test/*.e2e-spec.ts`). Mobile (`flutter`): Maestro (`.maestro/`) or `integration_test`.
   - Individual `[e2e]`/`[api]` ACs without a dedicated spec or runnable target degrade to `PARTIAL` (`L4a/L4b: N/A`), never `FAIL`. **E2E run policy (ADR 0033 amended):** run each E2E spec **once**, keyed on its own files (`verify-stamp.sh run e2e:<scope> --input <spec> [--input <page-object/fixture>] -- <cmd>`) — a passing spec is not re-run until one of those files changes. On failure: fix the root cause (never `retry(N)`), re-run once; at most **3 fix attempts** per spec. Still failing after the 3rd fix → append `- <path> | <last failure, one line> | <YYYY-MM-DD> | <NNN>` to `devflow/test-quarantine.md`, mark the covered `[e2e]`/`[api]` ACs `PARTIAL` (`L4b: quarantined`) in `verification.md`, and move on — no Escalation Ladder for quarantined E2E specs. Unit tests keep the failure handling below.
5. **Execute** — run the exact commands from the adapter test step file through the stamp: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run test -- <cmd>` for the whole unit suite, `test:<scope>` for a subset (never reused as the full suite), `e2e[:<scope>]` for integration/E2E targets (monorepo: `--cwd`, `@<app>`). On `**Complexity:** thorough`, if `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" config-cmd mutation` returns a configured command, run feature-scoped mutation testing via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run mutation -- <cmd>` after detail tests pass (missing `mutation` key → skip per `P6`). The result line carries passed/failed/skipped counts and the log path; a failure prints its decisive lines. The full output stays in the log (`.devflow-verify/<name>.log`) — the evidence of record. Runs are killed after 15 min for `e2e*`, 30 min otherwise (`✗ <name>: TIMEOUT`, exit 124): a desktop or device run waiting on window focus, a permission dialog or a missing device hangs instead of failing — read the log tail and fix that cause before re-running; pass `--timeout N` only for a suite that is genuinely slower.
6. **Arbitration of failing tests (ADR 0034):** if a `test-author` test fails because of code vs test vs spec disagreement (after `implement` / `--fix`), the implementer may **never** rewrite `test-author` tests (`pre-scope-guard.sh` denies in run mode, warns interactively). Interactive main session or run-mode orchestrator (escalating ambiguous cases to `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md`) arbitrates against `task.md` AC wording (max 2 rounds per test → Escalation Ladder Level 5; ambiguous AC → `devflow.backprop`), routes the fix to `implement --fix` OR `test-author`, and logs `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" log [NNN] --phase arbitration --test "<path>" --verdict <code|test|spec> --rounds <N>`.

**Output discipline:** retry loops and analysis runs follow `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` → **Derive, don't dump** — quote decisive failure lines from the log, report delta on re-runs. Step 7 reports the stamp lines, never pasted output.

Failure handling:

- Max 3 attempts per failing test
- Attempt 1: analyze failure output and fix the test or implementation (if failure is in an untouched module or intermittent, run the **Paired Control** isolation check per `${CLAUDE_PLUGIN_ROOT}/references/testing-patterns.md` before patching)
- Attempt 2: verify mocks and dependencies are correctly set up
- Attempt 3: isolate and fix root cause
- After each failed attempt: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" checkpoint --step devflow.test --error "<error> — <what was tried>"` — resume/recovery skip already-tried fixes
- After 3 attempts: escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` — Level 2 debug mode (one hypothesis, minimal probe), Level 3 re-approach (question the plan step), Level 5 block with stuck-report. Never mark a failing test as passing
- Context pressure (host compaction warning, long retry session) → write `devflow/features/[NNN]_[feature-name]/handoff.md` via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step devflow.test --next devflow.test --reason context-pressure --body -` (`${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md`), stop, tell user: restart session + `devflow.resume`

### Step 6b - Goal-backward verification

Verify backwards from `task.md` ACs via `plan.md` **Traceability** (open the files it names in one batch of parallel reads) per `references/goal-backward-verification.md` and `${CLAUDE_PLUGIN_ROOT}/references/verification-levels.md` (L1–L4 per depth profile, `format` stamp fresh, `TREE=$(verify-stamp.sh tree)`, write `verification.md` with `**Tree:** $TREE`; `--changed <files>` carries over untouched rows). Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" audit [NNN]` and record `## Test independence` (the audit's `barrier_reads=<N>` line verbatim) + `test-brief.sh log` (`phase: detail` / `e2e`) in `verification.md`. Also confirm `ac-coverage.sh` exits 0 (or document gaps). Any **FAIL** verdict → do NOT set `tested`.

### Step 7 - Notify user

If tests pass AND `verification.md` **Result** is not FAIL: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan tested` (refuses a missing/FAIL `verification.md` or stale/missing `**Tree:**`). Unless `## Sessions` `handoff` is `off`/`pressure`, write boundary handoff (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.test --next devflow.ship --reason planned-boundary --body -`) and suggest `/clear` per `suggest_clear` (default `heavy` suggests `/clear` before ship).

Evidence = the stamp result lines (counts + log path), copied as printed — never "all tests passed" from memory. Emit using `assets/report-template.md`.

No menu: ship is the only next step (skipping it skips the review gate; the full suite already runs in `devflow.pr` Step 3). **Run mode** (`.devflow-run.json` present): control returns to the orchestrator (`devflow.run` stops at its `--until` boundary, or `devflow.auto` continues to `devflow.ship`).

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
| Reads (conditional) | `.devflow-test-brief.md`, `.devflow-run.json` (existence — run-mode switch), `devflow/test-quarantine.md`; `references/anti-patterns.md` (when unsure / retry) |
| Reads (optional) | `${CLAUDE_PLUGIN_ROOT}/references/testing-patterns.md` — stack-agnostic patterns reference |
| Reads (optional) | `.devflow-test-summary.json` — structured pass/fail/skipped counts from the most recent recognized test-runner command (written by `post-bash-output-filter.sh`; cross-check only, not evidence of record) |
| Writes | Test output paths per the adapter test step file |
| Writes | `devflow/features/[NNN]_[feature-name]/verification.md` — per-AC verdict table; `## Coverage gaps` (run mode) |
| Writes | `devflow/features/[NNN]_[feature-name]/.checkpoint.json` — `errors_tried` on retry loops, via `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` |
| Writes (conditional) | `devflow/features/[NNN]_[feature-name]/handoff.md` — on context pressure (handoff-file.md); `devflow/test-quarantine.md` — E2E specs still failing after 3 fix attempts (`path \| reason \| date \| feature`) |
| Writes | `plan.md` — `**Status:** tested` (only when tests pass + verification has no FAIL) |
| Next step | `devflow.ship` |
