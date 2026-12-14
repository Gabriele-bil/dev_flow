# 0044 — Blocking correctness findings are proven by a failing test

- **Status:** Accepted
- **Date:** 2026-12-14
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `finding-validator` (ADR 0009) confirms a finding when the cited code *looks* defective and keeps it on doubt ("Uncertain → CONFIRMED"), so a plausible but wrong correctness finding still starts a fix loop or stops `devflow.auto`. The `pr-review-crew` quickstart in `anthropics/claude-quickstarts` (its prove prompt) proves each finding with a test that fails on the new code before acting on it. P1-1 already requires every correctness finding to state input, expected and actual result.
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`review-log --proven/--suspected`); `templates/devflow/scripts/test-metrics.sh` (proven/suspected aggregation); `templates/devflow/agents/test-author.md` (`## Prove mode`)

## Context

ADR 0009 routes every confirmed Critical/Required finding into rework. For correctness findings the validator reads code, it does not run it: confirmation is still an opinion. In run mode a false Required costs a full `implement --fix → test → review` iteration, and a false Critical stops the run. Correctness is the one axis where a cheap, objective proof exists: the finding's own input and expected result, written as a test.

## Options considered

1. **`test-author` in prove mode after the validator.** Confirmed correctness findings go to `test-author` in `<findings>`; it writes one black-box test per finding from the stated input and expected result through the public API (barrier of ADR 0034 unchanged) and runs it under `devflow-state.sh red on`. Fails on its assertion → **proven** (blocking; the test stays as the fix's regression test). Passes, or fails for another reason → **suspected** (reported, not blocking in run mode). Limitation: needs a test command, and covers correctness only.
2. **A new `prove` mode in `finding-validator`.** Keeps one agent, but the validator is read-only by design and would need write access and test execution. Rejected.
3. **Prove every finding, any axis.** Architecture, scope or security findings rarely reduce to one failing test; forcing it would demote real findings to suspected. Rejected.

## Decision

After Step 3b, every CONFIRMED Critical/Required finding on the correctness axis goes to `test-author` in prove mode. Only a finding whose test fails on its assertion keeps blocking; an unproven one is listed as **Suspected** in the gate report, recorded in `reviews.jsonl`, and never stops `devflow.auto` (it becomes a `## Decision flags` entry). Other axes keep the ADR 0009 behavior.

## Consequences

- Ship gains one `test-author` dispatch when correctness findings are confirmed; no test command in `## Commands` → the prove step is skipped and ADR 0009 applies unchanged.
- A proven finding arrives at `implement --fix` with a failing regression test already written (registered as test-owned, so the fix cannot edit it).
- Interactive runs show Suspected findings with the test outcome; the user may still choose to fix them.
- `review-log` records `proven` and `suspected`; `devflow.metrics` shows how many confirmed findings a test actually proved.
- Accepted trade-off: a real bug the test-author cannot reproduce from the finding's text is demoted to Suspected. The finding format of P1-1 (input, expected, actual, verbatim line) keeps that rare, and the report still shows it.
