---
name: threejs-shaders
description: "Writes custom three.js materials and post-processing in threejs-adapter apps: GLSL ShaderMaterial on the default WebGLRenderer, TSL NodeMaterials and RenderPipeline on the WebGPU path, uniforms owned by materials and driven by systems, shader precompilation. Use when a file lives in src/shaders, is .glsl/.vert/.frag/.wgsl, imports three/tsl, or uses ShaderMaterial, a NodeMaterial, RenderPipeline or EffectComposer."
---

# three.js shaders and post-processing

Renderer decision lives in `plan.md` (adapter default WebGL). Renderer rules, color pipeline, verification: `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md`.

## Purpose

Custom look without breaking on the renderer the app runs: right shader language per renderer, uniforms updated not rebuilt, no compile stutter.

## When NOT to Use

- File matches no row of `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` → skill load decision matrix
- Built-in material parameters do the job (`MeshStandardMaterial` props, textures) — no custom shader
- Tweening values on the CPU → `threejs-animation`

## Language per renderer

| Renderer (`plan.md`) | Materials | Post-processing |
| --- | --- | --- |
| `WebGLRenderer` (default) | `ShaderMaterial` with GLSL; `onBeforeCompile` patch of built-ins only when a full shader is overkill | `EffectComposer` + passes from `three/addons/postprocessing/`, last pass `OutputPass`; react variant: `@react-three/postprocessing` |
| `WebGPURenderer` | NodeMaterials (`MeshStandardNodeMaterial`, …) + TSL from `three/tsl` | `RenderPipeline` + `pass(scene, camera)` + effect nodes from `three/addons/tsl/display/` |

Never cross the columns: `ShaderMaterial`, `onBeforeCompile`, `EffectComposer` do not run on `WebGPURenderer` (not supported); TSL NodeMaterials need `WebGPURenderer`. Switching renderer = porting every custom material — a plan-level decision, never a drive-by.

## Files

- TSL: `src/shaders/<name>.ts` exporting a factory `create<Name>Material(params)` that returns the material plus its uniforms.
- GLSL: `src/shaders/<name>.vert` / `.frag` imported with Vite `?raw`; one TS module builds the `ShaderMaterial`.

```ts
import vertexShader from './ripple.vert?raw';
import fragmentShader from './ripple.frag?raw';
export const createRippleMaterial = () =>
  new ShaderMaterial({ vertexShader, fragmentShader, uniforms: { uTime: { value: 0 } } });
```

## Rules

- **Uniforms owned by material, driven by a system:** create once; per frame write `material.uniforms.uTime.value` (GLSL) or `uTime.value` of a TSL `uniform()` node. Never rebuild a material or node graph per frame or per prop change.
- **TSL style:** method chaining (`a.mul(b).add(c)`); reusable logic in `Fn()`; check function names with Context7 (`/mrdoob/three.js`) before writing — TSL renames often. Since r187 numbers mixed with integer nodes stay integer (`instanceIndex.mul(0.5)` → `0`): convert with `.toFloat()` first.
- **Share materials:** one material per look, reused across meshes; per-instance variation through instance attributes, not material clones.
- **Precompile:** `await renderer.compileAsync(scene, camera)` after assets load and before reveal — removes first-frame shader stutter.
- **Post-processing cost:** every full-screen pass costs fill rate; budget it in `plan.md`, lower internal resolution on mobile.
- **Verify:** every shader change gets a canvas screenshot (`common-threejs` → verification); compile errors appear only at runtime in the console.

## Anti-Patterns

| Wrong | Problem | Correct |
| --- | --- | --- |
| GLSL string copied into a WebGPU app | Material silently unsupported | Port to TSL NodeMaterial |
| `new ShaderMaterial` inside `useMemo` with changing deps | Recompile per change | Stable material, update uniforms |
| Shader code inline in component file | Unreviewable, no syntax tooling | `src/shaders/` modules |
| Post-processing stack copied from a demo | Frame budget blown | Only passes the plan names |

## I/O Reference

| | |
| --- | --- |
| Reads | `plan.md` (renderer, effects list, budget), `devflow/context/constitution.md` (`**Variant:**`), files in batch |
| Writes | `src/shaders/**`, material factories, post-processing setup |
| Invoked by | `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` matrix rows |
| Next step | Screenshot verification (`common-threejs`), adapter implement checklist |
