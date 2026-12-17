<!-- devflow-managed:start:patterns -->
| Pattern | When | Path |
| --- | --- | --- |
| App owner | Renderer, camera, loop, resize, dispose (vanilla) | `src/app/app.ts` (`App` class with `dispose()`) |
| Canvas shell | Renderer + loop (react) | `src/App.tsx` (`<Canvas dpr={[1, 2]}>` + overlay) |
| Scene entity | Object built from an asset or procedurally | `src/scene/entities/<name>.ts` (create + dispose) / `<Name>.tsx` |
| System | Per-frame behaviour | `src/systems/<name>.ts` (`update(dt)`) / `use<Name>System.ts` (`useFrame`) |
| Store | Shared state scene ↔ UI | `src/state/<slice>.ts` (Zustand, plain data) |
| Asset manifest | Any loaded model/texture | `src/assets/manifest.ts` + `public/models/<name>.glb` |
| Shader | Custom material | `src/shaders/<name>.ts` (TSL) / `<name>.glsl` (WebGL) |
| Overlay UI | DOM controls, HUD, loading/error | `src/ui/<name>.ts` / `<Name>.tsx` |
| Visual spec | AC that changes the scene | `e2e/<feature>.spec.ts` (ready flag + `toHaveScreenshot`) |
<!-- devflow-managed:end:patterns -->

<!-- devflow-managed:start:conventions -->
**Naming:** files `kebab-case.ts` (vanilla) / `PascalCase.tsx` components (react); classes and components `PascalCase`; systems `<noun>System`; stores `use<Slice>Store` / `<slice>Store`
**Renderer:** WebGLRenderer default; WebGPURenderer + TSL only with a plan decision
**Versions:** `three` and `@types/three` pinned exact, same version
**State:** Zustand; plain data only; per-frame reads via `getState()`
**Assets:** `.glb` Meshopt/Draco + KTX2, optimised with gltf-transform; source + command recorded
**Branches:** `feat/[NNN]_<name>`, `fix/[NNN]_<name>`
**Commits:** `<type>: <desc>` (`feat|fix|chore|docs|perf`)
**Lint:** `pnpm lint` (ESLint CLI)
**Test:** `pnpm exec vitest run --passWithNoTests`; visual `pnpm exec playwright test`
**Build:** `pnpm build`
<!-- devflow-managed:end:conventions -->
