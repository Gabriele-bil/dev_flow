# 0045 — Acceptance criteria fingerprint locked at plan ready

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** ADR 0005 binds verification and shipping to the working-tree hash, but nothing binds them to the acceptance criteria the plan was written for: an AC edited in `task.md` after `plan ready` (by hand, or by an autonomous step "fixing" a failing test by loosening the spec) passes `tested` and `shipped` unnoticed. The `autonomous-coding` quickstart in `anthropics/claude-quickstarts` treats its feature list the same way ("only `passes` may change").
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (AC fingerprint suite: recorded at `plan ready`, checkbox ticks ignored, `set plan tested` refused on change, `backprop` re-records, `ac-check` exit 2)

## Context

`task.md` is the contract `devflow.test` verifies and `devflow.ship` reviews against. ADR 0031 and ADR 0034 make the test author derive tests from it. If the ACs change silently between plan and test, the verification proves a different promise than the one planned, and the review packet shows the new ACs as if they were the original.

## Options considered

1. **Hash the `## Acceptance Criteria` section at `plan ready`; refuse `tested`/`shipped` on mismatch; re-record on `backprop` and on `plan --revise`.** One field in `plan.md`, checked in `devflow-state.sh` where the status transitions already live. Limitation: plans written before this ADR carry no fingerprint and are not checked.
2. **Diff `task.md` against the commit that set `ready`.** Needs the commit to exist (interactive runs may not commit between plan and test) and breaks on rebases. Rejected.
3. **A skill-only rule ("do not edit ACs after planning").** Prose an autonomous step can rationalize past; the transition script is the only place every path goes through. Rejected.

## Decision

`devflow-state.sh set plan ready` records `**AC fingerprint:**` (hash of `## Acceptance Criteria`, checkbox state ignored) in `plan.md`; `set plan tested` and `set plan shipped` refuse when the ACs changed, unless `--force`; `devflow-state.sh backprop` re-records it; `devflow-state.sh ac-check` exposes the check to the `devflow.test` and `devflow.ship` input contracts.

## Consequences

- Changing an AC after planning goes through `devflow.backprop` (records why, re-records the fingerprint) or `devflow.plan --revise` (re-plans, `set plan ready` re-records it).
- Ticking AC checkboxes is not a change.
- A run that loosened an AC to make a test pass stops at `set plan tested` with the old and new fingerprints in the error.
- Accepted trade-off: pre-existing plans without the field keep today's behavior until their next `plan ready`.
