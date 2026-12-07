---
name: auto
description: "Delivers a raw feature idea end to end as an opened pull request: chains task, plan, implement, test, ship and pr (beautify opt-in) in full autonomy, chooses defensible defaults, records minor discrepancies in the pull request and halts only on critical blockers. Use when the user runs devflow.auto or asks to go from idea to PR automatically without pausing for questions."
argument-hint: "[idea-or-attached-context] [--app <name>] [--beautify]"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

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

- Idea maps to existing/planned feature in `devflow/context/product.md` — `task.md` exists → `devflow.plan` or `devflow.run`
- Idea brainstorm-scale (no concrete problem or user) — `devflow-task` Step 3 routes it away; auto never defaults around it
- User wants step-by-step review — individual commands
- Interrupted run, blocked or corrupted state — `devflow.resume`

## Input contract

Collected **before** arming — no user prompt after Step 0:

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing or `< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] Idea text (or attached context) in `$ARGUMENTS` — empty → ask
- [ ] No active `.devflow-run.json` — stale → ask user: delete (`run disarm`) or `devflow.resume`
- [ ] Monorepo (`## Apps` table) → `--app` valid, or ask now — never guessed later

Any item fails → stop, report, do not arm.

## Workflow

### Step 0 - Arm

Arm immediately (no confirmation): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm --orchestrator devflow.auto --from task --until pr` (`feature: null`, grader cap 2; missing `jq` → stop cleanly, instruct `brew install jq`; exit 2 = stale marker → stop, ask). Announce: `🤖 devflow.auto: task → plan → implement → [beautify →] test → ship → pr (unattended; halts only on major discrepancies)`.

### Step 1 - Chain

**Staging the feature folder** (every commit below): `git add -- devflow/features/<feature>/ ':(exclude)devflow/features/<feature>/handoff.md' ':(exclude)devflow/features/<feature>/.handoffs' ':(glob,exclude)devflow/features/<feature>/.test-*'` — `handoff.md`, its archive and the test-author markers are runtime files, never committed (`state-machine.md` → Handoff file), even where `.gitignore` predates `devflow.setup`.

Every step: full skill workflow, run-mode clauses active, status boundaries written. Stop/continue per **Discrepancy classes** in `run-mode.md`. `task`, `plan`, optional `beautify`, and `test` execution/verification run in `step-runner` subagents (passing `Handoff: devflow/features/<feature>/handoff.md` when present); `implement` (waves via `slice-implementer` + `doc-keeper`), `test-author`, reviewers, `ship`, and `pr` execute from the orchestrator per `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md` → **Step dispatch** (on Antigravity, track stages live with `update_steps` when available). After every completed dispatch keep the recovery handoff current (`devflow-state.sh handoff refresh` when the step-runner left an unconsumed one, else `handoff write --reason planned-boundary`); under host context pressure `devflow.auto` continues through host compaction (D9) instead of stopping.

1. `devflow-task` (arguments: idea text, `--app`) — own `step-runner` (feature `none yet`; runner sets `run feature` after task). After `RESULT: ok`, if `task-reviewer` trigger applies (`devflow-task` Step 5b: ≥ 3 use cases or attached file/ticket), launch `${CLAUDE_PLUGIN_ROOT}/agents/task-reviewer.md` here (+ `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` on `required` findings): `CONFIRMED (proven)` → re-dispatch `step-runner` (`devflow-task`) to apply fixes; `CONFIRMED (suspected)` → defensible default in `task.md` `## Assumptions & Risks`. Commit `devflow/features/<feature>/` (and `devflow/context/product.md` if changed) and push feature branch (`task.md` `**Branch:**`).
2. `devflow-plan` (arguments: `devflow/features/<feature>/task.md`, `Handoff:` if present) — own `step-runner`. Plan Step 5b consistency check runs (optional interactively, always run in run mode — `devflow-plan` Step 5b): Critical → stop; Required → plan fix or waiver flag. After `RESULT: ok`, if `plan-reviewer` trigger applies (`devflow-plan` Step 4f: `plan.md` `**Complexity:**` is `standard` or `thorough`), launch `${CLAUDE_PLUGIN_ROOT}/agents/plan-reviewer.md` here (`model: opus` on `thorough`, + `${CLAUDE_PLUGIN_ROOT}/agents/finding-validator.md` on `critical`/`major`): `CONFIRMED` `critical` → stop (major discrepancy); `CONFIRMED` `major` → re-dispatch `step-runner` to fix `plan.md` or record waiver in `## Decision flags` (max 2 rounds; unresolved critical/major after round 2 → stop). Commit `devflow/features/<feature>/` and push feature branch.
3. Middle pipeline (`devflow-run` Step 1 chain rules, `--from implement --until ship`) — run `devflow-implement` in orchestrator (`slice-implementer` waves + `doc-keeper` Step 7c), optional `devflow-beautify` (`step-runner` with `--beautify` only), then `test-author` (`test-brief.sh` + register, arbitrating failed disputes max 2 rounds) + `devflow-test` (`step-runner` for suite, `test-brief.sh audit`, Step 6b). After **each** completed phase (`implement`, `beautify`, `test`) writes status, orchestrator stages expected files (`plan.md` File List + `## Docs` sync/managed targets + `.test-owned` tests + `devflow/features/<feature>/` minus runtime files, never `git add .` or `--no-verify`), commits to feature branch, and pushes (failing pre-commit hook → `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`). Then execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-ship/SKILL.md` here (recording confirmed Step 4b findings as `candidate` entries in `devflow/playbook.md`, max 3/feature); commit and push any remaining tracked changes after `shipped` status is written.
4. Ship gate passes (or loop cap reached with exceptions flagged) → `devflow-ship` Step 5 executes `${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/SKILL.md` once at end; PR body carries `## Autonomous Decisions & Discrepancies` from `## Decision flags`, `## Deviations`, `task.md` `## Assumptions & Risks`. `devflow-pr` commits only if dirty, pushes only if ahead, opens PR, sets terminal statuses (`plan` `pr-opened`, `task` `done`), and performs the single final status commit and push.

### Step 2 - Verify clean tree, disarm + report

Verify clean working tree (`git status --porcelain`): `devflow-pr` Step 6 already committed and pushed terminal statuses (`pr-opened`/`done`), so never perform a duplicate status commit here; if unexpected dirty files remain (e.g. stopped mid-run or unstaged artifacts), list them in the final report.

Disarm on every exit path: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" run disarm`. Then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" report` (computed Feature, Files, Checks, Verification, Flags lines — paste as printed). Run stopped before `task.md` existed (no feature resolved, `report` would exit 1) → skip the script and emit `Feature: none (stopped before task.md)` with the stop reason as the only report line. Emit report using `${CLAUDE_PLUGIN_ROOT}/assets/run-report.md`.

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
| Reads | `${CLAUDE_PLUGIN_ROOT}/references/run-mode.md`, `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md` (handoff format), `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/assets/run-report.md` |
| Dispatches | `step-runner` (`devflow-task`, `devflow-plan`, `devflow-beautify`, `devflow-test`), `slice-implementer` (waves ≥ 2), `doc-keeper` (Step 7c), `test-author` (before `devflow-test` runner), `task-reviewer`, `plan-reviewer`, `finding-validator` (between runners & arbitration) |
| Executes | `devflow-implement` (wave orchestration), `devflow-ship`, `devflow-pr` (in orchestrator context) |
| Runs | step-boundary `git commit` + `git push` to feature branch (`task.md` `**Branch:**`) after each `RESULT: ok` |
| Writes | `.devflow-run.json` (armed Step 0 — `run arm` also appends it to `.gitignore` —, `feature` set by the step-runner after task, deleted Step 2); feature artifacts via chained skills |
| Output | Opened PR with autonomous decisions & discrepancies section |
| Related | `devflow-run` (middle pipeline only), `devflow-resume` |
