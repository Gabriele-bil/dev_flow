# three.js adapter — Test step

Loaded by `devflow-test` (and `devflow-backprop` for test conventions) together with the adapter core (`ADAPTER.md`).

## Test: layout and commands

### Coverage threshold

`test-coverage-threshold: 70`

Measured on `src/state/`, `src/systems/`, `src/physics/` and pure math modules. Scene builders, shaders and the App shell are covered by visual specs, not line coverage. Any feature leaving these surfaces below threshold must be called out explicitly in the Step 2b gap report.

### Placement

- Unit: colocated `*.test.ts` / `*.test.tsx` next to the source (Vitest, `environment: 'node'` for state/math/physics, `jsdom` for overlay UI).
- R3F components (react variant): `@react-three/test-renderer` — structure and `useFrame` advancing, no GPU.
- Visual / E2E (Playwright): `e2e/*.spec.ts` — scene ready flag, canvas screenshot (`toHaveScreenshot`), console clean, overlay flows.
- Baselines: `e2e/__screenshots__/`, generated in the CI image only.

### Commands

```bash
pnpm exec vitest run --passWithNoTests --coverage
pnpm exec playwright test
```

Headless WebGL in CI: Chromium launched with `--use-angle=swiftshader --enable-unsafe-swiftshader` (`playwright.config.ts` → `use.launchOptions.args`). WebGPU path → `forceWebGL: true` in the test build. Details: `common-threejs` → `references/verification.md`.

### Required test focus

- State: store actions and derived values; no three.js needed.
- Math / procedural motion: pure functions of time with fixed inputs.
- Physics: step the world N times with fixed `dt`, assert positions and collision events.
- Systems: `update(dt)` with fake objects, deterministic.
- Lifecycle: App `dispose()` (vanilla) or unmount (react) leaves no running loop and no listeners.
- Visual: one screenshot per AC that changes what the scene shows.

### Verify (runtime)

Level-4 goal-backward verification targets (`devflow.test` Step 6b):

- **Level 4a (logic):** Vitest suites covering state, systems and physics for the AC.
- **Level 4b (scene in browser):** Playwright spec covering the AC:

```bash
pnpm exec playwright test --grep "[feature-name]"
```

When running in an agentic environment with browser tools (Playwright MCP):

1. Start or verify dev server is running (`pnpm dev`, port 5173).
2. Open the page; wait for the scene ready flag.
3. Screenshot the canvas; confirm the AC visually (object present, framed, lit, correct colors and scale).
4. Console: zero WebGL/WebGPU errors, zero three.js deprecation warnings.
5. Read `renderer.info` (calls, triangles, memory); compare with `plan.md` → Frame budget.
6. Execute the interaction flow of the AC (pointer or overlay control) and screenshot the result.
7. Record screenshots and numbers in `verification.md`.

No Playwright setup, no spec covering the AC, and no browser tool available → level 4 `N/A` (verdict PARTIAL).
