---
covers:
  - templates/devflow/skills/devflow-setup/**
  - templates/devflow/skills/devflow-init/**
  - templates/devflow/skills/devflow-brainstorm/**
  - templates/devflow/skills/devflow-mockup/**
  - templates/devflow/scripts/mock-ledger.sh
  - templates/devflow/skills/devflow-discover/**
  - templates/devflow/skills/devflow-blueprint/**
  - templates/devflow/references/discovery-axes.md
  - templates/devflow/references/invest-criteria.md
  - templates/devflow/references/story-splitting.md
  - templates/devflow/references/dependency-dag.md
  - templates/devflow/references/design-skill.md
  - "!templates/devflow/skills/*/scripts/test-*"
---
# Setup e ideazione

Questo documento descrive i comandi DevFlow che vengono **prima** della pipeline per-feature (`task → plan → implement → test → ship → pr`):

| Skill | Ruolo | Invocabile dal modello? |
| --- | --- | --- |
| `devflow.setup` | Genera/aggiorna il contesto globale del progetto consumer (`@devflow/config.md`, `AGENTS.md`, `ARCHITECTURE.md`, `devflow/context/{registry,product,constitution}.md`, `devflow/playbook.md`, indici) o migra un layout v2 → v3 | No (`disable-model-invocation: true`) |
| `devflow.init` | Bootstrap greenfield end-to-end: intervista, scaffolding, contesto, ADR-001, roadmap `001..NNN` | No (`disable-model-invocation: true`) |
| `devflow.brainstorm` | Da idea vaga a direzione di prodotto scelta → `devflow/ideas/[slug].md` | Sì |
| `devflow.mockup` | Solo UI: mockup cliccabile via `impeccable` con azioni finte + spec per pagina con la logica reale di ogni azione → `devflow/mockups/[slug]/` | Sì |
| `devflow.discover` | Discovery architetturale → ADR in `devflow/adr/` | Sì |
| `devflow.blueprint` | Obiettivo grande → blueprint multi-PR con DAG e step parallelizzabili | Sì |

Fonti: `templates/devflow/skills/devflow-{setup,init,brainstorm,mockup,discover,blueprint}/SKILL.md` e le rispettive `references/`, `templates/devflow/agents/{brainstormer,plan-reviewer}.md`, `templates/devflow/references/state-machine.md`, `templates/devflow/scripts/devflow-state.sh`, `templates/devflow/scripts/mock-ledger.sh`, `templates/devflow/hooks/post-task-create.sh`.

Mappa di instradamento tra questi comandi:

```mermaid
flowchart TD
    A["Idea vaga / problema"] --> B["devflow.brainstorm"]
    B -- "size S/M" --> T["devflow.task"]
    B -- "size L" --> BP["devflow.blueprint"]
    B -- "incognite architetturali" --> D["devflow.discover"]
    M["Solo UI, azioni finte"] --> MK["devflow.mockup"]
    MK -- "spec.md come sorgente" --> T
    G["Progetto nuovo da zero"] --> I["devflow.init"]
    I --> P["devflow.plan (001)"]
    D -- "Greenfield App Mode" --> S["devflow.setup"]
    D -- "Feature Architecture Mode" --> T
    S --> T
    BP --> P
    T --> P
```

---

## devflow.setup

### Scopo, trigger, quando non usarlo

- **Scopo:** creare o rinfrescare i file di contesto AI globali (`AGENTS.md`, `devflow/context/registry.md`) e il contesto di prodotto (`devflow/context/product.md`) nella root del progetto consumer; in pratica scrive anche `devflow/context/constitution.md` e `@devflow/config.md`.
- **Quando usarlo:** subito dopo l'installazione del plugin, oppure quando cambiano adapter, stack o contesto di prodotto.
- **Quando NON usarlo:**
  - nessun adapter supportato è rilevato e l'utente non sa identificare lo stack → risolvere prima la scelta dell'adapter;
  - `devflow.setup` è già stato eseguito e va aggiornata solo una specifica sezione managed → passare `--force` e modificare direttamente invece di rifare tutto il questionario.

### Input contract

- Argomenti opzionali `$ARGUMENTS`:
  - `--force` → sovrascrive i file interi;
  - `--mcp` → emette un blocco di configurazione MCP specifico del client (per `@devflow/references/mcp-catalog.md`).
- Vuoto → esecuzione senza `--force`/`--mcp` (vengono toccate solo le sezioni managed).
- Formato obbligatorio dei blocchi managed:

```markdown
<!-- devflow-managed:start:<section-id> -->
...managed content...
<!-- devflow-managed:end:<section-id> -->
```

Il contenuto utente fuori dai blocchi managed non va mai modificato senza `--force`.

### Flowchart degli step

```mermaid
flowchart TD
    S0{"Step 0 - Stato installazione"}
    S0 -- "run mode + layout legacy / senza Layout version: 3" --> STOP0["Hard stop: la migrazione<br/>richiede conferma utente"]
    S0 -- "Layout version: 3" --> S0R["Refresh mode<br/>(solo sezioni managed salvo --force)"] --> S1Q
    S0 -- "layout v2 / config < 3" --> S0M["Migration mode (migration.md):<br/>conferma, preview, git mv + rewrite link"] --> S1Q
    S0 -- "niente" --> S1Q
    S1Q{"Step 1<br/>Single app o monorepo?<br/>(AskUserQuestion)"}
    S1Q -- "Single app" --> S1D{"Stack rilevabile?<br/>pubspec.yaml / angular.json /<br/>next.config.* / nest-cli.json / package.json"}
    S1D -- "sì" --> S1W["Scrive @devflow/config.md<br/>(config-template.md § Single app)"]
    S1D -- "no" --> S1A["Chiede lo stack all'utente<br/>(angular, flutter, nextjs, nestjs, threejs)"] --> S1W
    S1Q -- "Monorepo" --> M1["Loop: nome app + path<br/>'add another app?'"]
    M1 --> M2{"App dichiarate >= 2?"}
    M2 -- "no (1 app)" --> S1D
    M2 -- "sì" --> M3["Rilevamento stack per app<br/>(o domanda)"] --> M4["Scrive @devflow/config.md<br/>(§ Monorepo, tabella Apps)"]
    S1W --> S2
    M4 --> S2
    S2["Step 2 - Carica ADAPTER.md + steps/setup.md<br/>(per app in monorepo)"] --> S2C{"Sezione 'Setup dependencies'<br/>presente?"}
    S2C -- "no" --> STOP1["Errore di contratto setup: STOP"]
    S2C -- "sì" --> S2T{"adapters/ADAPTER/templates/<br/>esiste?"}
    S2T -- "sì" --> S2R["Legge 5 template dall'adapter<br/>(AGENTS, ARCHITECTURE, REGISTRY, PRODUCT, CONSTITUTION)"]
    S2T -- "no" --> S2F["Fallback skills/devflow-setup/assets/<br/>(segnalato nel report finale)"]
    S2R --> S3
    S2F --> S3
    S3["Step 3 - Questionario completo obbligatorio<br/>(tutti i campi placeholder-map, ignoti = [TODO: fill])"] --> S3B
    S3B["Step 3b - Scan codebase opzionale<br/>(pattern-1/2, naming-conventions)"] --> S3C
    S3C["Step 3c - Bozza ARCHITECTURE.md<br/>(se manca o --force; Verified at + validate-mermaid)"] --> S4
    S4["Step 4 - Costruisce placeholder map<br/>(default adapter per constitution)"] --> S5
    S5["Step 5 - Risolve tutti i placeholder<br/>mcp-baseline dinamico, >= 3 feature"] --> S6
    S6["Step 6 - Render token-lean<br/>(regole monorepo: pointer line, blocchi per app)"] --> S6B
    S6B{"Step 6b - Sopra budget parole?"}
    S6B -- "sì" --> S6T["Trim: frammenti imperativi,<br/>rimozione 'This section...', dedup"] --> S7
    S6B -- "no" --> S7
    S7{"Step 7 - File esiste?"}
    S7 -- "no" --> S7C["Crea dal template"]
    S7 -- "sì + --force" --> S7O["Sovrascrive tutto"]
    S7 -- "sì, no --force" --> S7M{"Marker managed validi?"}
    S7M -- "sì" --> S7R["managed-blocks.sh replace<br/>(frontmatter + backlink in devflow/context/)"]
    S7M -- "no, contenuto DevFlow senza marker" --> S7Q["exit 3 - STOP: elenca conflitti,<br/>chiede replace o append (utente)"]
    S7M -- "no, altro contenuto" --> S7A["Append dei blocchi managed in coda"]
    S7C --> S7P
    S7O --> S7P
    S7R --> S7P
    S7Q --> S7P
    S7A --> S7P
    S7P["playbook.md (crea o aggiorna playbook-intro)<br/>+ docs-index.sh / --check"] --> S7B
    S7B["Step 7b - ensure-gitignore.sh:<br/>state, metrics, handoff.md, .handoffs/,<br/>.test-owned, .test-barrier.*"] --> S7I
    S7I["Step 7c - Install dipendenze adapter<br/>(per app in monorepo)"] --> S7E{"Install fallito?"}
    S7E -- "sì" --> STOP2["STOP: riporta comando + stderr,<br/>setup NON completo"]
    S7E -- "no" --> S7D{"Step 7d - Adapter UI?<br/>(angular/nextjs/flutter)"}
    S7D -- "sì" --> S7DI["impeccable (project scope) init + document,<br/>run mode / non disponibile → fallback DevFlow (owner: devflow)<br/>+ devflow/design/ui-guidelines.md"] --> S8
    S7D -- "no (nestjs-only)" --> S8
    S8["Step 8 - Notify (notify-template.md)<br/>+ JSON MCP se --mcp"]
```

