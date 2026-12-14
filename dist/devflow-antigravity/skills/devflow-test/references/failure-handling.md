# Failure Handling (`devflow.test` Step 3–6)

Read when a unit/integration run fails, times out, a `test-author` test disputes the code, or context pressure hits. E2E specs follow `references/e2e-policy.md` instead (fix ×3 → quarantine).

## Unit test retries

- Max 3 attempts per failing test
- Attempt 1: analyze failure output and fix test or implementation (failure in untouched module or intermittent → run **Paired Control** isolation check per `${DEVFLOW_PLUGIN_ROOT}/references/testing-patterns.md` before patching)
- Attempt 2: verify mocks and dependencies correctly set up
- Attempt 3: isolate and fix root cause
- After each failed attempt: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" checkpoint --step devflow.test --error "<error> — <what was tried>"` — resume/recovery skip already-tried fixes
- After 3 attempts: escalate per `${DEVFLOW_PLUGIN_ROOT}/references/escalation-ladder.md` — Level 2 debug mode (one hypothesis, minimal probe), Level 3 re-approach (question plan step), Level 5 block with stuck-report. Never mark a failing test as passing

## Timeouts

Runs killed after 15 min for `e2e*`, 30 min otherwise (`✗ <name>: TIMEOUT`, exit 124): desktop or device run waiting on window focus, permission dialog or missing device hangs instead of failing — read log tail and fix that cause before re-running; pass `--timeout N` only for a suite genuinely slower.

## Arbitration of failing tests (ADR 0034)

If a `test-author` test fails because of code vs test vs spec disagreement (after `implement` / `--fix`):

- Implementer may **never** rewrite `test-author` tests (`pre-scope-guard.sh` denies in run mode, warns interactively).
- Interactive main session or run-mode orchestrator (escalating ambiguous cases to `${DEVFLOW_PLUGIN_ROOT}/agents/finding-validator.md`) arbitrates against `task.md` AC wording (max 2 rounds per test → Escalation Ladder Level 5; ambiguous AC → `devflow.backprop`).
- Route fix to `implement --fix` OR `test-author`.
- Log: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/test-brief.sh" log [NNN] --phase arbitration --test "<path>" --verdict <code|test|spec> --rounds <N>`.

## Context pressure

Host compaction warning, long retry session → write `devflow/features/[NNN]_[feature-name]/handoff.md` via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step devflow.test --next devflow.test --reason context-pressure --body -` (`${DEVFLOW_PLUGIN_ROOT}/references/handoff-file.md`), stop, tell user: restart session + `devflow.resume`.
