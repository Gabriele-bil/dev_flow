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

Run `/devflow:implement [optional plan path] [--slice <N>] [--sequential] [--fix <findings|files>]`.

- If an argument is passed, use it as the `plan.md` path
- `--slice <N>` → **slice-by-slice mode**: implement only `Slice <N>` (after confirming its `deps:` slices are `[done]`), run Step 5–6 checks and slice checkpoint, mark `Slice <N>` entries `[done]`, keep `plan.md` `**Status:** implementing` while `[pending]` slices remain, and stop for human review with a proposed commit subject (never commit automatically during implement)
- `--sequential` → force classic linear Step 4 even when `waves` has parallel slices
- `--fix` → **re-entry mode** (see below): targeted fixes only
- If no argument is passed, resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)

## Purpose

Implement all files in `plan.md` per architecture conventions. Third DevFlow step.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **reuse-first** — before writing any file, verify shared folder and `devflow/context/registry.md`; extend over duplicate, always

## When NOT to Use

- No `plan.md` exists — run `devflow.plan` first
- The current branch was not created from the base branch (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" base`) — switch to it and re-branch before starting
- There are uncommitted changes unrelated to this feature on the current branch — stash or commit them first
- Unresolved errors from a previous partial implementation — fix before continuing

DevFlow artifacts (e.g. `devflow/features/*/task.md`, `devflow/features/*/plan.md`) are expected and do **not** block this step.

## Input contract

Before proceeding, verify:

- [ ] `devflow/config.md` has `**Layout version:** 3` (checked via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `plan.md` exists at `devflow/features/[NNN]_[feature-name]/plan.md`
- [ ] `plan.md` **Status** ∈ `ready` | `implementing` (`implementing` = resume at first `[pending]` entry) — or any of `implemented` | `beautified` | `tested` | `shipped` **with** `--fix` (re-entry mode)
- [ ] `plan.md` has a non-empty `## File List` section (at least one `###` file entry)
- [ ] `plan.md` has a non-empty `## Traceability` table (every `task.md` subtask mapped to a file)
- [ ] Plan structure clean: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [NNN]` exits 0
- [ ] Drift check (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" drift`): if planned files changed since `**Verified at:**`, re-verify only those entries (symbol present, contract unchanged) before editing — contradiction routes back to `devflow.plan` (interactive) or adds a `## Decision flags` entry / blocks (run mode per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`)

If any item fails → stop, report which check failed, do not touch application code.

## Input

`devflow/features/[NNN]_[feature-name]/plan.md` — if no arg, resolve feature with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask).

## Re-entry mode (`--fix`)

Targeted rework after the plan was already implemented. Callers: `devflow.ship` fix loop, `devflow.backprop` Step 5, user with explicit findings.

- Input: list of findings (`file:line` + description) or File List paths. Empty list → stop.
- Entry: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implementing` (documented backward transition).
- Scope: edit only files named by the findings (+ their direct callers when the fix changes a contract). Never touch other `[done]` markers; never re-implement untouched files; new file needed → add File List entry `[done]` + **Traceability** row + `## Deviations` entry.
- **Test ownership (ADR 0034):** `--fix` and `slice-implementer` MUST NEVER edit tests registered by `test-author` (`.test-owned` / `.checkpoint.json` `test_author_files`; enforced by `pre-scope-guard.sh` — denied in run mode, warned interactively). If a `test-author` test appears wrong, report for arbitration in `devflow.test` / `devflow.ship`.
- Skip Step 3 branch creation (verify only) and Step 7 registry unless a shared element changed.
- Run Steps 5–6 (codegen, format, analyze) on touched files; exit via Step 8 (`**Status:** implemented`). Next step `devflow.test` (beautify offered per Step 8) — re-entry never skips test.

## Workflow

### Step 0 - Resolve adapter

Resolve adapter, adapter root, and app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (reads `plan.md`'s `**App:**` field in monorepo mode). Then read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core: **Technology skills**, **MCP**) plus `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/implement.md` (skill load matrix, commands, checklist, UI/data rules). Follow those sections for the remainder of this skill.

### Step 1 - Read docs

Always read before starting:

- `devflow/features/[NNN]_[feature-name]/handoff.md` (if unconsumed `**Consumed:** —` — read first, load `## Read first` before general reads, honor `## Carry forward`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`)
- `devflow/features/[NNN]_[feature-name]/plan.md`
- `devflow/context/constitution.md`
- `devflow/context/registry.md`
- If `devflow/playbook.md` exists: run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" query --paths <batch File List paths> --step implement --max 5 --feature [NNN]` (slice subagents: `--max 3`) and cite applied rules as `[playbook:AP-NNN]`

Conditional — current batch touches **File List** entries tagged `[ui]` (set by `devflow.plan`):

- Read `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) for token locations, shared component library, mandatory async/a11y/i18n rules.
- impeccable design skill available → invoke it per `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` → **Implement brief** (run mode → its **Run mode** section; monorepo → work in `<app-path>` cwd), passing `ui-guidelines.md` constraints; impeccable reads `DESIGN.md` itself
- Not available → load `DESIGN.md` (monorepo: root `DESIGN.md` + `<app>/DESIGN.md`) alongside `devflow/design/ui-guidelines.md` and `devflow/context/constitution.md`

Read `references/context-loading.md` for reuse pre-check (≥70% shared candidate stops before coding), minimal context loading, index-first exploration (`${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`), and adapter `steps/implement.md` skill load matrix.

**Ambiguity:** conflict with code/registry → surface options; do not pick silently. Unspecified behavior → find repo precedent; none found → ask; never invent product rules. **Run mode** (`.devflow-run.json` present): do not pause — default + `## Decision flags` entry per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Decision flags**, continue; still never invent product rules.

**Large File Lists (>5 files):** emit a 3–5 bullet inline plan aligned with **File List** order before editing. On Antigravity (`update_steps` available), publish slices/steps live and update each from `in_progress` to `done`.

**Long sessions / session resume:** at each slice checkpoint (every 5 files on unsliced plans), mark the slice's **File List** entries `[done]` in one call: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" mark-done <path> <path> …`; also before writing a handoff. A file written but not yet marked is re-checked, not rewritten, on resume. When resuming an interrupted session: run `devflow.resume` (first-class entry point — reads state, cross-checks markers, confirms position). Fallback without state: re-read `plan.md`, find the first `[pending]` entry, confirm resume position to the user before continuing. Never re-implement a `[done]` file unless explicitly asked.

**Session handoff, slice boundary & pause (ADR 0031):** per `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` → **Boundary & user-pause protocol**: (1) after `mark-done` + `checkpoint`, if `plan.md` File List exceeds `slice_break_files` (default `8`, `## Sessions`) and `[pending]` slices remain (interactive mode), write `handoff.md` (`--reason slice-boundary`) and stop suggesting `/clear` + `/devflow:implement`; (2) on host compaction pressure, write `handoff.md` (`--reason context-pressure`) and stop; (3) on user chat pause, mark completed files `[done]`, checkpoint, write `handoff.md` (`--reason user-pause`), and print restart command.

### Step 2 - MCP usage

Follow the **MCP** section of the active `ADAPTER.md`.

### Step 3 - Create and switch branch

Verify git branch against `task.md` `**Branch:**` or `.devflow-state.json` (convention: `<type>/<NNN>_<feature-name>`):

- **Already on feature branch**: verify clean/allowed state and proceed directly to Step 4.
- **On another branch**: switch to feature branch (`git switch <type>/<NNN>_<feature-name>`).
- **Branch does not exist yet**: classify dirty changes (allowed: feature artifacts; blocking: unrelated app/source/config changes). If blocking changes exist, stop and ask user to stash/commit. Otherwise `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" branch <type>/<NNN>_<feature-name>` — creates it from `origin/<base>` (base = repo default branch, not a hardcoded `main`). Use `<type>` matching `task.md` (`feat`, `fix`, `chore`, `perf`, or `doc`) and later `devflow.pr`. Its line says when it fell back to `HEAD` — tell the user.

### Step 4 - Implement files

Before the first file (Status `ready` only — skip on `implementing` resume and re-entry): save git checkpoint tag (`git tag -f "devflow-checkpoint/$(git branch --show-current 2>/dev/null)/implement" HEAD 2>/dev/null || true`); `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implementing`; `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" product-status [NNN] in-progress`.

**Mode selection (`--slice`, sequential, or wave-orchestrated, ADR 0032):**
- **Orchestrated wave mode** (default on `standard`/`thorough` interactive runs when `--sequential`/`--slice` are absent, host supports subagents, and `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN] --json` has ≥2 slices in at least one wave): follow `references/orchestration.md` — confirm waves once, implement `Slice 1` in main context, dispatch waves ≥2 via `${CLAUDE_PLUGIN_ROOT}/agents/slice-implementer.md`, run Step 5–6 checks once per wave, and reconcile `DEVIATIONS:`/`FLAGS:`/`REGISTRY:` in the orchestrator.
- **Sequential mode** (`quick` profile, `--sequential`, unsliced plan, single-slice waves, or host without subagents): implement all files from the plan in the exact order defined in the **File List**. Slice headings carrying `deps:` annotations: enter a slice only when every listed dep slice is fully `[done]` — File List order already satisfies this on sequential plans; the annotation matters when slices were reordered or a dep slice still has `[pending]` entries.

**Verify-criteria first:** per subtask, before writing code, state the check that proves it done — test name, command, or observable behavior. Implement loop is self-verifying, not clarification-driven. For `fix/` features where `### 001.` is the regression test, enforce observe-fail → fix → observe-pass: run `### 001.` before editing production code and confirm it fails **on its assertion** (compile/import/fixture errors do not count; if it passes or cannot fail on the assertion, stop before applying any fix).

Each file must:

- Follow architecture and naming conventions from `devflow/context/constitution.md`
- Reuse existing patterns from `devflow/context/registry.md` where applicable
- **Shared components first (non-negotiable):** honour Step 1 reuse decisions. Confirm shared folder and `devflow/context/registry.md` were checked before writing any widget, component, or service class; extend or parameterise instead of duplicating. Write new generic elements directly to the shared folder and propose a `devflow/context/registry.md` entry in Step 7.
- Use relative imports pointing to the nearest barrel file (or the import style mandated by `devflow/context/constitution.md`)
- Be complete; do not leave placeholder comments such as `// TODO` or `// implement this`
- **Trace to plan (scope fidelity):** every file and function traces to a **File List** or **Traceability** entry — build only what the acceptance criteria require. Urge to add a "while I'm here" improvement → log it via `devflow.learn`; do not write it
- **Log deviations at settle time:** the moment a confined deviation from `plan.md` is settled, append `- \`[file]\`: [planned] → [actual] — [reason]` to `plan.md` `## Deviations` immediately (create heading on first entry; cite `[instinct:<id>]` when an injected instinct changed the decision); on resume, a logged deviation outranks the plan text it deviates from. Any **shape-changing** workaround (adds unplanned files/areas, alters a contract later slices/ACs rely on, delivers other than the 4-part brief, or abandons the prescribed approach) → stop immediately and escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` Level 4/5
- Satisfy **all implementation rules** in the adapter implement step file (responsive UI, localization, state architecture, accessibility, layout, contracts, data boundaries — load the referenced technology skills from the adapter table when touching those areas)

Apply `references/build-discipline.md` (lazy ladder + parallel `[P]` leaf dispatch after `Slice 1` `[done]`). After implementing planned entries, verify scope alignment with `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-implement/scripts/check-scope.sh"`.

### Checkpoint at slice boundaries

After completing each vertical slice (or every 5 files on unsliced plans), record working context `[done]` markers cannot hold — read by `devflow.resume` after crash or compaction: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" checkpoint --step devflow.implement --slice "<slice>" [--decision "…"] [--constraint "…"] [--error "…"]` (flags repeatable; arrays are appended).

### Save point (for large plans)

**No commits during implement.** Mark progress with `[done]` in `plan.md`; commits happen only in `devflow.pr`.

### Step 5 - Codegen (conditional)

If the adapter implement step file defines a **codegen** step and implemented files match its triggers (annotations, schema definitions, generated clients, localization catalogs, etc.), run the adapter codegen command (monorepo: from the resolved app's working directory). On failure follow `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` from Level 1 (max 3 bounded attempts, then debug mode → re-approach → block).

### Step 6 - Format and analyze

At each vertical-slice checkpoint (every 5 files on unsliced plans) and once after the last file, run the **format** and **analyze/typecheck** commands from the adapter implement step file, in the order given there, each through the verification stamp: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run format -- <cmd>`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run analyze -- <cmd>` (`lint` for a separate linter). Monorepo: `--cwd <app dir>` and an `@<app>` suffix (`analyze@web`); app dir per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`. A pass is stamped on this exact tree — beautify, test, ship and pr skip the re-run while nothing changes, and the Stop hook stays silent.

**Output discipline:** the stamp prints one line per check, plus the decisive lines of a failure and its log path — open the log only for needed lines (`${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` → **Derive, don't dump**).

If errors are found:

- Resolve autonomously; max 3 attempts per command, each attempt materially different
- After 3 failed attempts: escalate per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (Level 2 debug mode → Level 3 re-approach → Level 5 block with stuck-report)

#### Pre-handoff checklist (adapter)

Before Step 7, confirm every item in the **Pre-handoff checklist** section of the adapter implement step file (adapter-specific quality gates), each with its evidence: a stamp line (`verify-stamp.sh`), a `file:line`, or a command result. An item without evidence is not done — fix it or report it in the Step 8 notify block.

### Step 7 - Registry update

After all files implemented, update `devflow/context/registry.md` for every element written to shared folder or identified as reusable. Mandatory entries (shared components/helpers) written immediately; proposed entries (new patterns) only after user confirmation. Templates and rule: `assets/registry-update-template.md`.

### Step 7b - Reconcile deviations in plan.md

Confined deviations are appended to `plan.md` `## Deviations` in Step 4 the moment they are settled. Run a final pass here: confirm every diverged file has its `- \`[file path]\`: [planned behavior] → [actual behavior] — [reason]` line, and mark any deviation from a later-abandoned attempt `[discarded]` (or remove it).

Read by `devflow.beautify`, `devflow.resume`, and `devflow.pr`. Omit if fully aligned.

### Step 7c - Docs (`doc-keeper`, ADR 0035)

Sync consumer documentation **before** `devflow.test` (and before `set plan implemented`) so verification stamps remain valid:

1. Build the doc packet: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh" [NNN]` (`**Complexity:** quick` → pass `--mode quick`: broken-ref checks + `product-status` only, no new prose; `--fix` re-entry → skip unless fixed files touched public contracts, configs, routes, or CLI flags, in which case pass `--delta "<fixed files>"`).
2. When `docs-packet.sh` reports matched `sync`/`managed` targets or proposal triggers (`Decision flags` / `## Architecture impact`), dispatch `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (`sonnet`; hosts without subagents → run inline bounded strictly to `.devflow-docs-packet.md` allowed paths). Doc-keeper writes only `sync`/`managed` paths in `devflow/config.md` `## Docs` (never ADRs or `ARCHITECTURE.md` directly) and appends `propose` items to `devflow/features/[NNN]_[feature-name]/docs-proposals.md`.
3. If `devflow/docs/` or `devflow/context/` changed, run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"`. If any doc outside `devflow/` changed (`README.md`, `docs/`, `CHANGELOG.md`), re-run `verify-stamp.sh run format` (when configured). Record telemetry: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh" log [NNN] --updated <n> --proposed <n>`.

### Step 8 - Notify user

`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implemented`. Unless `## Sessions` `handoff` is `off`/`pressure`, write boundary handoff (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [NNN] --step devflow.implement --next devflow.test --reason planned-boundary --body -`) and include `/clear` hint per `suggest_clear` (default `heavy` suggests `/clear` before test).

Respond using template in `assets/notify-template.md`, then offer the optional beautify step (not a slash command): `Run beautify (readability, conventions, design tokens, a11y basics) before test? (Recommended for standard/thorough)` — `quick` profile: default no. Yes → execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md` exactly (`implemented` → `beautified`). No → next `devflow.test` (`implemented → tested` is legal). `--fix` re-entry: offer only when the fix touched UI or conventions.

**Run mode** (`.devflow-run.json` present): emit the notify block but do not wait for user — control returns to the orchestrator (`devflow.run` or `devflow.auto`).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Fixing beautify/test issues during implement | Log in `## Deviations` (Step 7b); fix in the beautify step (Step 8 offer) |
| Skipping codegen, localization, or loading/error states | Adapter rules apply from first line; hardcoded copy/colors fail beautify |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/plan.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `references/context-loading.md`, `references/build-discipline.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/implement.md`, `assets/registry-update-template.md`, `assets/notify-template.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (failure handling), `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (handoff format, context pressure only), `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md` (index-first + derive-don't-dump) |
| Reads (conditional) | `${CLAUDE_PLUGIN_ROOT}/references/design-skill.md` + skill `impeccable` (when available), `DESIGN.md` (+ `<app>/DESIGN.md`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`) for `[ui]`-tagged batches; `devflow/playbook.md` (via `playbook.sh query`); `.devflow-docs-packet.md` (Step 7c); `references/orchestration.md` (Step 4 wave mode); `.devflow-run.json` (existence — run-mode switch, contract `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`); `references/anti-patterns.md` (when unsure / retry) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-implement/scripts/check-scope.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`resolve`, `base`, `branch`, `lint`, `waves`, `drift`, `set`, `product-status`, `mark-done`, `checkpoint`, `handoff`, `slice-log`), `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh` (`query`), `${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh` (`Step 7c` + `log`), `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh` |
| Dispatches (conditional) | `${CLAUDE_PLUGIN_ROOT}/agents/slice-implementer.md` (Step 4 waves ≥2 in interactive orchestrated mode); `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (Step 7c) |
| Writes | all files defined in `plan.md` |
| Writes | `plan.md` — `[done]` markers, `**Status:** implementing → implemented`, `## Deviations`, `## Decision flags` (run mode) |
| Writes (conditional) | `devflow/features/[NNN]_[feature-name]/handoff.md` — on context pressure (state-machine.md → Handoff file); `devflow/features/[NNN]_[feature-name]/docs-proposals.md` (Step 7c proposals); `sync`/`managed` docs declared in `devflow/config.md` `## Docs`; `devflow/context/product.md` — `in-progress` status row via `product-status` |
| Writes | `devflow/features/[NNN]_[feature-name]/.checkpoint.json` — slice-boundary working context (state-machine.md → Checkpoint file) |
| Writes | `devflow/context/registry.md` (mandatory for shared-folder elements; proposed for architectural patterns) |
| Next step | optional beautify (Step 8 offer → `${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md`), then `devflow.test` |
| Related skills | Per active `ADAPTER.md` → **Technology skills** |
