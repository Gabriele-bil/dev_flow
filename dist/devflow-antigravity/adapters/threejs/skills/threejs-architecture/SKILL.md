---
name: threejs-architecture
description: "Structures standalone three.js apps (vanilla TypeScript or React Three Fiber on Vite): folder layout, one app owner for renderer and loop, scene/state/UI separation, per-frame systems, asset manifest, DOM overlay, dev-only debug GUI. Use when creating or moving src/main, src/App, src/app, the asset manifest, vite.config or a new top-level src folder in a threejs-adapter app."
---

# three.js app architecture

Read `**Variant:**` (`vanilla` | `react`) in `devflow/context/constitution.md` first. three.js rules (versions, renderer, dispose, color, assets, budget, verification): `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md` — not repeated here.

## Purpose

Keep a three.js app splittable and testable: one owner per GPU resource, state free of three.js objects, UI outside the canvas.

## When NOT to Use

- File matches no row of `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` → skill load decision matrix
- three.js inside Next.js or Angular — their adapters own structure; load `common-threejs` only
- Shader, animation, input or physics internals → `threejs-shaders`, `threejs-animation`, `threejs-physics`

## Layout

| Folder | `vanilla` | `react` |
| --- | --- | --- |
| entry | `src/main.ts` — bootstrap only: create `App`, mount on container | `src/main.tsx` — `createRoot` only |
| owner | `src/app/` — `App` class: renderer, camera, `setAnimationLoop`, `ResizeObserver`, systems registry, `dispose()` | `src/App.tsx` — DOM shell + `<Canvas>` (R3F owns renderer and loop) |
| `src/scene/` | builders: `world.ts`, `entities/<name>.ts` each exporting `create…()` + `dispose…()` | R3F components: `Scene.tsx`, `entities/<Name>.tsx` |
| `src/systems/` | `update(dt)` functions registered on `App` loop (animation, input, camera, physics sync) | hooks wrapping `useFrame` (`useCameraRig`, `usePhysicsSync`) |
| `src/state/` | Zustand `createStore` from `zustand/vanilla` | Zustand `create` hooks; `useStore.getState()` inside `useFrame` |
| `src/ui/` | DOM overlay (HTML/CSS) subscribed to store | React DOM components outside `<Canvas>` |
| shared | `src/shaders/`, `src/assets/manifest.ts`, `src/physics/`, `src/workers/` | same |
| static | `public/models`, `public/textures`, `public/hdr`, `public/draco`, `public/basis` | same |

## Rules

- **Dependency direction:** `ui → state ← systems → scene`. Scene never imports UI; UI never imports three.js. Scene ↔ UI talk only through the store.
- **State is plain data:** numbers, strings, ids, enums. No `Object3D`, `Vector3`, materials in the store → state tests run in Node without WebGL. Systems map ids → objects.
- **One owner:** whoever creates a renderer, geometry, material, texture, controls or worker disposes it. `App.dispose()` (vanilla) tears down in reverse creation order; React: R3F unmount + effect cleanups.
- **Text and controls in the DOM, never in the canvas** — accessible, selectable, translatable (`common-web-interface-guidelines`).
- **Assets through `src/assets/manifest.ts`:** one list of URLs + one shared loader cache; load progress and errors written to store, overlay renders loading / error / retry states. No `fetch`/`load` calls scattered in entities.
- **Pause when unseen:** stop loop when tab hidden (`visibilitychange`) or canvas offscreen (`IntersectionObserver`); React: `frameloop="never"` or `"demand"` while hidden.
- **Debug GUI dev-only:** lil-gui (vanilla) / leva (react) imported behind `import.meta.env.DEV` so production bundle excludes it.
- **Hot reload (vanilla):** wire teardown to Vite HMR, else every save leaks a WebGL context:

```ts
const app = new App(container);
if (import.meta.hot) import.meta.hot.dispose(() => app.dispose());
```

## Anti-Patterns

| Wrong | Problem | Correct |
| --- | --- | --- |
| Global `scene`/`renderer` module singletons | Untestable, leaks on HMR | `App` instance owns them |
| `Mesh` stored in Zustand | Re-renders, unserialisable, Node tests break | Store ids; systems resolve objects |
| Game logic inside `App.tick` | God class | One system per concern |
| HUD drawn as canvas text | Inaccessible, blurry | DOM overlay |

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/context/constitution.md` (`**Variant:**`), `plan.md` (scene plan, renderer decision), files in batch |
| Writes | `src/main.*`, `src/app/**` or `src/App.tsx`, `src/assets/manifest.ts`, folder skeleton per layout |
| Invoked by | `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` matrix rows |
| Next step | `common-threejs` verification, then adapter implement checklist |
