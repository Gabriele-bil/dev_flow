# 0002 — User-gated pipeline; skills do not chain each other except listed orchestrators

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/orientation.md` ("User orchestrates; only `ship`, `run`, `auto`, `hotfix` chain other skills"); `templates/devflow/skills/devflow-implement/SKILL.md`; `templates/devflow/skills/devflow-test/SKILL.md`; `docs/architecture.md`
- **Enforced by:** `templates/devflow/scripts/validate-skills.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

Automatic skill-to-skill chaining without explicit stops hides bad assumptions early in the pipeline (`task` / `plan`) until hundreds of lines of wrong code are already written, and makes context boundaries opaque.

## Options considered

1. **User-gated step skills + explicit opt-in orchestrators (`ship`, `run`, `auto`, `hotfix`)** — each core step stops with a structured Next-step prompt unless the user explicitly invoked an orchestrator (or accepted `beautify` offered at `implement` exit). Limitation: interactive mode requires manual `/devflow.<step>` invocations between steps.
2. **Always auto-advance from `task` to `pr`** — fewer commands for happy paths, but removes human checkpoints on scope and design. Rejected.
3. **Purely isolated steps with zero orchestrators** — preserves gates, but forces manual supervision across long multi-step runs and ship fix loops. Rejected.

## Decision

Interactive step skills end cleanly and hand control back to the user (`orientation.md`), never auto-chaining the next step; only the explicitly listed orchestrators (`ship`, `run`, `auto`, `hotfix`) — plus the user-accepted `beautify` offer at `devflow.implement` exit and `devflow-ship` fix loops — chain downstream skills.

## Consequences

- Human checkpoints remain intact between `task → plan → implement → test → ship → pr` by default.
- Adding or changing skill triggers or orchestrator chaining must preserve `orientation.md` and pass `run-evals.sh`.
- Autonomous chaining requires explicit user invocation of `/devflow.run` or `/devflow.auto` (armed via `.devflow-run.json`).
