---
summary: three.js app architecture — app owner, scene, systems, state, overlay UI, assets and physics boundaries
read_when: Planning cross-layer scene changes, renderer or physics decisions, asset pipeline changes, or ship reviews
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} (three.js)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  UI["Overlay UI (src/ui)"] --> State["Store (src/state)"]
  Systems["Systems (src/systems)"] --> State
  Systems --> Scene["Scene (src/scene)"]
  Systems --> Physics["Physics (src/physics)"]
  App["App owner / Canvas (src/app, App.tsx)"] --> Systems
  App --> Scene
  Scene --> Assets["Assets manifest (src/assets) + public/"]
  State --> Data["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** {{entry-points}}
- **Render loop:** one owner (`renderer.setAnimationLoop` / R3F `<Canvas>`); systems receive `dt`
- **Scene/UI boundary:** overlay UI reads and writes the store only; never touches three.js objects
- **State & persistence:** {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
