# 0009 — Ship review through subagent fan-out and finding-validator

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-ship/SKILL.md`; `templates/devflow/agents/code-reviewer.md`; `templates/devflow/agents/security-auditor.md`; `templates/devflow/agents/finding-validator.md`; `templates/devflow/hooks/pre-agent-fanout-cap.sh`
- **Enforced by:** `templates/devflow/hooks/tests/test-pre-agent-fanout-cap.sh`; `templates/devflow/skills/devflow-ship/scripts/test-review-packet.sh`; `templates/devflow/scripts/test-devflow-state.sh` (`review-log`)

## Context

Inline self-review in the implementation thread suffers from confirmation bias, while unbounded parallel subagents saturate quotas or surface hallucinated blocking findings that trigger unnecessary rework loops.

## Options considered

1. **Read-only reviewer fan-out (`code-reviewer`, plus `security-auditor` from `standard` up) on a shared `.devflow-review-packet.md` + `finding-validator` challenge on Critical/Required findings, capped by `pre-agent-fanout-cap.sh`**. Limitation: requires subagent support on the host (single-context fallback when unavailable).
2. **Inline review in main thread** — retains author bias and consumes implementation context. Rejected.
3. **Unfiltered multi-agent review without validator** — false-positive Critical/Required findings stall autonomous runs and waste fix-loop iterations. Rejected.

## Decision

`devflow.ship` builds `.devflow-review-packet.md`, dispatches `code-reviewer` (and `security-auditor` for `standard`/`thorough`) within the `pre-agent-fanout-cap.sh` limit, challenges blocking findings via `finding-validator` against cited files/specs, and routes confirmed rework by target (`implement`, `plan`, or `spec`).

## Consequences

- Confirmed Critical findings block `shipped`; confirmed Required findings route cleanly to `implement --fix → test` (or bounded autonomous grader loop in `run`/`auto`), `plan --revise`, or `devflow.backprop`.
- Confirmed fixed findings feed `devflow/playbook.md` `candidate` entries (ADR 0036).
- `reviews.jsonl` records Critical/Required/Optional counts and `discarded_by_validator` per ship synthesis (ADR 0027).
