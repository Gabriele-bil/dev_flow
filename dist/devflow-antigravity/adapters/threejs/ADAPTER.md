# three.js adapter (DevFlow)

**Verified against:** three@0.187, @types/three@0.187, vite@8.4, typescript@7.0, vitest@5.1, @playwright/test@1.66, zustand@5.1, @react-three/fiber@9.8, @react-three/drei@10.7, @react-three/rapier@2.2, @dimforge/rapier3d-compat@0.21 (2026-12-17)

**Language server (Claude Code, optional):** `typescript-lsp@claude-plugins-official` — suggested by `devflow.setup` and checked by `devflow.doctor`

**UI adapter:** yes — requires `templates/UI-GUIDELINES.template.md`; `devflow.setup` writes the design context

Single source of truth for standalone three.js apps (no Next.js, no Angular — those stay on their adapters and load `common-threejs` from their matrices). Pipeline skills (`devflow-plan`, `devflow-implement`, `devflow-beautify`, `devflow-test`, `devflow-pr`) **must** read `@devflow/config.md`, resolve adapter, then load this core file **plus** the `steps/<step>.md` file for the active step (see **Step files** below). Do not load step files for other steps.

Baseline: **Vite 8 · TypeScript · three.js (WebGLRenderer default; WebGPURenderer + TSL only when `plan.md` asks) · Zustand 5 vanilla store · Vitest · Playwright · pnpm** (`dev_port: 5173`). Keep output token-lean and imperative.

**Variants** — one per app, recorded as `**Variant:**` in `devflow/context/constitution.md` by `devflow.setup`; never mixed in one app:

| Variant | Detect | Scene code | Shell |
| --- | --- | --- | --- |
| `vanilla` | `three` in `package.json`, no `@react-three/fiber` | TypeScript modules, one `App` owner class | HTML + CSS overlay |
| `react` | `@react-three/fiber` in `package.json` | R3F components (`@react-three/fiber@9`, drei) | React DOM overlay |

Every three.js rule (release pinning, renderer choice, lifecycle, color, assets, budget, visual verification) lives in `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md` — loaded for every scene file; adapter skills add structure on top, never restate it.

Banned APIs (validator-enforced): `deprecated-apis.txt`. three.js breaks APIs between minors: check current docs with Context7 (`/mrdoob/three.js`, `/pmndrs/react-three-fiber`, `/dimforge/rapier.js`) before writing renderer, TSL, post-processing, loader, controls or physics code.

## Technology skills (what each covers)

Index only. Triggers (file path / content → skill) live in one place: `steps/implement.md` → skill load decision matrix.

| Skill | Covers |
| --- | --- |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/threejs-architecture/SKILL.md` | Folder layout per variant, app owner + lifecycle, scene/state/UI separation, systems, asset manifest, overlay UI |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/threejs-shaders/SKILL.md` | Custom materials: TSL NodeMaterials (WebGPU), `ShaderMaterial` (WebGL), post-processing (`RenderPipeline` / `EffectComposer`) |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/threejs-animation/SKILL.md` | glTF clips (`AnimationMixer`), procedural motion, camera controls, pointer input, raycasting, picking |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/skills/threejs-physics/SKILL.md` | Rapier: fixed timestep, worker vs main thread, colliders from assets, sync to scene, `@react-three/rapier` |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md` | three.js rules shared with Next.js/Angular: versions, renderer, dispose, color, glTF pipeline, budget, verification |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-state-patterns/SKILL.md` | State scope decision (local / lifted / store) |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-web-interface-guidelines/SKILL.md` | DOM overlay accessibility and UX audit rules |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-clean-code/SKILL.md` | Naming language, file size, duplication, dependency direction |

## MCP (when available)

- Required baseline for this adapter:
  - `context7`
  - `sequential-thinking` (MCP server: <https://github.com/modelcontextprotocol/servers/tree/main/src/sequentialthinking>)
  - `code-review-graph` (code graph MCP — setup in `${DEVFLOW_PLUGIN_ROOT}/references/mcp-catalog.md`; index-first exploration, blast radius)
- Testing & verification:
  - Playwright MCP server — `@playwright/mcp` (canvas screenshots, console errors, `renderer.info` via page evaluation)
- Conditional (only when used in project):
  - `sentry` (`https://mcp.sentry.dev/mcp` / `getsentry/sentry-mcp`) — error triage and stack traces (add ONLY if project uses Sentry)
- **Context7**: three.js, React Three Fiber, drei, Rapier, Vite, Vitest docs and version deltas.
- **Sequential Thinking**: break scene refactors (renderer switch, physics introduction) into small, verifiable steps.
- **Playwright MCP**: Level 4 runtime verification in `devflow.test` — screenshot of the canvas is the evidence a scene works.

3D asset generation tools (Sculta, Blender scripts) are project choices documented in `common-threejs` → `references/assets.md`, never baseline MCP.

## Caveman response rules (mandatory)

Apply to narrative text in plans, updates, reviews, PR notes:

- Drop: articles, filler (`just/really/basically/actually/simply`), pleasantries, hedging.
- Keep: technical terms exact, code blocks unchanged.
- Prefer: `fix`, `use`, `build`, `test`. Pattern: `[thing] [action] [reason]. [next step].`

## Step files (load only the active step)

| Step | File | Contains |
| --- | --- | --- |
| setup | `steps/setup.md` | Variant detection, templates, dependencies, config commands |
| plan | `steps/plan.md` | Scene plan, renderer decision, asset list, frame budget |
| implement | `steps/implement.md` | Skill load decision matrix, commands, checklist |
| beautify | `steps/beautify.md` | Beautify commands, review axes, overlay guidelines, accessibility, profiling |
| test | `steps/test.md` | Test layout, commands, coverage threshold, visual verify |
| pr | `steps/pr.md` | PR verification and body checklist |
