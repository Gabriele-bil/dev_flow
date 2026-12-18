# 0053 — UI mockup with fake actions and a per-page behaviour spec

- **Status:** Accepted
- **Date:** 2026-12-18
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** request for a command that builds only the UI of an app with fake actions, through `impeccable`, and describes every page's actions and logic so real implementation leaves nothing mocked; `templates/devflow/skills/devflow-mockup/SKILL.md`, `templates/devflow/scripts/mock-ledger.sh`.
- **Enforced by:** `templates/devflow/scripts/mock-ledger.sh` (tests: `test-mock-ledger.sh`); `templates/devflow/scripts/test-docs-index.sh` (no index inside a mockup `site/`)

## Context

Teams want a clickable UI before committing to backend work: to show a client, test a flow, settle the look. Built ad hoc, such a mockup leaves fake toasts, inline fixtures and `href="#"` scattered in code, and the behaviour it implied (validation, errors, permissions, side effects) lives only in the conversation. ADR 0012 keeps the command surface small, so a new command must own a job no existing step covers: `devflow.brainstorm` stops at a product brief, `devflow.task` builds real behaviour, beautify polishes implemented code.

## Options considered

1. **New `devflow.mockup` skill: spec first, fakes marked, ledger script.** Writes `devflow/mockups/[slug]/spec.md` (pages, states, actions with mock behaviour and real logic) before building; screens built through `impeccable` (fallback: `DESIGN.md` + craft passes); every fake handler carries `MOCK(P-NN.AN)`; `scripts/mock-ledger.sh check` proves spec ↔ markers, `residual` lists what real code still has to replace; `devflow.task` takes the spec as source. Limitation: nothing forces a feature to clear its markers before ship — the task subtask and `residual --ids` carry it.
2. **A `--mockup` mode of `devflow.task` / `devflow.implement`.** Would run the plan, test and ship contracts on code meant to be thrown away, or weaken them for one mode. Rejected.
3. **Extend `devflow.init` Phase A2 (`pages.md`) with a mockup build.** Init is greenfield-only and already long; mockups are also wanted on existing projects and outside DevFlow projects. Rejected.

## Decision

`devflow.mockup` builds UI-only mockups with fake handlers marked `MOCK(P-NN.AN)`, writes the per-page behaviour spec before any screen, and `scripts/mock-ledger.sh` keeps spec and markers consistent until real implementation removes every marker.

## Consequences

- New optional consumer artifact `devflow/mockups/[slug]/spec.md` (+ `site/` for the `html` target, skipped by `docs-index.sh`); listed in `references/project-layout.md`.
- The skill never writes `DESIGN.md`, `PRODUCT.md` (ADR 0030) or `devflow/design/pages.md` (ADR 0050); new pages go to the spec's `## pages.md delta`.
- `devflow.task` reads a mockup spec as source file: UCs cite `P-NN.AN`, ACs come from the action details, and a subtask requires `mock-ledger.sh residual --ids` to exit 0.
- `impeccable` commands that are user-triggered (`critique`, `polish`, `live`) stay suggestions in the handoff (`references/design-skill.md`).
