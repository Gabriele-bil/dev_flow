# 0023 — `devflow.resume` diagnoses and hands off; the stuck-report is a file

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-resume/SKILL.md` (frontmatter `disallowed-tools: Write, Edit, NotebookEdit`; Step 2b looks for `🛑 BLOCKED` in `handoff.md`; Step 4 re-enters the next skill inline); `templates/devflow/references/escalation-ladder.md` line 14 (Level 5 emits the stuck-report to the user only); analysis F3, F4
- **Enforced by:** `templates/devflow/scripts/validate-skills.sh` (checks `devflow-resume` keeps `disallowed-tools: Write, Edit`, hands off command instead of inline execution, uses `handoff consume`, and `references/escalation-ladder.md` Level 5 persists stuck-report via `handoff write`); `templates/devflow/scripts/test-devflow-state.sh` (`handoff blocked`)

## Context

`devflow.resume` cannot write files, yet Step 4 runs the next pipeline skill (e.g. `devflow.implement`) inline, which needs Write/Edit. Step 2b searches the stuck-report in `handoff.md`, but escalation Level 5 only prints it, so after a restart the report is gone.

## Options considered

1. **Resume diagnoses, resyncs and hands off** — state changes go through `devflow-state.sh` (Bash), then resume names the exact command to run next. Stays read-only on artefacts.
2. **Resume executes the next skill inline** — remove `disallowed-tools`; one command instead of two, but resume becomes a second entry point to every skill, with that skill's whole contract to honour. Rejected.

## Decision

`devflow.resume` keeps `disallowed-tools: Write, Edit, NotebookEdit`. It reads state, resyncs or unblocks through `devflow-state.sh` (user-confirmed as today), deletes consumed `handoff.md` and stale `.devflow-run.json`, and ends by printing the command to run (`/devflow.<step> …`). Escalation Level 5 writes the stuck-report into `devflow/features/NNN_name/handoff.md` as well as printing it.

## Consequences

- The user types one more command after resume; in exchange resume cannot partially execute a skill outside its contract.
- The stuck-report survives restarts and compaction; resume Step 2b finds it.
- `handoff.md` gains a stuck-report section in its schema (`state-machine.md` → Handoff file).
