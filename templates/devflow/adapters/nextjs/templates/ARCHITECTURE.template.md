---
summary: Next.js App Router architecture, Server/Client boundaries, Server Actions, and persistence
read_when: Planning cross-route changes, Server Actions, caching/rendering boundaries, or ship reviews
updated: {{updated}}
owner: devflow
---

> Index: [devflow/README.md](devflow/README.md)

# Architecture — {{project-name}} (Next.js)

**Verified at:** {{verified-sha}} ({{updated}})

## Overview

<!-- devflow-managed:start:arch-overview -->
{{overview}}
<!-- devflow-managed:end:arch-overview -->

## Modules & Dependencies

<!-- devflow-managed:start:arch-diagram -->
```mermaid
flowchart LR
  Routes["App Router Pages & Layouts (RSC)"] --> Client["Client Components ('use client')"]
  Routes --> Actions["Server Actions & Route Handlers"]
  Client --> Actions
  Actions --> Lib["Domain / Data Access (lib/)"]
  Lib --> Data["{{external-services}}"]
```
<!-- devflow-managed:end:arch-diagram -->

## Data Flow & Boundaries

<!-- devflow-managed:start:arch-boundaries -->
- **Entry points:** `app/` (App Router layouts, pages, route handlers; no `src/` dir)
- **Client/Server boundary:** Server Components by default; no server modules imported into Client Components
- **State & persistence:** URL search params + Zustand client store + {{persistence-and-external}}
- **Key ADRs:** `devflow/adr/README.md`
<!-- devflow-managed:end:arch-boundaries -->
