# 0004 — plan.md is authoritative state; .devflow-state.json is a derived cache

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/state-machine.md`; `templates/devflow/scripts/devflow-state.sh`; `templates/devflow/hooks/pre-compact.sh`; `templates/devflow/skills/devflow-resume/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh`; `templates/devflow/hooks/tests/test-pre-compact.sh`

## Context

JSON state files are fast for hooks and telemetry to read, but easily drift or corrupt on interrupted runs, manual edits, or branch switches. Meanwhile `plan.md` already holds human-readable `**Status:**` and `[done]`/`[pending]` markers committed with each feature.

## Options considered

1. **`plan.md` (and `task.md` before planning) as single source of truth; `.devflow-state.json` as atomic merged derived cache** — scripts and skills derive transitions and progress directly from Markdown via `devflow-state.sh`, while hooks cache fast lookups without overwriting unknown keys. Limitation: scripts must parse Markdown headers cleanly and maintain lock discipline on updates.
2. **`.devflow-state.json` as authoritative state** — fast lookups, but diverges silently from `plan.md` when users edit plans or switch branches. Rejected.
3. **Markdown only with no JSON cache** — prevents drift, but forces hooks (`session-start.sh`, `observe.sh`) to scan all feature directories on every turn. Rejected.

## Decision

`plan.md` (`**Status:**` and `[done]`/`[pending]` File List markers) and `task.md` (`**Status:**`, `**Branch:**`, `**Blockers:**`) are authoritative; `.devflow-state.json` is strictly a derived cache synchronized atomically by `devflow-state.sh` (`set`, `sync`, `mark-done`) and `hooks/pre-compact.sh`.

## Consequences

- Whenever `.devflow-state.json` conflicts with `plan.md`, `plan.md` wins and `devflow.resume` reconciles via `devflow-state.sh sync`.
- Skills never edit `**Status:**` lines or `.devflow-state.json` directly; all transitions pass through `devflow-state.sh` legal-transition guards (exit 2 on invalid jump).
- Concurrent writers use `df_lock` / `df_json_update` to preserve independent cache keys (`app`, `branch`, `progress`, `done_files`, `pending_files`).
