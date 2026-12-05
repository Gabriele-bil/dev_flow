# 0010 — Run mode: marker file, step-runner subagents, and decision flags

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/run-mode.md`; `templates/devflow/agents/step-runner.md`; `templates/devflow/skills/devflow-run/SKILL.md`; `templates/devflow/skills/devflow-auto/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`run arm|feature|bump|disarm`); `templates/devflow/scripts/validate-skills.sh`

## Context

Autonomous pipeline runs (`/devflow.run`, `/devflow.auto`) previously risked saturating the parent conversation's context window across steps or silently overriding interactive safety contracts when a step paused to ask the user.

## Options considered

1. **`.devflow-run.json` opt-in marker + isolated `step-runner` subagents + explicit `## Decision flags` in `plan.md`** — step skills switch to non-interactive defaults only when `.devflow-run.json` exists, step bodies stay isolated inside `step-runner` contexts returning `RESULT:`, and every minor ambiguity is logged in `## Decision flags` while major discrepancies halt immediately. Limitation: requires `jq` to arm `.devflow-run.json` and host support for subagents (graceful single-context fallback otherwise).
2. **Honor autonomous flags passed purely in chat prose** — impossible for scripts and hooks (`pre-bash-stamp-guard.sh`, `session-start.sh`) to observe reliably across compactions. Rejected.
3. **Run all steps inline in the orchestrator context** — simpler dispatch, but exhausts context before `test`/`ship` on real features. Rejected.

## Decision

Autonomous execution is strictly opt-in via `.devflow-run.json` (`devflow-state.sh run arm`), executes pipeline steps inside `step-runner` subagents communicating on disk (`plan.md`, `.checkpoint.json`, `.devflow-verify.json`), records non-blocking defaults in `## Decision flags`, and disarms `.devflow-run.json` on every exit path.

## Consequences

- Without `.devflow-run.json`, every step skill strictly enforces interactive rules regardless of prior conversation text.
- Unconsumed stale `.devflow-run.json` markers from crashed sessions block silent re-arming and route through `devflow.resume` (ADR 0023) or explicit user disarm.
- Host-dispatched subagents cannot spawn nested subagents, motivating ADR 0022 for orchestrator-dispatched `task-reviewer` / `plan-reviewer` in `devflow.auto`.
