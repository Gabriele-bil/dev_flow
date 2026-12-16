---
summary: Flutter application architecture, feature layers, Riverpod providers, and data repositories
read_when: Planning cross-feature Flutter changes, state/repository wiring, or reviewing ship diffs
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} (Flutter)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  UI["UI Screens & Widgets"] --> State["Riverpod Providers / Controllers"]
  State --> Domain["Domain Entities & Use Cases"]
  State --> Data["Data Repositories & Models"]
  Data --> Backend["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** `lib/main.dart` + app router
- **Layer boundaries:** `domain → data → riverpod → ui` via per-folder barrels `_[folder_name].dart` (`_domain.dart`, `_data.dart`, `_providers.dart`, …); cross-folder imports through the nearest barrel, same-folder imports direct
- **State & persistence:** Riverpod providers + {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
