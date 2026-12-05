---
name: resume
description: Resumes and diagnoses an interrupted, drifted, or blocked DevFlow pipeline session — reads saved state and handoff.md, cross-checks plan.md markers, resyncs drifted state cache, unblocks a blocked plan (user-confirmed), consumes handoff, and hands off the exact next pipeline command. Use when returning after session restart, compaction, or break to pick up where the pipeline stopped, or when a step is blocked, a stale run marker exists, or state or handoff looks inconsistent.
argument-hint: "[optional-feature]"
disallowed-tools: Write, Edit, NotebookEdit
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.resume

**Arguments:** `$ARGUMENTS` — empty → resume feature resolved via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve`.

Read-only diagnosis and re-entry. Reads state and `handoff.md`, validates against files, repairs drift, unblocks `blocked` plans, marks `handoff.md` consumed, and prints the exact next command — never executes another skill inline.

## Purpose

Diagnose and recover an interrupted, drifted, or `blocked` pipeline at the exact position it stopped. Repairs state drift (`devflow-state.sh sync`), unblocks `blocked` plans (user-confirmed reset), marks `handoff.md` consumed (`handoff consume`), and hands off the exact `/devflow.<step>` command to run next.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **Diagnose and hand off** — stay read-only on artifacts (`disallowed-tools`); never execute downstream skills inline

## When NOT to Use

- User only wants a snapshot of where things stand — use `devflow.status`
- No pipeline was ever started (no `devflow/features/`, no `.devflow-state.json`) — use `devflow.task` or `devflow.setup`
- Starting a new feature — resume continues existing work only

## Input contract

- [ ] `devflow/config.md` exists (adapter known; monorepo: `plan.md`'s App resolves in `## Apps` — `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`)
- [ ] `.devflow-state.json` exists OR at least one `devflow/features/*/plan.md` exists

Both absent → stop: "Nothing to resume. Start with `/devflow:task` (or `/devflow:setup` on a new project)."

## Workflow

### Step 1 — Read saved state

Resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask). Read `plan.md` `**Status:**` and map `next_step` via `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`. State file (`plan_status`, `next_step`, `pending_files`) = hint only — Step 2 cross-checks it.

Read feature checkpoint when present (`slice`, `decisions`, `constraints`, `errors_tried`):

```bash
cat devflow/features/[NNN]_[feature-name]/.checkpoint.json 2>/dev/null
```

Read extended `handoff.md` when present (`${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` → **Handoff file**):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff show [F] 2>/dev/null
```

Check `**Consumed:**` in `handoff.md`: if already set to a timestamp (no newer unconsumed handoff exists), still use its `Read first` / `Carry forward` / `Open questions` / `Dead ends` as context and flag `"prior-session handoff (already consumed, may be outdated)"`.

`.devflow-run.json` present (stale run marker from interrupted `devflow.run` or `devflow.auto` — check `from`/`until`): note for Step 3 — run mode died with its session, never silently re-arm.

### Step 2 — Cross-check state against files

Trust order: `plan.md` > `.devflow-state.json` > `handoff.md`.

1. Read `plan.md` `**Status:**` for active feature.
2. Count `[done]` / `[pending]` markers in **File List**.
3. Validate consistency:

| Check | Inconsistent when | Action |
| --- | --- | --- |
| Status valid | value not in `state-machine.md` table | Step 2b — propose reset (ask) |
| Status vs markers | `implemented`+ but `[pending]` entries remain | Step 2b — propose reset to `implementing` (ask) |
| Status `blocked` | escalation ladder Level 5 | Step 2b — unblock |
| Status vs state file | state file `plan_status` ≠ `plan.md` Status, or state file missing/corrupt | trust `plan.md`; `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [F]` (corrupt → `rm .devflow-state.json` first); note drift in Step 3 |
| `tested` status | `verification.md` missing or Result FAIL | downgrade resume position to `devflow.test` |
| Feature in state file | `devflow/features/<feature>/` absent | `sync` on resolved feature; note in Step 3 |
| Handoff coherence | `handoff.md` `**Reason:** blocked`, `**Step:**` target ≠ `next_step`, or `**Written:**` older than `saved_at` | flag as blocked or stale/incoherent in Step 3 (`plan.md` wins) |
| Codebase drift | `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" drift [F]` lists planned files changed since `**Verified at:**` | note affected entries in Step 3; re-verify symbols/contracts on re-entry (contradiction → propose `devflow.plan`) |

