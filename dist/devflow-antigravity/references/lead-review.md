# Lead / PM Review Gate Protocol

Shared by `devflow.task` (Step 5b) and `devflow.plan` (Step 4f).

## Dispatch Rules

- **Interactive only:** skip when `.devflow-run.json` exists (`step-runner` cannot dispatch subagents; orchestrator runs reviewers between steps).
- **Challenge pass:** any blocking finding (`required` for `task-reviewer`; `critical`/`major` for `plan-reviewer`) is verified by `${DEVFLOW_PLUGIN_ROOT}/agents/finding-validator.md` before forcing rework.
- **Outcomes:**
  - `DISCARDED` → drop and list in final notify with validator evidence.
  - `CONFIRMED (proven)` → fix draft directly (never override deliberate documented decisions on opinion alone).
  - `CONFIRMED (suspected)` → ask user via `ask_question`.
  - `nit` / `minor` → apply inline when cheap; no re-dispatch.
- Record verdict via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" gate [NNN] --gate <task-review|plan-review> --verdict <lgtm|issues> --findings <N>`.
