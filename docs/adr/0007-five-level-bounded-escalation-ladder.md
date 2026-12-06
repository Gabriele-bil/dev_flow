# 0007 — Five-level bounded escalation ladder

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/escalation-ladder.md`; `templates/devflow/references/state-machine.md`; `templates/devflow/skills/devflow-implement/references/orchestration.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`handoff write` blocked, `checkpoint`); `templates/devflow/scripts/validate-skills.sh`

## Context

Previously each pipeline skill defined ad-hoc `retry 3x` clauses that either looped endlessly on failing commands or abandoned work without recording tried hypotheses, leaving `devflow.resume` without diagnostic context.

## Options considered

1. **Single five-level bounded escalation ladder (`Retry(3) → Debug(2 hypotheses) → Re-approach → Decompose → Block + stuck-report`)** — shared across `implement`, `beautify`, `test`, and `slice-implementer`, recording tried errors in `.checkpoint.json` and writing a Level 5 `blocked` `handoff.md` via `devflow-state.sh`. Limitation: interactive mode prompts before Level 4/5 while run mode hard-stops at Level 4/5.
2. **Per-skill retry counters in prose** — inconsistent bounds and duplicated failure guidance across skills. Rejected.
3. **Fail-fast on first error** — forces manual intervention on trivial compiler/lint fixes. Rejected.

## Decision

All pipeline failure recovery follows `@devflow/references/escalation-ladder.md`: max 3 materially different retries (Level 1), max 2 debug-mode hypotheses (Level 2), one plan-aligned re-approach (Level 3), slice decomposition (Level 4), and explicit `blocked` state with a structured stuck-report in `handoff.md` (Level 5).

## Consequences

- Agents never repeat identical failing commands indefinitely; every retry records `errors_tried` in `.checkpoint.json`.
- Level 3 `[discarded]` approaches and Level 5 stuck-reports feed `devflow/playbook.md` `candidate` entries (ADR 0036).
- Parallel wave failures apply the ladder per slice while allowing independent slices in the active wave to complete (ADR 0032).
