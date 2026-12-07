# 0008 — Goal-backward verification, separate from review

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/verification-levels.md`; `templates/devflow/skills/devflow-test/SKILL.md`; `templates/devflow/skills/devflow-ship/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`tested` gate requires `verification.md` with zero `FAIL`); `templates/devflow/skills/devflow-test/scripts/test-ac-coverage.sh`

## Context

Passing unit test suites do not prove that an acceptance criterion is wired end-to-end into routes, UI handlers, or non-stubbed services, while overloading code review with wiring checks mixes architectural judgment with mechanical completeness.

## Options considered

1. **Four-level goal-backward verification (`L1 Existence`, `L2 Substantive`, `L3 Wired`, `L4 Runtime`) in `devflow.test` Step 6b writing `verification.md`**, kept strictly separate from `devflow.ship` review. Limitation: adds a verification pass at the end of `devflow.test`.
2. **Test suite pass/fail only** — misses unreferenced components, `TODO` stubs, and unwired handlers. Rejected.
3. **Merge verification into `code-reviewer`** — expands reviewer context with AC traceability lookups and delays failure discovery until `ship`. Rejected.

## Decision

`devflow.test` Step 6b runs four-level goal-backward verification per acceptance criterion (`Existence`, `Substantive`, `Wired`, `Runtime`) and records verdicts (`PASS`/`PARTIAL`/`FAIL`) bound to the working-tree hash in `verification.md`; `devflow.ship` remains dedicated to code and security review.

## Consequences

- `devflow-state.sh set plan tested` mechanically blocks transition when `verification.md` is missing, stale, or contains any `FAIL`.
- `verifications.jsonl` logs per-AC counts and attempt number on transition to `tested` for first-pass yield telemetry (ADR 0027).
- `PARTIAL` L4 verdicts signal missing runtime/E2E coverage into PR risk scoring (ADR 0033, ADR 0037).
