# Setup e ideazione

Questo documento descrive i comandi DevFlow che vengono **prima** della pipeline per-feature (`task → plan → implement → test → ship → pr`):

| Skill | Ruolo | Invocabile dal modello? |
| --- | --- | --- |
| `devflow.setup` | Genera/aggiorna il contesto globale del progetto consumer (`@devflow/config.md`, `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/context/constitution.md`) | No (`disable-model-invocation: true`) |
| `devflow.init` | Bootstrap greenfield end-to-end: intervista, scaffolding, contesto, ADR-001, roadmap `001..NNN` | No (`disable-model-invocation: true`) |
| `devflow.brainstorm` | Da idea vaga a direzione di prodotto scelta → `devflow/ideas/[slug].md` | Sì |
| `devflow.discover` | Discovery architetturale → ADR in `devflow/adr/` | Sì |
| `devflow.blueprint` | Obiettivo grande → blueprint multi-PR con DAG e step parallelizzabili | Sì |

Fonti: `templates/devflow/skills/devflow-{setup,init,brainstorm,discover,blueprint}/SKILL.md` e le rispettive `references/`, `templates/devflow/agents/{brainstormer,plan-reviewer}.md`, `templates/devflow/references/state-machine.md`, `templates/devflow/scripts/devflow-state.sh`, `templates/devflow/hooks/post-task-create.sh`.

Mappa di instradamento tra questi comandi:

```mermaid
flowchart TD
    A["Idea vaga / problema"] --> B["devflow.brainstorm"]
    B -- "size S/M" --> T["devflow.task"]
    B -- "size L" --> BP["devflow.blueprint"]
    B -- "incognite architetturali" --> D["devflow.discover"]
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
    S1Q{"Step 1<br/>Single app o monorepo?<br/>(AskUserQuestion)"}
    S1Q -- "Single app" --> S1D{"Stack rilevabile?<br/>pubspec.yaml / angular.json /<br/>next.config.* / nest-cli.json / package.json"}
    S1D -- "sì" --> S1W["Scrive @devflow/config.md<br/>(config-template.md § Single app)"]
    S1D -- "no" --> S1A["Chiede lo stack all'utente<br/>(angular, flutter, nextjs, nestjs)"] --> S1W
    S1Q -- "Monorepo" --> M1["Loop: nome app + path<br/>'add another app?'"]
    M1 --> M2{"App dichiarate >= 2?"}
    M2 -- "no (1 app)" --> S1D
    M2 -- "sì" --> M3["Rilevamento stack per app<br/>(o domanda)"] --> M4["Scrive @devflow/config.md<br/>(§ Monorepo, tabella Apps)"]
    S1W --> S2
    M4 --> S2
    S2["Step 2 - Carica ADAPTER.md + steps/setup.md<br/>(per app in monorepo)"] --> S2C{"Sezione 'Setup dependencies'<br/>presente?"}
    S2C -- "no" --> STOP1["Errore di contratto setup: STOP"]
    S2C -- "sì" --> S2T{"adapters/ADAPTER/templates/<br/>esiste?"}
    S2T -- "sì" --> S2R["Legge 4 template dall'adapter"]
    S2T -- "no" --> S2F["Fallback skills/devflow-setup/templates/<br/>(segnalato nel report finale)"]
    S2R --> S3
    S2F --> S3
    S3["Step 3 - Questionario completo obbligatorio<br/>(tutti i campi placeholder-map, ignoti = [TODO: fill])"] --> S3B
    S3B["Step 3b - Scan codebase opzionale<br/>(pattern-1/2, naming-conventions)"] --> S4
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
    S7M -- "sì" --> S7R["Sostituisce solo le sezioni managed"]
    S7M -- "no, contenuto DevFlow senza marker" --> S7Q["STOP: elenca conflitti,<br/>chiede replace o append (utente)"]
    S7M -- "no, altro contenuto" --> S7A["Append dei blocchi managed in coda"]
    S7C --> S7B
    S7O --> S7B
    S7R --> S7B
    S7Q --> S7B
    S7A --> S7B
    S7B["Step 7b - .gitignore:<br/>.devflow-state.json, .devflow-metrics/"] --> S7I
    S7I["Step 7c - Install dipendenze adapter<br/>(per app in monorepo)"] --> S7E{"Install fallito?"}
    S7E -- "sì" --> STOP2["STOP: riporta comando + stderr,<br/>setup NON completo"]
    S7E -- "no" --> S7D{"Step 7d - Adapter UI?<br/>(angular/nextjs/flutter, non run mode)"}
    S7D -- "sì" --> S7DI["Installa impeccable (project scope),<br/>PRODUCT.md / DESIGN.md mancanti →<br/>offre /impeccable init + document"] --> S8
    S7D -- "no (nestjs-only o run mode)" --> S8
    S8["Step 8 - Notify (notify-template.md)<br/>+ JSON MCP se --mcp"]
```

