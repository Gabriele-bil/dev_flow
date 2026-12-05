# Planning Rules (`devflow.plan`)

## Planning discipline

Until `plan.md` is written and saved: no code/test/asset changes. Read `task.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, sources, and MCP docs as needed. Deliverable: `plan.md` only (plus `data-model.md` when triggered).

## Vertical slicing (> 5 files)

For plans >5 files: define ≥2 vertical slice increments in **Architecture decisions** — each slice is one end-to-end user-visible increment (not a layer). Group **File List** entries under slice headings (`**Slice N — [name]** (deps: ...)` per `assets/plan-template.md`); omit `deps:` when strictly sequential.

For plans with ≤5 files, slicing is optional — note in Overview if sequential layer ordering is clearer. Never rewrite subtask/use case wording; **Traceability** must map every original use case / subtask to file path(s).

## Dependency ordering

Order **File List** bottom-up per `devflow/context/constitution.md` and the adapter plan step file (`steps/plan.md`) → **Dependency ordering**. `devflow/context/constitution.md` wins for layout; adapter wins for stack tooling. Deviations for vertical slices → note in **Architecture decisions**.

## Parallelization (multi-session / multi-agent)

- **Usually sequential:** Schema/migration changes, shared state-contract changes, wide router changes.
- **Often parallelizable once contracts exist:** Focused leaf tests, copy/content-only updates, isolated components/modules that do not change shared contracts.
- **Rule:** Lock shared types/contracts first; then parallelize leaf work.
