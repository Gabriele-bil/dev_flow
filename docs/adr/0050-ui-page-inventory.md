# 0050 — UI page inventory in devflow/design/pages.md

- **Status:** Accepted
- **Date:** 2026-12-16
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `devflow.init` derived UI `UC-*` / `AC-*` straight from a 4–10 line feature list (QA.3), so screens, the data they show and the actions they allow were invented per task and never confirmed by the user; `templates/devflow/skills/devflow-init/references/pages-inventory.md`, `templates/devflow/skills/devflow-init/assets/pages-template.md`.
- **Enforced by:** `templates/devflow/skills/devflow-init/scripts/check-page-coverage.sh` (tests: `test-check-page-coverage.sh`)

## Context

UI projects need a screen contract before tasks are written: which pages exist, what each shows (sections, fields, loading/empty/error states) and which actions it offers (CTAs, forms, navigation, filters, mutations, permissions). Without it, `task.md` use cases and acceptance criteria for UI work rest on guesses, and `devflow.plan` Step 4e has visual rules (`DESIGN.md`, `ui-guidelines.md`) but no functional page spec.

## Options considered

1. **New consumer file `devflow/design/pages.md`, written by `devflow.init` Phase A2.** Interactive two-round inventory (confirm the page list, then per page confirm pre-filled information and actions); one `## P-NN` section per page plus an index table whose `Tasks` column links owning tasks; Step 4 derives UI UCs/ACs from it and `check-page-coverage.sh` proves every page has a task. Limitation: kept current by humans after init — no skill rewrites it when a later feature adds a page.
2. **A section inside `PRODUCT.md` or `devflow/context/product.md`.** `PRODUCT.md` may be owned by `impeccable` (never modified by DevFlow, ADR 0030) and `product.md` holds the feature-status managed block; mixing per-screen detail into either bloats files every task reads. Rejected.
3. **Per-feature page notes inside each `task.md` only.** No cross-feature view of navigation targets or permissions, no coverage check. Rejected.

## Decision

`devflow.init` writes `devflow/design/pages.md` for projects with at least one UI adapter, derives UI use cases and acceptance criteria from it, and records page → task coverage in the file and in `project-blueprint.md` (`## Page Coverage`).

## Consequences

- New optional consumer artifact in `references/project-layout.md`; absent on backend-only projects and on projects set up before this ADR — readers treat it as optional.
- `devflow.plan` Step 4e reads only the `P-NN` sections cited in `task.md`; when they disagree, `task.md` wins and the plan notes it.
- A page with no owning task, or a blueprint without `## Page Coverage`, fails `check-page-coverage.sh` before any `task.md` is written.
