# 08 — Adapter di stack

Gli adapter sono il punto in cui DevFlow diventa specifico per uno stack. Le skill core (`devflow-plan`, `devflow-implement`, …) sono agnostiche: comandi di build/test, sezioni extra del piano, matrici di caricamento delle skill tecnologiche e template di progetto vivono in `templates/devflow/adapters/<adapter>/`.

Stack disponibili: `angular`, `flutter`, `nestjs`, `nextjs`, più la libreria condivisa `common` (solo skill, nessun contratto).

Fonti principali: `adapters/ADAPTER.schema.md` (contratto), `references/adapter-resolution.md` (algoritmo di risoluzione), `scripts/validate-adapters.sh` (enforcement), `scripts/create-adapter.sh` (scaffolding), `scripts/check-adapter-versions.sh` (freschezza versioni).

---

## 1. Architettura e contratto (`ADAPTER.schema.md`)

Layout obbligatorio di ogni adapter (`[R]` = richiesto, `[O]` = opzionale):

```text
adapters/<adapter>/
├── ADAPTER.md              [R] core: caricato da ogni step dopo la risoluzione
├── deprecated-apis.txt     [R] API vietate: <ERE><TAB><use instead>
├── steps/                  [R] un file per step della pipeline, caricato solo nello step attivo
│   ├── setup.md   → devflow.setup
│   ├── plan.md    → devflow.plan
│   ├── implement.md → devflow.implement
│   ├── beautify.md → devflow.beautify
│   ├── test.md    → devflow.test (e devflow.backprop)
│   └── pr.md      → devflow.pr
├── templates/              [R] scaffolding applicato da devflow.setup
│   ├── AGENTS.template.md        [R]
│   ├── REGISTRY.template.md      [R]
│   ├── CONSTITUTION.template.md  [R]
│   └── PRODUCT.template.md       [O]
└── skills/<stack>-<topic>/SKILL.md   skill tecnologiche
```

Motivazione dichiarata nello schema: invece di un `ADAPTER.md` monolitico in ogni prompt, ogni skill di pipeline carica **solo** il core `ADAPTER.md` più il proprio `steps/<step>.md` → meno token, contesto focalizzato.

### Sezioni richieste per file

| File | Sezione / chiave obbligatoria | Opzionali |
| --- | --- | --- |
| `ADAPTER.md` | riga `**Verified against:** <pkg>@<x.y>, … (YYYY-MM-DD)`; `## Technology skills`; `## MCP`; `## Step files` | `## Caveman response rules` |
| `setup.md` | `## Setup: templates` | `## Setup dependencies` (solo warning se manca) |
| `plan.md` | `## Plan: extra sections and templates`; `### … dependency ordering` | `### State plan`, `### Forms plan`, `### Data model`, `### Localization` |
| `implement.md` | `## Implement: skill load decision matrix`; `## Implement: commands and checklist`; `### Pre-handoff checklist (implement)` | `### CLI conventions`, `### Codegen` |
| `beautify.md` | `## Beautify: commands`; `### Beautify: … review axes`; `### Beautify: … accessibility …`; `### Beautify: performance profiling trigger` | `### Beautify: web interface guidelines` |
| `test.md` | `### Coverage threshold` (con `test-coverage-threshold: NN`); `### Placement`; `### Commands` | `### Required test focus`, `### Verify (runtime)` |
| `pr.md` | `## PR: verification`; `### PR body checklist` | — |

Regole sulle skill di adapter (schema §4 + `validate-adapters.sh` §9):

- ogni cartella in `skills/` deve essere nominata (tra backtick) in una riga della **skill load decision matrix** di `implement.md` — è l'**unica sorgente di trigger**; altrimenti la skill è "unreachable" e il validatore fallisce;
- ogni `@devflow/...` citato in `ADAPTER.md` deve esistere su disco;
- le skill passano `validate-skills.sh` (frontmatter `name`/`description`, `## Purpose`, `## When NOT to Use` che nomina la decision matrix, `## I/O Reference`, max 100 righe per gli SKILL.md di adapter).

