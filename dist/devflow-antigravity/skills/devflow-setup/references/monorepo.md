# Monorepo Mode (`devflow.setup`, user answered "multiple apps")

Read when Step 1 answer = monorepo. Single-app: skip this file. Each section maps to the `SKILL.md` step of the same number; steps not listed run as in single-app.

## Step 1 - Declare apps & adapters

1. Loop: ask for one app's name (kebab-case) + path (relative, e.g. `apps/web/`) at a time; after each, ask "add another app?" — repeat until user stops. Require ≥2 declared apps (1 app → fall back to single-app flow). Apps are **declared explicitly by the user** — never auto-scan the repo tree or infer apps from folder names.
2. For each declared app, run the single-app detection heuristic scoped to that app's directory (e.g. `<path>/pubspec.yaml`); if undetectable, ask the user for that app's stack.
3. Overwrite `@devflow/config.md` using `assets/config-template.md` § Monorepo, filling `## Commands` (`### <app>`) per declared app from its `steps/setup.md` → **Setup: config commands**.

Build a list of `(app, adapter, adapter_root)` tuples and repeat Steps 2–7c per app unless noted.

## Step 2 - Load contract and templates

Repeat once per declared app, using that app's own adapter.

## Step 3b - Codebase scan

Repeat the scan once per declared app, scan root = that app's Path — producing separate `pattern-1/2` and `naming-conventions` values per app instead of one global set. Empty/missing feature directory → use questionnaire values or adapter defaults for that app's constitution fields.

## Step 3c - Architecture

Root `ARCHITECTURE.md` + per-app `<app>/ARCHITECTURE.md` (generated when missing or `--force`).

## Step 4/5 - Placeholder map

- `@devflow/config.md` source = Apps table; adapter contract (`ADAPTER.md` + `steps/setup.md`) read per app.
- Adapter-scoped fields resolved once per app.
- Features: still ≥3 globally (not per app). Feature table gains an **App** column, left blank at setup time (no features exist yet — `devflow.task` fills it).

## Step 6 - Monorepo-specific rendering

Template files are never forked or edited for monorepo support — the same `AGENTS.template.md` / `REGISTRY.template.md` / `PRODUCT.template.md` / `CONSTITUTION.template.md` render in both modes; only what gets written into the rendered output differs (orchestration logic, kept in this skill, not in the templates).

- **`AGENTS.md`**: replace the stack/adapter line with one pointer line — `**Apps:** see @devflow/config.md → Apps table` — never duplicate the Apps table here.
- **`devflow/context/registry.md`**: replace the `format-cmd`/`analyze-cmd`/`test-cmd` lines with one pointer line — `Per-app commands: see @devflow/config.md → Apps table + adapters/<adapter>/steps/*.md`. The **Patterns** table keeps one row per observed pattern but gains a leading **App** column (from Step 3b's per-app scan) since patterns genuinely differ per app.
- **`devflow/context/constitution.md`**: render one `<!-- devflow-managed:start:constitution-shared -->` block for cross-app rules (branch/commit conventions, engineering principles that don't vary by stack), then render the template **once per declared app** into its own `<!-- devflow-managed:start:constitution-<app-name> -->` block, headed `## App: <name> (<adapter>)`, using that app's placeholder values (layer table, naming, import conventions, key decisions). Do not merge apps into one block.
- **`devflow/context/product.md`**: Feature status table header gains an **App** column (left blank — see Step 5).

## Step 6b - Token budget

Budgets apply to each rendered file as a whole (all apps combined) — `devflow/context/constitution.md`'s per-app blocks share the ~530-token/~400-word budget; trim the largest app block first if over.

## Step 7c - Dependencies

Install once per declared app, from that app's own directory (its own `package.json`/`pubspec.yaml` lives there, not at repo root).

## Step 7d - Design context

Check `**UI adapter:** yes` per declared app. `PRODUCT.md` + `DESIGN.md` at root and `<app>/`; UI guidelines → `devflow/design/apps/<app>.md`.

## Checklist additions

- [ ] `<app>/ARCHITECTURE.md` per app has `**Verified at:**` SHA
- [ ] constitution layer table has ≥1 row per adapter layer, per declared app
- [ ] `@devflow/config.md` Apps table ≥2 rows, distinct Path
