---
name: run
description: "Executes the middle pipeline in one unattended session: chains implement, beautify and test for an approved plan, writes a consolidated report and stops before ship. Use when the user runs devflow.run or asks to take a plan through implementation and tests without pausing at each step gate."
argument-hint: "[--from implement|beautify|test] [--until beautify|test|ship]"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.run

**Arguments:** `$ARGUMENTS` — empty → use `--from implement --until test` on the feature resolved with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve`.

## Quick Start

Run `/devflow:run [--from implement] [--until test]`.

- Defaults: `--from implement --until test`
- `--from` ∈ `implement` | `beautify` | `test`; `--until` ∈ `beautify` | `test` | `ship`
- `--until ship`: ship fan-out runs, but Critical/Required verdicts and routing to `devflow.pr` stay human

## Purpose

Opt-in gated autonomy. Execute middle pipeline (implement → beautify → test) as one chained unattended session, then stop with consolidated report. Upstream gates (task/plan approval) and downstream gates (ship verdicts, PR) stay human.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## Autonomy policy

Run-mode contract (marker, autonomy table `run` column, decision flags, discrepancy classes, disarm): `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`. Commit/push/PR and config edits never unattended here.

**Decision flags (forward-motion, all of Step 1):** never block on ambiguity while armed — defensible default + `plan.md` `## Decision flags` entry, format and precedence per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Decision flags**. Major discrepancies stop the run per its **Discrepancy classes**.

## When NOT to Use

- `task.md` / `plan.md` not yet approved — upstream gates are human; run `devflow.task` / `devflow.plan` first
- First feature on unfamiliar stack or low-confidence plan — run steps interactively
- User wants to review each beautify proposal — run `devflow.implement` interactively and accept its beautify offer
- Interrupted run, blocked or corrupted state — `devflow.resume`
- `plan.md` Status already past `--until` step — nothing to chain; `devflow.status`

## Input contract

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] Feature resolved — explicit `NNN_name` argument, else `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)
- [ ] `task.md` + `plan.md` exist at `devflow/features/[NNN]_[feature-name]/`
- [ ] `plan.md` **Status** satisfies the `--from` step's input contract (`implement` → `ready`; `beautify` → `implemented`; `test` → `beautified` or `implemented`)
- [ ] No active `.devflow-run.json` (stale marker from crashed run → confirm deletion with user, or route `devflow.resume`)

Any item fails → stop, report which check failed, do not arm run mode.

## Workflow

### Step 0 - Arm run mode

Parse `$ARGUMENTS`; apply defaults. Present run plan + policy summary per `${CLAUDE_PLUGIN_ROOT}/assets/run-report.md`, WAIT for single confirmation.

On yes: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm --orchestrator devflow.run --from <from> --until <until> --feature <NNN_name>` (missing `jq` → stop cleanly, instruct `brew install jq`; exit 2 = stale marker → ask the user: delete (`run disarm`) or `devflow.resume`).

### Step 1 - Chain steps

Run each step from `--from` to `--until` in order per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Step dispatch** (on Antigravity, track stages live with `update_steps` when available):

1. **`devflow-implement` (orchestrator context)** — executes wave DAG orchestration (`slice-implementer` per wave, skipping interactive wave confirmation, never opening source bodies in orchestrator) + closing `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` Step 7c node (`docs-packet.sh`), then final format stamp and `set plan implemented`.
2. **`devflow-beautify` (`step-runner`, pass `Handoff:` if present)** — **certain improvements** only; opinable proposals become decision flags, never applied. `quick` profile (`plan.md` `**Complexity:**`) → skipped (⏭).
3. **`devflow-test` (`test-author` + `step-runner`)** — build `.devflow-test-brief.md` (`test-brief.sh`), dispatch `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md`, run `test-brief.sh register`, then run `step-runner` (`devflow-test` execution, `test-brief.sh audit`, Step 6b `verification.md`, passing `Handoff:`). Failed `test-author` test disputes arbitrate in orchestrator / `finding-validator` `test` mode (max 2 rounds/test).
4. **`${CLAUDE_PLUGIN_ROOT}/skills/devflow-ship/SKILL.md` (orchestrator context)** — only with `--until ship`; fan-out + synthesis + bounded Step 4b fix loop + `devflow/playbook.md` `candidate` recording (never Step 5 route to `devflow.pr`).

Chain rules:

- Between steps: no user prompt. Keep each step's `RESULT:` line (`ok | stopped | failed | human`) and `REPORT:` block (or `SLICE:`/`DOCS:`/`TESTS:` summaries) for the Step 2 consolidated report; after every completed dispatch/wave, refresh a `planned-boundary` recovery handoff (`from`/`until`, completed steps, grader count). Missing `RESULT:` line (truncated/max-turns) → check `devflow-state.sh status` per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` and **never redispatch the same step automatically**.
- `RESULT: human` → stop run, disarm, surface `Action required:` as a decision needed (not a failure).
- Step input contract fails mid-chain → stop run (Step 2), report failed check; never force a step.
- Failures inside a step follow `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`; Level 5 block → stop run, keep flags, write consolidated report with stuck-report.
- Context pressure (single-context mode, or a step-runner reporting a handoff) → write handoff via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step <step> --next <step> --reason context-pressure --body -` (`${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` → **Handoff file**), stop run, tell user: restart + `devflow.resume`.

### Step 2 - Disarm + consolidated report

Disarm on every exit path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`. Then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" report` — it computes the Feature, Files, Checks, Verification and Flags lines from `plan.md`, the verification stamps and `verification.md`; paste them as printed, never recount by hand. Emit report using `${CLAUDE_PLUGIN_ROOT}/assets/run-report.md` (next human: `devflow.ship`, or `devflow.pr` if `--until ship` passed).

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Leaving `.devflow-run.json` after stop | Delete marker on every exit path — stale marker corrupts next session's mode detection |
| Arming run mode from another skill or mid-conversation | Only Step 0, only after explicit user confirmation |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md`, `plan.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` (run-mode contract), `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (handoff format), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (failure bounds), `${CLAUDE_PLUGIN_ROOT}/assets/run-report.md` |
| Writes | `.devflow-run.json` — armed Step 0 (`run arm` also appends it to `.gitignore`), deleted Step 2 (every exit path); recovery `handoff.md` between dispatches |
| Writes | `plan.md` — `## Decision flags` entries |
| Dispatches / Executes | `implement` in orchestrator (`slice-implementer`, `doc-keeper`), `test-author`, `step-runner` (`devflow-beautify`, `devflow-test`), optional `devflow-ship` (`--until ship`) |
| Next step | `devflow.ship` (human) — or `devflow.pr` when `--until ship` passed |
| Related | `devflow-resume` (interrupted run, stale marker, blocked/corrupted state) |
