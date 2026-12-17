---
covers:
  - templates/devflow/adapters/**
  - scripts/create-adapter.sh
  - templates/devflow/scripts/validate-adapters.sh
  - templates/devflow/scripts/check-adapter-versions.sh
  - "!templates/devflow/adapters/*/scripts/test-*"
---
# 08 — Adapter di stack

Gli adapter sono il punto in cui DevFlow diventa specifico per uno stack. Le skill core (`devflow-plan`, `devflow-implement`, …) sono agnostiche: comandi di build/test, sezioni extra del piano, matrici di caricamento delle skill tecnologiche e template di progetto vivono in `templates/devflow/adapters/<adapter>/`.

Stack disponibili: `angular`, `flutter`, `nestjs`, `nextjs`, `threejs`, più la libreria condivisa `common` (solo skill, nessun contratto).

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
│   ├── ARCHITECTURE.template.md  [R]
│   ├── REGISTRY.template.md      [R]
│   ├── CONSTITUTION.template.md  [R]
│   ├── UI-GUIDELINES.template.md [O] obbligatorio se ADAPTER.md dichiara **UI adapter:** yes
│   └── PRODUCT.template.md       [O]
├── scripts/                [O] check deterministici dell'adapter (check-<adapter>.sh, check-*.sh, test-*.sh)
└── skills/<stack>-<topic>/SKILL.md   skill tecnologiche (con eventuali scripts/check-*.sh)
```

Motivazione dichiarata nello schema: invece di un `ADAPTER.md` monolitico in ogni prompt, ogni skill di pipeline carica **solo** il core `ADAPTER.md` più il proprio `steps/<step>.md` → meno token, contesto focalizzato.

### Sezioni richieste per file

| File | Sezione / chiave obbligatoria | Opzionali |
| --- | --- | --- |
| `ADAPTER.md` | riga `**Verified against:** <pkg>@<x.y>, … (YYYY-MM-DD)`; riga `**UI adapter:** yes\|no`; riga opzionale `**Language server (Claude Code, optional):**` con il plugin LSP ufficiale suggerito (`typescript-lsp@claude-plugins-official` per Angular, NestJS e Next.js; nessuno per Flutter), che `devflow.setup` propone allo Step 8 e `devflow.doctor` segnala come info; `## Technology skills`; `## MCP`; `## Step files` | `## Caveman response rules` (presente in tutti e 4 gli adapter) |
| `setup.md` | `## Setup: templates`; `## Setup: config commands` con le chiavi `format`, `lint`, `analyze`, `test`, `debug-pattern`, `protected-configs`, `dev-port` | `## Setup dependencies` (solo warning se manca) |
| `plan.md` | `## Plan: extra sections and templates`; `### … dependency ordering` | `### State plan`, `### Forms plan`, `### Data model`, `### Localization` |
| `implement.md` | `## Implement: skill load decision matrix`; `## Implement: commands and checklist`; `### Pre-handoff checklist (implement)` | `### CLI conventions`, `### Codegen` |
| `beautify.md` | `## Beautify: commands`; `### Beautify: … review axes`; `### Beautify: … accessibility …`; `### Beautify: performance profiling trigger` | `### Beautify: web interface guidelines` |
| `test.md` | `### Coverage threshold` (con `test-coverage-threshold: NN`); `### Placement`; `### Commands` | `### Required test focus`, `### Verify (runtime)` |
| `pr.md` | `## PR: verification`; `### PR body checklist` | — |

Regole sulle skill di adapter (schema §4 + `validate-adapters.sh` §9):

