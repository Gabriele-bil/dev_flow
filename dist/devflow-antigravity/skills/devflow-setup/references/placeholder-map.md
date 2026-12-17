# Setup placeholder map and adapter defaults

Used by `devflow.setup` Step 4 (adapter defaults for constitution fields) and Step 5 (required placeholder fields).

**Monorepo mode:** `project-name`, `product-domain`, `target-users`, `primary-outcome`, and `feature-[N]-*` fields are collected **once, globally**. `format-cmd`, `analyze-cmd`, `test-cmd`, `naming-rule` + `naming-conventions`, `pattern-N-*`, `layer-order`, `layer-N-*`, `import-conventions`, `key-decisions` are collected **once per declared app** — same field names, one full set per app, rendered into that app's own `constitution-<app-name>` block (see `monorepo.md` § Step 6).

## Step 4 sources

| Source | Extract | Required |
| --- | --- | :---: |
| `devflow/context/constitution.md` | architecture/layering, naming, default commands | no |
| existing `devflow/context/product.md` | product/app hints for continuity | no |
| Adapter-defined project manifests (language/package manifests) | package/project name | no |
| `@devflow/config.md` | adapter id (single-app) or Apps table (monorepo) | yes |
| `${DEVFLOW_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` + `steps/setup.md` | stack commands, key rules — per app in monorepo | yes |
| **Mandatory questionnaire answers** | all unresolved placeholders | yes |

## Constitution field adapter defaults

Use when the questionnaire answer is empty or `[TODO: fill]`.

**Flutter:**

- `layer-order`: `domain → data → riverpod → UI → i18n/codegen`
- `import-conventions`: `Barrel file _[folder_name].dart in every folder with Dart sources (_core.dart, _shared.dart, _domain.dart, _data.dart, _providers.dart, _pages.dart, _widgets.dart). Cross-folder imports via the nearest barrel; same-folder imports direct; never index.dart.`
- `key-decisions`:
  - State: Riverpod (flutter_riverpod + riverpod_annotation)
  - Models: Freezed + json_serializable
  - i18n: slang
  - Backend: Supabase
  - Routing: [TODO: fill]

**Angular:**

- `layer-order`: `core → shared → pages`
- `import-conventions`: `Path aliases: @core/, @shared/, @pages/. Barrel files: public-api.ts. No deep cross-module imports.`
- `key-decisions`:
  - State: Signal Store (no NgRx)
  - Components: standalone (no NgModules)
  - HTTP: HttpClient with typed responses
  - Routing: Angular Router with lazy loading

**NestJS:**

- `layer-order`: `modules → controllers → services → entities/repositories`
- `import-conventions`: `One feature module per folder with an index.ts barrel; cross-module imports only through that barrel. Controllers never import repositories directly.`
- `key-decisions`:
  - Architecture: modular DI (one Nest module per feature)
  - Validation: class-validator + class-transformer DTOs
  - API docs: Swagger / OpenAPI
  - Persistence: [TODO: fill] (TypeORM or Prisma)
  - Auth: [TODO: fill]

**Next.js:**

- `layer-order`: `app → components → lib → actions`
- `import-conventions`: `Path alias: @/ → project root. Barrel files: index.ts per directory. No server imports in Client Components.`
- `key-decisions`:
  - Components: Server Components by default; 'use client' only for hooks/browser API
  - State: Zustand for global client state; URL state for filters/pagination
  - Data: Server Actions (actions.ts) for mutations
  - Routing: App Router (app/ directory)

**three.js:**

- `layer-order`: `state → assets → shaders → scene → physics → systems → app → ui`
- `import-conventions`: `Relative imports inside a layer; cross-layer imports follow ui → state ← systems → scene. state/ never imports three.js. three.js addons per file from three/addons/... (react variant: @react-three/* only under scene/, systems/, App.tsx).`
- `key-decisions`:
  - Variant: `{{threejs-variant}}` (vanilla TypeScript or React + React Three Fiber)
  - Renderer: WebGLRenderer (WebGPURenderer + TSL only by plan decision)
  - State: Zustand (vanilla store or hooks), plain data, no three.js objects
  - Assets: glTF binary, Meshopt/Draco + KTX2, single manifest
  - Physics: [TODO: fill] (none or Rapier)

## Required placeholder fields

You must collect and resolve these fields before render:

