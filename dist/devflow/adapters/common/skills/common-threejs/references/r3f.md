# React Three Fiber (Next.js)

Project decisions only. API detail → Context7 `/pmndrs/react-three-fiber`; LLM docs `https://r3f.docs.pmnd.rs/llms.txt`. Version pairing: `@react-three/fiber@9` ↔ React 19 (check its `react` peer range before a React bump); v8 ↔ React 18. v10 is in beta (WebGPU default, `Canvas` for GLSL moves to `@react-three/fiber/legacy`, TSL hooks in `@react-three/tsl`): do not adopt it without a plan decision.

## Next.js wiring

- `next.config.ts`: `transpilePackages: ['three']` (R3F install guide).
- Scene component file starts with `'use client'`; page (Server Component) renders it. Heavy scene below the fold or not needed for first paint → `next/dynamic(() => import('./scene'), { ssr: false, loading: … })` from a Client Component.
- `<Canvas>` parent sets explicit size (CSS height); Canvas fills parent.
- Data fetching stays in Server Components; pass serializable props (URLs, numbers) into the scene, never three.js objects.

## Renderer

- WebGL default: `<Canvas dpr={[1, 2]} gl={{ antialias: true }}>`.
- WebGPU: async `gl` factory — `gl={async (props) => { const r = new THREE.WebGPURenderer(props as any); await r.init(); return r; }}` with `import * as THREE from 'three/webgpu'`, `extend(THREE)` and the `ThreeToJSXElements` module augmentation. R3F disposes a renderer it created from a factory; a passed instance is yours to dispose.

## Rules (R3F pitfalls page)

| Do | Never |
| --- | --- |
| Mutate `ref.current` in `useFrame`, motion × `delta` | `setState` in `useFrame`, `onPointerMove`, intervals |
| Module-level temp `Vector3`/`Quaternion`, reused | `new`/`.clone()` inside `useFrame` |
| Fast store reads via `useStore.getState()` inside `useFrame` | Subscribing a component to per-frame store values |
| `visible={false}` to hide | Mount/unmount to toggle (recompiles, re-uploads) |
| `useMemo` shared geometry/material, or declared once and reused | New geometry/material per render |
| `useGLTF` / `useLoader` (cached, Suspense) + `useGLTF.preload(url)` | Loaders inside `useEffect` |
| `<Instances>` / `instancedMesh` for repeats | One `<mesh>` per repeated item |
| `startTransition` for heavy state-driven scene changes | Blocking updates during interaction |

Lint: `@react-three/eslint-plugin` (`no-new-in-loop`, `no-clone-in-loop`) when the project uses R3F.

## Performance switches

- Static or interaction-only scene: `<Canvas frameloop="demand">` + `invalidate()` after imperative changes (drei controls call it).
- Adaptive quality: drei `<PerformanceMonitor>` driving `dpr`; `<Detailed>` for LOD; `<AdaptiveDpr>` while moving.
- `<Preload all />` + `<Suspense fallback>` around models; never block the page shell on a model download.

## Disposal

R3F disposes objects it created on unmount (`dispose={null}` opts out — use for cached `useGLTF` scenes shared across routes). Objects created imperatively (`new THREE.*` in `useMemo`/`useEffect`) are yours: dispose in the effect cleanup.

## Tests

- Scene logic (math, state reducers, animation curves) → plain Jest/Vitest, no renderer.
- Component structure → `@react-three/test-renderer` (no GPU).
- Pixels → Playwright screenshot ([verification.md](verification.md)).