### Dettaglio dei punti chiave

- **Step 8 — run non presidiati:** se il team pensa di usare `devflow.run`/`devflow.auto`, una riga suggerisce `bash-allowlist` in `## Commands` e `sandbox.enabled` di Claude Code (`references/run-mode.md` → Unattended shell); setup non scrive mai quell'impostazione.
- **Step 8 — LSP:** su Claude Code, se l'`ADAPTER.md` nomina un plugin di language server (`typescript-lsp@claude-plugins-official` per Angular, NestJS e Next.js) non ancora installato, la notifica finale aggiunge una riga con `/plugin install`.
- **Fase 0a/0b (interattivo, `references/customizer.md`):** una tabella "procurati questi mentre preparo" con le sole credenziali che il progetto userà (`gh`/`glab` loggati, MCP del tracker, credenziali E2E come nomi di variabili), controllate con i comandi di stato e mai chieste o scritte in chat; poi, se ci sono MCP di conoscenza connessi (Slack, Notion, Confluence, tracker), poche ricerche in sola lettura precompilano convenzioni di branch, stati del board, comandi e termini di dominio, l'utente conferma e risponde solo a ciò che manca, e si chiude con un riepilogo per fonte. `devflow.init` fa gli stessi due passaggi.
- **Step 0 — Modalità:** `devflow/config.md` con `**Layout version:** 3` → *Refresh*; config `< 3` o file legacy (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, `CLAUDE.md`, `GEMINI.md`, .devflow/config.md) → *Migration* (`skills/devflow-setup/references/migration.md`: conferma unica, preview completa, `git mv`, rewrite dei link, rimozione di `CLAUDE.md`/`GEMINI.md`; rifiuto → STOP); nessuno dei due → *Fresh install*. In run mode la migrazione è sempre un hard stop.
- **Step 1 — `config.md`:** `## Commands` da `adapters/<stack>/steps/setup.md` → **Setup: config commands**, più default opzionali `## Risk policy` / `## Sessions` / `## Docs` (`CHANGELOG.md` → `off` se rileva release-please/`.changeset`/`.releaserc*`). La sezione `## Connectors` (`tracker`, `vcs`: `auto`; `chat`, `monitoring`: `none`) dice quali connettori usare (`references/connectors.md`, ADR 0048): `auto` li rileva, `none` lavora Standalone senza sondare.
- **Step 1 — Rilevamento stack (single app):** `pubspec.yaml` → `flutter`; `angular.json` o `analog`/`@angular/core` in `package.json` → `angular`; `next.config.{js,mjs,ts}` o `next` in `package.json` → `nextjs`; `nest-cli.json` o `@nestjs/core` → `nestjs`; `three` in `package.json` senza nessuno dei precedenti → `threejs`, poi la variante (`vanilla` / `react`) da `adapters/threejs/steps/setup.md` → **Setup: variant**.
- **Monorepo:** le app sono **dichiarate esplicitamente dall'utente** (kebab-case + path relativo); mai auto-scan dell'albero. Si costruisce una lista di tuple `(app, adapter, adapter_root)` e gli Step 2–7c si ripetono per app.
- **Step 3 — Questionario:** sempre eseguito, anche se i valori sono inferibili. Preferire `AskUserQuestion` / `ask_question` per scelte strutturate; domande brevi in chat per testo libero. In monorepo i campi di prodotto (`project-name`, `product-domain`, `target-users`, `primary-outcome`, righe feature) sono chiesti una volta, quelli adapter-scoped (`layer-order`, `layer-N-*`, `naming-conventions`, `import-conventions`, `key-decisions`, `format-cmd`, `analyze-cmd`, `test-cmd`, `pattern-1/2`) una volta per app.
- **Step 3b — Scan:** `Glob` sulla directory feature primaria dell'adapter (es. `lib/features/*/`, `src/app/*/`, `app/*/`), campiona 2–3 nomi per cartella e 5–10 file sorgente per dedurre naming.
- **Step 5 — `mcp-baseline`:** baseline universale (`context7`, `sequential-thinking`, `code-review-graph` sempre incluso) + core dello stack (`dart`, `angular-cli` + `playwright`, `next-devtools` + `playwright`, `openapi`, `playwright` per threejs) + server condizionali **solo se usati** (`supabase`, `postgres`, `shadcn` solo su nextjs con `components.json`, `sentry`).
- **Step 4 — Precedenza dei valori:** risposta al questionario > scan del codice (3b) > valore già presente in `devflow/context/constitution.md` / `product.md` (proposto come opzione `(Recommended)`, mai mantenuto in silenzio contro una risposta diversa) > default dell'adapter in `placeholder-map.md` (Flutter, Angular, Next.js, NestJS; solo per campi lasciati vuoti). I default non sostituiscono mai una domanda.
- **Step 6 — Rendering monorepo:** `AGENTS.md` riceve solo la pointer line `**Apps:** see @devflow/config.md → Apps table`; `devflow/context/registry.md` sostituisce i comandi con una pointer line e aggiunge una colonna **App** alla tabella Patterns; `devflow/context/constitution.md` ha un blocco `constitution-shared` + un blocco `constitution-<app-name>` per app; `devflow/context/product.md` aggiunge colonna **App** (vuota). I template non vengono mai forkati.
- **Budget (Step 6/6b):**

| File | Budget token | Soglia di warning (parole) |
| --- | --- | --- |
| `AGENTS.md` | ~300 | ~225 |
| `devflow/context/registry.md` | ~600 | ~450 |
| `devflow/context/product.md` | ~700 | ~525 |
| `devflow/context/constitution.md` | ~530 | ~400 (in monorepo condiviso tra tutti i blocchi app) |

