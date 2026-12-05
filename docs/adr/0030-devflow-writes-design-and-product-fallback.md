# 0030 — DevFlow writes `DESIGN.md` and `PRODUCT.md` when impeccable cannot

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/13-analisi-architettura-design-docs.md` (D2, D4, D14, D17, §1.3, §4); `templates/devflow/references/design-skill.md` ("Never write `DESIGN.md` from DevFlow templates"); `templates/devflow/skills/devflow-plan/SKILL.md`, `templates/devflow/skills/devflow-implement/SKILL.md`, `templates/devflow/skills/devflow-beautify/SKILL.md` (fallback reads to legacy design doc)
- **Enforced by:** pending: `templates/devflow/skills/devflow-doctor/scripts/doctor.sh` check requiring `DESIGN.md` and `PRODUCT.md` for UI apps and `validate-consumer-paths.sh` check banning the legacy `docs/design` path

## Context

In 5 of 6 branches of the current `devflow.setup` Step 7d flow (run mode, Antigravity without Node, `impeccable` unavailable or declined, greenfield `devflow.init`), UI projects end up without `DESIGN.md` or `PRODUCT.md`. Downstream skills (`plan`, `implement`, `beautify`) fall back to generic guidelines or read a dead legacy design file path that no skill ever writes.

## Options considered

1. **Always guarantee `DESIGN.md` and `PRODUCT.md`, written by `impeccable` first and by DevFlow as fallback** — `impeccable` remains preferred when interactive and available; DevFlow writes compatible files marked `owner: devflow` otherwise (including greenfield `init` and run mode), plus a stack-specific `ui-guidelines.md`.
2. **Keep `DESIGN.md` strictly optional unless `impeccable` runs interactively** — leaves UI pipelines on Antigravity, greenfield `init`, and autonomous runs without a design contract. Rejected.

## Decision

Every UI project (and every UI app folder in a monorepo, subject to D17 validation on a real monorepo fixture) must have `DESIGN.md` and `PRODUCT.md`. DevFlow calls `impeccable` when available and interactive, and writes `DESIGN.md`/`PRODUCT.md` itself (frontmatter `owner: devflow`, format matched to real `impeccable` output) in all other cases, including `devflow.init` and run mode. Stack-specific UI implementation rules live separately in `devflow/design/ui-guidelines.md` provided by each UI adapter. The dead fallback `docs/design` path is removed.

## Consequences

- `templates/devflow/references/design-skill.md` reverses its ban on DevFlow-written `DESIGN.md` when the file is missing and `impeccable` cannot run.
- `devflow.doctor` and `devflow.ship` invite the user to replace `owner: devflow` files with `/impeccable init` / `/impeccable document` once `impeccable` is available; DevFlow never overwrites files owned by `impeccable`.
- `devflow.init` adds brand/tone and UI component library questions in Phases A and C.
- Prerequisite check before writing templates: verify `impeccable` behavior inside monorepo app subfolders (D17); if it fails there, revisit monorepo per-app placement (D2 of doc 13).

## Implementation

- Run monorepo `impeccable` fixture check (D17) and record exact `DESIGN.md`/`PRODUCT.md` format.
- Update `templates/devflow/references/design-skill.md`, `templates/devflow/skills/devflow-setup/SKILL.md`, and `templates/devflow/skills/devflow-init/SKILL.md`.
- Add `ui-guidelines` templates to UI adapters and remove all legacy `docs/design` references in `plan`, `implement`, `beautify`, and `task`.
- Update `templates/devflow/skills/devflow-doctor/scripts/doctor.sh`, `templates/devflow/skills/devflow-ship/SKILL.md`, and `validate-consumer-paths.sh`.
