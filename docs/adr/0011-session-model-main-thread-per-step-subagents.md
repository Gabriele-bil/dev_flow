# 0011 — Session model in the main thread, per-step models in subagents

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/model-selection.md`; `templates/devflow/hooks/pre-model-switch.sh`; `templates/devflow/agents/step-runner.md`; `templates/devflow/agents/slice-implementer.md`
- **Enforced by:** `templates/devflow/scripts/validate-skills.sh` (rejects `model:` on core skills); `templates/devflow/hooks/tests/test-pre-model-switch.sh`; `scripts/builders/build-antigravity.sh`

## Context

Setting `model:` inside core `SKILL.md` frontmatter switches the main conversation model mid-session, invalidating the prompt cache across turns, whereas keeping a single heavy model for every subagent inflates cost on routine `light` slices or docs/tests checks.

## Options considered

1. **Main thread stays on the user's session model (core skills use `effort:` only); subagents pick explicit per-step / per-tier models (`haiku`/`sonnet`/`opus`, mapped to Antigravity `flash_lite`/`inherit`/`pro`)** — preserves main-thread prompt cache and isolates tier routing to subagent dispatches. Limitation: Antigravity subagent tier mapping happens at build time in `build-antigravity.sh`.
2. **Allow `model:` overrides in core `SKILL.md` files** — busts prompt cache at every skill invocation. Rejected.
3. **Single static model across all subagents** — wastes `opus` tokens on `quick` or `light` leaf tasks. Rejected.

## Decision

Core pipeline skills run on the active session model and never declare `model:` in frontmatter; subagents (`step-runner`, `slice-implementer`, reviewers, `test-author`, `doc-keeper`, `pr-risk-assessor`) select `haiku`/`sonnet`/`opus` (or Antigravity equivalents) per `@devflow/references/model-selection.md`, guarded by `pre-model-switch.sh`.

## Consequences

- `validate-skills.sh --strict` fails if any core `SKILL.md` declares `model:`.
- `slice-implementer` and `step-runner` honour `[route: light|mid|strong]` and complexity tiers without disturbing the parent session cache.
- Mid-session model switches inside the main thread are guarded by `pre-model-switch.sh` and logged to `model-switch.jsonl`.
