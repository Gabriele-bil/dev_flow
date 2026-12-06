---
name: beautify
description: "Polishes code after devflow.implement: readability, conventions, design tokens, layout and accessibility basics, while correctness and security stay with devflow.ship. Not a slash command. Use when the user accepts the beautify offer at devflow.implement exit, or when devflow.run or devflow.auto chain it."
argument-hint: "[optional-plan-path]"
disable-model-invocation: true
user-invocable: false
effort: medium
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.beautify

## Quick Start

Not a slash command — entered from `devflow.implement` Step 8 (user accepts the beautify offer) or chained by `devflow.run` / `devflow.auto`.

- Caller passes the `plan.md` path; none → resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)

## Purpose

Polish `devflow.implement` output: readability/simplification, project conventions, design-token consistency, responsive layout, accessibility basics. Correctness, security and performance are `devflow.ship`'s review — not repeated here. Optional step between implement and test; offered by `devflow.implement`, skipped by default in the `quick` profile.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- `devflow.implement` has not run for this feature — there is nothing to beautify
- Active adapter analyze/typecheck still has errors from `devflow.implement` — fix before beautifying
- Scope is pre-existing code not touched by this DevFlow run — open a separate task
- `plan.md` depth profile is `quick` — skip to `devflow.test` (`implemented → tested` is legal; ship's `code-reviewer` covers readability)

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (checked via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `devflow.implement` has run and its summary lists at least one file created/modified
- [ ] `plan.md` exists at `devflow/features/[NNN]_[feature-name]/plan.md`
- [ ] Analyze clean: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run analyze -- <adapter analyze cmd>` exits 0 (skipped while implement's stamp is fresh)

If any item fails → stop, report which check failed, do not apply changes.

## Input

Files from `devflow.implement` summary + `devflow/features/[NNN]_[feature-name]/plan.md` — if no arg, resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask). Summary unavailable (new session) → `plan.md` File List `[done]` entries are the scope.

## Workflow

### Step 0 - Resolve adapter

Resolve adapter, adapter root, and app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (reads `plan.md`'s `**App:**` field in monorepo mode). Then read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) plus `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/beautify.md`. Use the beautify step file's commands and stack-specific review axes (monorepo: run commands from the resolved app's working directory).

### Step 1 - Read docs

Read before starting:

- `devflow/features/[NNN]_[feature-name]/handoff.md` (if unconsumed `**Consumed:** —`, read first, honor `## Carry forward`, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`; on chat pause follow `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`)
- `devflow/context/constitution.md`
- `devflow/context/registry.md`

### Step 2 - Scope

Scope: only files in current `devflow.implement` summary. No scope expansion; no pre-existing code refactor.

### Step 2b - Tests first (when present)

If implement summary includes test files, skim them first — they reflect intended behavior. Missing test coverage for new behavior → **Optional** or **Nit** finding (not a blocker).

### Step 2c - Protected blocks

Locate and snapshot blocks wrapped in `devflow-beautify-ignore-start` / `devflow-beautify-ignore-end` with `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/scripts/protected-blocks.sh" list <files>` (and `snapshot <tmp-dir> <files>` before edits; `verify <tmp-dir> <files>` after edits). Do not raise findings inside a protected block and do not rewrite it — if a protected block looks broken, surface as **FYI:** naming file and marker reason.

### Step 3 - Analysis areas

Beautify polishes; it does not review. Correctness, security and performance belong to `devflow.ship` (`code-reviewer`, `security-auditor`) — no axis here for them. A Critical correctness or security problem observed during polish is still fixed (Step 4), not hunted for.

Stack-specific checks: adapter beautify step file and technology skills. Review **every** in-scope file against all axes; collect all findings before applying changes.

Axes: readability/simplification · conventions (naming, imports, layering per `devflow/context/constitution.md`) · UI consistency · responsiveness/layout · accessibility basics (labels, alt text, focus, semantics — full correctness, security, and accessibility review stays in `devflow.ship`).

**UI consistency source:** for UI features (`angular`, `nextjs`, `flutter`), read `DESIGN.md` (monorepo: root `DESIGN.md` + `<app>/DESIGN.md`) AND `devflow/design/ui-guidelines.md` (`devflow/design/apps/<app>.md`) to verify token compliance, mandatory loading/empty/error states, i18n, and accessibility rules; any hardcoded value with a `DESIGN.md` token equivalent = Required finding.

**Depth profile:** read `**Complexity:**` from `plan.md` (per `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md`; missing → `standard`). `quick` → beautify does not run (When NOT to Use). `standard` / `thorough` → all 5 axes.

Full per-axis checklist: `references/analysis-axes.md` (accessibility baseline: `references/accessibility-checklist.md`).

### Step 4 - Apply changes

Follow `references/improvement-rules.md` for severity labels, certain improvements (apply directly), opinable proposals (one multi-select call in interactive mode; log in `## Decision flags` in run mode), and scope-limited dead code removal (barrel exception). Verify protected blocks unchanged with `protected-blocks.sh verify`.

### Step 5 - Run commands

After all approved and certain changes are applied, run the **format**, **analyze/typecheck**, and conditional **codegen** commands from the adapter beautify step file, in the order specified there, each as `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run <format|analyze|codegen> -- <cmd>` (monorepo: `--cwd <app dir>`, `@<app>` suffix).

On error: resolve autonomously; max 3 attempts; then escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (debug mode → re-approach → block).

### Step 6 - Notify user

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan beautified`. Unless `## Sessions` `handoff` is `off`/`pressure`, write boundary handoff (`handoff write [NNN] --step devflow.beautify --next devflow.test --reason planned-boundary --body -`) and suggest `/clear` per `suggest_clear`.

**Run mode** (`.devflow-run.json` present): emit the block below but do not wait — control returns to the orchestrator (`${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`).

Respond using `assets/report-template.md`.

**Run mode** (`.devflow-run.json` present): emit the notify block but do not wait for user — control returns to the orchestrator (`devflow.run` or `devflow.auto`).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Adding features during beautify ("while I'm here") | Log as new subtask; implement in next cycle |
| Format/analyze only on new files | Run on the full changed set |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## Completion checklist

- [ ] Scope stayed within `devflow.implement` touched files
- [ ] `plan.md` behavior and acceptance criteria were checked for obvious gaps
- [ ] Security boundaries (input, secrets, auth/data-access usage) sanity-checked on changed code
- [ ] Performance: heuristics applied; profiling only when warranted
- [ ] **Critical** and required issues fixed or explicitly escalated to the user
- [ ] Dead code in scope handled or listed for user decision
- [ ] Format and analyze/typecheck stamped pass on the final tree (`verify-stamp.sh check analyze`), or failure reported after retries
- [ ] Codegen run only when the adapter beautify step file says to and annotations changed

## I/O Reference

| | |
| --- | --- |
| Reads | files from `devflow.implement` summary |
| Reads | `devflow/features/[NNN]_[feature-name]/plan.md` |
| Reads | `devflow/context/constitution.md`, `devflow/context/registry.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (failure handling), `${CLAUDE_PLUGIN_ROOT}/references/complexity-scoring.md` (depth profile) |
| Reads (conditional) | `DESIGN.md` (+ `<app>/DESIGN.md`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`) — UI consistency, states, and a11y rules; `.devflow-run.json` (existence — run-mode switch, contract `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`); `references/analysis-axes.md`, `references/accessibility-checklist.md` (a11y axis), `references/improvement-rules.md` (Step 4), `assets/report-template.md` (Step 6), `references/anti-patterns.md` (when unsure / retry) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/scripts/protected-blocks.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` |
| Writes | improvements to existing files only (no new files) |
| Writes | `plan.md` — `**Status:** beautified`, `## Decision flags` (run mode — opinable candidates); `handoff.md` (boundary) |
| Next step | `devflow.test` |
| Reads (adapter) | `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/beautify.md` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