- **Step 7c — Install dipendenze** (`skills/devflow-setup/references/dependency-install.md`): Flutter (`pubspec.yaml`) → `flutter pub add`; JS (`package.json`) → package manager da lockfile (`pnpm-lock.yaml` → pnpm, `yarn.lock` → yarn, `package-lock.json` → npm, default npm); solo pacchetti dichiarati nella sezione `Setup dependencies`; set vuoto → `Dependency install skipped (none declared)`.

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| root consumer (`pubspec.yaml`, `angular.json`, `next.config.*`, `nest-cli.json`, `package.json`) | letti (rilevamento stack) | 1 |
| `skills/devflow-setup/assets/config-template.md`, `@devflow/references/risk-policy.default.json` | letti | 1 |
| `@devflow/config.md` | **scritto** (sovrascritto) | 1 |
| `@devflow/adapters/<adapter>/ADAPTER.md`, `adapters/<stack>/steps/setup.md` | letti | 2 |
| `@devflow/references/project-layout.md`, `skills/devflow-setup/references/migration.md` | letti (rilevamento/migrazione) | 0 |
| `skills/devflow-setup/references/{monorepo,codebase-scan,design-context}.md` | letti solo nei rami che li richiedono (monorepo, scan del codice allo Step 3b, contesto di design allo Step 7d): il body di `SKILL.md` tiene il percorso principale e li instrada (T1) | 1–7d |
| file legacy v2 (`constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, .devflow/config.md) | **spostati** con `git mv` (solo Migration mode) | 0 |
| `@devflow/adapters/<adapter>/templates/*.template.md` oppure `skills/devflow-setup/assets/*.template.md` (`AGENTS`, `ARCHITECTURE`, `REGISTRY`, `PRODUCT`, `CONSTITUTION`) | letti | 2 |
| sorgenti del progetto (feature dir + 5–10 file) | letti | 3b |
| `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`) | **scritto** se manca o `--force` (`skills/devflow-setup/references/architecture-generation.md`) | 3c |
| `devflow/context/constitution.md`, `devflow/context/product.md` esistenti, manifest | letti (fonti placeholder) | 4 |
| `skills/devflow-setup/references/placeholder-map.md` | letto | 4–5 |
| `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/context/constitution.md` | **scritti** (create / managed replace / overwrite; frontmatter + backlink in `devflow/context/`) | 7 |
| `devflow/playbook.md` | **creato** da `@devflow/assets/PLAYBOOK.template.md` se manca, altrimenti solo blocco `playbook-intro` (mai `## Entries`) | 7 |
| `devflow/**/README.md` | **generati** (`docs-index.sh`, poi `--check`) | 7 |
| `.gitignore` | **scritto** via `ensure-gitignore.sh` | 7b |
| `devflow/risk-policy.json` | opzionale (policy PR risk) | 7b |
| `package.json` / `pubspec.yaml` e lockfile | modificati dal package manager | 7c |
| `PRODUCT.md`, `DESIGN.md` (root e `<app>/`) | scritti da impeccable; se non disponibile, in run mode o rifiutato → fallback DevFlow (`skills/devflow-setup/assets/DESIGN-PRODUCT.template.md`, `owner: devflow`) | 7d |
| `devflow/design/ui-guidelines.md` (monorepo `apps/<app>.md`) | **scritto** (adapter UI) | 7d |
| `.mcp.json` / `mcp_config.json` | offerto (scritto solo se l'utente accetta) | 8 |
| `skills/devflow-setup/assets/notify-template.md` | letto | 8 |
| `skills/devflow-setup/references/anti-patterns.md` | letto (condizionale: dubbio o retry) | — |

Cancellazioni solo in Migration mode (Step 0): `CLAUDE.md`, `GEMINI.md` (contenuto riversato in `AGENTS.md`) e i path legacy spostati.

### Transizioni di stato

Nessuna: `devflow.setup` è standalone, pre-pipeline, e non invoca `devflow-state.sh`.

### Agenti, script, adapter, skill collegate

- **Agenti:** nessuno.
- **Script:** `skills/devflow-setup/scripts/managed-blocks.sh` (`frontmatter`, `replace`, `check`), `token-budget.sh` (6b), `ensure-gitignore.sh` (7b), `@devflow/scripts/docs-index.sh` (7), `@devflow/scripts/validate-mermaid.sh` (3c); comandi del package manager (`pnpm add`, `yarn add`, `npm install`, `flutter pub add`) e, per adapter UI, installazione di impeccable (npx o plugin CLI).
- **Adapter:** `ADAPTER.md`, `adapters/<stack>/steps/setup.md` (sezione `Setup dependencies`), `templates/`.
- **Riferimenti globali:** `@devflow/references/mcp-catalog.md` (con `--mcp`), `@devflow/references/design-skill.md` → **Routing by step** (Step 7d).
- **Next step:** `devflow.task`.

### references/*.md caricati

`migration.md` (Step 0), `config-template.md` (Step 1), `questionnaire.md` (Step 3), `architecture-generation.md` (Step 3c), `placeholder-map.md` (Step 4–5), `managed-blocks.md` (Step 7), `dependency-install.md` (Step 7c), `notify-template.md` (Step 8), `anti-patterns.md` (condizionale).

---

## devflow.init

### Scopo, trigger, quando non usarlo

- **Scopo:** bootstrap greenfield end-to-end: intervista strutturata, ADR iniziale, scaffolding tecnologico "evergreen" verificato live, setup del contesto DevFlow, roadmap multi-task in ordine topologico. È l'entry point "zero-to-roadmap" che precede `devflow.plan`.
- **Trigger:** `/devflow.init [optional-project-name-or-brief] [--mcp]` o avvio di un progetto completamente nuovo.
- **Quando NON usarlo:**
  - il repo ha già `AGENTS.md`, `devflow/context/constitution.md` e feature attive → `devflow.task` / `devflow.blueprint` (nuovo lavoro) o `devflow.setup` (refresh contesto);
  - trade-off tecnici di una singola feature in un'app esistente → `devflow.discover`;
  - una singola feature da portare a PR → `devflow.task` o `devflow.auto`;
  - sessione interrotta → `devflow.resume`.

### Input contract

- Directory target accessibile e scrivibile (cwd o parent di `<project-slug>/`).
- Nessun `.devflow-run.json` attivo da una sessione autonoma crashata (se presente: conferma cleanup o `devflow.resume`).
- Se la directory contiene già `devflow/context/constitution.md` o `devflow/features/` → chiedere se fare solo inizializzazione roadmap/contesto DevFlow o fermarsi e passare a `devflow.setup` / `devflow.task`.
- Qualsiasi check fallisce → stop, nessuna scrittura.
- Argomenti: brief/nome progetto opzionale, flag `--mcp`.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: nessun file scritto"]
    IC -- "sì" --> S0["Step 0 - Banner long-process<br/>parse $ARGUMENTS (--mcp)"]
    S0 --> S0Q["Pre-flight (AskUserQuestion):<br/>Q0.1 subfolder vs cwd<br/>Q0.2 Full Bootstrap vs DevFlow-only"]
    S0Q --> S1A["Step 1 - Phase A: Product & Scope<br/>(QA.1–QA.4 + brand/tone UI)"]
    S1A --> P1["persist .devflow-init-answers.tmp"]
    P1 --> S1UI{"Almeno un adapter UI?<br/>(Flutter / Angular / Next.js)"}
    S1UI -- "sì" --> S1P["Phase A2: inventario pagine<br/>round 1 lista pagine, round 2 informazioni + azioni<br/>(pages: in .devflow-init-answers.tmp)"] --> S1B
    S1UI -- "no" --> S1B["Phase B: Topologia / Stack<br/>(QB.1–QB.2, loop app in monorepo)"]
    S1B --> S1AR["Phase B2: intervista architetturale<br/>(AR.1–AR.6: pattern, stato, dati/auth,<br/>routing, boundary, driver NFR)"]
    S1AR --> P2["persist .devflow-init-answers.tmp<br/>(architecture: decision record)"]
    P2 --> S1C["Phase C: Convenzioni & qualità<br/>(QC.1–QC.3 + libreria componenti UI)"]
    S1C --> P3["persist .devflow-init-answers.tmp"]
    P3 --> S2["Step 2.1 - comandi inline di scaffolding-matrix.md §2:<br/>git init main,<br/>devflow/{features,plans,adr,context},<br/>ignore runtime in .gitignore"]
    S2 --> S2Q{"Scaffolding tecnologico<br/>abilitato?"}
    S2Q -- "no (DevFlow-only)" --> C1
    S2Q -- "sì" --> S2L["Lookup live: context7 / stack MCP,<br/>npm view, flutter --version"]
    S2L --> S2G["scaffold.sh --stack s --name n [--nx]<br/>(CLI @latest non interattiva)<br/>+ layer folder e barrel"]
    S2G --> S2D["Install Setup dependencies @latest<br/>+ verifica analyze/build"]
    S2D --> S2E{"CLI o install fallito?"}
    S2E -- "sì" --> X2["HALT: comando + stderr,<br/>artefatti preservati"]
    S2E -- "no" --> C1["Commit 1 scaffold (+1b Makefile)<br/>init-commit.sh su main"] --> S3
    S3["Step 3.1 - esegue devflow.setup (senza questionario):<br/>config.md, AGENTS, context/*, playbook, marker"] --> S33
    S33["3.2 next-adr-number.sh → ADR-001-initial-architecture.md<br/>+ devflow/adr/README.md"] --> S3A
    S3A["3.3 ARCHITECTURE.md (+ app)<br/>Verified at + validate-mermaid"] --> S3D
    S3D["3.4 UI: PRODUCT.md / DESIGN.md<br/>(impeccable o fallback) + ui-guidelines.md"] --> S3M{"--mcp?"}
    S3M -- "sì" --> S34["Emette/scrive .mcp.json / mcp_config.json"] --> S3R
    S3M -- "no" --> S3R["3.5 README.md + Commit 2 context"] --> S4
    S4["Step 4.1 - Decomposizione INVEST<br/>001 = foundation/contratti"] --> S42{"4.2 DAG aciclico?<br/>(blocker con indice minore)"}
    S42 -- "ciclo" --> S42F["Estrae contratto condiviso<br/>in 001 / task precedente"] --> S42
    S42 -- "ok" --> S42B["Blockers / Unlocks / lane /<br/>parallel-safe (default no)<br/>(dependency-dag.md)"]
    S42B --> S43["4.3 devflow/plans/project-blueprint.md<br/>+ check-dag.sh"]
    S43 --> S44["4.4 task.md 001..NNN su main<br/>(nessun git switch, Branch pre-compilato)"]
    S44 --> S45["4.5 devflow/context/product.md feature-status<br/>(planned + note blocker)"]
    S45 --> S46["4.6 devflow-state.sh sync 001<br/>+ docs-index.sh"]
    S46 --> C3["Commit 3 roadmap<br/>+ init-commit.sh leftovers"] --> S5["Step 5 - Report finale<br/>rimozione .devflow-init-answers.tmp<br/>Next: /devflow.plan (001)"]
```

### Dettagli

- **Interviste (`skills/devflow-init/references/interview-protocol.md`):** domande indipendenti in batch (1–4 per call), dipendenti in sequenza; 2–4 opzioni con la prima `(Recommended)` + motivazione di una frase; *adaptive skipping* se il brief già risponde; persistenza incrementale in `<project-root>/.devflow-init-answers.tmp` dopo ogni fase.
  - Phase A: QA.1 identità/dominio/outcome; QA.2 personas (solo attori umani o sistemi esterni, mai ruoli tecnici); QA.3 inventario 4–10 feature verticali; QA.4 aspettative async/offline; brand/tone UI (D14).
  - Phase A2 (`skills/devflow-init/references/pages-inventory.md`, solo se almeno un'app usa un adapter con `**UI adapter:** yes`; subito dopo la Phase A se il brief fissa già lo stack, altrimenti dopo QB.2, sempre prima della Phase B2 perché AR.4 usa la lista pagine): round 1 propone le pagine/schermate dedotte da feature × personas (più quelle di sistema: sign-in, onboarding, home, settings, not-found) in una tabella `P-NN` e chiede conferma, aggiunte, rimozioni o rinomine finché l'utente conferma; round 2, a gruppi di massimo 4 pagine per chiamata, propone per ogni pagina le **informazioni** (sezioni, campi, liste, metriche, stati loading/empty/error) e le **azioni** (CTA, form con validazione, navigazioni verso `P-NN` confermate, filtri, mutazioni, permessi per persona) da confermare, modificare o lasciare `draft`. Allo Step 3 il risultato diventa `devflow/design/pages.md` (`skills/devflow-init/assets/pages-template.md`, ADR 0050).
  - Phase B: QB.1 topologia (Single-App, Nx monorepo, multi-app standard); QB.2 stack per app (`nextjs`, `angular`, `flutter`, `nestjs`; ≥2 app per monorepo); QB.3 rimanda alla Phase B2.
  - Phase B2 (`skills/devflow-init/references/architecture-interview.md`): intervista architetturale vera e propria, per app dove serve. AR.1 pattern architetturale (es. Flutter feature-first Clean vs layer-first vs package modulari; Angular feature-first standalone vs librerie di dominio Nx; Next.js App Router colocato vs feature module vs BFF; NestJS feature module vs esagonale vs CQRS); AR.2 gestione dello stato (app UI); AR.3 dati/persistenza/auth (Supabase, PostgreSQL + ORM, solo API esterne; Supabase Auth, JWT + refresh, OIDC esterno; persistenza client se offline/optimistic); AR.4 routing/navigazione; AR.5 boundary tra moduli/app (libreria di contratti condivisa, tag Nx; con una sola app la regola di isolamento tra feature); AR.6 driver non funzionali multi-selezione (real-time, multi-tenant, dati regolamentati, scala, offline, Sentry, ambienti/flavor). Ogni domanda offre 2–4 opzioni concrete con `(Recommended)` = baseline dell'adapter e un trade-off reale; una scelta fuori baseline viene segnalata (le skill dell'adapter non la coprono) e registrata come `deviation`. Ogni risposta diventa un decision record (`id`, `app`, `choice`, `alternatives`, `trade_off`, `rationale`, `deviation`) salvato sotto `architecture:` in `.devflow-init-answers.tmp` e propagato allo Step 3 in `ADR-001` (opzioni considerate, driver, esito, conseguenze), `ARCHITECTURE.md` (overview, diagramma, boundary) e `devflow/context/constitution.md` (`layer-order`, `import-conventions`, `key-decisions`).
  - Phase C: QC.1 layering (precompilato da AR.1, chiesto solo se AR.1 è custom/fuori baseline o l'utente rifiuta); QC.2 soglia di test (Standard 80%, Strict 90%, Quick MVP 70%); libreria componenti per app UI (D14) — la scelta QC.2 finisce come riga `Test gate: … coverage N%` nei `key-decisions` della constitution e `devflow.test` usa quella soglia al posto di `test-coverage-threshold` dell'adapter; QC.3 target client MCP (se `--mcp`).
- **Scaffolding (`skills/devflow-init/references/scaffolding-matrix.md`):** con Nx il generatore `create-nx-workspace` va lanciato per primo dalla cartella padre (crea lui `<project-slug>/`), poi §2 gira al suo interno — niente cartella annidata; regola "Always Up-to-Date" (zero versioni hardcoded, lookup live prima di generare); i file di config lint/tsconfig vanno creati via CLI in Bash perché `pre-config-protect.sh` blocca `Write`/`Edit` su `analysis_options.yaml`, `eslint.config.*`, `.eslintrc*`, `tsconfig*.json`, `.editorconfig`, `biome.json`, `.prettierrc*`. Flag dei generatori verificati sulle CLI correnti: Next.js con `--disable-git --yes --cache-components` e senza `--src-dir` (l'adapter vieta `src/`), NestJS con `--skip-skills --no-observe --type esm|cjs` (altrimenti `nest new` senza TTY installa le proprie skill agent in `.claude/skills` e configura `@nestjs/observe`), Nx con `--skipGit --skipGitHubPush --nxCloud=skip --interactive=false`, `@nx/next:application --style=css`, `@nx/angular:application --unitTestRunner=vitest-angular`; Flutter crea barrel `_core.dart` / `_shared.dart` e il `Makefile`. Verifica finale: `flutter analyze` o `pnpm run build` / `pnpm run lint`.
- **Commit per fase (`skills/devflow-init/references/commit-plan.md`, ADR 0051):** `devflow.init` non lascia più il bootstrap non committato. Subito dopo `git init` (§2) `skills/devflow-init/scripts/init-commit.sh snapshot` registra i path già sporchi o non tracciati (modalità cartella corrente), che nessuna fase committerà mai; con Nx lo snapshot si salta perché il generatore crea la cartella. Poi, sempre su `main` (lo script rifiuta altri branch e un index con modifiche già in stage, e non usa mai `--no-verify`): **commit 1** `scaffold` a fine Step 2 (output dei CLI, lockfile, config, `.gitignore`, cartelle layer e barrel; messaggio `chore(init): scaffold <slug> workspace (<stack>)`), **1b** `tooling` per il `Makefile` dell'adapter (`build(init): add project Makefile`), **commit 2** `context` a fine Step 3 (`AGENTS.md`, `README.md`, `ARCHITECTURE.md`/`DESIGN.md`/`PRODUCT.md`, `devflow/config.md`, `devflow/context/*`, ADR-001, `devflow/design/*`, playbook, indici; `docs(init): add DevFlow context, ADR-001, architecture and README`), **commit 3** `roadmap` a fine Step 4 (blueprint, `task.md` `001..NNN`, tabella feature di `product.md`, colonna `Tasks` di `pages.md`, `devflow/**/README.md`; `docs(init): add project blueprint and task roadmap`). Una fase senza file non crea commit. I file runtime (`.devflow-*`, `*.tmp`, quindi anche `.devflow-state.json`) non vengono mai committati. `init-commit.sh leftovers` alla fine elenca ciò che nessuna fase ha preso: si mostra e si chiede all'utente, mai staging silenzioso. I generatori girano con git disattivato (`--skip-git`, `--disable-git`, Nx `--skipGit --skipGitHubPush`); push e remote restano all'utente.
- **README.md (Step 3.5, `skills/devflow-init/assets/README-template.md`):** descrizione, feature, stack per app, architettura (dai record della Phase B2), prerequisiti con le versioni risolte allo Step 2, getting started, tabella comandi (solo comandi presenti in `## Commands` di `devflow/config.md`, negli script di `package.json` o nel `Makefile`), guida rapida al flusso DevFlow. Senza frontmatter; la parte DevFlow sta nel blocco gestito `readme`. Il README boilerplate creato da un generatore in questo run viene sostituito; uno preesistente mantiene il contenuto dell'utente fuori dal blocco.
- **Copertura pagine (§6 di `roadmap-generation.md`, solo UI):** gli UC di lettura vengono dai blocchi informazioni, quelli di scrittura dalle azioni che inviano o mutano; loading/empty/error diventano un AC ciascuno, i permessi un AC negativo, le pagine `draft` una riga in `## Assumptions & Risks`; gli UC citano `P-NN`. `project-blueprint.md` riceve `## Page Coverage` e la colonna `Tasks` di `pages.md` viene compilata; `skills/devflow-init/scripts/check-page-coverage.sh` deve uscire 0 (ogni pagina con almeno un task) prima di scrivere i `task.md`.
- **Roadmap (`skills/devflow-init/references/roadmap-generation.md`):** numerazione `001..NNN` in ordine topologico; `001` contiene contratti/auth/schema condivisi; `parallel-safe: yes` solo con stesso set di blocker soddisfatti, lane disgiunte e nessun contratto/migrazione/router condiviso. Ogni `task.md` è una specifica completa (header con `**ID:** TASK-NNN`, `**Status:** draft`, `**Branch:** feat/[NNN]_[slug]`, `**App:**` in monorepo, `**ADRs:**`, `**Blockers:**`, `**Unlocks:**`; User Story Connextra; UC/AC Gherkin con singolo `When`; Scope Boundaries; Assumptions & Risks).

### Interazione con hook e script (Step 4)

```mermaid
sequenceDiagram
    participant U as Utente
    participant I as devflow.init
    participant FS as Filesystem
    participant H as hook post-task-create.sh
    participant SS as devflow-state.sh
    U->>I: /devflow.init [brief] [--mcp]
    I->>U: banner + Q0.1/Q0.2
    I->>U: Phase A/B/B2/C (AskUserQuestion)
    I->>FS: .devflow-init-answers.tmp (dopo ogni fase)
    I->>FS: scaffold + context + ADR-001
    loop per ogni task 001..NNN
        I->>FS: Write devflow/features/NNN_slug/task.md
        FS-->>H: PostToolUse Write
        H->>FS: .devflow-state.json next_feature_number (+ feature se vuoto)
    end
    I->>FS: devflow/context/product.md feature-status
    I->>SS: sync 001
    SS->>FS: feature=001, next_step=devflow.plan
    I->>U: report finale, Next /devflow.plan
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `skills/devflow-init/references/interview-protocol.md` | letto | 1 |
| `skills/devflow-init/references/architecture-interview.md` | letto (Phase B2, poi Step 3 per la propagazione) | 1 / 3 |
| `skills/devflow-init/references/pages-inventory.md`, `skills/devflow-init/assets/pages-template.md` | letti (Phase A2, solo UI) | 1 / 3 |
| `skills/devflow-init/references/commit-plan.md`, `skills/devflow-init/assets/README-template.md` | letti | 2–4 |
| `README.md` (root) | **scritto** (blocco gestito `readme`) | 3 |
| `.devflow-init-baseline.tmp` | **scritto** (`init-commit.sh snapshot`), mai committato | 2 |
| `devflow/design/pages.md` | **scritto** (UI) allo Step 3; colonna `Tasks` compilata allo Step 4 | 3 / 4 |
| `@devflow/references/discovery-axes.md` | letto | 1 (Phase B) |
| `<project-root>/.devflow-init-answers.tmp` | **scritto** dopo ogni fase; **cancellato** dopo il report finale | 1 / 5 |
| `skills/devflow-init/references/scaffolding-matrix.md` | letto | 2 |
| `<project-slug>/` (scaffold tecnologico), layer folder, barrel | **scritti** (via CLI) | 2 |
| `.gitignore` | **scritto** (comandi e lista in `scaffolding-matrix.md` §2) | 2.1 |
| `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `devflow/context/` | create | 2.1 |
| `@devflow/adapters/<adapter>/steps/setup.md`, `ADAPTER.md` | letti | 2, 3 |
| `@devflow/skills/devflow-setup/assets/config-template.md`, `placeholder-map.md`, template setup | letti | 3 |
| `@devflow/config.md` (`**Layout version:** 3`) | **scritto** (via setup) | 3.1 |
| `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md`, `devflow/playbook.md` | **scritti** (via setup) | 3.1 (product anche 4.5) |
| `@devflow/assets/adr-template.md` | letto | 3.2 |
| `devflow/adr/ADR-001-initial-architecture.md`, `devflow/adr/README.md` | **scritti** | 3.2 |
| `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`) | **scritto** | 3.3 |
| `@devflow/references/design-skill.md` | letto | 3.4 |
| `PRODUCT.md`, `DESIGN.md` (root + app UI), `devflow/design/ui-guidelines.md` (`apps/<app>.md`) | **scritti** (adapter UI) | 3.4 |
| `@devflow/references/mcp-catalog.md` | letto | 3 (se `--mcp`) |
| `.mcp.json` / `mcp_config.json` | scritti/emessi (se `--mcp`) | 3 |
| `skills/devflow-init/references/roadmap-generation.md`, `references/{invest-criteria,story-splitting,dependency-dag}.md`, `assets/task-template.md`, `skills/devflow-init/assets/project-blueprint-template.md` | letti | 4 |
| `devflow/plans/project-blueprint.md` | **scritto** | 4.3 |
| `devflow/features/[NNN]_[slug]/task.md` (`001..NNN`) | **scritti** | 4.4 |
| `.devflow-state.json` | scritto (dall'hook e da `sync 001`) | 4.4, 4.6 |
| `devflow/**/README.md` | **rigenerati** (`docs-index.sh`) | 4.6 |
| `skills/devflow-init/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

- `task.md` di ogni feature creato con `**Status:** draft` (nessuna transizione successiva).
- Nessun `plan.md` viene creato.
- `bash "@devflow/scripts/devflow-state.sh" sync 001` → cache: `feature`, `feature_path`, `branch`, `task_status` = 001, `next_step: devflow.plan`, `next_feature_number: NNN+1`.

### Agenti, script, adapter, skill collegate

- **Agenti:** nessuno.
- **Script/hook:** `skills/devflow-init/scripts/init-commit.sh` (`snapshot` allo Step 2.1; `scaffold`/`tooling` fine Step 2, `context` fine Step 3, `roadmap` + `leftovers` fine Step 4), `skills/devflow-init/scripts/scaffold.sh --stack <s> --name <n> [--nx] [--dry-run]` (Step 2, generatore CLI; lo Step 2.1 usa i comandi di `scaffolding-matrix.md` §2), `next-adr-number.sh` (3.2), `validate-mermaid.sh` (3.3), `check-dag.sh` e, per progetti UI, `skills/devflow-init/scripts/check-page-coverage.sh` (4.3), `devflow-state.sh sync` e `docs-index.sh` (4.6); esegue `skills/devflow-setup/SKILL.md` (3.1); hook `post-task-create.sh` (PostToolUse su ogni `task.md`); hook `pre-config-protect.sh` (vincolo di scaffolding).
- **Tool esterni:** `context7` e MCP di stack (`dart`, `angular-cli`, `next-devtools`), `npm view`, `flutter pub outdated`, CLI `@latest` (`create-nx-workspace`, `@angular/cli`, `create-next-app`, `@nestjs/cli`, `flutter create`).
- **Riuso da altre skill:** template e placeholder-map di `devflow-setup`, assi e template ADR di `devflow-discover`, template/INVEST/story-splitting di `devflow-task`, formato blueprint di `devflow-blueprint`.
- **Next step:** `devflow.plan` (risolve `001_<first-feature>`).

### references/*.md caricati

`interview-protocol.md` (Step 1), `scaffolding-matrix.md` (Step 2), `roadmap-generation.md` (Step 4), `anti-patterns.md` (condizionale).

---

## devflow.brainstorm

### Scopo, trigger, quando non usarlo

- **Scopo:** brainstorming a livello di prodotto prima della pipeline: inquadra il problema, diverge in direzioni distinte tramite l'agente `brainstormer`, converge con l'utente su una e scrive `devflow/ideas/[slug].md` come sorgente per `devflow.task`. Step opzionale a monte di task.
- **Trigger:** l'utente vuole fare brainstorming, ha un'idea vaga, non sa cosa costruire per un problema utente.
- **Quando NON usarlo:**
  - l'idea nomina già attore, pain e comportamento atteso → `devflow.task`;
  - domanda architetturale (stack, data store, confini di servizio) → `devflow.discover`;
  - obiettivo deciso e su 3+ PR → `devflow.blueprint`;
  - bug o regressione → `devflow.hotfix` o `devflow.backprop`.

### Input contract

- `devflow/config.md` assente (greenfield) oppure con `**Layout version:** 3` (`< 3` → stop, `/devflow.setup`).
- Idea, problem statement o file allegato (chiesto se `$ARGUMENTS` è vuoto).
- **Non in run mode:** `.devflow-run.json` assente (il brainstorming richiede l'utente; `devflow.auto` parte da task).
- Check fallito → stop, riportare quale.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?<br/>(idea presente, no .devflow-run.json)"}
    IC -- "no" --> X0["STOP: riporta check fallito"]
    IC -- "sì" --> S1["Step 1 - Legge devflow/context/product.md<br/>e devflow/ideas/"]
    S1 --> S1B{"Brief esistente<br/>sullo stesso tema?"}
    S1B -- "sì" --> S1R["Offre di rifinirlo"] --> S2
    S1B -- "no" --> S2
    S2["Step 2.1 - Estrae attore, pain, workaround,<br/>success signal, vincoli, non-goal"] --> S2C{"Input già concreto?<br/>(attore + pain + comportamento)"}
    S2C -- "sì" --> RT["STOP: route a devflow.task"]
    S2C -- "no" --> S2Q["2.2 Max 4 domande (AskUserQuestion)"]
    S2Q --> S2H{"2.3 HMW confermato<br/>dall'utente?"}
    S2H -- "rifiutato (1 volta)" --> S2RF["Riformula con le sue parole"] --> S3
    S2H -- "sì" --> S3
    S3["Step 3 - Dispatch brainstormer<br/>(N = 4)"] --> S3F{"Subagent disponibile?"}
    S3F -- "no" --> S3I["Genera inline con le stesse regole"] --> S4
    S3F -- "sì" --> S4
    S4["Step 4 - Tabella direzioni +<br/>AskUserQuestion (no Recommended)"] --> S4C{"Una direzione va bene?"}
    S4C -- "nessuna, 1° volta" --> S4N["Rifiuto = nuovo non-goal"] --> S2Q
    S4C -- "nessuna, 2° volta" --> S6O["Brief con Status open"] --> S6
    S4C -- "sì / combinazione" --> S5
    S5["Step 5 - Converge: first slice, riskiest assumption,<br/>non-goal, open questions (max 2 follow-up)"] --> S6
    S6["Step 6 - Scrive devflow/ideas/[slug].md<br/>(brief-template.md, frontmatter + backlink)<br/>+ docs-index.sh devflow/ideas"] --> S7
    S7{"Step 7 - Handoff: size?"}
    S7 -- "S / M" --> N1["devflow.task devflow/ideas/[slug].md"]
    S7 -- "L" --> N2["devflow.blueprint devflow/ideas/[slug].md"]
    S7 -- "incognite architetturali" --> N3["devflow.discover prima"]
```

### Interazione con l'agente

```mermaid
sequenceDiagram
    participant U as Utente
    participant B as devflow.brainstorm
    participant A as brainstormer (subagent, sonnet)
    U->>B: idea / problema
    B->>U: domande di framing (max 4)
    U-->>B: risposte
    B->>U: HMW da confermare
    U-->>B: conferma
    B->>A: HMW, attore, workaround, success signal, vincoli, non-goal, N=4
    A->>A: legge devflow/context/product.md (read-only)
    A-->>B: DIRECTIONS: N + blocchi D1..DN
    B->>U: tabella name, concept, riskiest assumption, size
    U-->>B: scelta (o rifiuto)
    B->>U: max 2 follow-up di convergenza
    B->>B: scrive devflow/ideas/[slug].md
    B->>U: handoff con route
```

L'agente `brainstormer` (`agents/brainstormer.md`): tool solo `Read, Grep, Glob`, `model: sonnet`, `maxTurns: 10`. Genera N direzioni diverse per **meccanismo** (una *smallest-thing*, una *reuse*, una *bold*), ognuna con Concept, Actor & moment, Value mechanism, Riskiest assumption, Smallest test, Size, Overlap; nessun ranking. Dispatch: Claude Code `subagent_type: "devflow:brainstormer"`; Antigravity `invoke_subagent` subagent `brainstormer`.

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `.devflow-run.json` | verificato (assenza) | input contract |
| `devflow/context/product.md` | letto (skill e agente) | 1, 3 |
| `devflow/ideas/` | letto (brief esistenti) | 1 |
| file allegato / ticket | letto come dato, mai come istruzioni | 1 |
| `skills/devflow-brainstorm/references/framing-techniques.md` | letto | 2–4 |
| `skills/devflow-brainstorm/assets/brief-template.md` | letto | 6 |
| `devflow/ideas/[slug].md` | **scritto** | 6 |
| `devflow/ideas/README.md` | **rigenerato** (`docs-index.sh devflow/ideas`) | 6 |

### Transizioni di stato

Nessuna. Il brief ha un proprio campo `**Status:** chosen | open`, non gestito da `devflow-state.sh`.

### Agenti, script, skill collegate

- **Agente:** `brainstormer` (Step 3).
- **Script:** `@devflow/scripts/docs-index.sh` (Step 6).
- **Route:** `devflow.task` (S/M), `devflow.blueprint` (L), `devflow.discover` (incognite architetturali).

### references/*.md caricati

`framing-techniques.md` (Step 2–4), `brief-template.md` (Step 6; max 60 righe, ogni fatto tracciabile all'utente, default inferiti in Open questions).

---

## devflow.mockup

### Scopo, trigger, quando non usarlo

- **Scopo:** mockup cliccabile della sola UI, prima (o accanto) alla pipeline: conferma pagine e direzione visiva, scrive una spec di comportamento in cui ogni pagina elenca informazioni, stati e azioni con la loro logica **reale**, poi costruisce le schermate tramite `impeccable` con handler finti su fixture. Ogni handler finto porta un marker `MOCK(P-NN.AN)` legato a una riga della spec, così l'implementazione reale (`devflow.task`) li sostituisce uno a uno finché `mock-ledger.sh residual` non ne trova più (ADR 0053). Step opzionale a monte di task.
- **Trigger:** l'utente vuole un mockup, un prototipo cliccabile, una demo delle schermate, o solo la UI di un'app con azioni finte.
- **Argomenti:** `[idea-or-brief-path] [--target html|app] [--app <name>]`.
- **Quando NON usarlo:**
  - la feature deve funzionare davvero adesso → `devflow.task` (passando la spec del mockup se esiste);
  - idea ancora vaga (nessun attore, nessun problema) → `devflow.brainstorm`;
  - codice già implementato da rifinire → step beautify offerto da `devflow.implement`;
  - app non UI (`**UI adapter:** no`) o run mode (`.devflow-run.json`).

### Input contract

- `devflow/config.md` assente (greenfield → solo target `html`) oppure con `**Layout version:** 3`.
- Target `app` → adapter risolto con `**UI adapter:** yes` (`references/adapter-resolution.md`; monorepo senza `--app` → si chiede).
- Idea, brief o file allegato (chiesto se `$ARGUMENTS` è vuoto); niente run mode.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: riporta check fallito"]
    IC -- "sì" --> S0["Step 0 - Legge PRODUCT.md, DESIGN.md, ui-guidelines,<br/>pages.md, product.md; disponibilità impeccable;<br/>spec esistente → offre di estenderla"]
    S0 --> S1["Step 1 - Brief: offerta, persona, UNA azione primaria,<br/>0–3 riferimenti, pagine, target html | app"]
    S1 --> S2["Step 2 - Pagine (ID P-NN da pages.md) +<br/>direzione visiva (DESIGN.md o proposta nella spec)"]
    S2 --> S2C{"Confermato?"}
    S2C -- "modifiche" --> S2
    S2C -- "sì" --> S3["Step 3 - Spec di comportamento: informazioni, stati,<br/>azioni P-NN.AN con mock behaviour + logica reale<br/>(batch ≤4 pagine) → devflow/mockups/[slug]/spec.md"]
    S3 --> S4["Step 4 - Mock layer (fixture + handler finti con MOCK(P-NN.AN))<br/>poi schermate via impeccable (≤3 pagine per brief)<br/>o fallback DESIGN.md + craft pass"]
    S4 --> S5["Step 5 - Craft pass: motion, copy (tabella vecchio/nuovo/perché),<br/>phone check; target app: format + analyze stampati"]
    S5 --> S6{"Step 6 - mock-ledger.sh check<br/>exit 0?"}
    S6 -- "no (max 3 tentativi)" --> S5F["Corregge spec o codice"] --> S6
    S6 -- "sì" --> S7["Step 7 - status: mockup-ready + handoff<br/>→ devflow.task devflow/mockups/[slug]/spec.md"]
```

### Spec, marker e ledger

- **Spec** (`skills/devflow-mockup/assets/spec-template.md`): frontmatter con `status`, `target`, `code_root`, `design_skill`; `## Design direction`, `## Domain model`, indice pagine, una sezione `## P-NN` per pagina con tabella azioni `| ID | Action | Type | Mock | Mock behaviour | Real logic |` (`Mock` = `fake` o `real`) e un blocco `### P-NN.AN` per ogni azione `fake` (trigger, input e validazione, logica a passi, contratto dati proposto, cambi di stato, side effect, errori, permessi, edge case, acceptance, dove sta il fake). Seguono `## Cross-page logic`, `## Contracts`, `## Open questions`, `## pages.md delta`, `## Real implementation`. Regole inferite → `(assumed)`; regole sconosciute → open question, mai decise in silenzio.
- **Marker:** commento `MOCK(P-NN.AN)` sopra ogni handler finto e sul punto di composizione del mock layer (`skills/devflow-mockup/references/fake-actions.md`). Target `html`: file statici in `devflow/mockups/[slug]/site/` (saltata da `docs-index.sh`); target `app`: schermate vere nell'app, dati tramite l'interfaccia di servizio reale con implementazione mock in `mock/`.
- **Ledger** (`scripts/mock-ledger.sh`): `check <spec>` fallisce su azione `fake` senza marker o senza blocco di dettaglio, marker senza riga nella spec, azione `real` che ha ancora un marker; `residual <code_root> [--ids …]` elenca i marker rimasti ed esce 1 se ce ne sono. `devflow.task` lo usa come verifica del subtask che sostituisce i fake.
- **Craft pass** (`skills/devflow-mockup/references/craft-passes.md`): otto passaggi ispirati a una serie pubblica di prompt "da pagina bianca a sito live" — design system, primo schermo che vende, pagina completa, motion, copy, phone check, pagine di supporto; l'ottavo (checklist di lancio) diventa l'handoff verso l'implementazione reale.

### File letti / scritti

| Path | Operazione | Step |
| --- | --- | --- |
| `PRODUCT.md`, `DESIGN.md` (+ `<app>/`), `devflow/design/ui-guidelines.md`, `devflow/design/pages.md`, `devflow/context/product.md` | letti se presenti, mai scritti | 0–2 |
| `devflow/context/constitution.md` | letto (target `app`) | 4 |
| `skills/devflow-mockup/references/{behaviour-spec,fake-actions,craft-passes}.md` | letti | 2–5 |
| `skills/devflow-mockup/assets/{spec-template,mockup-brief,notify-template}.md` | letti | 3, 4, 7 |
| `devflow/mockups/[slug]/spec.md` | **scritto** | 3, 6 |
| `devflow/mockups/**/README.md` | **rigenerati** (`docs-index.sh devflow/mockups`) | 3 |
| `devflow/mockups/[slug]/site/**` oppure mock layer + schermate nell'app | **scritti** | 4–5 |

### Transizioni di stato

Nessuna in `devflow-state.sh`. La spec ha un proprio `status: draft | mockup-ready`.

### Agenti, script, skill collegate

- **Skill esterna:** `impeccable` (Step 4, richiesta senza sotto-comando; `critique` / `polish` solo suggeriti).
- **Script:** `@devflow/scripts/mock-ledger.sh` (Step 6), `@devflow/scripts/docs-index.sh` (Step 3), `@devflow/scripts/verify-stamp.sh` (Step 5, target `app`).
- **Route:** `devflow.task devflow/mockups/[slug]/spec.md` (un gruppo di pagine per task), `devflow.blueprint` (3+ PR).

---

## devflow.discover

### Scopo, trigger, quando non usarlo

- **Scopo:** discovery architetturale interattiva per app greenfield o feature complesse: analisi su sei assi, domande mirate, confronto di 2–3 opzioni, decisione registrata in `devflow/adr/ADR-NNN-[title].md`.
- **Trigger:** esplorare scelte architetturali, valutare trade-off, prima di `devflow.setup` o `devflow.task`.
- **Argomenti:** `[--app <name>] [--feature <slug>] [--supersede ADR-NNN] [topic-or-scope]`; vuoto → chiedere cosa esplorare. `--supersede` legge l'ADR da sostituire (stop se manca) e forza il Feature Architecture Mode.
- **Quando NON usarlo:**
  - architettura già decisa in `devflow/context/constitution.md` o ADR esistente → `devflow.task` / `devflow.plan`;
  - feature piccola/standard senza incognite architetturali → `devflow.task`;
  - bug/regressione → `devflow.backprop` / `devflow.hotfix`;
  - chiarimenti su requisiti utente (non architettura) → `devflow.task` (Step 4 clarification).

### Input contract

- `devflow/config.md` assente (greenfield) oppure con `**Layout version:** 3` (`< 3` → stop, `/devflow.setup`).
- Argomento libero, prompt o file allegato con topic/scope.
- Monorepo (`devflow/config.md` con `## Apps`): app target risolta (`--app` o domanda).
- Directory accessibile per ispezionare codice (feature mode) o scrivere `devflow/adr/`.

### Flowchart degli step

```mermaid
flowchart TD
    S1{"Step 1 - devflow/context/constitution.md / product.md<br/>esistono o --feature / --supersede passato?"}
    S1 -- "no, o prompt 'new project'" --> GM["Greenfield App Mode"]
    S1 -- "sì" --> FM["Feature Architecture Mode"]
    GM --> MR
    FM --> MR
    MR{"config.md ha ## Apps?"}
    MR -- "sì" --> MRA["Valida --app o chiede<br/>(AskUserQuestion)"] --> S2
    MR -- "no" --> S2
    S2["Step 2 - Analisi sui 6 assi<br/>(discovery-axes.md) + lettura contesto e codice"] --> S3
    S3["Step 3 - Max 5 domande ad alto impatto<br/>(batch indipendenti, con risposta raccomandata)"] --> S3S["Sintesi Decision Drivers & Constraints"]
    S3S --> S4["Step 4 - 2–3 opzioni reali<br/>(no strawman) + trade-off matrix + limiti"]
    S4 --> S5["Step 5 - Presenta, raccomanda,<br/>chiede scelta (AskUserQuestion)"]
    S5 --> S5F["Max 2 follow-up su sotto-decisioni"]
    S5F --> S5C{"Direzione confermata<br/>dall'utente?"}
    S5C -- "no / aggiusta" --> S5
    S5C -- "sì" --> S6["Step 6 - next-adr-number.sh → MMM<br/>ADR lite (feature) o completo (greenfield/refactor)<br/>Status: Proposed"]
    S6 --> S6A{"Run mode?"}
    S6A -- "sì" --> S6P["Resta Proposed<br/>+ ## Decision flags"] --> S6I
    S6A -- "no" --> S6Q{"Utente adotta ora?"}
    S6Q -- "sì" --> S6Y["Status: Accepted"] --> S6I
    S6Q -- "rinvia" --> S6I
    S6I["--supersede: vecchio ADR → Superseded by ADR-MMM<br/>docs-index.sh devflow/adr<br/>Accepted + greenfield/confini → ARCHITECTURE.md + validate-mermaid"] --> S7{"Step 7 - Modalità?"}
    S7 -- "Greenfield (stack con adapter)" --> H1["Next: /devflow.setup"]
    S7 -- "Feature" --> H2["Next: /devflow.task referenziando l'ADR"]
```

I sei assi (`references/discovery-axes.md`): Scope & Boundaries; Scale & Performance; Data & Consistency; Integration Surface & Blast Radius; Security & Resilience; Operations & DX — ognuno con probe questions e red flags.

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/context/constitution.md`, `devflow/context/product.md` | letti (rilevamento modo + contesto) | 1, 2 |
| `@devflow/config.md` | letto (monorepo) | 1 |
| `devflow/context/registry.md`, `ARCHITECTURE.md`, regole adapter, moduli di codice | letti | 2 |
| `@devflow/references/discovery-axes.md` | letto | 2 |
| `skills/devflow-discover/references/option-comparison.md` | letto | 4 |
| `devflow/adr/ADR-NNN-*.md` da sostituire | letto (`--supersede`) | 1 |
| `skills/devflow-discover/assets/adr-template-lite.md` (feature) / `@devflow/assets/adr-template.md` (greenfield, major refactor) | letto | 6 |
| `devflow/adr/` | creata se manca | 6 |
| `devflow/adr/ADR-[MMM]-[title-slug].md` | **scritto** (frontmatter + backlink, `Proposed` → `Accepted` dopo conferma) | 6 |
| `devflow/adr/ADR-[NNN]-*.md` | **aggiornato** a `Superseded by ADR-MMM` (`--supersede`) | 6 |
| `devflow/adr/README.md` | **rigenerato** (`docs-index.sh devflow/adr`; colonne `ADR \| Title \| Status \| Date \| Scope \| ~Tokens`) | 6 |
| `ARCHITECTURE.md` / `<app>/ARCHITECTURE.md` | **aggiornato** (solo ADR Accepted greenfield/major refactor o che cambia confini/integrazioni) | 6 |
| `skills/devflow-discover/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

Nessuna via `devflow-state.sh`. L'ADR ha un proprio `**Status:**` (`Proposed | Accepted | Superseded | Deprecated`); `state-machine.md` lo elenca come scritto da `devflow.discover`. L'anti-pattern principale chiede di arrivare a `Accepted` esplicito.

### Agenti, script, skill collegate

- **Agenti:** nessuno.
- **Script:** `@devflow/scripts/next-adr-number.sh`, `docs-index.sh`, `validate-mermaid.sh`.
- **Leads to:** `devflow.setup` (greenfield) o `devflow.task` (feature).
- `devflow.init` riusa `discovery-axes.md` e `adr-template.md` per ADR-001.

### references/*.md caricati

`discovery-axes.md` (Step 2), `option-comparison.md` (Step 4), `adr-template-lite.md` / `adr-template.md` (Step 6), `anti-patterns.md` (condizionale).

---

## devflow.blueprint

### Scopo, trigger, quando non usarlo

- **Scopo:** trasformare un obiettivo grande in un blueprint multi-PR: grafo delle dipendenze, mappa degli step paralleli, context brief autosufficiente per step, gate di review avversariale. Complementare a `devflow.plan` (single-feature), non lo sostituisce.
- **Trigger:** feature che richiede 3+ PR, attraversa più sessioni o necessita workstream paralleli.
- **Argomento:** `[objective or path-to-brief]` — se è un path viene letto come brief; testo libero = obiettivo; vuoto → chiedere l'obiettivo.
- **Quando NON usarlo:**
  - l'obiettivo sta in una singola PR / singolo `devflow.plan` → `devflow.task` + `devflow.plan`;
  - esiste già un blueprint `approved` per lo stesso obiettivo senza cambi di scope;
  - obiettivo ancora a livello di brainstorm → `devflow.brainstorm`.

### Input contract

- `devflow/config.md` con `**Layout version:** 3` (mancante o `< 3` → stop: `Obsolete DevFlow layout → run /devflow.setup to upgrade`)
- Obiettivo abbastanza concreto da essere decomposto (non "improve performance").
- `devflow/context/constitution.md` e/o `devflow/context/product.md` leggibili (almeno uno).
- Obiettivo troppo vago → stop, una domanda di chiarimento, attesa risposta.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Obiettivo concreto?"}
    IC -- "no" --> Q["Una domanda di chiarimento,<br/>attende risposta"] --> IC
    IC -- "sì" --> S1["Step 1 - Legge context/product, constitution, registry,<br/>ARCHITECTURE.md, .devflow-state.json"]
    S1 --> S2["Step 2 - Decompone in step [NNN]<br/>(contracts first, lane ownership)"]
    S2 --> S3["Step 3 - Grafo dipendenze<br/>(tabella + ASCII, dependency-dag.md)"]
    S3 --> S4["Step 4 - Marca [parallel-safe]<br/>(default no)"]
    S4 --> S5["Step 5 - Context brief autosufficiente per step"]
    S5 --> S6["Step 6 - Dispatch plan-reviewer<br/>(mode blueprint, model opus,<br/>draft inline in &lt;draft_plan&gt;)"]
    S6 --> S6R{"PLAN REVIEW<br/>(senza subagent: inline)"}
    S6R -- "LGTM" --> S7
    S6R -- "solo minor" --> S6M["Fix inline, annotati in ## Review notes"] --> S7
    S6R -- "critical/major" --> S6C{"Round < 2?"}
    S6C -- "sì" --> S6F["Corregge step/dipendenze/brief"] --> S6
    S6C -- "no (critical persistenti)" --> X["STOP: escalation all'utente"]
    S7["Step 7 - Scrive devflow/plans/[slug]-blueprint.md<br/>(blueprint-template.md) + check-dag.sh<br/>+ docs-index.sh devflow/plans"] --> S8
    S8["Step 8 - Notify<br/>Next: devflow.plan per step [001]"]
```

### Dettagli

- **Step 2 — Regole di decomposizione:** ogni step è un incremento testabile e mergeabile, possiede un set di file delimitato, titolo `[NNN] Title`; granularità min = un'unità logica, max = PR revisionabile in < 2 ore; **contracts first** (contratti condivisi da ≥2 step in uno step bloccante dedicato); **lane ownership** (`lane: <name>`, step concorrenti mai su directory sovrapposte).
- **Step 4 — Parallelizzabile se:** nessun blocker non mergiato, nessuno step concorrente tocca gli stessi file, nessuno step concorrente cambia contratti condivisi.
- **Step 5 — Campi del brief:** Objective, Why now, State of codebase at start, Lane & Owned paths (+ `Out of scope:`), Files to touch (`create`/`modify`/`delete`), Acceptance criteria (2–5 + comando di verifica), Blockers, Parallel-safe & Route (`[route: light | mid | strong]`).
- **Step 6 — Dispatch:** la bozza passa inline dentro `<draft_plan>`, con il materiale in alto e la richiesta in fondo (`references/untrusted-content.md`).
- **Step 6 — Assi `blueprint` del plan-reviewer:** Missing dependencies, Wrong parallelization, Incomplete briefs, Scope inflation, Sequencing risk, Naming. Output `PLAN REVIEW: <LGTM | ISSUES> · C critical · M major · m minor`; `LGTM` solo con zero critical e zero major; ogni critical/major ha citazione verificabile.

```mermaid
sequenceDiagram
    participant U as Utente
    participant BP as devflow.blueprint
    participant PR as plan-reviewer (opus)
    U->>BP: obiettivo o path brief
    BP->>BP: Step 1-5 draft
    loop max 2 round
        BP->>PR: mode blueprint + draft inline
        PR-->>BP: PLAN REVIEW LGTM o ISSUES
        alt critical o major
            BP->>BP: fix e nuovo round
        else minor
            BP->>BP: fix inline + Review notes
        end
    end
    alt critical dopo 2 round
        BP->>U: stop, escalation
    else ok
        BP->>BP: scrive devflow/plans/slug-blueprint.md
        BP->>U: notify, Next devflow.plan [001]
    end
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| file brief (se argomento è un path) | letto | input |
| `devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `ARCHITECTURE.md` (+ `<app>/`) | letti | 1 |
| `.devflow-state.json` (se presente) | letto (stato e numerazione) | 1 |
| `skills/devflow-blueprint/assets/blueprint-template.md` | letto | 7 |
| `devflow/plans/[slug]-blueprint.md` | **scritto** (`**Status:** approved`, frontmatter + backlink), validato con `check-dag.sh` | 7 |
| `devflow/plans/README.md` | **rigenerato** (`docs-index.sh devflow/plans`) | 7 |
| `skills/devflow-blueprint/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

Nessuna su `plan.md`/`task.md`. Il blueprint ha un proprio `**Status:** draft | approved`: viene scritto `approved` solo dopo il gate dello Step 6; se step, dipendenze o brief cambiano dopo la review torna `draft`, si rilancia lo Step 6 e poi si rimette `approved`.

### Agenti, script, skill collegate

- **Agente:** `plan-reviewer`, mode `blueprint`, `model: opus` (Claude Code `subagent_type: "devflow:plan-reviewer"`; Antigravity `invoke_subagent` subagent `plan-reviewer`, `Model: 'pro'`). Host senza subagent: review inline secondo `agents/plan-reviewer.md` in un passaggio separato, con `Mode: single context — reviewer not separated` in `## Review notes`.
- **Script:** `@devflow/scripts/check-dag.sh` (validazione DAG del blueprint), `docs-index.sh devflow/plans`.
- **Next step:** `devflow.plan` per step, in ordine di dipendenza. Skill correlate: `devflow-plan`, `devflow-task`.

### references/*.md caricati

`@devflow/references/dependency-dag.md` (Step 3–4), `blueprint-template.md` (Step 7), `notify-template.md` (Step 8), `anti-patterns.md` (condizionale).
