---
name: common-threejs
description: "Writes and reviews three.js and React Three Fiber code for the release the project installs: renderer choice (WebGL or WebGPU + TSL), import paths, lifecycle and dispose, render loop, color management, glTF asset pipeline, frame budget, visual verification. Use when a file imports three, three/webgpu, three/tsl, three/addons or @react-three/*, loads .glb/.gltf, or holds GLSL/TSL shader code."
---

# three.js

Framework-neutral core: standalone apps (`threejs` adapter, vanilla or React Three Fiber), Next.js (React Three Fiber), Angular. Training data skews to old releases: every rule below assumes the version in `package.json`, never the one remembered.

## Purpose

Write three.js code that runs on the installed release, frees GPU memory, holds the frame budget and is verified on screen — not code that only compiles.

## When NOT to Use

- File matches no row of the active adapter's `steps/implement.md` → skill load decision matrix that names this skill
- 2D only (Canvas 2D, SVG, CSS 3D transforms) — no WebGL/WebGPU scene
- Authoring complex model geometry by hand (parts, props, CAD) — generate an asset instead ([references/assets.md](references/assets.md))
- Flutter — out of scope

## Workflow

1. **Pin release.** Read `three` (and `@react-three/fiber`, `@react-three/drei`) version from `package.json`/lockfile; `0.<N>.x` = `r<N>`. Before writing renderer, TSL, post-processing, loader or controls code check current docs with Context7 (`/mrdoob/three.js`, `/pmndrs/react-three-fiber`) — these APIs change every release. Tutorial code for an older `r<N>` is suspect until checked against the migration guide.
2. **Renderer.** Follow `plan.md` when it names one; else pick by table and state the choice in the implement report:

   | Need | Renderer | Import |
   | --- | --- | --- |
   | Broadest compatibility, existing GLSL/`ShaderMaterial`, `EffectComposer` | `WebGLRenderer` | `three` |
   | TSL materials, compute, node post-processing | `WebGPURenderer` (falls back to WebGL 2 backend) | `three/webgpu` + `three/tsl` |

   Never mix both paths in one scene: WebGPU path = NodeMaterials + TSL only.
3. **Imports.** npm `three` + `three/addons/...`. No CDN script tags. Import map only for bundler-free pages, pinned to the `package.json` version. Addons and core from the same install.
4. **Lifecycle.** One owner creates renderer, scene, camera, controls; same owner tears down: `renderer.setAnimationLoop(null)`, dispose geometries, materials, textures, render targets, controls, renderer; remove listeners; disconnect `ResizeObserver`. Size from the container (`ResizeObserver`), not `window`. Mapping per framework: [references/core-rules.md](references/core-rules.md); R3F: [references/r3f.md](references/r3f.md).
5. **Render loop.** `renderer.setAnimationLoop` (R3F: `useFrame`). Motion scaled by delta (`Timer` / R3F `delta`). Zero allocations per frame (reuse module-level `Vector3`/`Quaternion`/`Matrix4`). No framework state (React state, signals) written per frame. Static scenes render on demand.
6. **Color and light.** `SRGBColorSpace` on color textures only (`map`, `emissiveMap`); data textures (normal, roughness, metalness, AO) keep default. Physical light units; tone mapping set once on renderer. Environment map before adding lights.
7. **Assets.** Models as glTF/GLB, compressed (Meshopt or Draco geometry, KTX2 textures), one shared loader with decoders configured. Pipeline and agent-friendly generation tools: [references/assets.md](references/assets.md).
8. **Budget.** Draw calls, triangles, texture memory, pixel ratio cap, shadows: [references/performance.md](references/performance.md).
9. **Verify on screen.** Run scan, then [references/verification.md](references/verification.md): dev server + browser screenshot of the canvas, console free of WebGL/WebGPU errors, `renderer.info` stable across mount → unmount → mount. Math and state logic unit-tested without a renderer.

## Pre-scan

High-confidence regressions (removed APIs, CDN builds, GLSL material on WebGPU, mixed `three`/`three/webgpu` imports, uncapped `devicePixelRatio`, `setState` in `useFrame`):

```bash
bash "${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/scripts/scan-threejs.sh" <paths>
```

Exit 1 → fix every line before verification. Clean scan ≠ correct scene: step 9 still required.

## Anti-Patterns

| Wrong | Problem | Correct |
| --- | --- | --- |
| Copy snippet from memory or old tutorial | Removed APIs, wrong imports, silent black canvas | Pin release, check Context7 + migration guide |
| `new Vector3()` / `.clone()` inside loop | GC pauses, frame drops | Preallocate outside loop, mutate |
| Remove mesh from scene, no `dispose()` | GPU memory leak per route change | Dispose geometry, material, textures on teardown |
| One `Mesh` per repeated object | Draw calls explode | `InstancedMesh` / `BatchedMesh` / merged geometry |
| Hand-built `BufferGeometry` for complex model | Unmaintainable, unverifiable shape | Generated or authored GLB asset |
| "Builds, so it works" | Blank or wrong scene ships | Screenshot + console + `renderer.info` check |

## I/O Reference

| | |
| --- | --- |
| Reads | Files in batch importing three.js, `package.json`/lockfile (versions), `plan.md` (renderer decision), `references/*.md` on demand |
| Runs | `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/scripts/scan-threejs.sh` |
| Writes | three.js source per plan — nothing else |
| Invoked by | Adapter `steps/implement.md` matrix rows (threejs, nextjs, angular); `threejs` adapter skills link here |
| Next step | Verification ([references/verification.md](references/verification.md)), then adapter's implement checklist |
