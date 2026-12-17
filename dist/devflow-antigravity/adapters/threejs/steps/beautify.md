# three.js adapter — Beautify step

Loaded by `devflow-beautify` together with the adapter core (`ADAPTER.md`).

## Beautify: commands

Same as implement pipeline: `lint`, `tsc`, `test`, `build`, plus the adapter check.

```bash
pnpm lint
pnpm exec tsc -b
pnpm exec vitest run --passWithNoTests
pnpm build
bash "${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/scripts/check-threejs.sh" src
```

### Beautify: performance profiling trigger

Profile only when plan flags performance, `renderer.info` exceeds the plan's frame budget, or a **Critical** hotspot is found:

- Read `renderer.info.render.calls` / `.triangles` and `renderer.info.memory` in the running app (dev hook) — compare with `plan.md` → Frame budget.
- Chrome DevTools Performance panel: long frames, GC sawtooth (allocations in the loop), shader compile spikes on first render.
- Spector.js (WebGL) or the WebGPU `Inspector` addon for draw-call breakdown.
- `npx @gltf-transform/cli inspect <file>.glb` for geometry/texture-heavy assets.
- Bundle: `pnpm build` output sizes; three.js addons imported per file (`three/addons/...`), never whole-library re-exports.

Fixes in order: `common-threejs` → `references/performance.md`. Default beautify uses heuristics. Profile only when warranted.

### Beautify: three.js-specific review axes

Apply core `devflow-beautify` axes, then evaluate touched code with relevant skills:

- `common-threejs` — release-correct APIs, dispose ownership, no per-frame allocation, color spaces, asset compression
- `threejs-architecture` — layer direction (ui → state ← systems → scene), one owner per GPU resource, no three.js objects in state
- `threejs-shaders` — renderer-consistent material path, uniforms updated not recreated, precompiled
- `threejs-animation` — delta-based motion, one mixer per root, shared raycaster, reduced-motion honored
- `threejs-physics` — fixed timestep, collider choice, one sync point, `world.free()` on teardown
- `common-clean-code` — module size, naming, duplication

### Beautify: web interface guidelines

Trigger: `common-web-interface-guidelines` row of `steps/implement.md` → skill load decision matrix (DOM overlay files).

1. Load `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-web-interface-guidelines/SKILL.md`
2. Read modified overlay files
3. Apply all rules
4. Output `file:line — rule`. No preamble.

### Beautify: accessibility checks

A WebGL canvas is opaque to assistive technology. Apply in addition to core accessibility axis:

- Canvas has `role="img"` + `aria-label` describing the scene, or is `aria-hidden="true"` when purely decorative
- Every action reachable only by pointing at 3D objects has a DOM control in the overlay (button, list, form)
- Keyboard: camera and selection operable without a mouse when interaction is part of an AC; focus visible on overlay controls
- `prefers-reduced-motion`: auto-rotate, camera shake, large parallax off or reduced
- Loading and error states announced in the overlay (`aria-live="polite"`), not drawn in the canvas
- Text never rendered only inside the canvas when it carries information
- Color contrast of overlay over the scene: WCAG AA against the brightest frame, use a scrim when needed

Severity: **Critical** for an AC unreachable without a pointer; **Required** for missing canvas label / overlay alternative; **Nit** for enhancement.
