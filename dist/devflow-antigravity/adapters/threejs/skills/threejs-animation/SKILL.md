---
name: threejs-animation
description: "Animates and makes interactive threejs-adapter scenes: glTF clips through AnimationMixer or drei useAnimations, procedural motion as pure functions of time, damping, camera controls, pointer and keyboard input, raycasting and picking, reduced-motion and DOM alternatives. Use when a file under src/systems handles animation, input or camera, or uses AnimationMixer, useAnimations, a Controls class, Raycaster or pointer handlers."
---

# three.js animation and interaction

Loop ownership and system registration: `threejs-architecture`. Render loop rules (delta, no per-frame allocation): `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-threejs/SKILL.md`.

## Purpose

Motion and input that stay frame-rate independent, testable without a GPU, and usable without a mouse.

## When NOT to Use

- File matches no row of `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` → skill load decision matrix
- Motion driven by forces or collisions → `threejs-physics`
- Animated shader effects (uniform time) → `threejs-shaders`

## Clips (glTF)

| `vanilla` | `react` |
| --- | --- |
| One `AnimationMixer` per animated root; `mixer.clipAction(clip).play()`; `mixer.update(dt)` in the animation system | drei `useAnimations(animations, scene)` → `actions[name]` |

- Switch states with `from.crossFadeTo(to, duration, true)` (or `fadeIn`/`fadeOut`); set target weight to 1 before fading.
- Clip names from the asset are a contract: list them in `plan.md`, fail loudly on a missing name.
- Stop actions and drop mixer references on teardown.

## Procedural motion

- Motion = pure function `(t, params) → value` in `src/systems/` or `src/scene/` helpers, applied by a system. Pure → unit-tested in Vitest with fixed `t`.
- Smoothing toward targets: `MathUtils.damp(current, target, lambda, dt)` (react: `easing.damp` from `maath`) — frame-rate independent, unlike `lerp` with a constant factor.

## Camera controls

- `vanilla`: controls from `three/addons/controls/*` created by `App`, `controls.update()` in camera system when damping is on, `controls.dispose()` on teardown.
- `react`: drei `<OrbitControls makeDefault />` (other code reads `useThree((s) => s.controls)`).
- Clamp distance and polar angle in `plan.md` terms; never let the camera enter geometry or go under the ground.

## Pointer and keyboard

- Listen on the canvas element: `pointerdown` / `pointermove` / `pointerup`; `setPointerCapture` for drags. Convert to normalized device coords (−1…1) from the canvas rect, not `window`.
- One shared `Raycaster`; `raycaster.setFromCamera(ndc, camera)`; test only pickable objects: `raycaster.layers.set(n)` + `object.layers.enable(n)` on low-poly proxies, never full render meshes.
- Hover raycast at most once per frame (store last pointer, raycast in the input system), not in every `pointermove` event.
- `react`: R3F `onPointer*` / `onClick` on meshes; `e.stopPropagation()` so only the nearest hit reacts.
- Keyboard: `keydown`/`keyup` update a pressed-keys map; systems read the map each frame. Logic never lives in the event handler.
- Picked/selected ids go to the store; overlay reads them.

## Accessibility

- `prefers-reduced-motion: reduce` → disable auto-rotate, camera shake, parallax; keep state changes instant.
- Every 3D-only action (select, rotate, open) has a DOM overlay equivalent (buttons, list) reachable by keyboard — `common-web-interface-guidelines`.

## I/O Reference

| | |
| --- | --- |
| Reads | `plan.md` (clip names, interactions, camera limits), `devflow/context/constitution.md` (`**Variant:**`), files in batch |
| Writes | `src/systems/animation*`, `src/systems/input*`, `src/systems/camera*`, related scene helpers and tests |
| Invoked by | `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/implement.md` matrix rows |
| Next step | Screenshot + interaction check (`common-threejs` verification), adapter implement checklist |
