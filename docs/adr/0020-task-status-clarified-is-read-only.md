# 0020 — The `clarified` task status is read, never written

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/state-machine.md` (line 80: "read, never written"); `templates/devflow/scripts/devflow-state.sh` (line 124 accepts `draft>clarified`); `feat!` 2026-11-05 removing the clarify command
- **Enforced by:** pending: test in `templates/devflow/scripts/test-*` that `devflow-state.sh set task clarified` exits 2

## Context

The former clarify command was folded into `devflow.task`. The state machine says `clarified` is legacy and never written, but `devflow-state.sh` still accepts the `draft → clarified` transition, so a skill or a user can write a status that no step produces or expects.

## Options considered

1. **Read-only legacy status** — `draft → done` is the only written path; `clarified` is still parsed and may still move to `done`.
2. **Reinstate `clarified`** as a real step (e.g. after `task-reviewer`) — adds a status with no owner skill and a new routing case. Rejected.

## Decision

`task.md` statuses written by DevFlow are `draft` and `done`. `devflow-state.sh` rejects `draft>clarified` with exit 2; it keeps `clarified` in `TASK_STATUSES` for reading and keeps `clarified>done` so legacy features can finish.

## Consequences

- Legacy features with `clarified` keep working (`next_step` = `devflow.plan`).
- No skill may write `clarified`; `state-machine.md` needs no change.

## Implementation

- `templates/devflow/scripts/devflow-state.sh`: remove `"draft>clarified"` from the legal transition case.
- Test for the rejection; run `bash templates/devflow/scripts/run-hook-tests.sh`, then `bash scripts/build-plugin.sh`.
