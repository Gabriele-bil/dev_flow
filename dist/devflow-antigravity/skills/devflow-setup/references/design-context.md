# Design Context (`devflow.setup` Step 7d, UI adapters, ADR 0030)

Read only when a selected adapter's `ADAPTER.md` has `**UI adapter:** yes` (single-app, or each declared UI app in monorepo).

1. Follow `${DEVFLOW_PLUGIN_ROOT}/references/design-skill.md` (`devflow.setup` row).
2. Guarantee `PRODUCT.md` + `DESIGN.md` (root, and `<app>/` in monorepo) via `/impeccable` when interactive+available, else DevFlow `assets/DESIGN-PRODUCT.template.md` / `assets/DESIGN.template.md` (`owner: devflow`, tokens deduced from code when present).
3. Always write `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) from `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/templates/UI-GUIDELINES.template.md`, then re-run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-index.sh"`.
4. Never overwrite impeccable-owned files. Skip design files when no selected adapter is a UI adapter.
