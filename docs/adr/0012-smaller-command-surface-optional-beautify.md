# 0012 — Smaller command surface: clarify/analyze/rollback/recovery removed, beautify optional

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/flows/01-panoramica.md`; `templates/devflow/references/orientation.md`; `templates/devflow/skills/devflow-implement/SKILL.md`; `templates/devflow/skills/devflow-resume/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/validate-skills.sh`; `templates/devflow/scripts/validate-doc-links.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

Having separate slash commands for `clarify`, `analyze`, `rollback`, `recovery`, and mandatory `beautify` inflated the trigger surface, caused NL routing collisions in `run-evals.sh`, and encouraged users to invoke overlapping recovery/pre-flight commands.

## Options considered

1. **Fold `clarify` into `devflow.task`, `analyze` into `devflow.plan` Step 5b, `rollback`/`recovery` into `devflow.resume` + git checkpoints, and make `devflow-beautify` an optional step offered at `devflow.implement` exit** — shrinks public commands while preserving every capability inside a single coherent step. Limitation: legacy `clarified` task statuses remain readable in `devflow-state.sh` (ADR 0020).
2. **Keep aliases for removed commands** — retains routing ambiguity and double maintenance in `agent.yaml` and `evals/`. Rejected.

## Decision

The removed commands (`clarify`, `analyze`, `rollback`, `recovery`) are not exposed as skills or aliases, and `devflow-beautify` is an optional exit offer from `devflow.implement` (and opt-in `--beautify` in `devflow.auto`) rather than a mandatory pipeline command.

## Consequences

- `validate-skills.sh --strict` and `validate-doc-links.sh` fail on any stray `devflow.<removed>` reference.
- `run-evals.sh` enforces clean trigger separation across the streamlined public command set.
- `implemented → tested` is a legal state-machine transition alongside `implemented → beautified → tested` (ADR 0004).
