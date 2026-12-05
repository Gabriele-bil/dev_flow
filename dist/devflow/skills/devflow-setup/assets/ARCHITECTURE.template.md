---
summary: System architecture overview, module boundaries, data flow, and external dependencies
read_when: Planning cross-module features, onboarding, reviewing ship diffs, or running devflow.discover
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}}

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  Entry["Entry / Client"] --> App["{{core-module}}"]
  App --> Data["{{data-layer}}"]
  Data --> Ext["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** {{entry-points}}
- **State & persistence:** {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
