# 0022 — In autonomous runs the orchestrator launches the task and plan reviewers

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-auto/SKILL.md` line 53 (task → plan in **one** step-runner); `templates/devflow/agents/step-runner.md` (subagents cannot launch subagents); analysis F2
- **Enforced by:** pending: check in `validate-skills.sh` that `devflow-auto` dispatches `task-reviewer` and `plan-reviewer`

## Context

`devflow.task` launches `task-reviewer` and `devflow.plan` launches `plan-reviewer`. In `devflow.auto` both skills run inside a `step-runner` subagent, which cannot start subagents, so both reviewers are silently skipped. The skill does not say so.

## Options considered

1. **The orchestrator launches the reviewers between step-runners** — keeps reviewer independence (separate context) and works on both hosts.
2. **The step-runner applies the reviewer checklist inline** — no independence: the author reviews its own output. Rejected.
3. **Declare the skip and rely on ship** — finds problems after implementation, when they cost most. Rejected.

## Decision

`devflow.auto` splits the `task → plan` group into two step-runners. After each one, the orchestrator launches the matching reviewer (`task-reviewer`, then `plan-reviewer`, each followed by `finding-validator` as in the interactive flow) and passes the validated findings to the next dispatch. Critical findings stop the run; Required findings go back to a step-runner for a fix or become `## Decision flags` waivers, as in run mode today.

## Consequences

- One more step-runner dispatch and two reviewer runs per autonomous feature: higher token cost, measured by `subagents.jsonl`.
- The interactive and autonomous paths apply the same gates.
- On Antigravity the reviewers use `invoke_subagent` like the other fan-outs.

## Implementation

- `templates/devflow/skills/devflow-auto/SKILL.md` Step 1: dispatch order, reviewer launch, findings hand-off, I/O table.
- `templates/devflow/references/run-mode.md` → Step dispatch: groups for `devflow.auto`.
- `templates/devflow/agents/task-reviewer.md`, `plan-reviewer.md`: list `devflow.auto` among callers.
- `validate-skills.sh --strict`, `build-plugin.sh`.
