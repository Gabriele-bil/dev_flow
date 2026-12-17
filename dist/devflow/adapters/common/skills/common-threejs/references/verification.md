# Verifying three.js work

Type-check and build prove nothing about pixels. A scene counts as working when it was seen.

## Every change touching a scene

1. `scan-threejs.sh` on changed files → clean.
2. Dev server up; open the page with the browser tool the adapter provides (Playwright MCP). Wait until the app signals the scene is ready (models loaded, first frame rendered) — expose a flag (`data-scene-ready` on the canvas container or `window.__sceneReady`), never a fixed sleep.
3. Screenshot the canvas. Check: not blank/black, model visible, framed, lit, correct colors (washed out or too dark = color space or tone mapping), correct scale/orientation.
4. Console: no WebGL/WebGPU errors, no shader compile errors, no three.js deprecation warnings (deprecated = removed within ~10 releases).
5. `renderer.info` read from the page (dev-only hook): draw calls and triangles within [performance.md](performance.md) budget.
6. Navigate away and back: `renderer.info.memory` counts stable, no duplicated canvas, animation loop stopped while unmounted.
7. Resize viewport (mobile and desktop widths): aspect correct, no stretching.

Report the screenshot path and the `renderer.info` numbers in the implement report.

## Automated tests

| Layer | Tool | Asserts |
| --- | --- | --- |
| Math, state, scene-graph logic | Jest/Vitest in Node (three.js math classes need no GPU) | Values, transforms, reducers |
| R3F component tree | `@react-three/test-renderer` | Structure, props, `useFrame` advancing |
| Pixels | Playwright `toHaveScreenshot()` with `maxDiffPixelRatio` | Visual regressions |

Deterministic screenshots (three.js's own e2e suite pattern): seed `Math.random`, freeze time (`page.clock`), disable damping/auto-rotate, wait for the ready flag, then capture.

## WebGL / WebGPU in CI

- Headless Chromium no longer falls back to SwiftShader WebGL automatically: launch with `--use-angle=swiftshader --enable-unsafe-swiftshader` (CI only, never in a user-facing browser).
- Headless WebGPU is unreliable (blank canvases). Snapshot tests on the WebGPU path → `forceWebGL: true` in test builds, or headed browser under `xvfb`. three.js's own CI runs headed with `--enable-unsafe-webgpu --enable-features=Vulkan`.
- Software rendering differs slightly from GPUs: baselines generated in the same CI image, never on a developer machine.
