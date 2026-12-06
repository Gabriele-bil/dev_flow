# 0019 — Tier-2 routing evals gate skill descriptions

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/evals/README.md`; `templates/devflow/scripts/run-evals.sh`; `templates/devflow/agent.yaml`; `templates/devflow/CONTRIBUTING.md`
- **Enforced by:** `templates/devflow/scripts/run-evals.sh`; `templates/devflow/scripts/validate-skills.sh`

## Context

Modifying or adding core `SKILL.md` descriptions in prose frequently introduces overlapping trigger keywords across commands (`task` vs `brainstorm` vs `blueprint`, `docs` vs `discover` vs `learn`), silently degrading natural-language skill routing without failing unit tests.

## Options considered

1. **Deterministic Tier-2 lexical evals (`run-evals.sh`) checking pairwise Jaccard description collisions (`>= 75%` error, `>= 50%` warn), positive/negative prompt top-k routing in `evals/cases/*.json`, and `agent.yaml` catalog sync** — zero token cost, CI-safe, and catches regressions on every skill edit. Limitation: lexical bag-of-words overlap approximates semantic routing rather than testing live LLM calls.
2. **Manual review of `description:` diffs** — misses subtle token collisions across 24+ core skills. Rejected.
3. **LLM-based evals on every PR** — slow, non-deterministic, and expensive in CI. Rejected (reserved for optional Tier-3 headless benchmarks).

## Decision

Every NL-invocable core skill must have an `evals/cases/<skill>.json` suite (at least 3 positive and 2 negative prompts) and a matching entry in `templates/devflow/agent.yaml`; `run-evals.sh` gates description collisions, top-k trigger ranking, and filesystem-to-catalog parity.

## Consequences

- Adding or rewording any core skill description requires running `bash templates/devflow/scripts/run-evals.sh`.
- Skills with `disable-model-invocation: true` skip NL trigger routing while still participating in pairwise collision and catalog drift checks.
- `agent.yaml` cannot drift from `skills/`, `adapters/`, `agents/`, or `references/` on disk.