- ogni cartella in `skills/` deve essere nominata (tra backtick) in una riga della **skill load decision matrix** di `implement.md` — è l'**unica sorgente di trigger**; altrimenti la skill è "unreachable" e il validatore fallisce;
- ogni `@devflow/...` citato in `ADAPTER.md` deve esistere su disco;
- i template `ARCHITECTURE.template.md` (sempre) e `UI-GUIDELINES.template.md` (solo se `ADAPTER.md` dichiara `**UI adapter:** yes`: oggi `angular`, `flutter`, `nextjs`, `threejs`; `nestjs` dichiara `no`) sono controllati come obbligatori da `validate-adapters.sh`. La riga `**UI adapter:**` è l'unica fonte di verità su quali adapter sono UI: la leggono il validatore e lo schema, e `devflow-setup` (Step 7d, contesto di design) deve fare lo stesso;
- `--strict` aggiunge solo **warning** (exit code invariato): soglia numerica `test-coverage-threshold: NN`, placeholder `{{mcp-baseline}}` in `AGENTS.template.md`, nessun blocco `bash` vuoto negli step file. Lo schema lo descrive così;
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

### Comandi dell'adapter nel `config.md` del consumer (ADR 0024)

`devflow.setup` copia i valori di `adapters/<adapter>/steps/setup.md` → `## Setup: config commands` nella tabella `## Commands` di `devflow/config.md` (in monorepo una sezione `### <app>` per app). Hook e script leggono **questa tabella** con `df_config_cmd` (`hooks/lib/payload.sh`) o `devflow-state.sh config-cmd`; chiave mancante o placeholder (`—`) = controllo saltato.

| Chiave | angular | flutter | nestjs | nextjs | threejs | Consumatore |
| --- | --- | --- | --- | --- | --- | --- |
| `format` | — | `dart format {files:*.dart}` | — | — | — | `stop-format-typecheck.sh` |
| `lint` | `pnpm run lint` | — | `npm run lint` | `pnpm lint` | `pnpm lint` | `stop-format-typecheck.sh` |
| `analyze` | `pnpm exec tsc --noEmit` | `dart analyze` | `npx tsc --noEmit` | `pnpm exec tsc --noEmit` | `pnpm exec tsc -b` | `stop-format-typecheck.sh` |
| `test` | `pnpm run test -- --watch=false` | `flutter test` | `npm test -- --passWithNoTests` | `pnpm test -- --passWithNoTests --watchAll=false` | `pnpm exec vitest run --passWithNoTests` | skill |
| `debug-pattern` | `console\.log\(:*.ts` | `print\(:*.dart` | `console\.log\(:*.ts` | `console\.log\(:*.ts,*.tsx` | `console\.log\(:*.ts,*.tsx` | `stop-debug-check.sh` |
| `protected-configs` | `eslint.config.*, .eslintrc*, tsconfig*.json` | `analysis_options.yaml` | come angular | come angular | `eslint.config.*, tsconfig*.json, vite.config.*` | `pre-config-protect.sh` |
| `dev-port` | `4200` | `8080` | `3000` | `3000` | `5173` | `devflow-worktree` (`skills/devflow-worktree/scripts/worktree.sh`) |

### Risoluzione "parallela" negli hook e negli script

Alcuni componenti non leggono il reference ma rifanno il parsing di `config.md` in bash:

| Componente | Cosa fa con l'adapter |
| --- | --- |
| `hooks/stop-format-typecheck.sh` | in monorepo raggruppa i file cambiati per `Path` di `## Apps`; per ogni gruppo esegue `format`/`lint`/`analyze` della tabella `## Commands` (per app) nella cartella dell'app. Nessun comando hardcoded, nessun auto-rilevamento dell'adapter |
| `hooks/stop-debug-check.sh` | cerca i pattern di `debug-pattern` (per app) nei file modificati |
| `hooks/metrics-collect.sh` | registra `adapter` nella telemetria |
| `hooks/post-bash-output-filter.sh` | riconosce le classi di comando degli adapter (flutter/dart, pnpm/npm/yarn/ng) |
| `hooks/pre-config-protect.sh` | config comuni hardcoded (`.editorconfig`, `biome.json`, `prettier.config.js`, `.prettierrc*`) + glob di `protected-configs` (per app) |
| `scripts/devflow-state.sh lint plan [--adapter A]` | risolve l'adapter (`## Apps` + `**App:**` o `**Adapter:**`) e ricava i **test target** dai blocchi `bash` di `adapters/<adapter>/steps/test.md` (più le parole chiave playwright/maestro/vitest/jest): ogni slice del piano deve nominarne uno |

