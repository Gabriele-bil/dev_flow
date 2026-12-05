---
name: auto
description: "Full-cycle autonomous delivery: turns a raw feature idea directly into an opened pull request via task, plan, implement, test, ship, and pr (beautify opt-in). Operates in total autonomy, choosing defensible defaults and documenting minor discrepancies in the pull request; halts only on major discrepancies (Critical blockers). Use when user runs devflow.auto or asks to deliver end to end from idea to PR automatically without pausing for questions."
argument-hint: "[idea-or-attached-context] [--app <name>] [--beautify]"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.auto

## Quick Start

Run `/devflow:auto <idea> [--app <name>] [--beautify]`.

- `devflow.run` with the `task → pr` preset: `task → plan → implement → test → ship → pr`, unattended from raw idea to opened PR
- `--app <name>`: required only when `devflow/config.md` has a `## Apps` table (monorepo)
- `--beautify`: adds the beautify step (certain improvements only) between implement and test — off by default: ship's `code-reviewer` covers readability and conventions, and run mode never applies opinable proposals

## Purpose

End-to-end autonomous delivery from raw idea to opened PR. Same contract as `devflow.run` (`${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`, `auto` column) — extended upstream (task, plan) and downstream (ship → pr). Halts only on major discrepancies; minor ones become decision flags surfaced in the PR body.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Idea maps to existing/planned feature in `docs/product.md` — `task.md` exists → `devflow.plan` or `devflow.run`
- Idea brainstorm-scale (no concrete problem or user) — `devflow-task` Step 3 routes it away; auto never defaults around it
- User wants step-by-step review — individual commands
- Interrupted run, blocked or corrupted state — `devflow.resume`

## Input contract

Collected **before** arming — no user prompt after Step 0:

- [ ] Idea text (or attached context) in `$ARGUMENTS` — empty → ask
- [ ] No active `.devflow-run.json` — stale → ask user: delete (`run disarm`) or `devflow.resume`
- [ ] Monorepo (`## Apps` table) → `--app` valid, or ask now — never guessed later

Any item fails → stop, report, do not arm.

## Workflow

### Step 0 - Arm

Arm immediately (no confirmation): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm --orchestrator devflow.auto --from task --until pr` (`feature: null`, grader cap 2; missing `jq` → stop cleanly, instruct `brew install jq`; exit 2 = stale marker → stop, ask). Announce: `🤖 devflow.auto: task → plan → implement → [beautify →] test → ship → pr (unattended; halts only on major discrepancies)`.

### Step 1 - Chain

Every step: full skill workflow, run-mode clauses active, status boundaries written. Stop/continue per **Discrepancy classes** in `run-mode.md`. Steps up to test run in `step-runner` subagents per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Step dispatch** (groups for `devflow.auto`; on Antigravity, track stages live with `update_steps` when available); ship and pr run here.

1. `devflow-task` (arguments: idea text, `--app`) — own `step-runner` (feature `none yet`; runner sets `run feature` after task). After `RESULT: ok`, if `task-reviewer` trigger applies (`devflow-task` Step 5b: ≥ 3 use cases or attached file/ticket), launch `${CLAUDE_PLUGIN_ROOT}/agents/task-reviewer.md` here (+ `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` on `required` findings): `CONFIRMED (proven)` → re-dispatch `step-runner` (`devflow-task`) to apply fixes; `CONFIRMED (suspected)` → defensible default in `task.md` `## Assumptions & Risks`. Commit `devflow/features/<feature>/` (and `docs/product.md` if changed) and push feature branch (`task.md` `**Branch:**`).
2. `devflow-plan` (arguments: `devflow/features/<feature>/task.md`) — own `step-runner`. Plan Step 5b consistency check always runs: Critical → stop; Required → plan fix or waiver flag. After `RESULT: ok`, if `plan-reviewer` trigger applies (`devflow-plan` Step 4f: `plan.md` `**Complexity:**` is `standard` or `thorough`), launch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` here (`model: opus` on `thorough`, + `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` on `critical`/`major`): `CONFIRMED` `critical` → stop (major discrepancy); `CONFIRMED` `major` → re-dispatch `step-runner` to fix `plan.md` or record waiver in `## Decision flags` (max 2 rounds; unresolved critical/major after round 2 → stop). Commit `devflow/features/<feature>/` and push feature branch.
3. Middle pipeline — `devflow-run` Step 1 chain rules, `--from implement --until ship`: `implement` → (`beautify`, only with `--beautify`) → `test` (incl. Step 6b) in separate `step-runner` dispatches. After **each** step-runner returns `RESULT: ok` and status is written, orchestrator stages expected files (`plan.md` File List + `devflow/features/<feature>/`, never `git add .` or `--no-verify`), commits to feature branch, and pushes (failing pre-commit hook → `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`). Then execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-ship/SKILL.md` here; commit and push any remaining tracked changes after `shipped` status is written.
4. Ship gate passes (or loop cap reached with exceptions flagged) → `devflow-ship` Step 5 executes `${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/SKILL.md` once at end; PR body carries `## Autonomous Decisions & Discrepancies` from `## Decision flags`, `## Deviations`, `task.md` `## Assumptions & Risks`. `devflow-pr` commits only if dirty, pushes only if ahead, opens PR, sets terminal statuses (`plan` `pr-opened`, `task` `done`), and performs the single final status commit and push.

### Step 2 - Verify clean tree, disarm + report

Verify clean working tree (`git status --porcelain`): `devflow-pr` Step 6 already committed and pushed terminal statuses (`pr-opened`/`done`), so never perform a duplicate status commit here; if unexpected dirty files remain (e.g. stopped mid-run or unstaged artifacts), list them in the final report.

Disarm on every exit path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`. Then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" report` (computed Feature, Files, Checks, Verification, Flags lines — paste as printed; skip when no `task.md` was written). Report:

```text
🤖 devflow.auto [complete: idea → PR opened | paused for human decision at <step>: <Action required> | stopped at <step>: <major discrepancy>]

Branch:        [type]/[NNN]_[feature-name]   PR: [URL, when opened]
Steps:         task · plan · implement · [beautify] · test · ship · pr  [✅/⏭/❌/⏸ each]
[report lines, as printed]
[Decision needed: <Action required> — continue with interactive command or devflow.resume, when paused for human]
[Blocker + action required, when stopped — continue with devflow.resume or interactive commands]
```

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Asking the user mid-chain | Collect idea/app/stale-marker decisions before Step 0 |
| Silent defaults | Every autonomous choice → `## Decision flags` → PR body |
| Leaving modified `plan.md` or `task.md` at end of run | Commit/push at step boundaries (`devflow-auto`), and let `devflow-pr` Step 6 do the single terminal status commit |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (handoff format), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` |
| Dispatches | `step-runner` (`devflow-task`, `devflow-plan`, `devflow-implement`, `devflow-beautify`, `devflow-test`), `task-reviewer`, `plan-reviewer`, `finding-validator` (between `task`/`plan` step-runners) |
| Executes | `devflow-ship` → `devflow-pr` (in orchestrator context) |
| Runs | step-boundary `git commit` + `git push` to feature branch (`task.md` `**Branch:**`) after each `RESULT: ok` |
| Writes | `.devflow-run.json` (armed Step 0, `feature` set by the step-runner after task, deleted Step 2); feature artifacts via chained skills |
| Output | Opened PR with autonomous decisions & discrepancies section |
| Related | `devflow-run` (middle pipeline only), `devflow-resume` |
