---
name: threejs-physics
description: "Adds rigid-body physics to threejs-adapter apps with Rapier: @dimforge/rapier3d-compat in vanilla, @react-three/rapier in react, fixed timestep with interpolation, main thread vs Web Worker decision, collider choice from simplified collision meshes, one sync system, collision events, teardown, deterministic tests. Use when a file lives in src/physics or src/workers/physics, or imports @dimforge/rapier3d or @react-three/rapier."
---

# three.js physics (Rapier)

Physics engine: Rapier. Check current API with Context7 (`/dimforge/rapier.js`, `/pmndrs/react-three-rapier`) before writing — bindings change between minors. Loop and owner rules: `threejs-architecture`; scene rules: `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md`.

## Purpose

Stable, deterministic simulation that never stalls rendering and keeps one source of truth for moving bodies.

## When NOT to Use

- File matches no row of `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` → skill load decision matrix
- Scripted motion with no collisions or forces → `threejs-animation` (kinematic tween, no engine)
- Simple picking / overlap tests → `Raycaster` or bounding boxes, no physics engine

## Setup per variant

| `vanilla` | `react` |
| --- | --- |
| `@dimforge/rapier3d-compat`; `await RAPIER.init()` before any call; `new RAPIER.World(new RAPIER.Vector3(0, -9.81, 0))` | `@react-three/rapier`: `<Physics>` wrapping bodies, `<RigidBody colliders="cuboid\|hull\|trimesh">` |
| World owned by `src/physics/world.ts`, created and freed by `App` | `<Physics>` mount/unmount owns the world |

Units metres, gravity −9.81 on Y (glTF convention, same as scene).

## Timestep

- Fixed step: `world.timestep` (default 1/60) with an accumulator — step 0…N times per frame, render interpolates between last two states. Never step with the variable frame delta: unstable and non-deterministic.
- `react`: keep `<Physics>` default fixed `timeStep` with `interpolate`; `timeStep="vary"` not allowed (non-deterministic).
- Clamp accumulated time (tab switch) to avoid a spiral of catch-up steps.

## Main thread or worker

| Condition | Where |
| --- | --- |
| ≲ 200 dynamic bodies and frame budget holds | Main thread, physics system before render |
| More bodies, heavy trimeshes, or measured frame budget overrun | `src/workers/physics.worker.ts`: steps world, posts transforms as transferable `Float32Array` each step |

Decision + measurement recorded in `plan.md`. Worker path: main thread only applies transforms, never calls Rapier.

## Colliders

- Preference: primitives (`cuboid`, `ball`, `capsule`) > `convexHull` > `trimesh`. Trimesh only for static (fixed) level geometry.
- Source: simplified collision meshes authored in the GLB (naming convention `*_col`, hidden at load), never render meshes at runtime.
- Dynamic bodies: compound primitives before convex hulls.

## Sync and events

- One physics sync system copies body translation/rotation into scene objects after stepping. Nothing else writes transforms of dynamic bodies.
- Gameplay moves bodies through the engine: forces/impulses for dynamic, `setNextKinematicTranslation` / `setNextKinematicRotation` for kinematic bodies.
- Collisions: `ActiveEvents.COLLISION_EVENTS` on colliders, `world.step(eventQueue)`, `eventQueue.drainCollisionEvents(...)` → store/game events (map collider handles → entity ids). `react`: `onCollisionEnter` / `onCollisionExit` on `<RigidBody>`.
- Teardown: `world.free()` (frees every body and collider); free `EventQueue`; terminate worker.
- Debug colliders dev-only (`<Physics debug>` / debug render pipeline behind `import.meta.env.DEV`).

## Tests

Rapier compat runs in Node: Vitest creates a world, steps N times with fixed dt, asserts positions/contacts within tolerance. No renderer needed.

## I/O Reference

| | |
| --- | --- |
| Reads | `plan.md` (body count, colliders, thread decision), `devflow/context/constitution.md` (`**Variant:**`), files in batch |
| Writes | `src/physics/**`, `src/workers/physics.worker.ts`, physics sync system, physics tests |
| Invoked by | `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` matrix rows |
| Next step | Screenshot + frame budget check (`common-threejs` verification), adapter implement checklist |
