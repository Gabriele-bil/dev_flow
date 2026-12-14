---
name: resume
description: Resumes and diagnoses an interrupted, drifted, or blocked DevFlow pipeline session — reads saved state and handoff.md, cross-checks plan.md markers, resyncs drifted state cache, unblocks a blocked plan (user-confirmed), consumes handoff, and hands off the exact next pipeline command. Use when returning after session restart, compaction, or break to pick up where the pipeline stopped, or when a step is blocked, a stale run marker exists, or state or handoff looks inconsistent.
argument-hint: "[optional-feature]"
disallowed-tools: Write, Edit, NotebookEdit
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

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

- [ ] `devflow/config.md` exists with `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`; adapter known; monorepo: `plan.md`'s App resolves in `## Apps` — `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`)
- [ ] `.devflow-state.json` exists OR at least one `devflow/features/*/plan.md` exists

Both absent → stop: "Nothing to resume. Start with `/devflow:task` (or `/devflow:setup` on a new project)."

## Workflow

### Step 1 — Read saved state

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-resume/scripts/resume-position.sh"` (resolves active feature, extracts `plan.md` Status, File List counts + first `[pending]`, `.devflow-state.json` drift, `handoff.md` metadata, `.checkpoint.json`, `.devflow-run.json`).

Read `plan.md` `**Status:**` and map `next_step` via `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`. State file (`plan_status`, `next_step`, `pending_files`) = hint only — Step 2 cross-checks it.

Check `**Consumed:**` in `handoff.md`: if already set to a timestamp (no newer unconsumed handoff exists), still use its `Read first` / `Carry forward` / `Open questions` / `Dead ends` as context and flag `"prior-session handoff (already consumed, may be outdated)"`.

`.devflow-run.json` present (stale run marker from interrupted `devflow.run` or `devflow.auto` — check `from`/`until`): note for Step 3 — run mode died with its session, never silently re-arm.

### Step 2 — Cross-check state against files

Trust order: `plan.md` > `.devflow-state.json` > `handoff.md`. Full consistency check matrix: `references/cross-check-rules.md`.

1. Read `plan.md` `**Status:**` and `[done]`/`[pending]` markers (via `resume-position.sh` or directly).
2. Validate against `references/cross-check-rules.md` (status validity, markers vs status, `blocked`, state sync, `tested` verification gate, handoff coherence, codebase drift).
3. On drift, sync: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [F]`.

### Step 2b — Unblock / reset (user-confirmed)

Only for ask rows in `references/cross-check-rules.md`. Find blocking step — stuck-report (`🛑 BLOCKED: [step]`) in `handoff.md` (persisted by `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` Level 5), else `.checkpoint.json` `step`, else File List markers — then pick reset status from `state-machine.md` → **Unblock reset table**. Present stuck cause + `errors_tried` + proposed status; WAIT.

- Cause unresolved (same failure reproduces) → no reset; propose re-plan (`devflow.plan`) or `devflow.backprop`; stop.
- Confirmed → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan <status> --force [F]` (backward transition, never silent) → continue Step 3 with new `next_step`.

### Step 2c — Regression smoke (status `implementing` or later)

Code may have moved since the session stopped (other branches merged, a teammate's commit, a dependency update). Before handing off, re-check cheaply:

1. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" ac-check [F]` — ACs changed since plan ready → report it; the hand-off becomes `devflow.backprop` or `devflow.plan --revise` (ADR 0045).
2. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" show --relevant` — every stamp that passed before and is now **stale** is re-run with its `## Commands` command (`verify-stamp.sh run <name> -- <cmd>`; `analyze` first, never `e2e`).
3. Run the most central test once: the test file the first `plan.md` `## Test plan` row (or **Traceability** row) names, as `verify-stamp.sh run test:resume -- <test cmd> <file>`.

All green → note "smoke: ok" in the resume position. A check that passed before and fails now is a regression: show the decisive lines and hand off `devflow.implement --fix` (or `devflow.backprop` when the failure is an AC mismatch) instead of the saved next step. No `## Commands` test command, or status before `implementing` → skip and say so.

### Step 3 — Confirm resume position

Present using `assets/resume-position.md`, then WAIT for user confirmation.

### Step 4 — Consume handoff and hand off next command

On confirmation:

1. Mark unconsumed `handoff.md` consumed (keep file for context and `Open questions`/`Dead ends` carry-forward; `devflow.pr` deletes it at pipeline end):
   ```bash
   [ -f "devflow/features/[NNN]_[feature-name]/handoff.md" ] && bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [F] --via resume
   ```
2. Delete stale `.devflow-run.json` (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`) unless user chose to re-arm via `devflow.run` or `devflow.auto`.
3. Do **not** execute the next pipeline skill here. Print the exact command and re-entry notes for the user to run next:
   - `implementing` with `[pending]` entries: `/devflow:implement` (resume at first `[pending]` File List entry of an unblocked slice; never re-implement `[done]` files; non-discarded `## Deviations` outrank plan text; apply `Read first` and `Carry forward`).
   - `implementing` with zero `[pending]` entries (interrupted `--fix` re-entry): `/devflow:implement --fix <findings>`.
   - `implemented`: `/devflow:test` (beautify is an optional step offered at `devflow.implement` exit, not a command — `${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md`; mention it only when not `quick`).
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
| Reads | `.devflow-state.json`, `devflow/features/[NNN]_[feature-name]/plan.md`, `verification.md` (existence), `.checkpoint.json`, `handoff.md`, `.devflow-run.json`, `devflow/config.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`, `references/cross-check-rules.md`, `assets/resume-position.md` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-resume/scripts/resume-position.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `ac-check`, `sync`, `drift`, `set ... --force`, `handoff show`, `handoff consume`, `run disarm`)  · `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh` (`show --relevant`, `run` — Step 2c smoke) |
| Deletes | stale `.devflow-run.json` (via `run disarm`, unless user re-arms `devflow.run` or `devflow.auto`) — never deletes `handoff.md` |
| Writes | `plan.md` `**Status:**` + `.devflow-state.json` via `devflow-state.sh` only; `handoff.md` `**Consumed:**` via `handoff consume` |
| Next step | Prints exact `/devflow.<step>` command for user to run (never executes inline) |
| Related | `devflow-status` (snapshot only), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (writes Level 5 stuck-report to `handoff.md`) |
