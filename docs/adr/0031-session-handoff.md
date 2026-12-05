# 0031 — Session handoff at pipeline boundaries (amends 0023)

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/21-analisi-handoff-sessioni.md` (D1–D10); `docs/adr/0023-resume-diagnoses-and-hands-off.md`; `templates/devflow/references/state-machine.md`; `templates/devflow/hooks/session-start.sh`; `templates/devflow/hooks/lib/payload.sh` (missing `source` field)
- **Enforced by:** pending: `devflow-state.sh handoff` unit tests in `templates/devflow/scripts/test-devflow-state.sh` and hook tests for `session-start.sh` / Stop fallback in `templates/devflow/hooks/tests/`

## Context

`handoff.md` is currently written only under context pressure in `implement`/`test`/`run`, deleted immediately when `devflow.resume` reads it, and bypassed on `/clear` because `session-start.sh` does not inspect `source` or handoff coherence. ADR 0023 also makes `devflow.resume` the mandatory entry point whenever an `handoff.md` exists, forcing an extra command even when state is clean.

## Options considered

1. **Extend `handoff.md` with script-owned State, write at every step boundary, mark `Consumed` instead of deleting, and enter directly on coherent state** — keeps one file, splits deterministic state (`devflow-state.sh handoff`) from concise narrative (`<= 60` lines), and routes clean `/clear` restarts directly to the next step while keeping `devflow.resume` for drift or blocks.
2. **Keep pressure-only handoffs deleted on read and always require `devflow.resume`** — loses conversational context between steps (`plan` → `implement`) and adds friction to intentional `/clear` boundaries. Rejected.

## Decision

Amends `docs/adr/0023-resume-diagnoses-and-hands-off.md` on two points: `handoff.md` is marked `**Consumed:** <ts>` rather than deleted on read (and cleaned up only by `devflow.pr`), and when `handoff.md` is coherent with `plan.md` the new session enters the next pipeline step directly (via `session-start.sh` / `orientation.md`) instead of going through `devflow.resume`. `devflow-state.sh handoff write|show|consume|lint` owns the generated `## State` block and ~60-line budget; skills write narrative handoffs at step boundaries, large-plan slice boundaries, context pressure, Level 5 blocks, and explicit user pauses (`## Sessions` in `devflow/config.md` controls `/clear` prompts). In run/auto mode, step-runner prompts carry `Handoff:` and the orchestrator writes a recovery handoff after each dispatch.

## Consequences

- `devflow.resume` remains read-only on artifacts (per ADR 0023) and focuses on drift, stale `.devflow-run.json`, and `blocked` plans.
- A lightweight synchronous fallback in the Stop hook writes the generated `## State` block if a session ends after a state change without a newer narrative handoff.
- `hooks/lib/payload.sh` exposes `DF_SOURCE` so `session-start.sh` distinguishes fresh starts, `/clear`, and `compact`.

## Implementation

- `templates/devflow/scripts/devflow-state.sh` (`handoff write|show|consume|lint`) + `templates/devflow/scripts/test-devflow-state.sh`.
- `templates/devflow/references/state-machine.md` (extended schema), `templates/devflow/references/orientation.md`, `templates/devflow/skills/devflow-resume/SKILL.md`.
- `templates/devflow/hooks/lib/payload.sh` (`DF_SOURCE`), `templates/devflow/hooks/session-start.sh`, new Stop fallback hook + `templates/devflow/hooks/hooks.json` + hook tests.
- Pipeline `SKILL.md` entry/exit handoff instructions, `templates/devflow/skills/devflow-setup/SKILL.md` (`## Sessions` optional config), `templates/devflow/references/run-mode.md`, `templates/devflow/agents/step-runner.md`, `templates/devflow/scripts/metrics.sh`.