### Step 2b — Unblock / reset (user-confirmed)

Only for ask rows above. Find blocking step — stuck-report (`🛑 BLOCKED: [step]`) in `handoff.md` (persisted by `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` Level 5), else `.checkpoint.json` `step`, else File List markers — then pick reset status from `state-machine.md` → **Unblock reset table**. Present stuck cause + `errors_tried` + proposed status; WAIT.

- Cause unresolved (same failure reproduces) → no reset; propose re-plan (`devflow.plan`) or `devflow.backprop`; stop.
- Confirmed → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan <status> --force [F]` (backward transition, never silent) → continue Step 3 with new `next_step`.

### Step 3 — Confirm resume position

Present, then WAIT for user confirmation:

```text
📍 Resume position

Feature:       [NNN]_[feature-name]
App:           [app]   <!-- monorepo only, from plan.md's App field; omit line in single-app -->
Plan status:   [status]  →  next: [next_step]
Progress:      [done]/[total] files done
First pending: [file path, if mid-implement]
Checkpoint:    [slice + last decision + last error tried, if .checkpoint.json present]
Handoff:       [Reason + Next action from handoff.md; note if already consumed/outdated]
Read first:    [bullets from handoff.md ## Read first, if present]
Carry forward: [bullets from handoff.md ## Carry forward, if present]
Open questions:[bullets from handoff.md ## Open questions, if present]
[Drift note, if state file resynced] · [Drift: <planned files changed since Verified at>, if any] · [Unblocked: blocked → <status>, if Step 2b ran]
[Stale run marker found — resume interactively (disarm .devflow-run.json) or re-arm devflow.run / devflow.auto?, if present]

Confirm position and consume handoff to proceed with [next_step]? (yes / no / different step)
```

### Step 4 — Consume handoff and hand off next command

On confirmation:

1. Mark unconsumed `handoff.md` consumed (keep file for context and `Open questions`/`Dead ends` carry-forward; `devflow.pr` deletes it at pipeline end):
   ```bash
   [ -f "devflow/features/[NNN]_[feature-name]/handoff.md" ] && bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [F]
   ```
2. Delete stale `.devflow-run.json` (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`) unless user chose to re-arm via `devflow.run` or `devflow.auto`.
3. Do **not** execute the next pipeline skill here. Print the exact command and re-entry notes for the user to run next:
   - `implementing` with `[pending]` entries: `/devflow:implement` (resume at first `[pending]` File List entry of an unblocked slice; never re-implement `[done]` files; non-discarded `## Deviations` outrank plan text; apply `Read first` and `Carry forward`).
   - `implementing` with zero `[pending]` entries (interrupted `--fix` re-entry): `/devflow:implement --fix <findings>`.
   - `implemented`: offer optional `/devflow:beautify` (`quick`: default no) or `/devflow:test`.
   - Stale run marker re-arm requested: `/devflow:run` or `/devflow:auto`.
   - All other statuses: `/devflow.<step>` matching `next_step`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Executing the next skill inline from `devflow.resume` | `devflow.resume` stays read-only (`disallowed-tools`); consume handoff and print `/devflow.<step>` |
| Deleting `handoff.md` with `rm` on read | Use `devflow-state.sh handoff consume` so `Open questions`/`Dead ends` survive; `devflow.pr` deletes at end |
| Resuming from memory of previous session | Read `.devflow-state.json`, `plan.md`, and `handoff.md` fresh at invocation |
| Re-running completed pipeline steps "to be safe" | Statuses per `state-machine.md` are authoritative; hand off `next_step` only |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `.devflow-state.json`, `devflow/features/[NNN]_[feature-name]/plan.md`, `verification.md` (existence), `.checkpoint.json`, `handoff.md`, `.devflow-run.json`, `devflow/config.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `sync`, `drift`, `set ... --force`, `handoff show`, `handoff consume`, `run disarm`) |
| Deletes | stale `.devflow-run.json` (via `run disarm`, unless user re-arms `devflow.run` or `devflow.auto`) — never deletes `handoff.md` |
| Writes | `plan.md` `**Status:**` + `.devflow-state.json` via `devflow-state.sh` only; `handoff.md` `**Consumed:**` via `handoff consume` |
| Next step | Prints exact `/devflow.<step>` command for user to run (never executes inline) |
| Related | `devflow-status` (snapshot only), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (writes Level 5 stuck-report to `handoff.md`) |
