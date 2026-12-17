# 3D assets for three.js

Models are assets, not code. glTF 2.0 binary (`.glb`) is the only runtime format; FBX/OBJ/STL/STEP convert at build time.

## Pipeline

```
source (DCC export, generator output) → gltf-transform optimize → public/models/<name>.glb → GLTFLoader / useGLTF
```

1. Inspect: `npx @gltf-transform/cli inspect in.glb` — draw calls, vertex count, texture sizes.
2. Optimise: `npx @gltf-transform/cli optimize in.glb out.glb --compress meshopt --texture-compress ktx2` (check `optimize -h` for the installed version's defaults). Draco instead of Meshopt when the project already ships `DRACOLoader`.
3. Loader setup once, shared: `GLTFLoader` + `setMeshoptDecoder(MeshoptDecoder)` (`three/addons/libs/meshopt_decoder.module.js`) or `DRACOLoader` with decoder path; `KTX2Loader` with transcoder path + `detectSupport(renderer)` after renderer init. Decoder/transcoder files served from `public/`, same three.js version as the package.
4. Commit optimised `.glb` only when small; large assets → storage/CDN with versioned URLs. Record source + generator command next to the asset (`public/models/README.md`) so it can be regenerated.

Units: glTF = metres, +Y up. Check scale and orientation in the scene after the first import; fix at the asset, not with per-mesh rotations in code.

## Generating geometry with an agent

Hand-written `BufferGeometry` is fine for primitives, procedural terrain, particles, data visualisation. Complex shapes (mechanical parts, props, enclosures, product models) → generate an asset with a tool the agent can run and verify, then load it as a GLB.

### Sculta (evaluated 2026-12-17, v0.4.7)

`https://github.com/wrong-nebula/sculta` — pure-Rust headless polyhedral modeller for AI agents. CLI, npm/WASM package `sculta-3d`, MCP server with 4 tools (`eval`, `inspect`, `tx`, `export`).

| Fits | Does not fit |
| --- | --- |
| Hard-surface, parametric, mechanical shapes: booleans, bevels, shells, lofts, threads, gears, text, patterns | Organic / character / sculpted models, rigging, animation (separate tools from the same org) |
| Agent loop: script → strict watertight check → PNG preview → `.glb` export, in one call | Textured, UV-painted art assets (only PBR factors + generated UVs) |
| Repeatable assets: script is the source, regenerate on change | Runtime generation in the shipped app without license review |

Rules when a project uses it:

- **Dev-time tool, not a runtime dependency.** License GPL-3.0: run the CLI/MCP to produce `.glb` files; bundling `sculta-3d` WASM into client code needs explicit license approval recorded in `plan.md`.
- **MCP opt-in per project:** `npx -y -p sculta-3d sculta-mcp` in the project's MCP config, pinned to a version (`sculta-3d@<x.y.z>`) — releases ship weekly and the language still changes.
- **Script is the source of truth:** commit `assets-src/<name>.sculta`; the `.glb` is build output.
- **Verify before import:** `sculta eval --strict --critique --scene --out <name>.glb --render <name>.png <script>` — `WT=ok NM=0` in the output, preview PNG inspected; multi-part models need `--scene` (without it only the last-modified part exports).
- **Then the normal pipeline:** gltf-transform optimise, load with `GLTFLoader`. Sculta models are Z-up and exported as Y-up glTF in metres (`units("mm")` scales `.glb` to metres) — confirm orientation and scale on first load.
- Benchmarks in its README (speed, token cost, pass rate vs Blender `bpy`) are self-reported; judge it on the project's own shapes.

Other tools (Blender via script/MCP, AI image-to-3D services): same contract — script or prompt recorded, GLB output, optimised, previewed before import.