---

## 2. Risoluzione dell'adapter attivo (`references/adapter-resolution.md`)

Algoritmo unico condiviso: le skill non devono più leggere `config.md` "inline" ma puntare a questo reference.

1. Leggere `@devflow/config.md` (file del progetto consumer, scritto da `devflow.setup`).
2. **Rilevamento modalità**: heading `## Apps` presente → *monorepo*; altrimenti campo `**Adapter:**` → *single-app*.
3. **Single-app**: `adapter` = `**Adapter:**`, `adapter_root` = `**Adapter root:**`, `app_path` = `.`.
4. **Monorepo**: `app` = campo `**App:**` dell'header di `plan.md` (propagato da `task.md` in `devflow.plan` Step 0). Se manca → **hard stop**, chiedere all'utente (mai indovinare, mai prendere la prima riga). Lookup della riga in `## Apps` (`App | Path | Adapter | Adapter root`); app non trovata → hard stop con elenco app valide.
5. Caricare `@devflow/adapters/<adapter>/ADAPTER.md` + `@devflow/adapters/<adapter>/steps/<step>.md` dello step attivo (non quelli degli altri step).
6. In monorepo ogni comando shell preso dall'adapter gira come subshell `(cd "<path>" && <command>)`; in single-app è un no-op.
7. Nessuna allowlist Bash per-stack nelle skill: i permessi li decide l'host.

`AGENTS.md` **non** partecipa alla risoluzione: l'`AGENTS.md` del plugin (`templates/devflow/AGENTS.md`) si limita a rimandare a `references/adapter-resolution.md`; l'`AGENTS.md` del consumer è reso da `adapters/<adapter>/templates/AGENTS.template.md` e contiene regole operative + puntatori alle skill, non l'identità dell'adapter.

```mermaid
flowchart TD
    A["Skill core avviata<br/>(plan, implement, beautify, test, pr, ...)"] --> B["Leggi @devflow/config.md"]
    B --> C{"Heading '## Apps' presente?"}
    C -- "no" --> D{"Campo '**Adapter:**' presente?"}
    D -- "sì" --> E["Single-app<br/>adapter = **Adapter:**<br/>adapter_root = **Adapter root:**<br/>app_path = ."]
    D -- "no / placeholder" --> X1["Config incompleta<br/>suggerire devflow.setup"]
    C -- "sì" --> F["Monorepo"]
    F --> G["Trova feature attiva<br/>(path in input oppure<br/>state-machine: Active feature resolution)"]
    G --> H{"plan.md ha '**App:**'?"}
    H -- "no" --> S1["HARD STOP<br/>chiedere l'app all'utente"]
    H -- "sì" --> I{"App presente nella tabella '## Apps'?"}
    I -- "no" --> S2["HARD STOP<br/>elencare app valide, richiedere"]
    I -- "sì" --> J["adapter, adapter_root, Path<br/>dalla riga della tabella"]
    E --> K["Carica adapters/ADAPTER.md dell'adapter"]
    J --> K
    K --> L["Carica solo steps/STEP.md<br/>dello step attivo"]
    L --> M{"Monorepo?"}
    M -- "sì" --> N["Comandi adapter eseguiti come<br/>(cd Path && comando)"]
    M -- "no" --> O["Comandi eseguiti nella root"]
```

### Da dove arriva la feature attiva (e l'App) per ogni skill

| Skill | Feature attiva | Sorgente App |
| --- | --- | --- |
| `devflow-task` | nuova feature | domanda o `--app` |
| `devflow-plan` | `task.md` in input, altrimenti state-machine | `**App:**` di `task.md`, copiato nell'header di `plan.md` |
| `devflow-implement`, `-beautify`, `-test`, `-ship`, `-pr`, `-run` | `plan.md` in input, altrimenti state-machine | `**App:**` di `plan.md` |
| `devflow-resume` | state-machine | `plan.md` |
| `devflow-status` | tutte le feature | App per riga |
| `devflow-setup` | — | scrive lei la tabella `## Apps` |

