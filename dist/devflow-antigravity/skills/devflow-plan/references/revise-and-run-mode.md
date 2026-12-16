# Revise mode & run mode (`devflow.plan`)

Read when `--revise <findings>` is passed, or when `.devflow-run.json` exists (run mode, contract `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md`).

## `--revise <findings>`

Re-entry from `devflow.ship` or mid-implement reset.

- **Input:** resolved feature past `ready` without `--revise` → stop, report status. With `--revise`: confirm reset with user, then `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan ready [NNN]` when `plan.md` Status ∈ `implemented | beautified | tested | shipped` (use `--force` if Status == `implementing`).
- **Step 5 (write):** amend `plan.md` in place (never recreate), reset touched `[done]` entries to `[pending]`, append `## Deviations`, increment `**Plan reworks:**`. Same verification chain as a first plan (`check-plan.sh`, `lint plan`, `waves`, `sync`).
- `plan.md` already `ready` and no task subtasks changed → re-run only with `--revise` or when plan needs updating.

## Run mode (`.devflow-run.json` present)

- **Step 4f (lead review):** skip here — plan runs inside a step-runner, which never dispatches subagents (one delegation level, by design). `devflow.auto` launches `plan-reviewer` from the orchestrator after the plan step-runner returns (`devflow-auto` Step 1, item 2). Step 5b still runs.
- **Step 5 (Open questions):** a genuine **Open questions** entry (plan-level ambiguity, not a constitution violation) does not escalate — default + `## Decision flags` entry per `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md` → **Decision flags**; keep Status `ready`. Constitution Gate Critical/Required violations are the one exception — those stop regardless of mode (`references/constitution-gate.md`).
- **Step 5b (consistency check):** always run, no prompt. Critical → stop (major discrepancy); Required → fix `plan.md` or waiver in `## Decision flags`.
- **Writes:** `plan.md` `## Decision flags` (resolved Open questions).
- Antigravity `ArtifactMetadata` mirror (Step 5) is interactive-only — skip in run mode.
