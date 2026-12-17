# three.js core rules

Project decisions only. API detail → Context7 (`/mrdoob/three.js`) for the installed release. Official LLM guidance: `https://threejs.org/docs/llms.txt` (summary) and `https://threejs.org/docs/llms-full.txt` (full API + TSL reference) — prefer them to memory when Context7 is unavailable.

## Contents

- Release drift
- Renderer
- Imports
- Lifecycle per framework
- Render loop
- Color, light, materials

## Release drift

three.js ships a minor (`r<N>`) every few weeks; each minor may break APIs, so `^0.187.0` protects nothing — pin the exact version (`"three": "0.187.0"`). Before writing code with an API remembered from training data, confirm it exists in the installed release. Breaking changes per release: `https://github.com/mrdoob/three.js/wiki/Migration-Guide`.

| Old (do not write) | Current | Since |
| --- | --- | --- |
| `Geometry` | `BufferGeometry` | removed from core r125 |
| `three/examples/js/*` | `three/addons/*` (ES modules) | removed r148 |
| `physicallyCorrectLights`, then `useLegacyLights` | physical light units (only mode) | replaced r150, removed r165 |
| `renderer.outputEncoding`, `texture.encoding`, `sRGBEncoding` | `renderer.outputColorSpace`, `texture.colorSpace`, `SRGBColorSpace` | replaced r152 |
| `build/three.js`, `three.min.js` script tags | npm package or import map to `build/three.module.js` | removed r161 |
| `RGBELoader` | `HDRLoader` | renamed r180 |
| `renderAsync()`, `computeAsync()`, `KTX2Loader.detectSupportAsync()` (WebGPU) | sync method after `await renderer.init()` | deprecated r181 |
| `PCFSoftShadowMap` | `PCFShadowMap` (soft now) | deprecated r182 (WebGL), removed r186 (WebGPU) |
| `Clock` | `Timer` (`connect(document)` + `update()` each frame) | deprecated r183 |
| `PostProcessing` (WebGPU) | `RenderPipeline` | renamed r183 |

Deprecated APIs warn in the console for about 10 releases, then disappear: a deprecation warning in the console is a bug to fix, not noise. Upgrade in steps of at most 10 releases.

`scan-threejs.sh` flags the rows whose old name is unambiguous in source.

## Renderer

- `WebGLRenderer` (`three`): default for compatibility, existing GLSL, `EffectComposer` passes.
- `WebGPURenderer` (`three/webgpu`): required for TSL, compute, node post-processing. Falls back to a WebGL 2 backend where WebGPU is missing (`forceWebGL: true` to test it). three.js manual still marks it experimental: check the project's target browsers and needed features before choosing it.
- WebGPU path: no `ShaderMaterial`, `RawShaderMaterial`, `onBeforeCompile`, `EffectComposer` — port to NodeMaterials (`MeshStandardNodeMaterial`, …) + TSL (`three/tsl`) and `RenderPipeline` + `pass()`.
- Init: with `setAnimationLoop` the loop waits for init; any other first use (manual `requestAnimationFrame`, PMREM, `compileAsync`) needs `await renderer.init()` first.
- TSL (r187+): numbers combined with integer nodes stay integer (`instanceIndex.mul(0.5)` → `0`) — `.toFloat()` / `float()` first. Prefer method chaining (`.mul().add()`).
- Debug: WebGPU `renderer.inspector = new Inspector()` (`three/addons/inspector/Inspector.js`), dev builds only.

## Imports

```ts
import * as THREE from 'three';                       // WebGL path
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
// WebGPU path: import * as THREE from 'three/webgpu'; import { … } from 'three/tsl';
```

- One `three` install (`pnpm why three` shows one version); duplicate copies break `instanceof` checks and double bundle size.
- Prefer named or namespace imports from `three`; never import from `three/src/*`.
- `@types/three` minor = `three` minor when the project uses TypeScript.

## Lifecycle per framework

| Context | Create | Tear down |
| --- | --- | --- |
| Vanilla | module/class owning a container element | `dispose()` method called by owner |
| Next.js | R3F `<Canvas>` inside a `'use client'` component (see `r3f.md`) | R3F unmount disposes what it created |
| Angular | `afterNextRender` in component (browser only, SSR-safe) | `DestroyRef.onDestroy` |

Teardown order: `renderer.setAnimationLoop(null)` → controls `dispose()` → traverse scene: `geometry.dispose()`, every material `dispose()`, every texture on material `dispose()` → render targets / PMREM `dispose()` → `renderer.dispose()` → remove canvas, listeners, `ResizeObserver.disconnect()`.

Shared resources (one geometry/material used by many meshes): dispose once, by the owner of the cache, never per mesh. `Object3D.dispose()` (r186+) does not cascade to geometries, materials or textures — traverse.

Never touch `window`, `document`, WebGL or `three/webgpu` initialization during SSR.

## Render loop

- `renderer.setAnimationLoop(fn)`, never a second manual `requestAnimationFrame` loop.
- Movement × delta seconds; clamp delta (tab switches) — `Timer.connect(document)` handles hidden tabs.
- Preallocate temp math objects at module scope; mutate, never `new`/`.clone()` per frame.
- Static or interaction-driven scenes: render on change (controls `change` event → `render()`), not every frame.
- Resize: `ResizeObserver` on container → `renderer.setSize(w, h, false)` + `camera.aspect` + `camera.updateProjectionMatrix()`.

## Color, light, materials

- `renderer.outputColorSpace = SRGBColorSpace` (default). `texture.colorSpace = SRGBColorSpace` on `map`, `emissiveMap`, `specularColorMap`, `sheenColorMap` only; normal/roughness/metalness/AO/displacement stay linear. GLTFLoader sets these itself.
- Tone mapping (`ACESFilmicToneMapping`, `AgXToneMapping`, `NeutralToneMapping`) once on renderer; pick per art direction, record in plan.
- Image-based lighting first (`scene.environment` from HDR or `RoomEnvironment` via `PMREMGenerator`), then few direct lights. Light intensities are physical units: values tuned for pre-r155 scenes look wrong.
- Reuse materials across meshes; changing `defines`, `transparent` or texture presence after first render triggers recompile (`material.needsUpdate = true`).
