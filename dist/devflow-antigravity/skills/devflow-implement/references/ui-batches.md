# UI Batches (`devflow.implement` Step 1, `[ui]` entries)

Read when the current batch touches **File List** entries tagged `[ui]` (set by `devflow.plan`).

- Read `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) for token locations, shared component library, mandatory async/a11y/i18n rules.
- impeccable design skill available → invoke it per `${DEVFLOW_PLUGIN_ROOT}/references/design-skill.md` → **Implement brief** (run mode → its **Run mode** section; monorepo → work in `<app-path>` cwd), passing `ui-guidelines.md` constraints; impeccable reads `DESIGN.md` itself.
- Not available → load `DESIGN.md` (monorepo: root `DESIGN.md` + `<app>/DESIGN.md`) alongside `devflow/design/ui-guidelines.md` and `devflow/context/constitution.md`.