### Dettaglio dei punti chiave

- **Step 1 — Rilevamento stack (single app):** `pubspec.yaml` → `flutter`; `angular.json` o `analog`/`@angular/core` in `package.json` → `angular`; `next.config.{js,mjs,ts}` o `next` in `package.json` → `nextjs`; `nest-cli.json` o `@nestjs/core` → `nestjs`.
- **Monorepo:** le app sono **dichiarate esplicitamente dall'utente** (kebab-case + path relativo); mai auto-scan dell'albero. Si costruisce una lista di tuple `(app, adapter, adapter_root)` e gli Step 2–7c si ripetono per app.
- **Step 3 — Questionario:** sempre eseguito, anche se i valori sono inferibili. Preferire `AskUserQuestion` / `ask_question` per scelte strutturate; domande brevi in chat per testo libero. In monorepo i campi di prodotto (`project-name`, `product-domain`, `target-users`, `primary-outcome`, righe feature) sono chiesti una volta, quelli adapter-scoped (`layer-order`, `layer-N-*`, `naming-conventions`, `import-conventions`, `key-decisions`, `format-cmd`, `analyze-cmd`, `test-cmd`, `pattern-1/2`) una volta per app.
- **Step 3b — Scan:** `Glob` sulla directory feature primaria dell'adapter (es. `lib/features/*/`, `src/app/*/`, `app/*/`), campiona 2–3 nomi per cartella e 5–10 file sorgente per dedurre naming.
- **Step 5 — `mcp-baseline`:** baseline universale (`context7`, `sequential-thinking`, `code-review-graph`) + core dello stack (`dart`, `angular-cli` + `playwright`, `next-devtools` + `playwright`, `openapi`) + server condizionali **solo se usati** (`supabase`, `postgres`, `shadcn` solo su nextjs con `components.json`, `sentry`).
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
| `skills/devflow-setup/assets/config-template.md` | letto | 1 |
| `@devflow/config.md` | **scritto** (sovrascritto) | 1 |
| `@devflow/adapters/<adapter>/ADAPTER.md`, `adapters/<stack>/steps/setup.md` | letti | 2 |
| `@devflow/adapters/<adapter>/templates/*.template.md` oppure `skills/devflow-setup/templates/*.template.md` (`AGENTS`, `REGISTRY`, `PRODUCT`, `CONSTITUTION`) | letti | 2 |
| sorgenti del progetto (feature dir + 5–10 file) | letti | 3b |
| `devflow/context/constitution.md`, `devflow/context/product.md` esistenti, manifest | letti (fonti placeholder) | 4 |
| `skills/devflow-setup/references/placeholder-map.md` | letto | 4–5 |
| `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/context/constitution.md` | **scritti** (create / managed replace / overwrite) | 7 |
| `.gitignore` | **scritto** (append o creazione) | 7b |
| `package.json` / `pubspec.yaml` e lockfile | modificati dal package manager | 7c |
| `PRODUCT.md`, `DESIGN.md` | scritti da impeccable (mai da template DevFlow) | 7d |
| `.mcp.json` / `mcp_config.json` | offerto (scritto solo se l'utente accetta) | 8 |
| `skills/devflow-setup/assets/notify-template.md` | letto | 8 |
| `skills/devflow-setup/references/anti-patterns.md` | letto (condizionale: dubbio o retry) | — |

Nessun file viene cancellato.

### Transizioni di stato

Nessuna: `devflow.setup` è standalone, pre-pipeline, e non invoca `devflow-state.sh`.

### Agenti, script, adapter, skill collegate

- **Agenti:** nessuno.
- **Script:** nessuno script DevFlow; comandi del package manager (`pnpm add`, `yarn add`, `npm install`, `flutter pub add`) e, per adapter UI, installazione di impeccable (npx o plugin CLI).
- **Adapter:** `ADAPTER.md`, `adapters/<stack>/steps/setup.md` (sezione `Setup dependencies`), `templates/`.
- **Riferimenti globali:** `@devflow/references/mcp-catalog.md` (con `--mcp`), `@devflow/references/design-skill.md` → **Routing by step** (Step 7d).
- **Next step:** `devflow.task`.

### references/*.md caricati

`config-template.md` (Step 1), `placeholder-map.md` (Step 4–5), `dependency-install.md` (Step 7c), `notify-template.md` (Step 8), `anti-patterns.md` (condizionale).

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
    S0Q --> S1A["Step 1 - Phase A: Product & Scope<br/>(QA.1–QA.4)"]
    S1A --> P1["persist .devflow-init-answers.tmp"]
    P1 --> S1B["Phase B: Topologia / Stack / 6 assi<br/>(QB.1–QB.3, loop app in monorepo)"]
    S1B --> P2["persist .devflow-init-answers.tmp"]
    P2 --> S1C["Phase C: Convenzioni & qualità<br/>(QC.1–QC.3)"]
    S1C --> P3["persist .devflow-init-answers.tmp"]
    P3 --> S2["Step 2.1 - mkdir, git init -b main,<br/>.gitignore, devflow/features, devflow/plans, devflow/adr"]
    S2 --> S2Q{"Scaffolding tecnologico<br/>abilitato?"}
    S2Q -- "no (DevFlow-only)" --> S3
    S2Q -- "sì" --> S2L["Lookup live: context7 / stack MCP,<br/>npm view, flutter --version"]
    S2L --> S2G["CLI @latest non interattive<br/>(Nx, Angular, Next.js, NestJS, Flutter)<br/>+ layer folder e barrel"]
    S2G --> S2D["Install Setup dependencies @latest<br/>+ verifica analyze/build"]
    S2D --> S2E{"CLI o install fallito?"}
    S2E -- "sì" --> X2["HALT: comando + stderr,<br/>artefatti preservati"]
    S2E -- "no" --> S3
    S3["Step 3.1 - @devflow/config.md<br/>3.2 render AGENTS/REGISTRY/constitution/product<br/>(template setup, budget, marker)"] --> S33
    S33["3.3 devflow/adr/ADR-001-initial-architecture.md<br/>+ devflow/adr/README.md"] --> S3M{"--mcp?"}
    S3M -- "sì" --> S34["3.4 Emette/scrive .mcp.json / mcp_config.json"] --> S4
    S3M -- "no" --> S4
    S4["Step 4.1 - Decomposizione INVEST<br/>001 = foundation/contratti"] --> S42{"4.2 DAG aciclico?<br/>(blocker con indice minore)"}
    S42 -- "ciclo" --> S42F["Estrae contratto condiviso<br/>in 001 / task precedente"] --> S42
    S42 -- "ok" --> S42B["Blockers / Unlocks / lane /<br/>parallel-safe (default no)"]
    S42B --> S43["4.3 devflow/plans/project-blueprint.md"]
    S43 --> S44["4.4 task.md 001..NNN su main<br/>(nessun git switch, Branch pre-compilato)"]
    S44 --> S45["4.5 devflow/context/product.md feature-status<br/>(planned + note blocker)"]
    S45 --> S46["4.6 devflow-state.sh sync 001"]
    S46 --> S5["Step 5 - Report finale<br/>rimozione .devflow-init-answers.tmp<br/>Next: /devflow.plan (001)"]
```

### Dettagli

- **Interviste (`skills/devflow-init/references/interview-protocol.md`):** domande indipendenti in batch (1–4 per call), dipendenti in sequenza; 2–4 opzioni con la prima `(Recommended)` + motivazione di una frase; *adaptive skipping* se il brief già risponde; persistenza incrementale in `<project-root>/.devflow-init-answers.tmp` dopo ogni fase.
  - Phase A: QA.1 identità/dominio/outcome; QA.2 personas (solo attori umani o sistemi esterni, mai ruoli tecnici); QA.3 inventario 4–10 feature verticali; QA.4 aspettative async/offline.
  - Phase B: QB.1 topologia (Single-App, Nx monorepo, multi-app standard); QB.2 stack per app (`nextjs`, `angular`, `flutter`, `nestjs`; ≥2 app per monorepo); QB.3 dati/auth/osservabilità (Supabase, PostgreSQL, solo API esterne; Sentry sì/no).
  - Phase C: QC.1 layering; QC.2 soglia di test (Standard 80%, Strict 90%, Quick MVP 70%); QC.3 target client MCP (se `--mcp`).
- **Scaffolding (`skills/devflow-init/references/scaffolding-matrix.md`):** regola "Always Up-to-Date" (zero versioni hardcoded, lookup live prima di generare); i file di config lint/tsconfig vanno creati via CLI in Bash perché `pre-config-protect.sh` blocca `Write`/`Edit` su `analysis_options.yaml`, `eslint.config.*`, `.eslintrc*`, `tsconfig*.json`, `.editorconfig`, `biome.json`, `.prettierrc*`. Verifica finale: `flutter analyze` o `pnpm run build` / `pnpm run lint`.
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
    I->>U: Phase A/B/C (AskUserQuestion)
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
| `@devflow/references/discovery-axes.md` | letto | 1 (Phase B) |
| `<project-root>/.devflow-init-answers.tmp` | **scritto** dopo ogni fase; **cancellato** a fine run | 1 / 4–5 |
| `skills/devflow-init/references/scaffolding-matrix.md` | letto | 2 |
| `<project-slug>/` (scaffold tecnologico), layer folder, barrel | **scritti** (via CLI) | 2 |
| `.gitignore` | **scritto** | 2.1 |
| `devflow/features/`, `devflow/plans/`, `devflow/adr/` | create | 2.1 |
| `@devflow/adapters/<adapter>/steps/setup.md`, `ADAPTER.md` | letti | 2, 3 |
| `@devflow/skills/devflow-setup/assets/config-template.md`, `placeholder-map.md`, template setup | letti | 3 |
| `@devflow/config.md` | **scritto** | 3.1 |
| `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md` | **scritti** | 3.2 (product anche 4.5) |
| `@devflow/assets/adr-template.md` | letto | 3.3 |
| `devflow/adr/ADR-001-initial-architecture.md`, `devflow/adr/README.md` | **scritti** | 3.3 |
| `@devflow/references/mcp-catalog.md` | letto | 3.4 |
| `.mcp.json` / `mcp_config.json` | scritti/emessi (se `--mcp`) | 3.4 |
| `skills/devflow-init/references/roadmap-generation.md`, `references/{invest-criteria,story-splitting}.md`, `assets/task-template.md` | letti | 4 |
| `devflow/plans/project-blueprint.md` | **scritto** | 4.3 |
| `devflow/features/[NNN]_[slug]/task.md` (`001..NNN`) | **scritti** | 4.4 |
| `.devflow-state.json` | scritto (dall'hook e da `sync 001`) | 4.4, 4.6 |
| `skills/devflow-init/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

- `task.md` di ogni feature creato con `**Status:** draft` (nessuna transizione successiva).
- Nessun `plan.md` viene creato.
- `bash "@devflow/scripts/devflow-state.sh" sync 001` → cache: `feature`, `feature_path`, `branch`, `task_status` = 001, `next_step: devflow.plan`, `next_feature_number: NNN+1`.

### Agenti, script, adapter, skill collegate

- **Agenti:** nessuno.
- **Script/hook:** `devflow-state.sh sync`; hook `post-task-create.sh` (PostToolUse su ogni `task.md`); hook `pre-config-protect.sh` (vincolo di scaffolding).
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
    S6["Step 6 - Scrive devflow/ideas/[slug].md<br/>(brief-template.md)"] --> S7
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
| `skills/devflow-brainstorm/assets/brief-template.md` | letto | 6 |
| `devflow/ideas/[slug].md` | **scritto** | 6 |

### Transizioni di stato

Nessuna. Il brief ha un proprio campo `**Status:** chosen | open`, non gestito da `devflow-state.sh`.

### Agenti, script, skill collegate

- **Agente:** `brainstormer` (Step 3).
- **Script:** nessuno.
- **Route:** `devflow.task` (S/M), `devflow.blueprint` (L), `devflow.discover` (incognite architetturali).

### references/*.md caricati

`brief-template.md` (Step 6; max 60 righe, ogni fatto tracciabile all'utente, default inferiti in Open questions).

---

## devflow.discover

### Scopo, trigger, quando non usarlo

- **Scopo:** discovery architetturale interattiva per app greenfield o feature complesse: analisi su sei assi, domande mirate, confronto di 2–3 opzioni, decisione registrata in `devflow/adr/ADR-NNN-[title].md`.
- **Trigger:** esplorare scelte architetturali, valutare trade-off, prima di `devflow.setup` o `devflow.task`.
- **Argomenti:** `[--app <name>] [--feature <slug>] [topic-or-scope]`; vuoto → chiedere cosa esplorare.
- **Quando NON usarlo:**
  - architettura già decisa in `devflow/context/constitution.md` o ADR esistente → `devflow.task` / `devflow.plan`;
  - feature piccola/standard senza incognite architetturali → `devflow.task`;
  - bug/regressione → `devflow.backprop` / `devflow.hotfix`;
  - chiarimenti su requisiti utente (non architettura) → `devflow.task` (Step 4 clarification).

### Input contract

- Argomento libero, prompt o file allegato con topic/scope.
- Monorepo (`devflow/config.md` con `## Apps`): app target risolta (`--app` o domanda).
- Directory accessibile per ispezionare codice (feature mode) o scrivere `devflow/adr/`.

### Flowchart degli step

```mermaid
flowchart TD
    S1{"Step 1 - devflow/context/constitution.md / devflow/context/product.md<br/>esistono o --feature passato?"}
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
    S5C -- "sì" --> S6["Step 6 - NNN = max(devflow/adr/ADR-*) + 1 (o 001)<br/>scrive ADR + aggiorna devflow/adr/README.md"]
    S6 --> S7{"Step 7 - Modalità?"}
    S7 -- "Greenfield (stack con adapter)" --> H1["Next: /devflow.setup"]
    S7 -- "Feature" --> H2["Next: /devflow.task referenziando l'ADR"]
```

I sei assi (`references/discovery-axes.md`): Scope & Boundaries; Scale & Performance; Data & Consistency; Integration Surface & Blast Radius; Security & Resilience; Operations & DX — ognuno con probe questions e red flags.

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/context/constitution.md`, `devflow/context/product.md` | letti (rilevamento modo + contesto) | 1, 2 |
| `@devflow/config.md` | letto (monorepo) | 1 |
| `devflow/context/registry.md`, regole adapter, moduli di codice | letti | 2 |
| `references/discovery-axes.md` | letto | 2 |
| `devflow/adr/ADR-*.md` | letti (numerazione) | 6 |
| `assets/adr-template.md` | letto | 6 |
| `devflow/adr/` | creata se manca | 6 |
| `devflow/adr/ADR-[NNN]-[title-slug].md` | **scritto** | 6 |
| `devflow/adr/README.md` | **scritto/aggiornato** (colonne `ADR \| Title \| Status \| Date \| Scope`) | 6 |
| `skills/devflow-discover/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

Nessuna via `devflow-state.sh`. L'ADR ha un proprio `**Status:**` (`Proposed | Accepted | Superseded | Deprecated`); `state-machine.md` lo elenca come scritto da `devflow.discover`. L'anti-pattern principale chiede di arrivare a `Accepted` esplicito.

### Agenti, script, skill collegate

- **Agenti/script:** nessuno.
- **Leads to:** `devflow.setup` (greenfield) o `devflow.task` (feature).
- `devflow.init` riusa `discovery-axes.md` e `adr-template.md` per ADR-001.

### references/*.md caricati

`discovery-axes.md` (Step 2), `adr-template.md` (Step 6), `anti-patterns.md` (condizionale).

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

- Obiettivo abbastanza concreto da essere decomposto (non "improve performance").
- `devflow/context/constitution.md` e/o `devflow/context/product.md` leggibili (almeno uno).
- Obiettivo troppo vago → stop, una domanda di chiarimento, attesa risposta.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Obiettivo concreto?"}
    IC -- "no" --> Q["Una domanda di chiarimento,<br/>attende risposta"] --> IC
    IC -- "sì" --> S1["Step 1 - Legge devflow/context/product.md, devflow/context/constitution.md,<br/>devflow/context/registry.md, .devflow-state.json"]
    S1 --> S2["Step 2 - Decompone in step [NNN]<br/>(contracts first, lane ownership)"]
    S2 --> S3["Step 3 - Grafo dipendenze<br/>(tabella + ASCII)"]
    S3 --> S4["Step 4 - Marca [parallel-safe]<br/>(default no)"]
    S4 --> S5["Step 5 - Context brief autosufficiente per step"]
    S5 --> S6["Step 6 - Dispatch plan-reviewer<br/>(mode blueprint, model opus, draft inline)"]
    S6 --> S6R{"PLAN REVIEW"}
    S6R -- "LGTM" --> S7
    S6R -- "solo minor" --> S6M["Fix inline, annotati in ## Review notes"] --> S7
    S6R -- "critical/major" --> S6C{"Round < 2?"}
    S6C -- "sì" --> S6F["Corregge step/dipendenze/brief"] --> S6
    S6C -- "no (critical persistenti)" --> X["STOP: escalation all'utente"]
    S7["Step 7 - Scrive devflow/plans/[slug]-blueprint.md<br/>(blueprint-template.md)"] --> S8
    S8["Step 8 - Notify<br/>Next: devflow.plan per step [001]"]
```

### Dettagli

- **Step 2 — Regole di decomposizione:** ogni step è un incremento testabile e mergeabile, possiede un set di file delimitato, titolo `[NNN] Title`; granularità min = un'unità logica, max = PR revisionabile in < 2 ore; **contracts first** (contratti condivisi da ≥2 step in uno step bloccante dedicato); **lane ownership** (`lane: <name>`, step concorrenti mai su directory sovrapposte).
- **Step 4 — Parallelizzabile se:** nessun blocker non mergiato, nessuno step concorrente tocca gli stessi file, nessuno step concorrente cambia contratti condivisi.
- **Step 5 — Campi del brief:** Objective, Why now, State of codebase at start, Lane & Owned paths (+ `Out of scope:`), Files to touch (`create`/`modify`/`delete`), Acceptance criteria (2–5 + comando di verifica), Blockers, Parallel-safe & Route (`[route: light | mid | strong]`).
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
| `devflow/context/product.md`, `devflow/context/constitution.md`, `devflow/context/registry.md` | letti | 1 |
| `.devflow-state.json` (se presente) | letto (stato e numerazione) | 1 |
| `skills/devflow-blueprint/assets/blueprint-template.md` | letto | 7 |
| `devflow/plans/[slug]-blueprint.md` | **scritto** (`**Status:** approved`) | 7 |
| `skills/devflow-blueprint/references/anti-patterns.md` | letto (condizionale) | — |

### Transizioni di stato

Nessuna su `plan.md`/`task.md`. Il blueprint ha `**Status:** approved` nel template; gli anti-pattern prevedono di rimarcarlo `draft` se modificato dopo la review.

### Agenti, script, skill collegate

- **Agente:** `plan-reviewer`, mode `blueprint`, `model: opus` (Claude Code `subagent_type: "devflow:plan-reviewer"`; Antigravity `invoke_subagent` subagent `plan-reviewer`).
- **Script:** nessuno.
- **Next step:** `devflow.plan` per step, in ordine di dipendenza. Skill correlate: `devflow-plan`, `devflow-task`.

### references/*.md caricati

`blueprint-template.md` (Step 7), `anti-patterns.md` (condizionale).

---

## Note e incongruenze rilevate

1. **setup — file scritti incompleti nell'I/O Reference:** `Purpose` e la tabella `Writes` citano `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `@devflow/config.md`, `.gitignore`, ma lo Step 7 e la checklist scrivono anche `devflow/context/constitution.md` (quattro file).
2. **setup — `[TODO: fill]` contraddittorio:** lo Step 3 prescrive di salvare `[TODO: fill]` quando l'utente non sa rispondere e il report li elenca come "Manual placeholders"; `skills/devflow-setup/references/anti-patterns.md` invece dice "Leaving `[TODO: fill]` placeholders before routing to `devflow.task` → Fill all placeholders first".
3. **setup — "no defaults" vs default adapter:** l'anti-pattern "Skipping the questionnaire… Always run the full questionnaire; no defaults" contrasta con `placeholder-map.md` → "Constitution field adapter defaults", usati quando la risposta è vuota.
4. **setup — nomi dei campi:** `placeholder-map.md` usa sia `project-name` (tabella) sia `product-name` (paragrafo monorepo); sia `naming-rule` sia `naming-conventions`.
5. **setup — baseline MCP:** lo Step 5 parla di "code-index if present", `placeholder-map.md` di `code-review-graph` sempre incluso.
6. **setup — NestJS senza default:** `placeholder-map.md` fornisce default di constitution per Flutter, Angular e Next.js ma non per NestJS (che però `devflow.init` QC.1 descrive: `modules → controllers → services → entities/repositories`).
7. **setup — "Step 7d"** è citato come step ma è un paragrafo dentro lo Step 7c, senza heading proprio.
8. **setup — `devflow/context/constitution.md` sia sorgente sia destinazione:** lo Step 4 lo legge come fonte dei placeholder, lo Step 7 lo riscrive; non è specificato quale prevale su una risposta del questionario.
9. **init — `.gitignore` divergente:** SKILL.md Step 2.1 elenca pattern generici (`.devflow-*.jsonl`, `.devflow-*.tmp`) mentre `scaffolding-matrix.md` ha una lista diversa e più lunga (`.devflow-fanout-state.json`, `.devflow-worktrees.json`, `.devflow-instincts.yaml`, `*.tmp`…).
10. **init — cancellazione di `.devflow-init-answers.tmp`:** `interview-protocol.md` dice "deleted at Step 5 completion", `roadmap-generation.md` §5 la mette nello step finale di Step 4.
11. **init — comportamento dell'hook descritto male:** SKILL.md e `roadmap-generation.md` dicono che scrivere `001..NNN` lascia `.devflow-state.json` "senza `feature` che punta a 001" e l'anti-pattern dice "Hook only sets `next_feature_number`"; `hooks/post-task-create.sh` invece imposta anche `feature`/`feature_path` quando non c'è ancora una feature registrata (quindi su repo pulito punterebbe già a 001). Il `sync 001` resta utile per `task_status`/`next_step`, ma la motivazione è imprecisa.
12. **init — Nx annidato:** lo Step 2.1 crea `<project-slug>/` e ci entra, poi `scaffolding-matrix.md` §A esegue `create-nx-workspace@latest <project-slug>`, che creerebbe una seconda cartella annidata.
13. **init — soglia di test (QC.2) senza destinazione:** la scelta Standard/Strict/Quick (inclusa la "5-agent ship fan-out") non è mappata su nessun file o placeholder scritto.
14. **brainstorm — dispatch in run mode:** `model-selection.md` classifica `brainstormer` come "spec agent, interactive only"; coerente con il blocco in input contract su `.devflow-run.json`.
15. **blueprint — template disallineato con lo Step 5:** lo Step 5 richiede `Lane & Owned paths`, `Out of scope:` e `[route: light | mid | strong]`, ma `blueprint-template.md` non ha questi campi negli step d'esempio.
16. **blueprint — stato `draft` inesistente nel template:** gli anti-pattern prescrivono "Mark `draft` → re-run adversarial → re-approve", ma il template prevede solo `**Status:** approved` e lo skill non descrive un flusso di re-approve.
17. **blueprint — fence Markdown rotto nel template:** in `blueprint-template.md` il grafo ASCII è aperto con ```` ``` ```` e chiuso con ```` ```text ````, rompendo il code block annidato.
18. **blueprint — modello del reviewer:** il frontmatter di `agents/plan-reviewer.md` ha `model: sonnet`; il blueprint lo richiama con override `model: opus` (coerente con i Core Principles "plan-reviewer (Opus)", ma su Antigravity lo skill non specifica il tier `pro`).
19. **blueprint — fallback reviewer non definito:** a differenza di `devflow.brainstorm`, non è specificato cosa fare se il subagent `plan-reviewer` non è disponibile.
20. **discover — Status ADR:** lo skill non dice esplicitamente con quale `**Status:**` scrivere l'ADR allo Step 6 (il template offre `Proposed | Accepted | …`); solo l'anti-pattern implica `Accepted`.
