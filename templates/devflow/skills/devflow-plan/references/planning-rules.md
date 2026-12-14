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

## Step 4 — Conditional analysis checks

Apply each when it fires:

- **Architectural trade-offs:** state concrete mechanism + strongest real limitation/trade-off per decision (never empty boosters like `scalable` or `seamless`). Multiple viable designs → `AskUserQuestion` / `ask_question` checkpoint; recommend external grilling skill (e.g. `/grill-me`, if installed) for deep review.
- **Prior art & cascades:** prior art models shape, not content (check copied settings line-by-line; docs/ADRs outrank prior art). Trace deleted symbols' last-users transitively (keep tests for surviving behavior). Renames/moves → grep docs, `AGENTS.md`, CI, build scripts, config across all case/separator variants; list every hit.
- **Live-state & release compatibility:** staged migrations/backfills/swaps → walk every stop point (step, abort, timeout, re-run) and residual state. Separately deployed parts (BE/FE, callers, schema/code) → prefer backward-compatible additions with old defaults, or state release order in **Architecture decisions**.
- **Overlapping work:** read-only check of open PRs (`gh pr list --search "<path>"` when `gh` available) and active branches touching planned paths; note overlaps in the entry (`references/anti-patterns.md` → **Planning Guardrails**).

## Step 4b — Contracts, Test plan, 4-part brief

- **Contracts First:** migrations and shared contracts (types, schemas, state interfaces shared by ≥2 slices or `[P]` files) MUST sit in first blocking slice (`deps: none`) before consumers; shared components before consumers. Never copy contracts across parallel slices.
- Never plan or cite `task.md` rows marked `[wont]` or `[retired]`. **Entry `001` is never discovery work** (`fix/` features: `001` = fail-first regression test).
- **Test plan & Testability contract (ADR 0033):** `## Test plan` covers every active AC from `task.md` (`[e2e]` ACs need an `e2e` row; `standard`: ≥1 primary-flow smoke E2E; `thorough`: 1 per UC). `[e2e]`/`[api]` ACs → declare stable UI selectors (`data-testid` / accessible role+name / Flutter `Key`) and API contracts (`METHOD /route`, status codes) inside `Slice 1`.
- **Scope fidelity & 4-part brief:** every **File List** entry maps to ≥1 **Traceability** row (no gold-plating, one concern per entry) and carries the 4-part brief (`Change`, `Contract`, `Test`, `Out of scope`) per `assets/plan-template.md`.
- **Routing tags (optional):** `[route: light|mid|strong]` per slice/entry per `@devflow/references/model-selection.md`; `light` requires complete 4-part brief + exact test target. `check-plan.sh` fails a `[route: light]` entry without full brief → complete it, or rerun with `--fix` to route it `mid`.
- **Cheap Test commands:** run or resolve-check read-only `Test` commands (~1–2 min, no shared writes) while planning; rescope pre-existing failures (`references/anti-patterns.md`).