### Risoluzione "parallela" negli hook e negli script

Alcuni componenti non leggono il reference ma rifanno il parsing di `config.md` in bash:

| Componente | Cosa fa con l'adapter |
| --- | --- |
| `hooks/stop-format-typecheck.sh` | legge `**Adapter:**`; se assente auto-rileva (`.dart` → flutter, `next.config.*`/`"next"` in `package.json` → nextjs, `.ts` → angular); in monorepo parsa `## Apps` e lancia format/analyze per app con comandi **hardcoded** (dart format/analyze; `pnpm lint` + `tsc`; `pnpm run lint` + `tsc` per angular/nestjs) |
| `hooks/stop-debug-check.sh` | `flutter` → scan Dart, `angular` → scan TS, altro → rilevamento per estensione |
| `hooks/metrics-collect.sh` | registra `adapter` nella telemetria |
| `hooks/post-bash-output-filter.sh` | riconosce le classi di comando degli adapter (flutter/dart, pnpm/npm/yarn/ng) |
| `hooks/pre-config-protect.sh` | lista hardcoded di file di config lint/analyzer per Flutter, Angular e comuni |
| `scripts/devflow-state.sh lint plan [--adapter A]` | risolve l'adapter (`## Apps` + `**App:**` o `**Adapter:**`) e ricava i **test target** dai blocchi `bash` di `adapters/<adapter>/steps/test.md` (più le parole chiave playwright/maestro/vitest/jest): ogni slice del piano deve nominarne uno |

---

## 3. Quale skill core consuma quale parte dell'adapter

Ricavato con grep sui riferimenti in `templates/devflow/skills`, `agents`, `references`.

| Skill / componente | `ADAPTER.md` | `steps/` | `templates/` | skill di adapter |
| --- | --- | --- | --- | --- |
| `devflow-setup` | sì (MCP baseline, comandi) | `setup.md` (template + `Setup dependencies`) | tutti e 4 (fallback: `skills/devflow-setup/templates/`) | — |
| `devflow-init` | sì | `setup.md` (installazione dipendenze per app) | via setup | — |
| `devflow-plan` | sì (Technology skills per tipo di feature) | `plan.md` | — | `common-clean-code` citata direttamente |
| `devflow-implement` | sì | `implement.md` (decision matrix + comandi + checklist) | — | caricate per riga della matrix |
| `devflow-beautify` | sì | `beautify.md` | — | `common-web-interface-guidelines` (UI) |
| `devflow-test` | sì | `test.md` (threshold, placement, commands, `Verify (runtime)` per Level 4) | — | `*-testing` via matrix |
| `devflow-backprop` | — | `test.md` (convenzioni test) | — | — |
| `devflow-hotfix` | — | `implement.md` + `test.md` | — | — |
| `devflow-pr` | sì | `pr.md` | — | — |
| `devflow-run`, `devflow-worktree` | sì (worktree: "base dev port", con tabella di fallback) | — | — | — |
| `devflow-ship`, `-resume`, `-status`, `-auto` | solo risoluzione | — | — | — |
| agent `security-auditor`, reference `security-*`, `accessibility-checklist`, `testing-patterns`, `verification-levels` | sì | — | — | — |
| `references/token-economy.md` | — | — | — | `common-caveman` |

