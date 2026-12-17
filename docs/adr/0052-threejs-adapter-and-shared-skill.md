# 0052 — three.js knowledge as a shared skill plus a standalone adapter with variants

- **Status:** Accepted
- **Date:** 2026-12-17
- **Area:** adapters
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** three.js has to serve standalone projects as well as three.js inside Angular and React apps; LLM-written three.js fails mostly on APIs removed in recent releases (three.js `docs/llms.txt`, Migration Guide). `templates/devflow/adapters/common/skills/common-threejs/`, `templates/devflow/adapters/threejs/`.
- **Enforced by:** `templates/devflow/scripts/validate-adapters.sh` (threejs contract, `deprecated-apis.txt`, `common-threejs` reachable from a matrix), `templates/devflow/adapters/common/skills/common-threejs/scripts/scan-threejs.sh` (tests: `test-scan-threejs.sh`), `templates/devflow/adapters/threejs/scripts/check-threejs.sh` (tests: `test-threejs-scripts.sh`), `templates/devflow/skills/devflow-init/scripts/scaffold.sh` (tests: `test-scaffold.sh`)

## Context

DevFlow resolves exactly one adapter per app (`references/adapter-resolution.md`), and adapters stay single-stack (`CONTRIBUTING.md`). three.js is a library, not a stack: it appears inside Next.js and Angular apps, and as the whole app in Vite projects with or without React. Its API changes every minor release, so the rules an agent needs (version pinning, renderer choice, dispose, color management, assets, frame budget, visual verification) are the same in all three cases.

## Options considered

1. **Shared `common-threejs` skill + `threejs` adapter with `vanilla` / `react` variants.** The shared skill holds every three.js rule and is loaded by the `nextjs`, `angular` and `threejs` implement matrices; the adapter adds structure (layout, shaders, animation, physics) for standalone apps, with the variant recorded once as `**Variant:**` in the consumer constitution. Limitation: a React + Vite app without three.js still has no adapter.
2. **Two adapters (`threejs`, `react-three`).** Clean single-variant contracts, but duplicates steps, templates and four skills for one difference (scene code as modules or as R3F components). Rejected.
3. **Shared skill only.** Covers three.js inside Next.js/Angular, but a standalone three.js project resolves no adapter, so the skill is never loaded. Rejected.

## Decision

three.js rules live in `adapters/common/skills/common-threejs/` and are loaded by every adapter matrix that can host three.js; standalone three.js apps use the `threejs` adapter, whose variant (`vanilla` or `react`) `devflow.setup` detects or asks and writes into `devflow/context/constitution.md`.

## Consequences

- A three.js rule changes in `common-threejs` once; adapter skills link to it and never restate it.
- Stack detection (`devflow-setup`, `doctor.sh`) picks `threejs` only when `three` is in `package.json` and no other stack matches, so three.js inside Next.js or Angular keeps that adapter.
- WebGLRenderer is the adapter default; WebGPURenderer + TSL is a plan decision, never a side effect.
- 3D asset generators (Sculta, Blender scripts) stay project choices in `templates/devflow/adapters/common/skills/common-threejs/references/assets.md`, not baseline MCP.
