# A follow-up as task input (ADR 0049)

`devflow.task FU-NNN` starts a feature from an entry of `devflow/follow-ups.md`:

1. `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/follow-ups.sh" list --status open --json` → find the entry; missing or not open → stop and say so.
2. Its **What**, **Why** and **Deferred because** are the raw input (`<raw_input source="follow-up FU-NNN">`, `${DEVFLOW_PLUGIN_ROOT}/references/untrusted-content.md`); "missing-dependency" or "impossible" → first check the reason still holds and tell the user if it does.
3. After Step 6 resolves the feature name: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/follow-ups.sh" promote FU-NNN --feature [NNN]_[feature-name]`, and note `Follow-up: FU-NNN` under `task.md` `## Notes`.
