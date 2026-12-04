# 0021 — `devflow.auto` commits and pushes the feature branch; `devflow-pr` opens the PR

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/run-mode.md` line 27 ("`git commit` / `push` / open PR — only via `devflow-pr`"); `templates/devflow/skills/devflow-auto/SKILL.md` lines 55 and 59 (status commit and push done both by `devflow-pr` Step 6 and by auto Step 2)
- **Enforced by:** pending: run-mode contract test or `validate-skills.sh` check that the run-mode table and `devflow-auto` agree

## Context

`run-mode.md` allows commit and push only through `devflow-pr`, but `devflow.auto` Step 2 commits and pushes the status files itself, after `devflow-pr` Step 6 already did the same `chore: update task and plan status to pr-opened` commit. The rule and the skill disagree, and the status commit can be attempted twice.

## Options considered

1. **Auto commits and pushes during the run; `devflow-pr` only commits what is left and opens the PR** — progress is on the remote after every step and survives a lost machine or session; the PR is opened once, at the end.
2. **Auto commits locally, only `devflow-pr` pushes** — fewer remote updates, but a run interrupted before `pr` leaves the work only on the local disk. Rejected.
3. **Only `devflow-pr` commits** — matches today's table, but a long autonomous run accumulates one large uncommitted diff. Rejected.

## Decision

Under `devflow.auto`, the orchestrator (main thread, not the step-runner) commits and pushes the feature branch at each step boundary, after the step-runner returns a success `RESULT:` and the status has been written. `devflow-pr` is called once at the end: it commits only if the working tree is dirty, pushes only if the branch is ahead of its remote, then opens the PR and writes the terminal statuses with their final commit and push. `devflow.run` alone keeps the old rule (no commit or push).

## Consequences

- Commits are tree-neutral for verification: `verify-stamp.sh` hashes the working tree content through `git write-tree`, so committing does not invalidate `verification.md` `**Tree:**` or `**Shipped tree:**`.
- Pushes go only to the feature branch from `task.md` `**Branch:**`; `pre-bash-destructive-guard.sh` already blocks force-push to main/master and `--no-verify`.
- Consumer pre-commit hooks run on every step commit: a failing hook is a step failure handled by the escalation ladder, not bypassed.
- Auto Step 2's own status commit disappears; the duplicate is gone.

## Implementation

- `templates/devflow/references/run-mode.md`: split the commit/push row — `devflow.auto` orchestrator allowed (feature branch, step boundaries); `devflow.run` unchanged.
- `templates/devflow/skills/devflow-auto/SKILL.md`: add the step-boundary commit+push; remove the Step 2 status commit; I/O table.
- `templates/devflow/skills/devflow-pr/SKILL.md`: commit-if-dirty and push-if-ahead.
- `validate-skills.sh --strict`, `run-evals.sh` if descriptions change, `build-plugin.sh`.
