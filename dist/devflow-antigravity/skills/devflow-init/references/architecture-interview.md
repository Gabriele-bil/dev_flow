# Architecture Interview (`devflow.init` Phase B2)

Used by `devflow.init` Step 1 after Phase B (topology QB.1 + stack QB.2), before Phase C, scaffolding and `ADR-001`. Turns stack choice into conscious architecture decisions: pattern, state, data/auth, routing, boundaries, non-functional drivers. Product interview (Phase A) answers what; this answers how.

## Contents

1. [Rules](#1-rules)
2. [Questions AR.1–AR.6](#2-questions)
3. [Decision record](#3-decision-record)
4. [Propagation](#4-propagation)

---

## 1. Rules

- **Per app.** Single-app: once. Monorepo/Nx: AR.1, AR.2, AR.4 once per app (skip what the stack makes moot — NestJS has no AR.2 client state; UI apps have no ORM); AR.3, AR.5, AR.6 once per project.
- **Batching.** AR.1 + AR.2 + AR.4 independent → one `ask_question` call per app. AR.3 after AR.1 (pattern constrains repositories). AR.5 only with ≥ 2 apps or Nx. AR.6 `multiSelect: true`.
- **2–4 concrete options**, first `(Recommended)` = adapter baseline (`${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` → Baseline + architecture skill), each with 1 real trade-off grounded in the Phase A answers (personas, QA.4 async profile, feature inventory) — never a strawman.
- **Off-baseline choice** (e.g. Bloc on Flutter, `@ngrx/store` on Angular, Pages Router) → say before confirming: adapter technology skills do not cover it; implement/beautify fall back to `common-*` skills. User keeps it → record as `deviation` in the decision record.
- **Live check.** APIs that change between minors (router packages, ORM majors, auth SDKs): verify with Context7 / stack MCP before offering them as options.
- **Persist** every decision in `.devflow-init-answers.tmp` under `architecture:` right after the batch (resume skips answered AR items).

---

## 2. Questions

### AR.1 — Architectural pattern (discovery axes 1, 4)

| Stack | Options (first = Recommended) |
| --- | --- |
| Flutter | Feature-first Clean (`lib/features/<name>/{domain,data,providers,pages,widgets}`, `_[folder].dart` barrels) — isolation per feature, more folders · Layer-first (`lib/{domain,data,ui}` global) — simple for ≤ 3 features, coupling grows · Modular packages (pub workspaces, one package per feature) — hard boundaries, heavier tooling |
| Angular | Feature-first standalone (`core/`, `shared/`, `pages/<page>/{page,state,service}.ts`, lazy routes) — adapter default · Domain libraries (Nx `feature`/`data-access`/`ui`/`util` libs + module-boundary tags) — enforced boundaries, needs Nx · Layered by type (`components/`, `services/`) — familiar, scatters features |
| Next.js | Route-colocated App Router (`app/(group)/route/_components`, `actions.ts`, shared `components/`, `lib/<domain>/`, no `src/`) — adapter default · Feature modules (`features/<name>/` imported by thin routes) — reuse across routes, extra indirection · BFF split (Route Handlers as API for other clients) — only with non-web consumers |
| three.js | App owner + layered `src/{app,scene,systems,state,ui,shaders,assets}` (ui → state ← systems → scene) — adapter default · Entity-component-system (`bitecs`/`miniplex`) — many similar entities, games; more indirection · Single scene module — prototypes ≤ 1 screen only |
| NestJS | Feature modules (module/controller/service/repository per domain) — adapter default · Hexagonal (ports in domain, adapters for ORM/HTTP) — swappable infra, more boilerplate · CQRS (`@nestjs/cqrs` commands/queries/events) — heavy-write or audit domains only |

### AR.2 — State management (UI apps; axis 3)

| Stack | Options |
| --- | --- |
| Flutter | Riverpod 3 codegen + hooks (`@riverpod` notifiers, `AsyncValue` + `.skeleton(mock:)`) · Riverpod without hooks (plain `ConsumerWidget`) · Bloc/Cubit (off-baseline) |
| Angular | Signals local + NgRx Signal Store per page (`state.ts`) and `core/states` cross-page · Signal services only (no store) — fine for CRUD-light apps · `@ngrx/store` Redux (off-baseline) |
| Next.js | Server Components + Server Actions + URL search params; Zustand only for cross-component client state · + TanStack Query for client-heavy dashboards (polling, optimistic lists) · Client-only SPA state (off-baseline, loses RSC) |
| three.js | Zustand store of plain data shared by scene and overlay, per-frame values read with `getState()` · + ECS world for game entities (store keeps UI-facing state only) |

QA.4 = `Optimistic UI + Real-time` or `Offline-First` → state option must name the rollback / replay mechanism.

### AR.3 — Data, persistence & auth (axes 3, 5; replaces former QB.3)

Ask as one batch of 2–3 questions:

1. **Backend data:** Supabase (Postgres + RLS + Storage; activates `supabase` MCP) · PostgreSQL + ORM (NestJS: TypeORM 1 or Prisma 7 — pin per `${DEVFLOW_PLUGIN_ROOT}/adapters/nestjs/steps/setup.md`; activates read-only `postgres` MCP) · External REST/GraphQL API only (stateless client).
2. **Auth:** Supabase Auth · JWT access + refresh (`@nestjs/jwt` + Passport) · External OIDC provider (hosted login, tokens validated server-side) · None (public/internal tool). Roles/tenancy from Phase A personas → RLS policies or guards.
3. **Client persistence** (UI apps, only when QA.4 ≠ Standard): secure token storage only · local cache (key-value) · local database with mutation queue (offline-first).

### AR.4 — Routing & navigation (axis 1)

| Stack | Options |
| --- | --- |
| Flutter | `go_router` declarative + typed routes, auth via `redirect`, `ShellRoute` for tab scaffolds · `auto_route` (codegen routes) · Navigator 2 hand-written (off-baseline) |
| Angular | Standalone lazy `loadComponent`/`loadChildren`, functional guards + resolvers, `withComponentInputBinding()` · Eager routes (small apps) |
| Next.js | File-based App Router, `(marketing)`/`(app)` route groups, auth re-checked in layout + every Server Action, `proxy.ts` for redirects only · + parallel/intercepting routes for modals |
| three.js | No router (single scene) — adapter default · Scene states in the store (`menu`/`play`/`results`) driving what the App mounts · Hash/history router for the overlay only when screens need URLs |
| NestJS | REST, URI versioning (`/v1`), OpenAPI via `@nestjs/swagger` · GraphQL code-first · REST + async messaging (queues/events) for side effects |

### AR.5 — Module & app boundaries (axis 4; ≥ 2 apps or Nx)

- Shared contracts library (`libs/contracts` / `packages/contracts`: DTO schemas, OpenAPI-generated client) consumed by every client — one source of truth, needs regeneration step.
- Per-app DTO copies — zero coupling, drift risk; only for throwaway prototypes.
- Nx module-boundary tags (`scope:<app>`, `type:feature|data-access|ui|util`) enforced by `@nx/enforce-module-boundaries` — Nx only.

Single app: confirm feature-isolation rule instead — features never import each other; shared code in `core/` / `shared/` (Flutter, Angular), `components/` + `lib/` (Next.js), shared modules (NestJS).

### AR.6 — Non-functional drivers (axes 2, 5, 6; multiSelect)

Offer only drivers the brief makes plausible: real-time updates · multi-tenant isolation · regulated data (GDPR/HIPAA/PCI: audit log, PII encryption) · high read scale (caching/CDN) · offline/poor connectivity · observability with Sentry (`sentry` MCP; `No` recommended for MVP) · multiple environments/flavors (dev/staging/prod). Each selected driver → one decision driver in `ADR-001` and, when it changes code rules, one constitution bullet.

---

## 3. Decision record

One entry per answered item, stored under `architecture:` in `.devflow-init-answers.tmp`:

```yaml
- id: AR.1            # AR.1..AR.6
  app: mobile         # "—" for project-wide items
  choice: Feature-first Clean
  alternatives: [Layer-first, Modular packages]
  trade_off: more folders per feature; isolation + parallel-safe lanes
  rationale: 8 features, 2 teams (Phase A)
  deviation: false    # true when off adapter baseline
```

---

## 4. Propagation

`devflow.init` Step 3 writes every record into three artifacts — no choice lives only in the temp file:

| Record | `devflow/adr/ADR-001-initial-architecture.md` | `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`) | `devflow/context/constitution.md` |
| --- | --- | --- | --- |
| AR.1 pattern | `## Considered Options` = AR.1 options with trade-offs; `## Decision Outcome` = choice | `arch-overview`, `arch-diagram` layers | `layer-order`, layer table, `import-conventions` |
| AR.2 state | Decision driver + outcome detail | `arch-boundaries` → State & persistence | `key-decisions` → `State:` |
| AR.3 data/auth | Multi-axis → Data & Consistency, Security | `arch-diagram` external services, boundaries | `key-decisions` → `Backend:`, `Auth:`, `Persistence:` |
| AR.4 routing | Outcome detail | `arch-boundaries` → Entry points | `key-decisions` → `Routing:` |
| AR.5 boundaries | Multi-axis → Integration & Blast Radius | Modules & Dependencies diagram | `import-conventions` (cross-app/feature rule) |
| AR.6 drivers | `## Decision Drivers` + Multi-axis Scale/Security/Operations | — | `key-decisions` → one bullet per code-affecting driver |
| `deviation: true` | `### Negative Consequences / Trade-offs` → "Outside adapter baseline: <what skills do not cover>" | — | `key-decisions` bullet tagged `(off-baseline)` |

Monorepo: per-app records go to the per-app constitution block and `<app>/ARCHITECTURE.md`; project-wide ones (AR.3, AR.5, AR.6) to root files.
