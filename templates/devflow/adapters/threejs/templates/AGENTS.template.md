<!-- devflow-managed:start:stack -->
**Project:** {{project-name}}
**Stack:** threejs
**Adapter:** @devflow/adapters/threejs/ADAPTER.md
<!-- devflow-managed:end:stack -->

<!-- devflow-managed:start:rules -->
- Read `devflow/context/constitution.md` (`**Variant:**`, renderer) and `devflow/context/registry.md` before planning.
- Docs: read `devflow/README.md` first (index-first); `PRODUCT.md` is design brief, `devflow/context/product.md` is product spec.
- three.js version pinned exact in `package.json`; check Context7 before any renderer, TSL, loader, controls or physics API — never write three.js from memory.
- Every GPU resource has one owner that disposes it. No allocations and no reactive state writes inside the frame loop.
- Scene ↔ UI only through the store; state holds plain data, never three.js objects.
- A scene change is done when it was seen: canvas screenshot + clean console + `renderer.info` in the report.
- Run quality commands after edit batches: `pnpm lint`, `pnpm exec tsc -b`, `pnpm exec vitest run --passWithNoTests`, `pnpm build`.
- Required MCP baseline: {{mcp-baseline}}
<!-- devflow-managed:end:rules -->

<!-- devflow-managed:start:skills -->
Read a skill only when you touch matching files (full matrix: `@devflow/adapters/threejs/steps/implement.md`, read on demand):

- Any file importing `three` / `@react-three/*`, `src/scene/**`, `src/systems/**` → `common-threejs`
- `src/main.ts(x)`, `src/App.tsx`, `src/app/**`, asset manifest, `vite.config.ts` → `threejs-architecture`
- `src/shaders/**`, TSL, `ShaderMaterial`, post-processing → `threejs-shaders`
- Animation clips, controls, raycasting, pointer input → `threejs-animation`
- `src/physics/**`, Rapier → `threejs-physics`
- `src/state/**`, new store → `common-state-patterns`
- `src/ui/**`, `index.html`, CSS → `common-web-interface-guidelines`
- New `src/**` module or refactor → `common-clean-code`

Skill files: `@devflow/adapters/threejs/skills/<name>/SKILL.md`, common: `@devflow/adapters/common/skills/<name>/SKILL.md`. Pipeline steps: `/devflow.task`, `/devflow.plan`, `/devflow.implement`.
<!-- devflow-managed:end:skills -->