```mermaid
flowchart LR
    subgraph ADP["adapters/STACK/"]
        CORE["ADAPTER.md"]
        SSETUP["steps/setup.md"]
        SPLAN["steps/plan.md"]
        SIMPL["steps/implement.md<br/>(decision matrix)"]
        SBEAU["steps/beautify.md"]
        STEST["steps/test.md"]
        SPR["steps/pr.md"]
        TPL["templates/*.template.md"]
        SK["skills/STACK-*"]
        DEP["deprecated-apis.txt"]
    end
    COMMON["adapters/common/skills"]

    setup["devflow-setup"] --> CORE & SSETUP & TPL
    init["devflow-init"] --> CORE & SSETUP
    plan["devflow-plan"] --> CORE & SPLAN
    impl["devflow-implement"] --> CORE & SIMPL
    beau["devflow-beautify"] --> CORE & SBEAU
    test["devflow-test"] --> CORE & STEST
    backprop["devflow-backprop"] --> STEST
    hotfix["devflow-hotfix"] --> SIMPL & STEST
    pr["devflow-pr"] --> CORE & SPR
    state["devflow-state.sh lint plan"] --> STEST
    SIMPL -- "trigger per path/contenuto" --> SK
    SIMPL -- "trigger" --> COMMON
    va["validate-adapters.sh"] --> DEP
    cav["check-adapter-versions.sh"] --> CORE
```

---

## 4. I singoli adapter

Tutti dichiarano `test-coverage-threshold: 80` e baseline MCP `context7`, `sequential-thinking`, `code-review-graph`. Versioni verificate il 2026-10-30.

### 4.1 Angular

- **Verified against:** `@angular/core@22.2`, `@angular/cli@22.2`, `@angular/aria@22.2`, `@angular/ssr@22.2`, `@ngrx/signals@22.0`, `tailwindcss@4.3`, `vitest@5.0`, `@playwright/test@1.64`.
- **Baseline:** standalone + signals-first + zoneless, NgRx Signal Store (no `@ngrx/store`), animazioni CSS native, Vitest, pnpm.
- **MCP extra:** Angular CLI MCP (`npx @angular/cli mcp`), Playwright MCP; `sentry` condizionale.
- **Comandi** (implement / beautify / pr): `pnpm run lint`, `pnpm run test -- --watch=false`, `pnpm run build`; generazione con `ng generate`. Retry fino a 3 tentativi.
- **Test:** unit `pnpm run test -- --watch=false`; e2e `pnpm run e2e`; verify runtime `pnpm run e2e -- --grep "[feature-name]"`.
- **Plan extra:** dependency ordering, State plan, Forms plan, Data model.
- **Skill** (10):

| Skill | Scopo |
| --- | --- |
| `angular-architecture` | cartelle `core`/`pages`/`shared`, flusso page → state → service, wiring root |
| `angular-component` | componenti standalone, signal input/output/`model()`, host, control flow |
| `angular-forms` | Signal Forms: schema, validazione async, custom controls, submit |
| `angular-http` | `httpResource`/`resource`/`HttpClient`, interceptor, upload |
| `angular-state` | NgRx Signal Store, `rxMethod`, entities |
| `angular-routing` | route, guard/resolver funzionali, SSR render modes, view transitions |
| `angular-aria` | widget accessibili via `@angular/aria` |
| `angular-animations` | `animate.enter`/`animate.leave`, migrazione da `@angular/animations` |
| `angular-theme` | Tailwind v4, layer `src/styles/`, token, dark mode |
| `angular-testing` | Vitest + TestBed zoneless, harness, convenzioni Playwright |

### 4.2 Flutter

- **Verified against:** `sdk:flutter@3.47`, `sdk:dart@3.13`, `pub:flutter_riverpod@3.4`, `pub:hooks_riverpod@3.4`, `pub:riverpod_generator@4.0`, `pub:freezed@4.0`.
- **Baseline:** Riverpod 3 codegen + hooks, freezed 4, slang, skeletonizer, Material 3, Supabase opzionale.
- **MCP extra:** `dart` (`dart mcp-server`, richiesto); `supabase`, `sentry` condizionali.
- **Comandi implement/beautify:** `dart format .`, `flutter analyze`; codegen `dart run build_runner build --delete-conflicting-outputs` solo con annotazioni (`@freezed`, `@riverpod`, …); i18n `dart run slang`. Regole obbligatorie sui barrel file.
- **Test:** `flutter test test/features/[feature-name]/ --reporter expanded`; integration `flutter test integration_test/features/[feature-name]/ -d emulator-[ID]`; verify runtime anche Maestro e `-d chrome`.
- **PR:** `flutter analyze`, `flutter test test/ --reporter compact`.
- **Plan extra:** dependency ordering, tabella Riverpod Providers, Widget Tree, Supabase Schema, Data model, Localization.
- **Skill** (8):

