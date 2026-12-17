---
summary: three.js UI implementation rules — DOM overlay over the canvas bound to DESIGN.md tokens, scene look bound to the same palette
read_when: Planning, implementing, or beautifying [ui] files (overlay, HUD, loading/error states) or scene look in three.js apps
updated: {{updated}}
owner: devflow
---

> Index: [design/README.md](README.md)

# three.js UI Implementation Guidelines

All visual tokens live in `/DESIGN.md` (or `<app>/DESIGN.md` in monorepo). Do not duplicate token values here.

## Where Tokens Live in Code

- Overlay UI: `src/styles/tokens.css` (`:root` CSS custom properties) maps `/DESIGN.md` colors, typography, radii and spacing; overlay components use only these variables.
- Scene look: `src/scene/palette.ts` reads the same token values (one module, `THREE.Color` built once) for background, fog, accent materials and highlights — scene colors never hardcoded per mesh.
- Tone mapping and exposure chosen once in the App owner / `<Canvas>`; record in `devflow/context/constitution.md` → Key decisions.

## Component Library & Reuse

- Active UI library: **{{component-library}}** (plain DOM + CSS in `vanilla`; React components in `react`).
- Overlay sits in a layer above the canvas (`position: absolute` container, `pointer-events: none` on the layer, `auto` on controls) so the scene keeps receiving input outside controls.
- Reuse `devflow/context/registry.md` patterns first; no UI text drawn inside the canvas when it carries information.

## Mandatory States, a11y & i18n

- **Async states:** loading (asset progress from the store), empty/fallback when WebGL/WebGPU is unavailable, error with retry; scene never shows a blank canvas without an overlay message.
- **Accessibility:** canvas `role="img"` + `aria-label` (or `aria-hidden` when decorative); every 3D-only action has an overlay control; keyboard-operable overlay; `prefers-reduced-motion` honored; WCAG AA contrast of overlay against the scene (scrim when needed).
- **i18n & Responsive:** externalize overlay strings per project i18n setup; overlay layout mobile-first; canvas sized from its container, pixel ratio capped.
- **Banned:** hardcoded hex/rgb in overlay CSS or scene materials where tokens exist; UI rendered only in WebGL.
