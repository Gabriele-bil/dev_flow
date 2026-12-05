---
name: run
description: "Middle pipeline batch executor: chains implement → beautify → test for an approved plan in one unattended session with a consolidated report; stops before ship. Use when user runs devflow.run or asks to execute the middle pipeline autonomously without pausing at each step gate, or take plan through review and tests."
argument-hint: "[--from implement|beautify|test] [--until beautify|test|ship]"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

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

## When NOT to Use

- `task.md` / `plan.md` not yet approved — upstream gates are human; run `devflow.task` / `devflow.plan` first
- First feature on unfamiliar stack or low-confidence plan — run steps interactively
- User wants to review each beautify proposal — run `devflow.implement` interactively and accept its beautify offer
- Interrupted run, blocked or corrupted state — `devflow.resume`
- `plan.md` Status already past `--until` step — nothing to chain; `devflow.status`

## Input contract

- [ ] Feature resolved — explicit `NNN_name` argument, else `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (exit 1 → ask)
- [ ] `task.md` + `plan.md` exist at `devflow/features/[NNN]_[feature-name]/`
- [ ] `plan.md` **Status** satisfies the `--from` step's input contract (`implement` → `ready`; `beautify` → `implemented`; `test` → `beautified` or `implemented`)
- [ ] No active `.devflow-run.json` (stale marker from crashed run → confirm deletion with user, or route `devflow.resume`)

Any item fails → stop, report which check failed, do not arm run mode.

## Workflow

### Step 0 - Arm run mode

Parse `$ARGUMENTS`; apply defaults. Present run plan + policy summary, WAIT for single confirmation:

```text
🤖 devflow.run: [from] → ... → [until]   (feature [NNN]_[feature-name])

Unattended: write plan-scoped code, adapter commands, status/checkpoints/decision flags.
Never unattended: commit, push, PR, config edits, opinable refactors.
Ambiguity → defensible default + flag in plan.md ## Decision flags (you review before PR).

Proceed? (yes / no)
```

On yes: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm --orchestrator devflow.run --from <from> --until <until> --feature <NNN_name>` (missing `jq` → stop cleanly, instruct `brew install jq`; exit 2 = stale marker → ask the user: delete (`run disarm`) or `devflow.resume`).

### Step 1 - Chain steps

Run each step from `--from` to `--until` in order, honoring each input contract. Implement, beautify and test each run in their own `step-runner` subagent per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Step dispatch** (on Antigravity, mirror active steps live with `update_steps` when available):

1. `devflow-implement` — full workflow
2. `devflow-beautify` — **certain improvements** only; opinable proposals become decision flags, never applied. `quick` profile (`plan.md` `**Complexity:**`) → skipped (⏭), test follows implement
3. `devflow-test` — full workflow including Step 6b goal-backward verification
4. `${CLAUDE_PLUGIN_ROOT}/skills/devflow-ship/SKILL.md` — only with `--until ship`, executed here (it dispatches the reviewers); fan-out + synthesis, never Step 5 route to `devflow.pr`

Chain rules:

- Between steps: no user prompt. Keep each step's `RESULT:` line (`ok | stopped | failed | human`) and `REPORT:` block for the Step 3 consolidated report; nothing else from the subagent enters this context. Missing `RESULT:` line (truncated/max-turns) → check `devflow-state.sh status` per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` and **never redispatch the same step automatically**.
- `RESULT: human` → stop run, disarm, surface `Action required:` as a decision needed (not a failure).
- Step input contract fails mid-chain → stop run (Step 3), report failed check; never force a step.
- Failures inside a step follow `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`; Level 5 block → stop run, keep flags, write consolidated report with stuck-report.
- Context pressure (single-context mode, or a step-runner reporting a handoff) → write handoff via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step <step> --next <step> --reason context-pressure --body -` (`${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` → **Handoff file**), stop run, tell user: restart + `devflow.resume`.

### Step 2 - Decision flags (forward-motion)

Never block on ambiguity while armed — defensible default + `plan.md` `## Decision flags` entry, format and precedence per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Decision flags**. Major discrepancies stop the run per its **Discrepancy classes**.

### Step 3 - Disarm + consolidated report

Disarm on every exit path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`. Then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" report` — it computes the Feature, Files, Checks, Verification and Flags lines from `plan.md`, the verification stamps and `verification.md`; paste them as printed, never recount by hand. Report:

```text
🤖 devflow.run [complete | paused for human decision | stopped]: [from] → [last step executed]

Steps:         implement [✅/⏭/❌/⏸] · beautify [✅/⏭/❌/⏸] · test [✅/⏭/❌/⏸] [· ship [✅/❌/⏸]]
[report lines, as printed]
Pending:       [N] beautify proposals not applied (listed as flags)
[Decision needed at [step]: [Action required], when RESULT is human]
[Stopped at [step]: [failed check | stuck-report | handoff written | missing RESULT], when stopped/failed]

Next (human): devflow.ship — reviews code AND open flags
```

`--until ship` and gate passed: next human step is `devflow.pr`. Always wait for user here.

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
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` (run-mode contract), `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (handoff format), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (failure bounds) |
| Writes | `.devflow-run.json` — armed Step 0, deleted Step 3 (every exit path) |
| Writes | `plan.md` — `## Decision flags` entries |
| Executes | `devflow-implement`, `devflow-beautify`, `devflow-test` skills in order (+ `devflow-ship` with `--until ship`) |
| Next step | `devflow.ship` (human) — or `devflow.pr` when `--until ship` passed |
| Related | `devflow-resume` (interrupted run, stale marker, blocked/corrupted state) |