| Placeholder | Target file | Prompt intent |
| --- | --- | --- |
| `project-name` | AGENTS, PRODUCT | Product/app name shown to humans |
| `adapter` | AGENTS | Active stack adapter id |
| `format-cmd` | AGENTS, REGISTRY | Formatting command |
| `analyze-cmd` | AGENTS, REGISTRY | Static analysis command |
| `test-cmd` | REGISTRY | Test command |
| `naming-rule` | REGISTRY | One-line summary derived from `naming-conventions` (same source answer, shorter form) |
| `pattern-1-name` | REGISTRY | Pattern title |
| `pattern-1-when` | REGISTRY | When to apply pattern 1 |
| `pattern-1-path` | REGISTRY | Path for pattern 1 |
| `pattern-2-name` | REGISTRY | Pattern title |
| `pattern-2-when` | REGISTRY | When to apply pattern 2 |
| `pattern-2-path` | REGISTRY | Path for pattern 2 |
| `product-domain` | PRODUCT | Problem space/domain |
| `target-users` | PRODUCT | Primary actors/users |
| `primary-outcome` | PRODUCT | Main user value |
| `feature-[N]-name` | PRODUCT | Key feature label (N = 1, 2, 3…) |
| `feature-[N]-status` | PRODUCT | `implemented`, `planned`, `in-progress`, or `deprecated` |
| `feature-[N]-notes` | PRODUCT | Scope/status notes |
| `layer-order` | CONSTITUTION | Layer sequence label (e.g. `domain → data → UI`) |
| `layer-N-name` | CONSTITUTION | Layer name (N = 1…N) |
| `layer-N-path` | CONSTITUTION | Folder path for layer N |
| `layer-N-responsibility` | CONSTITUTION | What layer N owns |
| `naming-conventions` | CONSTITUTION | File/class/function naming rules |
| `import-conventions` | CONSTITUTION | Import style and barrel file rules |
| `key-decisions` | CONSTITUTION | Architectural decisions list (state, DI, routing, DB) |
| `threejs-variant` | CONSTITUTION | three.js adapter only: `vanilla` or `react`, per `${DEVFLOW_PLUGIN_ROOT}/adapters/threejs/steps/setup.md` → Setup: variant |
| `mcp-baseline` | AGENTS | Dynamic list of required/configured MCP servers for stack & project dependencies |
| `verified-sha` | ARCHITECTURE | Short commit SHA (`git rev-parse --short HEAD`) |
| `overview` | ARCHITECTURE | 2-3 sentence system/app architecture summary |
| `core-module` | ARCHITECTURE | Primary domain/app core block in Mermaid diagram |
| `data-layer` | ARCHITECTURE | State/persistence layer block in Mermaid diagram |
| `external-services` | ARCHITECTURE | External APIs/DB/auth providers (or `None`) |
| `entry-points` | ARCHITECTURE | Primary entry files/routes |
| `persistence-and-external` | ARCHITECTURE | State management + DB/external boundary summary |
| `design-tagline` | DESIGN | One-line design system tagline (`owner: devflow` fallback) |
| `design-platform` | DESIGN-PRODUCT | `web`, `ios`, `android`, or `adaptive` (`PRODUCT.md` fallback) |
| `brand-tone` | DESIGN, DESIGN-PRODUCT | Visual/brand voice north star (D14) |
| `component-library` | DESIGN, UI-GUIDELINES | Active component lib per UI app (shadcn/ui, Angular Material, Material 3, etc.) |
| `color-primary` | DESIGN | Primary accent hex (`#...`) deduced from CSS/ThemeData or brief |
| `color-bg` | DESIGN | Canvas background hex (`#...`) |
| `color-surface` | DESIGN | Elevated surface hex (`#...`) |
| `color-text` | DESIGN | Primary ink/text hex (`#...`) |
| `font-display` | DESIGN | Display font family stack |
| `font-body` | DESIGN | Body font family stack |
| `design-overview` | DESIGN | 2-sentence visual direction summary |
| `visual-density` | DESIGN | Density (`comfortable`, `compact`, `editorial`) |
| `layout-grid-notes` | DESIGN | Grid, container width, and spacing rhythm summary |
| `elevation-strategy` | DESIGN | Flat/tonal vs shadow elevation notes |

## Dynamic MCP baseline resolution (`mcp-baseline`)

Resolve `{{mcp-baseline}}` per project according to actual dependencies and questionnaire answers. **Never include conditional MCPs if the project does not use them**:

1. **Universal baseline** (always included):
   - `` `context7` ``, `` `sequential-thinking` ``
   - `` `code-review-graph` `` (code graph MCP, installed per README setup)
2. **Stack core**:
   - `flutter` → add `` `dart` ``
   - `angular` → add `` `angular-cli` `` (`@angular/cli mcp`) and `` `playwright` `` (`@playwright/mcp`)
   - `nextjs` → add `` `next-devtools` `` (`next-devtools-mcp`) and `` `playwright` `` (`@playwright/mcp`)
   - `nestjs` → add `` `openapi` `` (`@ivotoby/openapi-mcp-server`, dynamic mode)
   - `threejs` → add `` `playwright` `` (`@playwright/mcp`)
3. **Conditional infrastructure (ONLY add if detected or explicitly answered; omit otherwise)**:
   - `supabase`: Add `` `supabase` `` **ONLY** if project uses Supabase (detected in manifest dependencies `supabase_flutter`/`@supabase/*` or chosen in questionnaire). **Omit if app does not use Supabase.**
   - `postgres`: Add `` `postgres` `` (read-only) **ONLY** if project connects directly to PostgreSQL (detected via `pg`, `postgres`, TypeORM/Prisma postgres driver, or chosen in questionnaire). **Omit if app does not use Postgres.**
   - `shadcn`: Add `` `shadcn` `` **ONLY** on `nextjs` apps with `components.json`. **Omit otherwise.**
   - `sentry`: Add `` `sentry` `` **ONLY** if project uses Sentry for monitoring (detected via `@sentry/*` or `sentry_flutter`). **Omit if app does not use Sentry.**

Collect at least 3 features. Ask: "List your key features (name, status, notes). Add as many as needed." Add one table row per feature. `devflow.task` will maintain this table as features progress.
