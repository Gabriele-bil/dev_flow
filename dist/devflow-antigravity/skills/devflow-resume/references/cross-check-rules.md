# Cross-Check Rules (`devflow.resume` Step 2)

Trust order: `plan.md` > `.devflow-state.json` > `handoff.md`.

| Check | Inconsistent when | Action |
| --- | --- | --- |
| Status valid | value not in `state-machine.md` table | Step 2b — propose reset (ask) |
| Status vs markers | `implemented`+ but `[pending]` entries remain | Step 2b — propose reset to `implementing` (ask) |
| Status `blocked` | escalation ladder Level 5 | Step 2b — unblock |
| Status vs state file | state file `plan_status` ≠ `plan.md` Status, or state file missing/corrupt | trust `plan.md`; `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [F]` (corrupt → `rm .devflow-state.json` first); note drift in Step 3 |
| `tested` / `shipped` status | `verification.md` missing or Result FAIL | Step 2b — propose reset to `beautified` (`implemented` when beautify was skipped) via `set plan <status> --force`, next step `devflow.test` (ask) |
| Feature in state file | `devflow/features/<feature>/` absent | `sync` on resolved feature; note in Step 3 |
| Handoff coherence | `handoff.md` `**Reason:** blocked`, `**Step:**` target ≠ `next_step`, or `**Written:**` older than `saved_at` | flag as blocked or stale/incoherent in Step 3 (`plan.md` wins) |
| Codebase drift | `resume-position.sh` / `devflow-state.sh drift` lists planned files changed since `**Verified at:**` | note affected entries in Step 3; re-verify symbols/contracts on re-entry (contradiction → propose `devflow.plan`) |