| Skill | Scopo |
| --- | --- |
| `flutter-architecture` | layer, direzione delle dipendenze, albero della feature |
| `flutter-models` | entity, `mock()`, DTO, mapper, failure, contratti repository (freezed/json_serializable) |
| `flutter-riverpod` | provider, notifier, stato async, `.skeleton(mock:)`, test provider |
| `flutter-supabase` | datasource, repository, auth, storage, realtime (solo app Supabase) |
| `flutter-supabase-migrations` | migrazioni, RLS, SQL, drift (solo Supabase) |
| `flutter-theme` | token tema, colori, tipografia, component theme, light/dark |
| `flutter-layout` | vincoli, breakpoint, scrollable, overflow |
| `flutter-form` | `flutter_form_builder`, validazione, wizard |

### 4.3 NestJS

- **Verified against:** `@nestjs/core@12.3`, `typeorm@1.1`, `prisma@7.10`, `bullmq@6.5`, `jest@30.5`, `vitest@5.0`, `zod@4.6`.
- **Baseline:** NestJS 12, Express v5, ESM (Vitest) o CommonJS (Jest 30), ORM per progetto, solo backend.
- **Project choices** (unico adapter con questa sezione): ORM (TypeORM vs Prisma), validazione (DTO class-validator vs Standard Schema), test runner (Vitest vs Jest) — letti da `constitution.md` → `## Key decisions`, altrimenti rilevati dai file, altrimenti chiesti e registrati.
- **MCP extra:** `openapi` (spec da `/api-json`); `postgres`, `supabase`, `sentry` condizionali.
- **Comandi implement/beautify:** `npm run lint`, `npm run test -- --passWithNoTests`, `npm run build`; schematics `nest g resource|module|…`.
- **Test:** `npm test -- --passWithNoTests --coverage`, `npm run test:e2e`; verify runtime con `--testPathPatterns` (Jest 30) o filtro substring (Vitest).
- **PR:** lint, test, `test:e2e`, build.
- **Plan extra:** dependency ordering, Module structure map, Endpoint contract table, Data model, Sync vs async processing decision.
- **Skill** (8):

| Skill | Scopo |
| --- | --- |
| `nestjs-architecture` | moduli, DI, injection token, scope dei provider, config |
| `nestjs-error-handling` | exception filter, HTTP exception, errori async, logging |
| `nestjs-security` | guard, JWT, validazione input, header, CSRF, rate limiting |
| `nestjs-performance` | caching, lazy module, lifecycle hook, graceful shutdown |
| `nestjs-database` | entity/schema, repository, transazioni, migrazioni, N+1 (TypeORM o Prisma) |
| `nestjs-api-design` | serializzazione, interceptor, pipe, versioning, OpenAPI |
| `nestjs-testing` | TestingModule, mock, e2e Supertest |
| `nestjs-microservices` | `@MessagePattern`/`@EventPattern`, BullMQ, Terminus |

### 4.4 Next.js

