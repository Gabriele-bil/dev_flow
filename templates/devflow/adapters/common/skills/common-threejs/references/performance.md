# three.js performance budget

Measure before and after: `renderer.info.render.calls`, `.triangles`, `renderer.info.memory.geometries`, `.textures`. Optimise the largest number, not the most familiar one.

## Default budget (mid-range mobile, 60 fps)

Heuristics, not specs — tighten or relax in `plan.md` per target device.

| Metric | Target | Act when above |
| --- | --- | --- |
| Draw calls per frame | < 100 | > 300 |
| Triangles on screen | < 500k | > 1M |
| Texture memory | < 256 MB | any texture > 2048² without reason |
| Pixel ratio | `Math.min(devicePixelRatio, 2)` | uncapped |
| Shadow-casting lights | 1 | > 2 |
| Initial model download (compressed) | < 5 MB | > 10 MB |

## Levers, in order of usual payoff

1. **Draw calls.** Same geometry repeated → `InstancedMesh` (`setMatrixAt` + `instanceMatrix.needsUpdate = true`). Different geometries, one material → `BatchedMesh` (`addGeometry` + `addInstance`; benchmark Firefox, no multi-draw). Static scenery → `BufferGeometryUtils.mergeGeometries`. Fewer materials = fewer draw calls.
2. **Pixels.** Cap pixel ratio; render on demand for static scenes; lower resolution of post-processing passes; avoid full-screen transparent layers.
3. **Assets.** Meshopt/Draco geometry, KTX2 textures (GPU-compressed, stay compressed in VRAM; WebP/JPEG expand to RGBA). Resize textures to on-screen size. See [assets.md](assets.md).
4. **Shadows.** One shadow light, tight `shadow.camera` frustum, smallest `shadow.mapSize` that looks right; `castShadow` only on objects that need it. Static lighting → bake into lightmap/AO texture.
5. **Distance.** `LOD` (R3F drei `<Detailed>`); keep `frustumCulled` on; set correct bounds for skinned/morphing meshes instead of disabling culling.
6. **CPU per frame.** No allocations in loop; `matrixAutoUpdate = false` + `updateMatrix()` for static objects; raycast against simplified proxies, not render meshes; heavy work (physics, pathfinding) in a Web Worker.
7. **Startup.** `renderer.compileAsync(scene, camera)` before first visible frame to avoid shader-compile hitches; preload models; show a loading state.

## Leak check

Mount → unmount → mount the scene (route change). `renderer.info.memory.geometries` and `.textures` return to the same numbers. Growth = missing `dispose()`.
