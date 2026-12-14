---
name: implement
description: "Implements a DevFlow plan file by file, following the adapter's architecture conventions and validating with the available MCP servers. Use when the user runs devflow.implement, asks to execute plan.md, or reaches the third pipeline step."
argument-hint: "[optional-plan-path] [--slice <N>] [--sequential] [--fix <findings|files>]"
disable-model-invocation: true
effort: medium
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.implement

## Quick Start

`/devflow:implement [optional plan path] [--slice <N>] [--sequential] [--fix <findings|files>]`. Argument → `plan.md` path; none → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask). Flags → **Situational references**.

## Purpose

Implement all files in `plan.md` per architecture conventions. Third DevFlow step.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **reuse-first** — before writing any file, verify shared folder and `devflow/context/registry.md`; extend over duplicate, always

## When NOT to Use

- No `plan.md` exists — run `devflow.plan` first
- Branch not from base (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" base`) — re-branch first
- Unrelated uncommitted changes — stash or commit first
- Unresolved errors from previous partial run — fix first

DevFlow artifacts (`devflow/features/*/task.md`, `plan.md`) do **not** block.

## Input contract

Any failure → stop, report it, touch no application code:

- [ ] `devflow/config.md` has `**Layout version:** 3` (via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `plan.md` exists at `devflow/features/[NNN]_[feature-name]/plan.md`
- [ ] `plan.md` **Status** ∈ `ready` | `implementing` (resume at first `[pending]` entry) — or `implemented` | `beautified` | `tested` | `shipped` **with** `--fix`
- [ ] Non-empty `## File List` (≥1 `###` entry) and `## Traceability` table (every `task.md` subtask mapped to a file)
- [ ] `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [NNN]` exits 0
- [ ] Drift check (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" drift`): planned files changed since `**Verified at:**` → re-verify only those entries (symbol present, contract unchanged) before editing; contradiction → back to `devflow.plan` (interactive) or `## Decision flags` entry / block (run mode per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`)

## Situational references

| Situation | Read |
| --- | --- |
| `--fix` re-entry (named files only, **never** `test-author` tests, ADR 0034); unconsumed `handoff.md`, resume, `slice_break_files`/`context-pressure`/`user-pause` handoffs; Step 7c | `references/reentry-and-docs.md` |
| `--slice <N>`, `--sequential`, parallel waves | `references/orchestration.md` |
| Not on feature branch (Step 3) | `references/branch-setup.md` |
| `[ui]`-tagged batch | `references/ui-batches.md` |
| Before code: lazy ladder, `[P]` leaves, `fix/` regression-first | `references/build-discipline.md` |
| Before Step 4: reuse pre-check, context loading | `references/context-loading.md` |
| Unsure / retry after failed contract | `references/anti-patterns.md` |

## Workflow

### Step 0 - Resolve adapter

Resolve adapter, root, app dir per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (monorepo: `plan.md` `**App:**`). Read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (**Technology skills**, **MCP**) + `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/implement.md` (skill matrix, commands, checklist, rules); follow throughout.

### Step 1 - Read docs

- `handoff.md` unconsumed (`**Consumed:** —`) → read first, then `handoff consume` per `references/reentry-and-docs.md`
- `plan.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`
- `devflow/playbook.md` exists → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" query --paths <batch File List paths> --step implement --max 5 --feature [NNN]` (slice subagents: `--max 3`); cite applied rules `[playbook:AP-NNN]`
- `[ui]` batch → `references/ui-batches.md` (`${CLAUDE_PLUGIN_ROOT}/references/design-skill.md`)
- `references/context-loading.md` (≥70% shared candidate stops before coding; index-first per `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`)

**Ambiguity:** conflict with code/registry → surface options, never pick silently. Unspecified behavior → repo precedent; none → ask; never invent product rules. **Run mode** (`.devflow-run.json` present): no pause — default + `## Decision flags` entry per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Decision flags**, continue.

**>5 files:** 3–5 bullet plan in File List order first (Antigravity: `update_steps` live). Never re-implement `[done]` entries unless asked; handoffs per `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`.

### Step 2 - MCP usage

Follow **MCP** section of active `ADAPTER.md`.

### Step 3 - Create and switch branch

Verify branch vs `task.md` `**Branch:**` (`<type>/<NNN>_<feature-name>`). On it and clean/allowed → Step 4. Else (switch, create via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" branch`, dirty-change classification) → `references/branch-setup.md`.

### Step 4 - Implement files

Status `ready` only (skip on resume / re-entry), before first file: `git tag -f "devflow-checkpoint/$(git branch --show-current 2>/dev/null)/implement" HEAD 2>/dev/null || true`; `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implementing`; `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" product-status [NNN] in-progress`.

**Mode (ADR 0032):** `--slice`, `--sequential`, or `waves [NNN] --json` with ≥2-slice wave → `references/orchestration.md` → **Mode selection** (orchestrated mode dispatches `${CLAUDE_PLUGIN_ROOT}/agents/slice-implementer.md`). Else sequential: File List order; `deps:` slice only after its deps `[done]`.

**Verify-criteria first:** per subtask, before code, state the check proving it done (test name, command, observable behavior). `fix/` feature → regression-first per `references/build-discipline.md` (`red on`/`red off`, must fail on assertion).

Each file must:

- Follow `devflow/context/constitution.md` conventions
- **Shared components first (non-negotiable):** honour Step 1 reuse decisions; registry + shared folder checked before any widget/component/service; extend or parameterise, never duplicate; new generic elements → shared folder + proposed registry entry (Step 7)
- Relative imports to nearest barrel (or style mandated by constitution)
- Complete — no `// TODO` / `// implement this` placeholders
- **Trace to plan:** every file/function traces to a **File List** or **Traceability** entry; build only what ACs require. "While I'm here" urge → `devflow.learn`, do not write it
- **Log deviations at settle time:** append `- \`[file]\`: [planned] → [actual] — [reason]` to `plan.md` `## Deviations` immediately (create heading on first entry; cite `[instinct:<id>]` when an injected instinct decided it); on resume a logged deviation outranks plan text. **Shape-changing** workaround (unplanned files/areas, contract later slices/ACs rely on, delivery other than 4-part brief, abandoned approach) → stop, escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` Level 4/5
- Satisfy **all implementation rules** of adapter `steps/implement.md` (UI, localization, state, a11y, contracts, data boundaries; load matching technology skills)

Apply `references/build-discipline.md`. After planned entries: `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-implement/scripts/check-scope.sh"`.

**Slice checkpoint** (each slice, or 5 files unsliced): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" mark-done <paths...>`, then record context `[done]` cannot hold (read by `devflow.resume`): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" checkpoint --step devflow.implement --slice "<slice>" [--decision "…"] [--constraint "…"] [--error "…"]` (flags repeatable, appended).

**No commits during implement.** Progress = `[done]` in `plan.md`; commits only in `devflow.pr`.

### Step 5 - Codegen (conditional)

Adapter **codegen** triggers matched → run its command (monorepo: app dir). Failure → `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` from Level 1 (max 3 bounded attempts → debug mode → re-approach → block).

### Step 6 - Format and analyze

Each slice checkpoint and after last file: adapter **format** then **analyze/typecheck** via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run format -- <cmd>`, `... run analyze -- <cmd>` (`lint` for separate linter; monorepo `--cwd <app dir>` + `analyze@web` suffix). Stamped pass → later steps skip re-run while tree unchanged. Open failure log only for needed lines (**Derive, don't dump**).

Errors → max 3 materially different attempts per command, then `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (Level 2 debug → Level 3 re-approach → Level 5 block + stuck-report).

**Pre-handoff checklist:** every adapter **Pre-handoff checklist** item needs evidence (stamp line, `file:line`, command result); none = not done — fix or report in Step 8.

### Step 7 - Registry update

`devflow/context/registry.md`: shared-folder elements now (mandatory); new patterns only after user confirms. Templates: `assets/registry-update-template.md`.

### Step 7b - Reconcile deviations

Final pass on `## Deviations` (read by beautify/resume/pr): every diverged file listed; abandoned attempts `[discarded]` or removed.

### Step 7c - Docs (`doc-keeper`, ADR 0035)

Before `devflow.test` and `set plan implemented`: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh" [NNN]` (`quick` → `--mode quick`; `--fix` → `--delta` only on public contract/route/config changes). Triggered → dispatch `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md`, then `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh` / re-format / `docs-packet.sh log` per `references/reentry-and-docs.md` → Step 7c.

### Step 8 - Notify user

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implemented`. Unless `## Sessions` `handoff` is `off`/`pressure`: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.implement --next devflow.test --reason planned-boundary --body -` (format `${CLAUDE_PLUGIN_ROOT}/references/handoff-file.md`), `/clear` hint per `suggest_clear` (default `heavy`).

Respond with `assets/notify-template.md`, then offer beautify (not a slash command; readability, conventions, design tokens, a11y basics; recommended standard/thorough, `quick` default no, `--fix` only if UI/conventions touched). Yes → execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md` exactly (`implemented` → `beautified`). No → `devflow.test` (`implemented → tested` legal).

**Run mode:** emit notify, don't wait — control returns to `devflow.run`/`devflow.auto`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Fixing beautify/test issues during implement | Log in `## Deviations` (Step 7b); fix in beautify (Step 8 offer) |
| Skipping codegen, localization, or loading/error states | Adapter rules apply from first line; hardcoded copy/colors fail beautify |

Full catalog: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `plan.md`, `devflow/context/{constitution,registry}.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/{ADAPTER,steps/implement}.md`, `assets/{registry-update-template,notify-template}.md`, `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`, `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` |
| Reads (conditional) | **Situational references**; `devflow/playbook.md`, `.devflow-docs-packet.md`, `.devflow-run.json` |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-implement/scripts/check-scope.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh` |
| Dispatches (conditional) | `${CLAUDE_PLUGIN_ROOT}/agents/slice-implementer.md` (orchestrated mode); `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (Step 7c) |
| Writes | files in `plan.md`; `plan.md` (`[done]`, **Status**, `## Deviations`, `## Decision flags` in run mode); `.checkpoint.json`; `devflow/context/registry.md` |
| Writes (conditional) | `handoff.md`; `docs-proposals.md`; `sync`/`managed` docs (`devflow/config.md` `## Docs`); `devflow/context/product.md` via `product-status` |
| Next step | optional beautify (`${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md`), then `devflow.test` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
