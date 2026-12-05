# 0032 — Parallel slice orchestration in implement and run mode

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/16-analisi-orchestratore-implementazione-parallela.md` (D1–D7); `templates/devflow/skills/devflow-implement/SKILL.md` (line 143 serializes `[P]` in run mode); `templates/devflow/agents/step-runner.md` (subagents cannot dispatch subagents); `templates/devflow/references/run-mode.md`
- **Enforced by:** pending: `devflow-state.sh lint` disjointness check across parallel slices, `devflow-state.sh waves` and lock tests in `templates/devflow/scripts/test-devflow-state.sh`, and `validate-skills.sh` check for `slice-implementer` dispatch in `run-mode.md`

## Context

`plan.md` already annotates slices with `deps:` and `[route:]`, yet slices always execute sequentially. Worse, in `devflow.run` / `devflow.auto` `devflow.implement` runs inside a `step-runner` subagent, which cannot spawn child subagents (`[P]` files fall back to sequential execution). Concurrent writes to `plan.md`, `.devflow-state.json`, and global format/analyze commands are also unprotected.

## Options considered

1. **Wave-based DAG orchestrator with disjoint file ownership and a dedicated `slice-implementer` agent** — `devflow.implement` (interactive) and the `run`/`auto` orchestrator (moved out of `step-runner` into the orchestrator thread) schedule independent slices in waves up to `## Parallelism` (default 3, capped by `pre-agent-fanout-cap.sh`), serialize `plan.md`/state writes in the orchestrator with file locking, and run global checks once per wave.
2. **Worktree per slice with parallel git merges** — stronger filesystem isolation, but adds branch/merge-conflict orchestration complexity on every feature. Deferred as a future option if disjoint-ownership proves insufficient.

## Decision

Parallelism operates at the **slice** level (with `[P]` files parallelized inside a slice only when capacity remains below the concurrency cap) on a shared working tree with disjoint file ownership enforced by `devflow-state.sh lint` and `consistency-check.md`. Only the orchestrator writes `plan.md`, `.devflow-state.json`, and `REGISTRY.md`, and runs serialized checks (format/analyze/codegen) once per wave; `slice-implementer` subagents write only their assigned slice files and return a structured `SLICE:` result block. In `devflow.run` and `devflow.auto`, `implement` executes in the orchestrator context (like `devflow.ship`) rather than inside `step-runner`.

## Consequences

- `templates/devflow/references/run-mode.md` (Step dispatch) and `templates/devflow/references/model-selection.md` change contract to host `implement` in the orchestrator and route `slice-implementer` by `[route: light|mid|strong]`.
- `devflow-state.sh` acquires file locking on all state/plan mutations before any parallel consumers run.
- Plans without `deps:`, `quick` profile plans, or `--sequential` runs fall back cleanly to sequential execution.

## Implementation

- `templates/devflow/scripts/devflow-state.sh` (file locking, `waves`, parallel-slice disjointness in `lint plan`) + `templates/devflow/scripts/test-devflow-state.sh`.
- New `slice-implementer` agent in `templates/devflow/agents/` and `orchestration.md` reference in `devflow-implement`.
- Update `templates/devflow/skills/devflow-implement/SKILL.md`, `templates/devflow/skills/devflow-plan/references/plan-template.md`, `templates/devflow/skills/devflow-plan/references/consistency-check.md`.
- Update `templates/devflow/references/run-mode.md`, `templates/devflow/references/model-selection.md`, `templates/devflow/skills/devflow-run/SKILL.md`, `templates/devflow/skills/devflow-auto/SKILL.md`, and `templates/devflow/hooks/pre-agent-fanout-cap.sh`.