- **Verified against:** `next@16.4`, `react@19.3`, `zod@4.6`, `tailwindcss@4.3`, `zustand@5.0`.
- **Baseline:** App Router + Cache Components, React 19, Zustand 5, Tailwind 4 + shadcn/ui, Zod 4, Server Actions + Route Handlers, Turbopack, ESLint CLI, Jest + RTL, Playwright.
- **MCP extra:** Next.js DevTools MCP (`next-devtools-mcp`), Playwright MCP; `shadcn`, `postgres`, `supabase`, `sentry` condizionali.
- **Comandi implement/beautify/pr:** `pnpm lint` (ESLint CLI: `next lint` rimosso in Next 16 — se lo script lo usa ancora: stop + suggerire il codemod), `pnpm test -- --passWithNoTests --watchAll=false`, `pnpm build`.
- **Test:** `pnpm test -- --passWithNoTests --watchAll=false --coverage`; verify runtime `pnpm exec playwright test --grep "[feature-name]"`.
- **Plan extra:** dependency ordering, Server/Client boundary table, Route segment map, Zustand store plan, Server Actions vs API Routes, Data model.
- **Beautify:** unico adapter con `### Beautify: web interface guidelines`.
- **Skill** (9):

| Skill | Scopo |
| --- | --- |
| `nextjs-architecture` | struttura app, route group, segment file, `proxy.ts`, boundary |
| `nextjs-server` | Server Components, `'use cache'`/`cacheLife`/`cacheTag`, invalidazione, Server Actions, Route Handlers |
| `nextjs-components` | Client Components, hook React 19, errori di hydration |
| `nextjs-state` | store Zustand, selector, `persist`, test |
| `nextjs-ui` | shadcn/ui, token Tailwind 4 (`@theme inline`), CVA, dark mode |
| `nextjs-forms` | React Hook Form + Zod 4 + shadcn `Field`, submit via Server Action |
| `nextjs-testing` | Jest + RTL, Playwright E2E, coverage |
| `nextjs-metadata` | Metadata API, OG image, `robots.ts`, `sitemap.ts` |
| `nextjs-performance` | `next/image`, `next/font`, `next/script`, bundle analysis |

### 4.5 Common (libreria condivisa)

Solo `skills/`, nessun `ADAPTER.md`/`steps/`/`templates/` (esclusa dal controllo di schema in `validate-adapters.sh`). Ogni skill deve essere nominata da almeno una `implement.md`, da una skill core o da un reference, altrimenti è "unreachable".

| Skill | Scopo | Chi la nomina |
| --- | --- | --- |
| `common-clean-code` | Clean Code / SOLID cross-stack | matrix di tutti e 4 gli adapter, `beautify.md` NestJS, `devflow-plan` |
| `common-state-patterns` | scelta dello scope di stato (Riverpod / Signal Store / Zustand) | matrix angular, flutter, nextjs |
| `common-web-interface-guidelines` | audit UI/accessibilità (Vercel Web Interface Guidelines) | matrix angular e nextjs, `beautify.md` nextjs |
| `common-caveman` | stile di risposta compresso | `references/token-economy.md` |

---

## 5. Come le skill di pipeline usano `steps/`

| Step file | Contenuto tipico | Consumo |
| --- | --- | --- |
| `setup.md` | path dei template adapter (preferiti) e fallback globale; `Setup dependencies` (`js-runtime-dependencies`, `js-dev-dependencies`, `flutter-dependencies`, …) | `devflow-setup` Step 2 legge dipendenze e template; `devflow-init` installa le dipendenze per app |
| `plan.md` | sezioni extra da aggiungere a `plan.md` del consumer + ordering delle dipendenze | `devflow-plan` |
| `implement.md` | **skill load decision matrix** (pattern path/contenuto → skill), comandi format/lint/test/build, CLI conventions, pre-handoff checklist | `devflow-implement` carica solo le skill delle righe che matchano i file del batch; `devflow-hotfix` |
| `beautify.md` | comandi (di norma gli stessi di implement), assi di review dello stack, accessibilità, trigger di profiling | `devflow-beautify` |
| `test.md` | threshold, placement, comandi, focus richiesto, `Verify (runtime)` | `devflow-test` (gap report Step 2b, Level 4a), `devflow-backprop`, `devflow-hotfix`, `devflow-state.sh lint plan` (test target) |
| `pr.md` | comandi di verifica pre-push + checklist del body PR | `devflow-pr` |

