---
summary: NestJS backend architecture, modules, controllers, guards, services, and persistence
read_when: Planning new API modules, auth/guard changes, DB schema updates, or ship reviews
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} (NestJS)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  HTTP["API Clients / HTTP"] --> Guards["Guards, Pipes & Interceptors"]
  Guards --> Ctrl["Feature Controllers"]
  Ctrl --> Svc["Domain Services"]
  Svc --> Repo["Repositories / ORM"]
  Repo --> Store["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** `src/main.ts` + feature modules (`src/modules/*`)
- **Validation & auth boundary:** Global ValidationPipe + module guards before controllers
- **State & persistence:** {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
