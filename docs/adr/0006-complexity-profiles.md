# 0006 — Complexity profiles 0–20 (quick / standard / thorough)

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/complexity-scoring.md`; `templates/devflow/skills/devflow-plan/SKILL.md`; `templates/devflow/skills/devflow-ship/SKILL.md`; `templates/devflow/skills/devflow-test/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`lint plan`); `templates/devflow/skills/devflow-plan/scripts/test-check-plan.sh`; `templates/devflow/scripts/validate-skills.sh`

## Context

Applying full `opus` reviews, dual-reviewer fan-out, and multi-spec E2E gates to trivial copy/config changes wastes tokens and time, while letting the agent arbitrarily choose "lightweight" reviews risks missing security or migration bugs.

## Options considered

1. **Five-signal 0–20 complexity score (`quick` 0–5, `standard` 6–12, `thorough` 13–20) with mandatory `standard` floor for sensitive domains** — computed in `devflow.plan` Step 4d and stored in `plan.md` `**Complexity:**`; scales beautify offer, E2E smoke depth (ADR 0033), `ship` reviewer fan-out (`code-reviewer` only vs `+ security-auditor`), and `model-selection.md` tiers. Limitation: score relies on plan-time file/AC counts before implementation.
2. **User-chosen profile flag on every command** — adds friction and inconsistent depth across team members. Rejected.
3. **Single uniform depth for all features** — either over-spends on small tasks or under-reviews critical changes. Rejected.

## Decision

`devflow.plan` scores every feature 0–20 across five deterministic signals into `quick`, `standard`, or `thorough` (`auth`, `payments`, `security`, `migrations`, or `user input` enforce at least `standard`), and downstream skills (`implement`, `beautify`, `test`, `ship`) scale review axes, E2E checks, and subagent fan-out from that single header field.

## Consequences

- `quick` features skip `security-auditor`, default `beautify` to off, and keep sequential implementation without parallel wave overhead.
- `standard` and `thorough` features automatically enable `security-auditor` in `devflow.ship` and mandatory smoke E2E verification (ADR 0033).
- `devflow.pr` risk scoring (ADR 0037) independently inspects the real git diff to catch `quick` plans that touch core paths.