## 6. `templates/` (usati da `devflow.setup`)

`devflow-setup` risolve la directory template in quest'ordine: `@devflow/adapters/<adapter>/templates/` (preferita) → `skills/devflow-setup/templates/` (fallback globale con gli stessi 4 file). Esegue un questionario completo, poi sostituisce i placeholder `{{...}}` e scrive nel consumer `AGENTS.md`, `REGISTRY.md`, `constitution.md`, `<progetto>/docs/product.md` dentro blocchi `<!-- devflow-managed ... -->`. In monorepo i template **non** vengono forkati: `constitution.md` riceve un blocco condiviso più un blocco per app.

- `AGENTS.template.md`: regole operative brevi + elenco "quando tocchi X → leggi skill Y"; **nessun `@`-import** di skill (verrebbero caricate in ogni sessione). In `--strict` il validatore richiede il placeholder `{{mcp-baseline}}`.
- `REGISTRY.template.md`: registro compatto di pattern e convenzioni.
- `CONSTITUTION.template.md`: stack, layer, principi non negoziabili.
- `PRODUCT.template.md`: stato prodotto (opzionale; presente in tutti e 4 gli adapter).

## 7. `deprecated-apis.txt`

Formato: una riga `<extended regex><TAB><use instead>`, commenti con `#`. Righe: angular 27, flutter 18, nestjs 35, nextjs 33 (commenti inclusi).

**Chi lo legge:** soltanto `scripts/validate-adapters.sh` (sezione 9). Per ogni pattern esegue `grep -rnE` su tutti i `.md` dell'adapter; una corrispondenza è tollerata solo se la stessa riga contiene `removed|deprecated|instead|❌|never use|do not use|not supported`, altrimenti errore `banned API /pattern/ at file:line → hint`. File mancante = errore.

Non è letto a runtime da nessuna skill né hook: serve a impedire che documentazione/skill dell'adapter reintroducano API rimosse. Lo menzionano anche `CONTRIBUTING.md` (procedura di aggiornamento adapter), `ADAPTER.schema.md`, `adapters/nextjs/ADAPTER.md` e `scripts/create-adapter.sh` (che crea il file con solo l'header).

## 8. `scripts/create-adapter.sh`

Uso: `bash scripts/create-adapter.sh <adapter-name>` (nome lowercase `[a-z0-9-]+`, la directory non deve esistere).

```mermaid
flowchart TD
    A["create-adapter.sh NAME"] --> B{"NAME valido<br/>e directory assente?"}
    B -- "no" --> E1["exit 1 con errore"]
    B -- "sì" --> C["mkdir steps/, templates/, skills/NAME-architecture/"]
    C --> D["1. ADAPTER.md<br/>Verified against: NAME@0.0 (data odierna)<br/>Technology skills, MCP, Caveman, Step files"]
    D --> F["2-7. steps: setup, plan, implement,<br/>beautify, test, pr con sezioni richieste"]
    F --> G["8. templates: AGENTS (con mcp-baseline),<br/>REGISTRY, CONSTITUTION"]
    G --> H["9. deprecated-apis.txt (solo header)"]
    H --> I["10. skills/NAME-architecture/SKILL.md"]
    I --> J["Esegue validate-adapters.sh"]
```

Lo scheletro passa lo schema, ma va completato a mano: `Verified against` reale, comandi nei blocchi `bash` (generati vuoti/commentati), skill aggiuntive con righe nella decision matrix.

## 9. `scripts/check-adapter-versions.sh`

Script dev-only, mai bloccante di default. Per ogni `adapters/*/ADAPTER.md` legge la riga `**Verified against:**`, estrae data e pacchetti e confronta con l'ultima release stabile:

