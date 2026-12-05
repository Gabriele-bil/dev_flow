---
name: status
description: Shows current DevFlow pipeline state (read-only) — active feature, plan status, progress, next step, adapter. Supports --json with stable exit codes. Use when the user asks where they are in the pipeline, what to run next, or to show the current state.
argument-hint: "[--json]"
disallowed-tools: Write, Edit, NotebookEdit
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow-status

**Arguments:** `$ARGUMENTS` — empty → show the dashboard (not `--json`).

Pipeline dashboard. Shows current state without advancing the pipeline. `--json` → machine-readable output for CI/scripts.

## Purpose

Emit compact status dashboard. Answers "where am I in the pipeline?" — no step execution, no code changes.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- `devflow.setup` not yet run (no `devflow/config.md`) — inform user, stop
- User wants to advance to next step — redirect to correct command directly
- User wants to continue interrupted work — `devflow.resume` (status is snapshot only)

## Workflow

### Step 0 — Mode

`$ARGUMENTS` contains `--json` → skip Steps 1–3, run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-status/scripts/status-json.sh"` (schema in `references/status-schema.md`), output only the resulting JSON object (no prose, no dashboard), report its exit code (0 = healthy, 1 = no pipeline, 2 = inconsistent state). Otherwise continue below.

### Step 1 — Read pipeline state

Order (plan.md authoritative, state file = derived cache):

1. `devflow/config.md` — absent → Case C. Verify `**Layout version:** 3` via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" check-layout` (missing or `< 3` → report `Obsolete DevFlow layout → run /devflow:setup to upgrade` and stop; no legacy path fallback per D6). Active adapter (single-app) or `## Apps` table (monorepo)
2. Active feature — resolve with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)
3. Resolved feature's `plan.md` — `**Status:**`, `**App:**`, File List `[done]`/`[pending]` progress; no `plan.md` → `task.md` `**Status:**` (next step `devflow.plan`, or `devflow.task` when `[NEEDS CLARIFICATION]` markers open)
4. `.devflow-state.json` — drift check only: its `plan_status` ≠ `plan.md` Status → add `Drift:` line (plan.md wins; `devflow.resume` resyncs)

Status semantics and next-step mapping: `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (authoritative). Adapter/app resolution: `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`.

### Step 2 — List active features

Scan `devflow/features/`. For each directory found:

- Extract feature ID and name from directory name (`NNN_name` pattern)
- Check if `plan.md` exists; if yes, read its `Status:` field and (monorepo only) its `App:` field
- Collect list: `[id_name, status, app]` (`app` empty in single-app repos)

### Step 3 — Emit dashboard

Emit the matching template from `assets/`:

- **Case A — active feature resolved:** format with `assets/dashboard.txt` (omit `Metrics:` unless `.devflow-metrics/` exists; compute `Learnings:` with `status-json.sh --learnings` only when `.devflow-learnings.jsonl` or `.devflow-instincts.yaml` exists).
- **Case B — no active feature resolved, `devflow/config.md` present:** format with `assets/dashboard-compact.txt`.
- **Case C — no `devflow/config.md`:** emit `assets/not-configured.txt` (`DevFlow not configured. Run: /devflow:setup`).

## Metrics pointer (optional)

Savings/cost/pass@1 are owned by `devflow.metrics` — status never recomputes them. `Metrics:` line only when the `.devflow-metrics/` folder exists; absent → omit line.

## Learnings line (optional)

`Learnings:` line only when `.devflow-learnings.jsonl` or `.devflow-instincts.yaml` exists. Compute with:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-status/scripts/status-json.sh" --learnings
```

Both files absent → omit line, zero behavior change. Full detail stays in `devflow.learn list`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Editing `.devflow-state.json` directly | Use `devflow-resume` (`devflow-state.sh sync`); never hand-edit state |
| Reporting status from memory | Always read `plan.md` at invocation time |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `.devflow-state.json`, `devflow/config.md`, `devflow/features/*/plan.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`, `references/status-schema.md` (`--json` mode), `assets/dashboard.txt`, `assets/dashboard-compact.txt`, `assets/not-configured.txt` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh`, `${CLAUDE_PLUGIN_ROOT}/skills/devflow-status/scripts/status-json.sh` (`--json`, `--learnings`) |
| Reads (optional) | `.devflow-metrics/` — existence only (Metrics pointer line) |
| Reads (optional) | `.devflow-learnings.jsonl`, `.devflow-instincts.yaml` — auto-detected/contested learnings count (Learnings line) |
| Writes | nothing |
| Related | `${CLAUDE_PLUGIN_ROOT}/references/orientation.md` (full routing tree), `devflow-resume` (session re-entry), `devflow-resume` also repairs blocked/corrupted state, `devflow-learn` (full learnings detail), `devflow-metrics` (savings, cost, pass@1) |
