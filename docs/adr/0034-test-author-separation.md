# 0034 — Separate `test-author` subagent from implementation

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** analysis doc 19 (removed after implementation; see git history) (D1–D4, §1.1, §2); `templates/devflow/skills/devflow-test/SKILL.md` (reads `plan.md`, implement summaries, and implemented function bodies)
- **Enforced by:** `templates/devflow/scripts/test-test-brief.sh` (brief barrier, register, read-audit); `templates/devflow/hooks/tests/test-pre-scope-guard.sh` (`.test-owned` protection during `implement --fix`); `templates/devflow/scripts/test-run-mode.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

Currently the same context (in interactive mode) or a subagent reading implemented files and implement summaries (in `run`/`auto`) writes the tests. Tests derived by reading function bodies tend to mirror implementation misunderstandings rather than catching mismatches against acceptance criteria.

## Options considered

1. **Dedicated `test-author` subagent running in `devflow.test` after implementation, fed only spec + contracts via `test-brief.sh`** — isolates test authoring from implementation bodies with a soft barrier (packet + read audit) and forbids `implement --fix` from editing `test-author` tests without arbitration.
2. **Spawn `test-author` after Slice 1 in parallel with implementation slices** — maximizes TDD separation, but adds pre-implementation failing-test orchestration and noise on evolving contracts. Rejected (D2 of doc 19).

## Decision

A dedicated `test-author` subagent writes tests during `devflow.test` (both interactive and run mode) from a generated test brief containing only `task.md` ACs, `## Test plan`, Slice 1 contracts/public signatures, UI selector contracts, and test registry helpers—never implementation function bodies or implement summaries. When a `test-author` test fails during `implement` or the `ship` fix loop, the implementer cannot alter that test (`run`/`auto` block it, interactive warns); an arbitrator (orchestrator / `finding-validator`) decides whether the bug is in the code, the test, or the spec.

## Consequences

- `test-author` belongs to `devflow.test`, not the parallel slice orchestrator of ADR 0032.
- `run-mode.md` and `model-selection.md` add `test-author` dispatch (`sonnet` default, `opus` on `thorough`, `haiku` for `light` unit tests).
- `pre-scope-guard.sh` protects `test-author`-authored test paths during `implement --fix`.