---

## 3. Quale skill core consuma quale parte dell'adapter

Ricavato con grep sui riferimenti in `templates/devflow/skills`, `agents`, `references`.

| Skill / componente | `ADAPTER.md` | `steps/` | `templates/` | skill di adapter |
| --- | --- | --- | --- | --- |
| `devflow-setup` | sì (MCP baseline, comandi) | `setup.md` (template, `Setup: config commands`, `Setup dependencies`) | tutti (fallback: `skills/devflow-setup/assets/`) | — |
| `devflow-init` | sì | `setup.md` (installazione dipendenze per app) | via setup | — |
| `devflow-plan` | sì (Technology skills per tipo di feature) | `plan.md` | — | `common-clean-code` citata direttamente |
| `devflow-implement` | sì | `implement.md` (decision matrix + comandi + checklist) | — | caricate per riga della matrix |
| `devflow-beautify` | sì | `beautify.md` | — | `common-web-interface-guidelines` (UI) |
| `devflow-test` | sì | `test.md` (threshold, placement, commands, `Verify (runtime)` per Level 4) | — | `*-testing` via matrix |
| `devflow-backprop` | — | `test.md` (convenzioni test) | — | — |
| `devflow-hotfix` | — | `implement.md` + `test.md` | — | — |
| `devflow-pr` | sì | `pr.md` | — | — |
| `devflow-run`, `devflow-worktree` | sì (worktree: `dev-port` da `config.md` `## Commands`, con fallback alla porta base dell'adapter) | — | — | — |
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

Tutti dichiarano `test-coverage-threshold: 80` e baseline MCP `context7`, `sequential-thinking`, `code-review-graph`. Versioni verificate il 2026-12-16.

### 4.1 Angular

- **Verified against:** `@angular/core@22.3`, `@angular/cli@22.3`, `@angular/aria@22.3`, `@angular/ssr@22.3`, `@ngrx/signals@22.0`, `tailwindcss@4.3`, `vitest@5.1`, `@playwright/test@1.66`.
- **Baseline:** standalone + signals-first + zoneless, NgRx Signal Store (no `@ngrx/store`), animazioni CSS native, Vitest, pnpm; `HttpClient.query()` (verbo HTTP `QUERY`, 22.3+) per letture con filtri nel body, solo se server, proxy e CORS lo accettano.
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

- **Verified against:** `sdk:flutter@3.50`, `sdk:dart@3.14`, `pub:flutter_riverpod@3.5`, `pub:hooks_riverpod@3.5`, `pub:riverpod_generator@4.0`, `pub:riverpod_lint@3.2`, `pub:freezed@4.0`, `pub:build_runner@2.17`, `pub:material_ui@1.14`.
- **Baseline:** Riverpod 3 codegen + hooks, freezed 4, slang, skeletonizer, Material 3 tramite il pacchetto `material_ui` (Flutter 3.50 ha deprecato `package:flutter/material.dart` e `cupertino.dart`: le import vanno su `material_ui` / `cupertino_ui`, la migrazione è `dart fix --apply --code=migrate_design_widgets`), Supabase opzionale.
- **MCP extra:** `dart` (`dart mcp-server`, richiesto); `supabase`, `sentry` condizionali.
- **Comandi implement/beautify:** `dart format .`, `flutter analyze`; codegen `dart run build_runner build` solo con annotazioni (`--delete-conflicting-outputs` è ignorato da build_runner 2.7 ed è in `deprecated-apis.txt`; `--only-check` verifica in CI che l'output generato sia aggiornato) (`@freezed`, `@riverpod`, …); i18n `dart run slang`. Regole obbligatorie sui barrel file: uno per cartella con sorgenti Dart, nominato `_[nome_cartella].dart` (`_core.dart`, `_domain.dart`, `_data.dart`, `_providers.dart`, `_pages.dart`, `_widgets.dart`), mai `index.dart`; import tra cartelle diverse tramite il barrel più vicino, import nella stessa cartella diretti.
- **Makefile di progetto:** `templates/Makefile.template`, generato da `scripts/render-makefile.sh --project-name <nome> [--with supabase] --out <app>/Makefile` durante lo scaffolding di `devflow.init` (su progetti esistenti si lancia a mano lo stesso comando). Target `help` (default), `setup`, `get`, `upgrade`, `gen`, `watch`, `gen-check`, `i18n`, `format`, `format-check`, `fix`, `analyze`, `lint`, `test`, `coverage`, `integration`, `check`, `clean`, `run`, `build-apk`, `build-appbundle`, `build-ios`, `build-ipa`, `build-web`; con `--with supabase` anche `supabase-start|stop|status|reset|push|migration`. Variabili `DEVICE`, `FLAVOR`, `TARGET`, `ENV_FILE`, `COVERAGE_DIR`. Non sovrascrive mai un `Makefile` esistente (exit 1) se non con `--force`.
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

- **Verified against:** `@nestjs/core@12.7`, `typeorm@1.1`, `prisma@7.10`, `bullmq@6.7`, `jest@30.5`, `vitest@5.1`, `zod@4.6`.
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

- **Verified against:** `next@16.5`, `react@19.3`, `zod@4.6`, `tailwindcss@4.3`, `zustand@5.1`.
- **Baseline:** App Router + Cache Components con `partialPrefetching` esplicito (16.5 avvisa se manca), `prefetch="navigation"` di `next/link` solo sui link molto probabili, React 19, Zustand 5, Tailwind 4 + shadcn/ui, Zod 4, Server Actions + Route Handlers, Turbopack, ESLint CLI, Jest + RTL, Playwright.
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

### 4.5 three.js

- **Verified against:** `three@0.187`, `@types/three@0.187`, `vite@8.4`, `typescript@7.0`, `vitest@5.1`, `@playwright/test@1.66`, `zustand@5.1`, `@react-three/fiber@9.8`, `@react-three/drei@10.7`, `@react-three/rapier@2.2`, `@dimforge/rapier3d-compat@0.21`.
- **Ambito:** app three.js standalone su Vite. Un progetto three.js dentro Next.js o Angular resta sul suo adapter, che carica `common-threejs` dalla propria matrice. Rilevamento (`devflow-setup`, `doctor.sh`): `three` in `package.json` e nessuno degli altri stack.
- **Varianti:** `vanilla` (TypeScript, una classe `App` proprietaria di renderer e loop) o `react` (React Three Fiber 9 + drei). `devflow-setup` la rileva (`@react-three/fiber` in `package.json`) o la chiede, e la scrive come `**Variant:**` in `devflow/context/constitution.md`; `devflow.init` la passa a `scaffold.sh --stack threejs --variant <vanilla|react>` (`create-vite` `vanilla-ts` / `react-ts`).
- **Baseline:** WebGLRenderer di default (WebGPURenderer + TSL solo con decisione nel piano), Zustand per lo stato condiviso scena/overlay, asset glTF compressi, Rapier solo quando serve, Vitest + Playwright con screenshot del canvas. `three` e `@types/three` fissati alla stessa versione esatta.
- **MCP extra:** Playwright MCP (screenshot del canvas, console, `renderer.info`); `sentry` condizionale. Sculta e altri generatori di asset restano scelte di progetto (`templates/devflow/adapters/common/skills/common-threejs/references/assets.md`).
- **Comandi implement/beautify/pr:** `pnpm lint`, `pnpm exec tsc -b`, `pnpm exec vitest run --passWithNoTests`, `pnpm build`, `check-threejs.sh`.
- **Test:** soglia coverage 70 su state, systems, physics e matematica pura; verify runtime `pnpm exec playwright test --grep "[feature-name]"` con screenshot e confronto di `renderer.info` col budget del piano.
- **Plan extra:** dependency ordering, Renderer decision, Scene plan, Asset list, Frame budget, State plan, Interaction plan, Physics plan.
- **Beautify:** assi di review three.js, web interface guidelines sull'overlay DOM, accessibilità del canvas (`role="img"`, alternativa DOM a ogni interazione 3D, `prefers-reduced-motion`).
- **Skill** (4, più `common-threejs` per ogni file di scena):

| Skill | Scopo |
| --- | --- |
| `threejs-architecture` | layout per variante, App proprietaria di renderer e loop, separazione scena/stato/UI, system, manifest degli asset, overlay |
| `threejs-shaders` | `ShaderMaterial` su WebGL, NodeMaterial TSL e `RenderPipeline` su WebGPU, uniform, precompilazione |
| `threejs-animation` | clip glTF (`AnimationMixer`, `useAnimations`), moto procedurale, controlli camera, input, raycasting |
| `threejs-physics` | Rapier: timestep fisso, worker o main thread, collider da mesh di collisione, sincronizzazione, test deterministici |

### 4.6 Common (libreria condivisa)

Solo `skills/`, nessun `ADAPTER.md`/`steps/`/`templates/` (esclusa dal controllo di schema in `validate-adapters.sh`). Ogni skill deve essere nominata da almeno una `implement.md`, da una skill core o da un reference, altrimenti è "unreachable".

| Skill | Scopo | Chi la nomina |
| --- | --- | --- |
| `common-clean-code` | Clean Code / SOLID cross-stack | matrix di tutti e 5 gli adapter, `beautify.md` NestJS, `devflow-plan` |
| `common-state-patterns` | scelta dello scope di stato (Riverpod / Signal Store / Zustand) | matrix angular, flutter, nextjs, threejs |
| `common-web-interface-guidelines` | audit UI/accessibilità (Vercel Web Interface Guidelines) | matrix angular, nextjs e threejs, `beautify.md` nextjs e threejs |
| `common-caveman` | stile di risposta compresso | `references/token-economy.md` |
| `common-threejs` | scene three.js / React Three Fiber: renderer, lifecycle, asset glTF, performance, verifica visiva; `scan-threejs.sh` | matrix angular, nextjs e threejs, skill dell'adapter threejs |

### 4.7 Script deterministici (`adapters/<stack>/scripts/`)

Ogni adapter ha una cartella `scripts/`, opzionale per lo schema (`ADAPTER.schema.md` §5, quindi non richiesta da `validate-adapters.sh`), con check deterministici e i relativi test a fixture:

| Adapter | Script | Scopo |
| --- | --- | --- |
| angular | `check-angular.sh`, `check-boundaries.sh` | wrapper di tutti i check dell'adapter (`--rule <skill>`, `--warn`); confini architetturali e divieto di `@ngrx/store` |
| flutter | `check-flutter.sh`, `codegen.sh`, `render-makefile.sh` | wrapper dei check; `build_runner` (`--watch`, `--check` = `--only-check`); generazione del `Makefile` di progetto |
| nestjs | `check-nestjs.sh` | wrapper dei check |
| nextjs | `check-nextjs.sh`, `check-boundaries.sh` | wrapper dei check; posizione dei confini server/client dell'App Router |
| threejs | `check-threejs.sh`, `check-layers.sh` | wrapper (`scan-threejs.sh` di `common-threejs` + layer); direzione degli import tra `state/`, `ui/`, `scene/` |
| common | `check-hardcoded-styles.sh` | colori e tipografia hardcoded fuori dai token di tema (angular, flutter, nextjs) |

Exit code comune: 0 pulito (o `--warn`), 1 violazioni, 2 errore d'uso. Molte skill di adapter hanno anche `scripts/check-*.sh` propri (es. `check-riverpod.sh`, `check-aria.sh`), citati nel loro `SKILL.md`. I test `test-*.sh` di `adapters/*/scripts/` e `adapters/*/skills/*/scripts/` girano in `run-hook-tests.sh` e vengono rimossi dal build.

---

## 5. Come le skill di pipeline usano `steps/`

| Step file | Contenuto tipico | Consumo |
| --- | --- | --- |
| `setup.md` | path dei template adapter (preferiti) e fallback globale; `Setup: config commands` (valori di default per `## Commands` di `config.md`); `Setup dependencies` (`js-runtime-dependencies`, `js-dev-dependencies`, `flutter-dependencies`, …) | `devflow-setup` Step 2 legge dipendenze, template e comandi; `devflow-init` installa le dipendenze per app |
| `plan.md` | sezioni extra da aggiungere a `plan.md` del consumer + ordering delle dipendenze | `devflow-plan` |
| `implement.md` | **skill load decision matrix** (pattern path/contenuto → skill), comandi format/lint/test/build, CLI conventions, pre-handoff checklist | `devflow-implement` carica solo le skill delle righe che matchano i file del batch; `devflow-hotfix` |
| `beautify.md` | comandi (di norma gli stessi di implement), assi di review dello stack, accessibilità, trigger di profiling | `devflow-beautify` |
| `test.md` | threshold, placement, comandi, focus richiesto, `Verify (runtime)` | `devflow-test` (gap report Step 2b, Level 4a), `devflow-backprop`, `devflow-hotfix`, `devflow-state.sh lint plan` (test target) |
| `pr.md` | comandi di verifica pre-push + checklist del body PR | `devflow-pr` |

## 6. `templates/` (usati da `devflow.setup`)

`devflow-setup` risolve la directory template in quest'ordine: `@devflow/adapters/<adapter>/templates/` (preferita) → `skills/devflow-setup/assets/` (fallback globale con gli stessi template, più `config-template.md`, `DESIGN*.template.md` e altri asset). Esegue un questionario completo, poi sostituisce i placeholder `{{...}}` e scrive nel consumer, dentro blocchi `<!-- devflow-managed:start:<id> -->`: `AGENTS.md` (root), `ARCHITECTURE.md` (più `<app>/ARCHITECTURE.md` in monorepo), `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md` e, per gli adapter UI, `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`). In monorepo i template **non** vengono forkati: `devflow/context/constitution.md` riceve un blocco condiviso più un blocco per app.

- `AGENTS.template.md`: regole operative brevi + elenco "quando tocchi X → leggi skill Y"; **nessun `@`-import** di skill (verrebbero caricate in ogni sessione). In `--strict` il validatore richiede il placeholder `{{mcp-baseline}}`.
- `ARCHITECTURE.template.md` (obbligatorio): panoramica dell'architettura con diagramma Mermaid dei componenti (al massimo ~20 nodi) e confini; il risultato riporta `**Verified at:** <sha>` e viene validato con `scripts/validate-mermaid.sh`.
- `REGISTRY.template.md`: registro compatto di pattern e convenzioni.
- `CONSTITUTION.template.md`: stack, layer, principi non negoziabili.
- `UI-GUIDELINES.template.md` (obbligatorio con `**UI adapter:** yes`: `angular`, `flutter`, `nextjs`, `threejs`; assente in `nestjs`): mappatura token → codice, libreria condivisa, stati, accessibilità.
- `PRODUCT.template.md`: stato prodotto (opzionale; presente in tutti e 4 gli adapter).

## 7. `deprecated-apis.txt`

Formato: una riga `<extended regex><TAB><use instead>`, commenti con `#`. Righe: angular 27, flutter 18, nestjs 35, nextjs 33, threejs 13 (commenti inclusi).

**Chi lo legge:** soltanto `scripts/validate-adapters.sh` (sezione 9). Per ogni pattern esegue `grep -rnE` su tutti i `.md` dell'adapter; una corrispondenza è tollerata solo se la stessa riga contiene `removed|deprecated|instead|❌|never use|do not use|not supported`, altrimenti errore `banned API /pattern/ at file:line → hint`. File mancante = errore.

Non è letto a runtime da nessuna skill né hook: serve a impedire che documentazione/skill dell'adapter reintroducano API rimosse. Lo menzionano anche `CONTRIBUTING.md` (procedura di aggiornamento adapter), `ADAPTER.schema.md`, `adapters/nextjs/ADAPTER.md` e `scripts/create-adapter.sh` (che crea il file con solo l'header).

## 8. `scripts/create-adapter.sh`

Uso: `bash scripts/create-adapter.sh <adapter-name> [--ui]` (nome lowercase `[a-z0-9-]+`, la directory non deve esistere; `--ui` per un adapter UI).

```mermaid
flowchart TD
    A["create-adapter.sh NAME"] --> B{"NAME valido<br/>e directory assente?"}
    B -- "no" --> E1["exit 1 con errore"]
    B -- "sì" --> C["mkdir steps/, templates/, skills/NAME-architecture/"]
    C --> D["1. ADAPTER.md<br/>Verified against: sdk:NAME@0.0 (data odierna)<br/>UI adapter: yes/no, Technology skills,<br/>MCP, Caveman, Step files"]
    D --> F["2-7. steps: setup (con Setup: config commands),<br/>plan, implement, beautify, test, pr"]
    F --> G["8. templates: AGENTS (con mcp-baseline),<br/>ARCHITECTURE, REGISTRY, PRODUCT, CONSTITUTION,<br/>UI-GUIDELINES solo con --ui"]
    G --> H["9. deprecated-apis.txt (solo header)"]
    H --> I["10. skills/NAME-architecture/<br/>SKILL.md, references/, scripts/check-boundaries.sh"]
    I --> Y["11. voce dell'adapter in agent.yaml<br/>(se manca)"]
    Y --> J["Esegue validate-adapters.sh"]
```

Lo scheletro passa lo schema (incluse `## Setup: config commands`, con tutte le chiavi a `—` tranne `dev-port: 3000`, `ARCHITECTURE.template.md` e, con `--ui`, `**UI adapter:** yes` + `UI-GUIDELINES.template.md`), ma va completato a mano: `Verified against` reale (il placeholder `sdk:<name>@0.0` non viene controllato da `check-adapter-versions.sh`), comandi nei blocchi `bash` (generati vuoti/commentati) e in `## Setup: config commands`, skill aggiuntive con righe nella decision matrix. Il `setup.md` generato descrive `AGENTS.template.md` come gli adapter reali: puntatori "quando tocchi X → leggi skill Y", nessun `@`-import. La cartella `scripts/` dell'adapter (opzionale) non viene generata.

## 9. `scripts/check-adapter-versions.sh`

Script dev-only, mai bloccante di default. Per ogni `adapters/*/ADAPTER.md` legge la riga `**Verified against:**`, estrae data e pacchetti e confronta con l'ultima release stabile:

- `<name>@x.y` → npm (`npm view`; se `latest` è una pre-release prende l'ultima versione senza `-`, via `jq`);
- `pub:<name>@x.y` → pub.dev (`curl` + `jq`);
- `sdk:<name>@x.y` → non controllato (skipped).

Output: `✗` nuova major, `⚠` nuova minor; riepilogo `Results: N checked, M new major(s), …`. `--strict` → exit 1 se esiste una nuova major. Strumento mancante → quella sorgente è saltata.

**Chi lo chiama:** il workflow CI settimanale `.github/workflows/adapter-freshness.yml` (cron lunedì 06:00 UTC), oltre all'uso manuale indicato in `CONTRIBUTING.md`. La riga `Verified against` è a sua volta resa obbligatoria da `validate-adapters.sh`.

## 10. Come verificare gli adapter

```bash
bash templates/devflow/scripts/validate-adapters.sh           # contratto: errori → exit 1
bash templates/devflow/scripts/validate-adapters.sh --strict  # aggiunge warning di stile
```

L'output elenca una riga `✓`/`✗` per adapter (`angular`, `flutter`, `nestjs`, `nextjs`, `threejs`), una riga per la libreria `common` e il riepilogo `Results: N ok, E error(s), W warning(s)`. Lo stesso controllo gira in CI (`build-verify.yml`, job `quality-gates`, con `--strict`); i test a fixture degli script di adapter girano in `run-hook-tests.sh`.
