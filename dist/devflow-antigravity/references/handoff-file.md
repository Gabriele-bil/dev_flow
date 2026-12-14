# Handoff File (session & context pressure)

Split out of `state-machine.md` so a skill loads only the contract it needs; statuses, transitions and the state file schema stay there.

`devflow/features/[NNN]_[name]/handoff.md` — extended session handoff combining deterministic script-owned state (`## State`) with concise narrative context (≤60 lines total). Written via `devflow-state.sh handoff write` on context pressure (host compaction warning, >20 files in a large plan), Level 5 escalation block (`Reason: blocked` with stuck-report), and session boundaries.

```markdown
# Handoff — [NNN]_[feature-name]

**Written:** [ISO-8601 UTC] · **Step:** [from] → [to] · **Reason:** [planned-boundary | slice-boundary | context-pressure | user-pause | blocked | auto-fallback]
**Consumed:** —

<!-- generated: devflow-state.sh handoff (do not edit) -->
## State
Plan status: [status] → next: [command]
Progress: [done]/[total] files[ · Slices: ...]
Stamps: [stamp summary] · Verified at: [date or —]
Checkpoint decisions: [decisions or —]
<!-- /generated -->

## Done this session
- [facts with file/artifact refs, ≤ 8 lines]

## Next action
[single concrete command + entry point]

## Read first
- [minimum files/sections to reload; may state what NOT to re-read]

## Carry forward
- [constraints/preferences not in plan.md, task.md, checkpoint, or playbook]

## Open questions
- [ ] [carried forward across rewrites until resolved]

## Dead ends
- [discarded approaches + errors tried; carried forward across rewrites until resolved]
```

`Reason` ∈ `planned-boundary` · `slice-boundary` · `context-pressure` · `user-pause` · `blocked` (Level 5 stuck-report) · `auto-fallback`.

Lifecycle:

- Written via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step <from> --next <to> --reason <r> --body <file|->` (auto-carries unresolved `## Open questions` and `## Dead ends` from prior `handoff.md`; validated by `handoff lint`).
- State-only refresh via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff refresh [F]` — regenerates the `## State` block and adds `**Refreshed:** <ts>`, leaving `Written`/`Step`/`Reason`, `Consumed` and every narrative section untouched (Stop fallback on an unconsumed handoff, orchestrator lifebuoy). A consumed handoff is never refreshed: the Stop fallback replaces it with a fresh state-only `auto-fallback` handoff. Coherence checks use the later of `Written` and `Refreshed`.
- Marked consumed via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [F] [--via <resume|step|session-start>]` (`**Consumed:** <ISO-8601 UTC>` — never deleted on read).
- Deleted by `devflow.pr` Step 2 before staging (along with `.handoffs/` when `archive: on`) — never committed.

**Boundary & user-pause protocol (ADR 0031):**
- **Optional `## Sessions` in `devflow/config.md` (P6):** keys `handoff` (`step` default \| `pressure` \| `off`), `suggest_clear` (`heavy` default \| `always` \| `never`), `slice_break_files` (`8` default), `archive` (`off` default \| `on`). Missing section/key uses defaults; Level 5 `blocked` handoffs remain mandatory.
- **Step entry:** when `devflow/features/[NNN]_[name]/handoff.md` exists with `**Consumed:** —`, read it first, load `## Read first` before general Step 1 docs (skipping files marked irrelevant), obey `## Carry forward` like `devflow/context/constitution.md`, and run `devflow-state.sh handoff consume [F] --via step`.
- **Step exit:** unless `handoff` is `off` or `pressure`, write `handoff.md` (`--reason planned-boundary`) and suggest `/clear` per `suggest_clear` (`heavy` suggests `/clear` on `plan → implement`, `implement` slice boundary `> slice_break_files`, `implement/beautify → test`, `test → ship`; `task → plan` and `ship → pr` omit `/clear` under `heavy`).
- **User pause in chat:** when the user asks to pause mid-step, mark completed work `[done]` (and `checkpoint` if in implement), call `handoff write --reason user-pause`, and print the restart command (`/devflow.<step>` or `/clear` + `/devflow.<step>`).
- **Stop fallback:** `hooks/stop-handoff-state.sh` refreshes `## State` (`--reason auto-fallback`) if state changed after the last handoff write; never overwrites a newer narrative handoff.
