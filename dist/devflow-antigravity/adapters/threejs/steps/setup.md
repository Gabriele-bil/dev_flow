# three.js adapter — Setup step

Loaded by `devflow-setup` together with the adapter core (`ADAPTER.md`).

## Setup: variant

Resolve once per app, before rendering templates:

1. `@react-three/fiber` in `package.json` → `react`
2. `three` in `package.json`, no `@react-three/fiber` → `vanilla`
3. Neither (new project) → ask: "Variant: vanilla TypeScript, or React + React Three Fiber?" (two options, `vanilla` recommended for scene-heavy apps with little DOM UI, `react` when the overlay UI is large)

Write `**Variant:** <vanilla|react>` into `devflow/context/constitution.md` (`{{threejs-variant}}` placeholder). Skills read it from there; never re-detect.

## Setup: templates

`devflow.setup` uses adapter templates first, then global fallback:

- `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/templates/AGENTS.template.md`
- `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/templates/ARCHITECTURE.template.md`
- `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/templates/REGISTRY.template.md`
- `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/templates/CONSTITUTION.template.md`
- `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/templates/UI-GUIDELINES.template.md`

Template intent:

- `AGENTS.template.md`: short operational rules + "when you touch X → read skill Y" list. No `@`-imports of skills (they would load into every session).
- `REGISTRY.template.md`: compact pattern registry and core conventions, variant-specific rows rendered for the chosen variant only.

Output must stay token-lean, imperative, filler-free.

## Setup dependencies

Dependencies below are authoritative for `devflow.setup` auto-install. Pin `three` and `@types/three` to the same exact version (`pnpm add three@<x.y.z> @types/three@<x.y.z>`, no caret): every three.js minor may break APIs.

Baseline project: `pnpm create vite <name> --template vanilla-ts` (`vanilla`) or `--template react-ts` (`react`), `--no-interactive`. `package.json` scripts: `"lint": "eslint ."`, `"test": "vitest run"`, `"build": "tsc -b && vite build"`.

### js-runtime-dependencies

- `three`
- `zustand`

### js-runtime-dependencies (react variant only)

- `@react-three/fiber`
- `@react-three/drei`

### js-runtime-dependencies (on demand, added by the feature that needs them)

- `@dimforge/rapier3d-compat` (vanilla) / `@react-three/rapier` (react) — physics (`threejs-physics`)
- `@react-three/postprocessing` — react variant, WebGL post-processing (`threejs-shaders`)

### js-dev-dependencies

- `@types/three`
- `vitest`
- `jsdom`
- `@playwright/test`
- `eslint`
- `@eslint/js`
- `typescript-eslint`
- `lil-gui` (vanilla) — dev-only debug panel behind `import.meta.env.DEV`

### js-dev-dependencies (react variant only)

- `@testing-library/react`
- `@react-three/test-renderer`
- `@react-three/eslint-plugin`
- `leva` — dev-only debug panel

i18n library: none by default. Add one only when `devflow/context/constitution.md` requires i18n, and record the choice in `devflow/context/registry.md`.

## Setup: config commands

Default values written by `devflow.setup` into `devflow/config.md` → `## Commands`:

| Key | Value |
| --- | --- |
| format | — |
| lint | `pnpm lint` |
| analyze | `pnpm exec tsc -b` |
| test | `pnpm exec vitest run --passWithNoTests` |
| debug-pattern | `console\.log\(:*.ts,*.tsx` |
| protected-configs | `eslint.config.*, tsconfig*.json, vite.config.*` |
| dev-port | `5173` |
