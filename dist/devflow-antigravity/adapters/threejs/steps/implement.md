# three.js adapter — Implement step

Loaded by `devflow-implement` together with the adapter core (`ADAPTER.md`).

## Implement: skill load decision matrix

Single source of skill triggers. Load skills matching current batch's files only — never all preemptively. Adapter skills: `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/<name>/SKILL.md`; common skills: `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/<name>/SKILL.md`.

| File path / content pattern | Load skill |
| --- | --- |
| Any file importing `three`, `three/*` or `@react-three/*`; `src/scene/**`, `src/systems/**`, `src/assets/**`; `.glb`/`.gltf` loaders | `common-threejs` |
| `src/main.ts`, `src/main.tsx`, `src/App.tsx`, `src/app/**`, `src/assets/manifest.ts`, `vite.config.ts`, new top-level folder under `src/` | `threejs-architecture` (with `common-threejs`) |
| `src/shaders/**`, `*.glsl`, `*.vert`, `*.frag`, `*.wgsl`; files importing `three/tsl` or using `ShaderMaterial`, `*NodeMaterial`, `RenderPipeline`, `EffectComposer`, `@react-three/postprocessing` | `threejs-shaders` |
| `src/systems/animation*`, `src/systems/input*`, `src/systems/camera*`; files using `AnimationMixer`, `useAnimations`, `*Controls`, `Raycaster`, pointer handlers (`onPointer*`, `pointerdown`/`pointermove`) | `threejs-animation` |
| `src/physics/**`, `src/workers/physics*`; files importing `@dimforge/rapier3d*` or `@react-three/rapier` | `threejs-physics` |
| `src/state/**`, new store or new shared state (choosing scope) | `common-state-patterns` |
| DOM overlay: `src/ui/**`, `index.html`, `src/**/*.css` (a11y/UX rules) | `common-web-interface-guidelines` |
| New module in `src/**`, refactor, or any file growing past 300 lines | `common-clean-code` |

## Implement: commands and checklist

### Format, lint, test, build

Run after substantive edits, in order:

```bash
pnpm lint
pnpm exec tsc -b
pnpm exec vitest run --passWithNoTests
pnpm build
bash "${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/scripts/check-threejs.sh" src
```

`check-threejs.sh` runs `common-threejs` → `scan-threejs.sh` plus the adapter's layering check (`--warn` for advisory output).

Retry failed steps up to **3** attempts each; then stop and report the failing command + decisive error lines.

### CLI conventions

- Add packages with `pnpm add <pkg>`; three.js pinned exact (`pnpm add three@<x.y.z> @types/three@<x.y.z>`), never a caret range — every minor may break APIs.
- `@react-three/*` packages only in the `react` variant.
- Asset optimisation: `npx @gltf-transform/cli optimize` (see `common-threejs` → `references/assets.md`); never commit unoptimised source models to `public/`.

### Pre-handoff checklist (implement)

- [ ] `lint`, `tsc`, `test`, `build` pass (or failures documented)
- [ ] `check-threejs.sh` clean
- [ ] Skills from matrix loaded and applied for touched files
- [ ] Every created GPU resource has an owner that disposes it; scene mounts → unmounts → mounts with stable `renderer.info.memory`
- [ ] No allocations or framework state writes inside the frame loop
- [ ] Scene screenshot taken and inspected (`common-threejs` → `references/verification.md`); path + `renderer.info` numbers in the implement report
- [ ] Web Interface Guidelines applied to modified overlay files (`common-web-interface-guidelines`)
