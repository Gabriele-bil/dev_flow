# 0032 — Parallel slice orchestration in implement and run mode

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** analysis doc 16 (removed after implementation; see git history) (D1–D7); `templates/devflow/skills/devflow-implement/SKILL.md` (line 143 serializes `[P]` in run mode); `templates/devflow/agents/step-runner.md` (subagents cannot dispatch subagents); `templates/devflow/references/run-mode.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`waves`, `ready_slices`, `parallel-cfg`, `lint plan` slice disjointness, `slice-log`, concurrent lock); `templates/devflow/hooks/tests/test-pre-agent-fanout-cap.sh`; `templates/devflow/scripts/test-run-mode.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

`plan.md` already annotates slices with `deps:` and `[route:]`, yet slices always execute sequentially. Worse, in `devflow.run` / `devflow.auto` `devflow.implement` runs inside a `step-runner` subagent, which cannot spawn child subagents (`[P]` files fall back to sequential execution). Concurrent writes to `plan.md`, `.devflow-state.json`, and global format/analyze commands are also unprotected.

## Options considered

1. **DAG orchestrator with disjoint file ownership and `slice-implementer` agent (wave barrier evolving in Phase 5 to availability queue)** — `devflow.implement` (interactive) and the `run`/`auto` orchestrator schedule ready slices up to `## Parallelism` (`max_slices` default `3`, capped by `pre-agent-fanout-cap.sh`). Phase 5 (Doc 16 Fase 5) defaults `scheduling: availability` (`devflow-state.sh waves --json` `.ready_slices` dispatches downstream slices as soon as their direct `deps:` complete), while retaining `scheduling: wave` in `devflow/config.md` for repositories preferring wave barriers.
2. **Worktree per slice with parallel git merges** — stronger filesystem isolation, but adds branch/merge-conflict orchestration complexity on every feature. Deferred as a future option if disjoint-ownership proves insufficient.

## Decision

Parallelism operates at the **slice** level (with `[P]` files parallelized inside a slice only when capacity remains below the concurrency cap) on a shared working tree with disjoint file ownership enforced by `devflow-state.sh lint` and `consistency-check.md`. Only the orchestrator writes `plan.md`, `.devflow-state.json`, and `REGISTRY.md`, reconciles per-slice completion (`mark-done` + `.ready_slices` queue backfill under `scheduling: availability`, or wave barrier under `scheduling: wave`), and runs final serialized checks (`format`/`analyze`/`codegen`) on drain/wave completion; `slice-implementer` subagents write only their assigned slice files and return a structured `SLICE:` result block. In `devflow.run` and `devflow.auto`, `implement` executes in the orchestrator context (like `devflow.ship`) rather than inside `step-runner`.

## Consequences

- `templates/devflow/references/run-mode.md` (Step dispatch) and `templates/devflow/references/model-selection.md` change contract to host `implement` in the orchestrator and route `slice-implementer` by `[route: light|mid|strong]`.
- `devflow-state.sh` acquires file locking on all state/plan mutations before any parallel consumers run.
- Plans without `deps:`, `quick` profile plans, or `--sequential` runs fall back cleanly to sequential execution.
