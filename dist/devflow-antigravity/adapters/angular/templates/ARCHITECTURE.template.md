---
summary: Angular application architecture, feature routes, Signal Stores, and core services
read_when: Planning cross-feature Angular changes, routing/state updates, or reviewing ship diffs
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} (Angular)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  Router["Angular Router (pages)"] --> Pages["Standalone Feature Pages"]
  Pages --> Store["Signal Stores (@ngrx/signals)"]
  Pages --> Shared["@shared/ UI Components"]
  Store --> Core["@core/ HttpClient Services"]
  Core --> API["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** `src/app/app.routes.ts` (lazy-loaded standalone routes)
- **Layer boundaries:** `@pages/` → `@shared/` & `@core/` (no cross-page imports)
- **State & persistence:** Local Signal Store per feature + {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
