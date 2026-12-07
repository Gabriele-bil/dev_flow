# Architecture Generation (devflow.setup Step 3c & devflow.init Step 3)

Protocol for generating and refreshing `ARCHITECTURE.md` (single-app and monorepo) using `ARCHITECTURE.template.md`.

## Inputs

1. Code structure from `code-review-graph` MCP (index-first query when configured) OR Step 3b directory/manifest scan.
2. `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/templates/ARCHITECTURE.template.md` (fallback: `assets/ARCHITECTURE.template.md`).
3. `devflow/context/constitution.md`, `devflow/context/product.md`, and active ADRs in `devflow/adr/`.
4. Current commit hash (`git rev-parse --short HEAD`, or `uncommitted` before first commit) + today's ISO date (`YYYY-MM-DD`).

## Single-app vs Monorepo

- **Single-app:** Render root `ARCHITECTURE.md` from `<adapter>/templates/ARCHITECTURE.template.md`.
- **Monorepo:**
  - Render root `ARCHITECTURE.md` using `assets/ARCHITECTURE.template.md` as a **system-level map** connecting declared apps (`## Apps` in `devflow/config.md`) and shared boundaries/external services, linking each `<app>/ARCHITECTURE.md`.
  - Render `<path>/ARCHITECTURE.md` per declared UI/backend app using that app's `<adapter>/templates/ARCHITECTURE.template.md`, adding a header pointer `> Root: [../../ARCHITECTURE.md](../../ARCHITECTURE.md)` and pointing `> Index:` to `devflow/README.md` (`../../devflow/README.md` or root link relative to file).

## Constraints

- **Budget:** Keep each `ARCHITECTURE.md` under ~900 tokens (~650 words) and every Mermaid block **<= 20 nodes** (`flowchart LR`/`TD`). Collapse helper/util sub-files into module nodes.
- **Managed blocks:** Write via `scripts/managed-blocks.sh` (`arch-overview`, `arch-diagram`, `arch-boundaries`) when `ARCHITECTURE.md` already exists unless `--force` is passed.
- **Validation:** Run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/validate-mermaid.sh" ARCHITECTURE.md [<app>/ARCHITECTURE.md...]` after writing; fix any syntax failure immediately.
- **Confirmation (interactive setup only):** Present the drafted diagram summary to the user before writing unless running in `--force` / `devflow.init` after Step 1 confirmation. If an item is unknown, mark `[TODO: fill]` rather than inventing runtime topology.
