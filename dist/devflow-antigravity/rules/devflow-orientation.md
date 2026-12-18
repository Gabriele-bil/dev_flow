---
trigger: model_decision
description: DevFlow pipeline routing — which devflow skill to run next for a spec-driven feature (task, plan, implement, test, ship, pr).
---

# DevFlow Orientation

Session-start routing: map project state to one entry point. Context, not a user command — route, don't plan.

```text
init ─────────────────────────────────────┐
[discover] → setup → [brainstorm] → task ─┼→ plan → implement → [beautify] → test → ship → pr
                      blueprint (3+ PRs) ─┘
                      [mockup] (UI only, fake actions) → spec → task
```

Each step `devflow.<step>` is a skill the user runs as a slash command: `devflow.plan` is `/devflow-plan`, `devflow.ship` is `/devflow-ship` — suggest steps in that form.

Statuses + transitions: `${DEVFLOW_PLUGIN_ROOT}/references/state-machine.md`. Active feature: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve` (`status` for one line with next step). `plan.md` Status wins over `.devflow-state.json`.

## Decision tree (first match wins)

```text
No devflow/config.md?
  legacy v2 layout markers present (see project-layout.md) → devflow.setup (Obsolete DevFlow layout → run /devflow-setup to upgrade)
  greenfield, empty repo → devflow.init
  existing code          → devflow.setup
devflow/config.md missing `**Layout version:** 3` (or < 3)?
  → devflow.setup (Obsolete DevFlow layout → run /devflow-setup to upgrade; legacy paths unsupported)
Stack / architecture undecided?          → devflow.discover
Plan contradicts an accepted ADR?       → devflow.discover --supersede ADR-NNN
.devflow-run.json, plan Status blocked, handoff.md incoherent, or state inconsistent? → devflow.resume
(Coherent unconsumed handoff.md → enter next step directly; step reads & consumes it.)
Urgent bug, root cause known, ≤3 files?  → devflow.hotfix
Raw idea, no task.md:
  no concrete actor / problem yet        → devflow.brainstorm
  wants only the UI, fake actions        → devflow.mockup (spec → devflow.task later)
  3+ PRs / multi-session                 → devflow.blueprint
  otherwise                              → devflow.task
task.md has [NEEDS CLARIFICATION]        → devflow.task (resolve markers)
task.md, no plan.md                      → devflow.plan
plan Status:
  ready        → devflow.implement
  implementing → devflow.implement (resumes first [pending])
  implemented  → devflow.test (beautify: optional, offered by devflow.implement)
  beautified   → devflow.test
  tested       → devflow.ship
  shipped      → devflow.pr
  pr-opened    → next open feature, or devflow.task
Bug escaped a passing pipeline           → devflow.backprop
"Where am I?"                            → devflow.status
```

Opt-in autonomy, explicit command only: `/devflow-run` (implement → test unattended), `/devflow-auto` (idea → PR). Contract: `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md`.

## Rules

- User orchestrates; only `ship`, `run`, `auto`, `hotfix` chain other skills.
- Every entry skill checks its input contract — never skip a step or bypass a contract.
- Adapter + app: `${DEVFLOW_PLUGIN_ROOT}/references/adapter-resolution.md` (all steps except task/setup).
- Code-index MCP available → index-first exploration per `${DEVFLOW_PLUGIN_ROOT}/references/token-economy.md`.