- `<name>@x.y` → npm (`npm view`; se `latest` è una pre-release prende l'ultima versione senza `-`, via `jq`);
- `pub:<name>@x.y` → pub.dev (`curl` + `jq`);
- `sdk:<name>@x.y` → non controllato (skipped).

Output: `✗` nuova major, `⚠` nuova minor; riepilogo `Results: N checked, M new major(s), …`. `--strict` → exit 1 se esiste una nuova major. Strumento mancante → quella sorgente è saltata.

**Chi lo chiama:** il workflow CI settimanale `.github/workflows/adapter-freshness.yml` (cron lunedì 06:00 UTC), oltre all'uso manuale indicato in `CONTRIBUTING.md`. La riga `Verified against` è a sua volta resa obbligatoria da `validate-adapters.sh`.

## 10. Stato di validazione attuale

`bash templates/devflow/scripts/validate-adapters.sh` e `--strict` → exit 0: `✓ adapters/angular`, `✓ adapters/flutter`, `✓ adapters/nestjs`, `✓ adapters/nextjs`, `✓ adapters/common (shared library: 4 skills)`, `Results: 4 ok, 0 error(s), 0 warning(s)`.

---

## Note e incongruenze rilevate

1. **Hook con comandi hardcoded, non presi dagli adapter.** `hooks/stop-format-typecheck.sh` usa `pnpm run lint` + `pnpm exec tsc --noEmit` per `angular|nestjs`, mentre `adapters/nestjs/steps/implement.md` prescrive `npm run lint`/`npm run build`. Su un progetto NestJS con npm (senza `pnpm` nel PATH) il controllo viene saltato. Inoltre l'auto-rilevamento senza `config.md` classifica qualsiasi progetto `.ts` non-Next come `angular`, NestJS compreso.
2. **`stop-debug-check.sh`** gestisce esplicitamente solo `flutter` e `angular`; `nextjs` e `nestjs` passano dal ramo generico per estensione.
3. **`pre-config-protect.sh`** ha sezioni hardcoded solo per Flutter, Angular e comuni (nessuna specifica per NestJS/Next.js).
4. **`Adapter root` nel `config.md` del consumer** vale `devflow/adapters/<adapter>/` (da `skills/devflow-setup/references/config-template.md`), ma il commento in `scripts/builders/build-claude.sh` dice che nel progetto consumer `devflow/` contiene solo `config.md` e `features/`: quel path non esiste. Le skill in realtà caricano `@devflow/adapters/...`, risolto sulla root del plugin, quindi il campo è di fatto informativo.
5. **`devflow-worktree`** cerca una "base dev port" in `ADAPTER.md`, ma nessuno dei 4 `ADAPTER.md` ne dichiara una: si usa sempre la tabella di fallback della skill.
6. **`references/adapter-resolution.md`**, sezione "Load adapter contract": c'è un bullet vuoto (`-`) residuo in fondo alla lista.
7. **`create-adapter.sh` vs adapter esistenti:**
   - la skill generata ha `disable-model-invocation: true`, nessuna delle 39 skill di adapter esistenti (35 di stack + 4 common) lo usa;
   - il `setup.md` generato dice "skill references (`@...`) only", mentre tutti gli adapter reali (e il template AGENTS generato dallo stesso script) vietano gli `@`-import;
   - non aggiorna `templates/devflow/agent.yaml`, e `run-evals.sh` (catalog drift) fallisce finché la nuova skill di adapter non viene catalogata lì;
   - non crea `PRODUCT.template.md` (opzionale per lo schema, presente in tutti gli adapter reali);
   - la riga `Verified against: <name>@0.0` verrebbe interpretata da `check-adapter-versions.sh` come pacchetto npm `<name>`.
8. **Flutter** è l'unico adapter senza `## Caveman response rules` (opzionale per lo schema) e il suo `ADAPTER.md` non elenca le skill `common-*`, che pure la sua decision matrix carica (`common-clean-code`, `common-state-patterns`).
9. **Header dello schema:** `ADAPTER.schema.md` descrive la modalità `--strict` come "checks threshold formats, non-empty code blocks, etc.", ma in `--strict` questi controlli producono solo **warning** (exit 0), non errori.
