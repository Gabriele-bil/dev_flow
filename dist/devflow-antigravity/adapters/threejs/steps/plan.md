# three.js adapter — Plan step

Loaded by `devflow-plan` together with the adapter core (`ADAPTER.md`).

## Plan: extra sections and templates

Include these in `plan.md` when applicable (after core sections from `devflow-plan`). Variant from `devflow/context/constitution.md` → `**Variant:**`.

### Dependency ordering (layering)

Order the **File list** bottom-up by layer ownership:

1. Types, pure math and domain logic (`src/state/`, `src/**/*.math.ts`) — no three.js imports where avoidable
2. State store (`src/state/`)
3. Assets: manifest entries, optimised `.glb`/`.ktx2` in `public/` (`src/assets/manifest.ts`)
4. Shaders and materials (`src/shaders/`)
5. Scene builders / R3F components (`src/scene/`)
6. Physics (`src/physics/`, `src/workers/`)
7. Systems wired into the loop (`src/systems/`)
8. App owner / Canvas shell (`src/app/` or `src/App.tsx`)
9. DOM overlay UI (`src/ui/`)
10. Unit tests (colocated `*.test.ts`), Playwright visual specs (`e2e/`)

### Renderer decision

One line, required when the feature adds the first scene, a custom material, post-processing or compute:

| Renderer | Reason | Impact |
| --- | --- | --- |
| `WebGLRenderer` (adapter default) | — | GLSL / `EffectComposer` allowed |
| `WebGPURenderer` | TSL / compute / node post-processing needed | Whole app on NodeMaterials + TSL + `RenderPipeline`; target browsers checked |

Switching renderer later = its own feature, never a side effect.

### Scene plan

| Object / group | Source | Owner (builder / component) | Per-frame work | Disposed by |
| --- | --- | --- | --- | --- |
| `<name>` | `public/models/<name>.glb` / procedural | `src/scene/entities/<name>.ts` | none / `<system>` | owner `dispose()` / R3F unmount |

### Asset list (omit if no new assets)

| Asset | Format | Compression | Budget | Source / regenerate |
| --- | --- | --- | --- | --- |
| `<name>.glb` | glTF binary | Meshopt + KTX2 | ≤ N MB, ≤ N tris | DCC file / generator script path |

### Frame budget

Target device class (from `devflow/context/constitution.md` or task): draw calls, triangles, texture memory, pixel-ratio cap. Defaults: `common-threejs` → `references/performance.md`. State expected numbers after the feature; `devflow.test` compares them with measured `renderer.info`.

### State plan

| Store slice | Shape | Written by | Read by |
| --- | --- | --- | --- |
| `<slice>` | plain data, no three.js objects | systems / UI actions | overlay UI / systems |

Rules: scene ↔ UI talk only through the store; per-frame values never in reactive state (read with `getState()` in the loop).

### Interaction plan (omit if no input)

Per interaction: input (pointer / keyboard / touch), target (raycast layer or proxy), result (store action), accessible DOM alternative.

### Physics plan (omit if no physics)

Bodies count estimate, main thread vs worker (worker above ~200 dynamic bodies or when budget is tight), collider source (primitives / hull / static trimesh), fixed timestep.
