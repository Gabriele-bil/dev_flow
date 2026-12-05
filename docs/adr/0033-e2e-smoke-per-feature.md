# 0033 — Smoke E2E per feature and testability contract

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/19-analisi-test-author-e2e.md` (D5, D6, §1.2, §2.5, §4.1–4.3); `templates/devflow/references/verification-levels.md` (L4 optional in `standard`, `PARTIAL` on missing target in `thorough`); `templates/devflow/skills/devflow-test/SKILL.md`
- **Enforced by:** pending: `check-task` / `check-plan` lint checks for AC tags (`[e2e]`/`[api]`/`[unit]`) and `## Test plan`, plus E2E target smoke check in `templates/devflow/skills/devflow-doctor/scripts/doctor.sh`

## Context

User-facing features can pass `devflow.test` and reach PR with only unit tests because L4 runtime verification is optional in `standard` and degrades to `PARTIAL` when no E2E spec exists, and plans do not declare stable UI selectors (`data-testid`, accessible roles, Flutter `Key`) or API contracts in advance.

## Options considered

1. **Mandatory smoke E2E per feature (`standard`: 1 main-flow spec; `thorough`: 1 per use case) with AC tags, `## Test plan`, and selector contract** — keeps `PARTIAL` when an `[e2e]`/`[api]` AC has no spec (avoiding hard `FAIL` blocks on constrained environments) and avoids 3x repeat-run flakiness gates.
2. **Hard `FAIL` from `standard` on any missing `[e2e]`/`[api]` spec plus 3x repeat execution and quarantine list** — stricter, but adds high CI/runtime cost and false blocks where browser/emulator targets are unavailable. Rejected (D5, D6).

## Decision

Acceptance criteria in `task.md` carry `[e2e]`, `[api]`, or `[unit]` tags, and `plan.md` adds `## Test plan` plus a Slice 1 testability contract (stable selectors/keys and API routes). For `standard` profile features, `devflow.test` must produce at least one smoke E2E spec covering the primary user flow; for `thorough`, one smoke E2E spec per use case. Missing specs for individual `[e2e]`/`[api]` ACs remain `PARTIAL` (never `FAIL`), and flaky tests continue to follow root-cause fixing without `retry(N)` or quarantine lists.

## Consequences

- `devflow.setup` checks and configures adapter E2E infrastructure (e.g. Playwright `webServer` with worktree port offset, Maestro / `integration_test`) and `devflow.doctor` verifies E2E target dry-run startup.
- Uncovered user-facing ACs (`L4 N/A` / `PARTIAL`) feed the PR risk score signal in ADR 0037.

## Implementation

- Update `templates/devflow/skills/devflow-task/SKILL.md` and `bdd-acceptance-criteria.md` for `[e2e]`/`[api]`/`[unit]` AC tags.
- Update `templates/devflow/skills/devflow-plan/assets/plan-template.md` and `consistency-check.md` (`## Test plan` and Slice 1 testability contract).
- Update `templates/devflow/references/verification-levels.md`, `templates/devflow/references/complexity-scoring.md`, `templates/devflow/skills/devflow-test/SKILL.md`, and adapter `setup` / `test` step files.
- Add E2E smoke readiness check in `templates/devflow/skills/devflow-doctor/scripts/doctor.sh` and `templates/devflow/skills/devflow-doctor/SKILL.md`.
