# 14 — Analisi: nomi delle skill al gerundio, struttura `references/ scripts/ assets/`, terza persona

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `templates/devflow/skills/*`, `templates/devflow/adapters/*/skills/*`, `templates/devflow/{references,scripts,assets}/`, `scripts/builders/*.sh`, `templates/devflow/scripts/validate-skills.sh`, hook in `templates/devflow/hooks/`, linee guida Anthropic sulle skill (*Skill authoring best practices*) e specifica Agent Skills.

La richiesta ha tre parti, che si possono fare in tre PR indipendenti:

| # | Tema | Impatto | Breaking per chi usa il plugin |
| --- | --- | --- | --- |
| **A** | Nomi delle skill al gerundio (`-ing`) | Alto: cambiano cartelle, `name:`, comandi slash, eval, build | **Sì**: `/devflow:plan` diventa `/devflow:planning` |
| **B** | Ogni skill con le sue `references/`, `scripts/` e `assets/` | Medio: si spostano file, cambiano i path, cambia il build | No (il path è interno al plugin) |
| **C** | Skill scritte in terza persona | Basso: si riscrivono le `description` (e poche righe nel corpo) | No, ma cambia il routing: vanno rifatti gli eval |

Ordine consigliato: **C → B → A**. C e B non rompono niente e riducono il diff di A; A è il cambio di contratto e va fatto per ultimo, in una major (3.0.0) con ADR.

---

## 0. Punti da decidere

| Punto | Opzioni | Raccomandazione |
| --- | --- | --- |
| D1 — Quanto rinominare | (a) solo le 23 skill core · (b) core + 44 skill degli adapter | **(b)**, ma in due PR: le skill degli adapter non sono comandi slash, quindi non rompono l'utente |
| D2 — Id dei passi della pipeline (`task`, `plan`, `implement`…) | (a) rinominarli insieme alle skill · (b) tenerli come id interni e aggiungere una mappa passo → skill | **(b)**: gli id stanno in `devflow-state.sh`, nelle metriche, in `board.sh`, nei `.checkpoint.json` e nella telemetria storica dei progetti consumer. Rinominarli vuol dire migrare dati, non solo testo |
| D3 — Notazione `devflow.<passo>` nel testo (1148 occorrenze) | (a) riscriverla in `devflow.<gerundio>` · (b) lasciarla, e il build la traduce con la mappa | **(b)** per la prosa interna; i comandi mostrati all'utente (README, `session-start.sh`, `orientation.md`) li genera il build |
| D4 — Alias per i vecchi comandi | (a) skill "ponte" deprecate · (b) nessun alias, rottura secca | **(b)**: 23 skill ponte aggiungono 23 description al contesto di ogni sessione. Meglio una nota di migrazione + un controllo in `devflow.doctor` |
| D5 — Reference condivise (`templates/devflow/references/`) | (a) duplicarle in ogni skill · (b) spostare solo quelle con un solo utente, le altre restano al livello del plugin | **(b)**: `adapter-resolution.md` ha 12 skill che la usano, `devflow-state.sh` ne ha 14 |
| D6 — "Terza persona" | (a) solo la `description` · (b) `description` + parti narrative del corpo | **(b)**: la description deve essere in terza persona (lo chiede la guida Anthropic); il corpo può restare all'imperativo nelle istruzioni, ma senza "I/we/you" |

---

## 1. Riferimento: cosa chiedono le linee guida

| Regola | Fonte | Stato in DevFlow |
| --- | --- | --- |
| `name`: max 64 caratteri, solo minuscole/cifre/trattini, niente `anthropic`/`claude` | spec Agent Skills | ✅ già rispettato (`validate-skills.sh` controlla il kebab-case) |
| `name` uguale al nome della cartella | spec Agent Skills | ✅ in `templates/`; ❌ in `dist/devflow/` il build accorcia `name: devflow-plan` in `name: plan` (scelta voluta, per avere `/devflow:plan`) |
| Nome al gerundio consigliato (`processing-pdfs`, `analyzing-spreadsheets`); nomi-sostantivo accettati come alternativa; vietati i nomi vaghi (`helper`, `utils`, `tools`) | best practices Anthropic | ❌ 0/67 al gerundio, tranne per caso `angular-routing`, `*-testing` |
| `description`: max 1024 caratteri, **sempre in terza persona** ("Processes Excel files…", mai "I can help…" o "You can use…"), dice cosa fa **e** quando usarla | best practices Anthropic | ⚠ 15/67 in terza persona, vedi §4 |
| Corpo di `SKILL.md` sotto le 500 righe; il resto in file caricati a richiesta | best practices Anthropic | ✅ la più lunga è `devflow-setup` (249 righe) |
| Reference a un livello di profondità da `SKILL.md`; TOC nei file oltre 100 righe | best practices Anthropic | ⚠ catene esistono: `run-mode.md` → `design-skill.md`, `state-machine.md` → `escalation-ladder.md` |
| `scripts/` = codice eseguibile (deterministico, "solve, don't punt"); `references/` = documenti da leggere; `assets/` = file usati nell'output (template, immagini, dati) | spec Agent Skills | ⚠ nessuna skill ha `scripts/`; solo `devflow-board` ha `assets/`; i template di output stanno in `references/`; `devflow-setup` usa una cartella `templates/` fuori standard |

---

## 2. Parte A — nomi al gerundio

### 2.1 Dove il nome della skill è un contratto

Il nome non è solo un'etichetta: cartella, `name:` e comando slash sono la stessa cosa.

| Punto | File | Cosa fa con il nome |
| --- | --- | --- |
| Build Claude Code | `scripts/builders/build-claude.sh:70-84` | Toglie `devflow-` dal `name:` (→ `/devflow:<passo>`); costruisce `STEPS_RE` **dai nomi delle cartelle** e riscrive `/devflow.<passo>` in `/devflow:<passo>`; fallisce se resta un `/devflow.<x>` non riscritto |
| Build Antigravity | `scripts/builders/build-antigravity.sh:14-15, 249-258, 70-72` | `name` = nome della cartella → `/devflow-<passo>`; `AGY_STEPS_RE` dalle cartelle; prompt di benvenuto con `/devflow-setup`, `/devflow-status`, `/devflow-task` scritti a mano |
| Validator | `templates/devflow/scripts/validate-skills.sh:91` | Mappa `devflow-<name>` → `devflow.<name>` |
| Eval | `templates/devflow/evals/cases/devflow-*.json` (75 occorrenze) | Un file per skill, nome del file = nome della skill |
| Manifest Antigravity | `templates/devflow/agent.yaml` (23 voci `skill: devflow-*`) | Elenca le skill per nome |
| Hook | `session-start.sh:80-83` (`/devflow:${NEXT_STEP#devflow.}`), `pre-agent-fanout-cap.sh`, `pre-bash-stamp-guard.sh`, `pre-model-switch.sh` (`ACTIVE = "ship"`) | Costruiscono il comando dall'**id del passo** |
| Stato / metriche / board | `devflow-state.sh`, `observe.sh:73-77`, `post-task-create.sh`, `board.sh:489-562`, `stop-metrics.sh:184` (`.input.skill`), `metrics.sh:489` | Id dei passi (`task`, `plan`…) e nomi delle skill registrati nella telemetria |
| Adapter | `adapters/*/ADAPTER.md` (tabella *Technology skills*), `adapters/*/steps/*.md`, `adapters/*/templates/AGENTS.template.md`, `scripts/create-adapter.sh:35,53,304` (genera `<stack>-architecture`) | Path `@devflow/adapters/<stack>/skills/<skill>/SKILL.md` scritti a mano |
| Doc | `README.md`, `templates/devflow/README.md`, `CONTRIBUTING.md`, `docs/adr/0021-*`, `flows/*.md` | Comandi citati per esteso |

Occorrenze di `devflow-<skill>` per area: skills 227, hooks 97, adapters 95, evals 75, scripts 73, references 52, agents 15, agent.yaml ~60. Notazione `devflow.<passo>`: 1148.

### 2.2 Il punto chiave: separare *id del passo* e *nome della skill*

Oggi passo e skill coincidono (`plan` ↔ `devflow-plan`), e il build ricava l'uno dall'altro togliendo il prefisso. Con il gerundio non coincidono più (`plan` ↔ `devflow-planning`). Proposta:

1. **Gli id dei passi non cambiano** (`task`, `plan`, `implement`, `beautify`, `test`, `ship`, `pr`, …). Restano in stato, metriche, board, checkpoint, telemetria: nessuna migrazione dei dati nei progetti consumer.
2. **Una mappa unica passo → skill**, per esempio in `templates/devflow/manifest.json`:

   ```json
   "steps": {
     "task": "devflow-specifying",
     "plan": "devflow-planning",
     "implement": "devflow-implementing"
   }
   ```

3. La mappa la leggono: `build-claude.sh` (riscrittura di `/devflow.<passo>` → `/devflow:<gerundio>`), `build-antigravity.sh` (→ `/devflow-<gerundio>`), `validate-skills.sh`, `session-start.sh` (comando suggerito per `NEXT_STEP`), `run-evals.sh`. Un controllo nel build fallisce se una cartella `devflow-*` non è nella mappa o viceversa.
4. `.input.skill` in `stop-metrics.sh` registra il nuovo nome: `metrics.sh` deve normalizzare i vecchi nomi (tabella alias in sola lettura) per non spezzare le serie storiche. Stesso discorso per `norm_cmd` in `board.sh`.

### 2.3 Nomi proposti — skill core

Il comando Claude Code resta `/devflow:<nome senza prefisso>`, quello Antigravity `/devflow-<nome senza prefisso>`.

| Attuale | Proposta | Comando Claude Code | Alternativa | Note |
| --- | --- | --- | --- | --- |
| `devflow-task` | `devflow-specifying` | `/devflow:specifying` | `devflow-writing-tasks` | Scrive `task.md` (spec di prodotto) |
| `devflow-plan` | `devflow-planning` | `/devflow:planning` | — | |
| `devflow-implement` | `devflow-implementing` | `/devflow:implementing` | — | |
| `devflow-beautify` | `devflow-beautifying` | — (`user-invocable: false`) | `devflow-polishing` | |
| `devflow-test` | `devflow-testing` | `/devflow:testing` | — | |
| `devflow-ship` | `devflow-shipping` | `/devflow:shipping` | `devflow-reviewing-for-merge` | |
| `devflow-pr` | `devflow-opening-prs` | `/devflow:opening-prs` | `devflow-publishing` | |
| `devflow-auto` | `devflow-automating` | `/devflow:automating` | `devflow-delivering-autonomously` | |
| `devflow-run` | `devflow-running-pipeline` | `/devflow:running-pipeline` | `devflow-running` | `running` da solo è troppo vago |
| `devflow-hotfix` | `devflow-hotfixing` | `/devflow:hotfixing` | — | |
| `devflow-backprop` | `devflow-backpropagating` | `/devflow:backpropagating` | — | |
| `devflow-blueprint` | `devflow-blueprinting` | `/devflow:blueprinting` | `devflow-splitting-objectives` | |
| `devflow-board` | `devflow-rendering-board` | `/devflow:rendering-board` | — | |
| `devflow-brainstorm` | `devflow-brainstorming` | `/devflow:brainstorming` | — | |
| `devflow-discover` | `devflow-discovering` | `/devflow:discovering` | `devflow-exploring-architecture` | |
| `devflow-doctor` | `devflow-diagnosing` | `/devflow:diagnosing` | — | |
| `devflow-init` | `devflow-bootstrapping` | `/devflow:bootstrapping` | `devflow-initializing` | |
| `devflow-learn` | `devflow-learning` | `/devflow:learning` | `devflow-managing-instincts` | |
| `devflow-metrics` | `devflow-reporting-metrics` | `/devflow:reporting-metrics` | — | |
| `devflow-resume` | `devflow-resuming` | `/devflow:resuming` | — | |
| `devflow-setup` | `devflow-setting-up` | `/devflow:setting-up` | `devflow-configuring` | |
| `devflow-status` | `devflow-reporting-status` | `/devflow:reporting-status` | `devflow-checking-status` | |
| `devflow-worktree` | `devflow-managing-worktrees` | `/devflow:managing-worktrees` | — | |

Costo da mettere in conto: i comandi diventano più lunghi da digitare (`/devflow:plan` → `/devflow:planning`, `/devflow:pr` → `/devflow:opening-prs`). Il completamento del menu slash attenua il problema, ma è un peggioramento di UX reale; le linee guida Anthropic considerano il gerundio una raccomandazione, non un obbligo. Se il costo pesa, un compromesso è: gerundio per le skill degli adapter (nessun comando da digitare) e per i nuovi nomi, id corti invariati per i comandi della pipeline.

### 2.4 Nomi proposti — skill degli adapter

Schema: `<stack>-<gerundio>-<oggetto>`. Il prefisso di stack resta (serve a `validate-adapters.sh` e alla lettura delle tabelle in `ADAPTER.md`).

| Attuale | Proposta | | Attuale | Proposta |
| --- | --- | --- | --- | --- |
| `angular-animations` | `angular-animating-elements` | | `nestjs-api-design` | `nestjs-designing-apis` |
| `angular-architecture` | `angular-structuring-apps` | | `nestjs-architecture` | `nestjs-structuring-modules` |
| `angular-aria` | `angular-building-accessible-widgets` | | `nestjs-database` | `nestjs-accessing-data` |
| `angular-component` | `angular-building-components` | | `nestjs-error-handling` | `nestjs-handling-errors` |
| `angular-forms` | `angular-building-forms` | | `nestjs-microservices` | `nestjs-building-microservices` |
| `angular-http` | `angular-fetching-data` | | `nestjs-performance` | `nestjs-optimizing-performance` |
| `angular-routing` | `angular-routing` (già gerundio) | | `nestjs-security` | `nestjs-securing-apis` |
| `angular-state` | `angular-managing-state` | | `nestjs-testing` | `nestjs-testing` (invariato) |
| `angular-testing` | `angular-testing` (invariato) | | `nextjs-architecture` | `nextjs-structuring-routes` |
| `angular-theme` | `angular-theming` | | `nextjs-components` | `nextjs-building-client-components` |
| `common-caveman` | `common-compressing-responses` | | `nextjs-forms` | `nextjs-building-forms` |
| `common-clean-code` | `common-writing-clean-code` | | `nextjs-metadata` | `nextjs-managing-metadata` |
| `common-state-patterns` | `common-choosing-state-patterns` | | `nextjs-performance` | `nextjs-optimizing-performance` |
| `common-web-interface-guidelines` | `common-auditing-web-interfaces` | | `nextjs-server` | `nextjs-rendering-on-server` |
| `flutter-architecture` | `flutter-structuring-features` | | `nextjs-state` | `nextjs-managing-state` |
| `flutter-form` | `flutter-building-forms` | | `nextjs-testing` | `nextjs-testing` (invariato) |
| `flutter-layout` | `flutter-laying-out-widgets` | | `nextjs-ui` | `nextjs-styling-ui` |
| `flutter-models` | `flutter-modeling-data` | | | |
| `flutter-riverpod` | `flutter-managing-state` | | | |
| `flutter-supabase` | `flutter-integrating-supabase` | | | |
| `flutter-supabase-migrations` | `flutter-migrating-supabase-schema` | | | |
| `flutter-theme` | `flutter-theming` | | | |

Da aggiornare insieme: `ADAPTER.md` di ogni stack, `steps/*.md`, `templates/AGENTS.template.md`, `common-state-patterns/SKILL.md` (cita le skill di stato degli altri adapter), `scripts/create-adapter.sh` (genera `<stack>-architecture` → `<stack>-structuring-<oggetto>`), `ADAPTER.schema.md`, `check-adapter-versions.sh` se legge i nomi.

### 2.5 Impatto sui progetti consumer

- `AGENTS.md` generato da `devflow.setup` e i template degli adapter citano i comandi: dopo l'upgrade restano vecchi finché l'utente non rilancia setup. → `devflow.doctor` segnala i vecchi comandi trovati in `AGENTS.md`/`CLAUDE.md` e propone `--fix`.
- `handoff.md` e lo stuck-report scritti da `resume`/escalation possono contenere `/devflow:plan`: innocui (testo), ma `resume` deve accettarli.
- Stato e checkpoint usano gli id dei passi → nessun impatto se si sceglie D2(b).

### 2.6 Processo

È un cambio di contratto: per ADR 0000 serve un ADR (`docs/adr/0029-gerund-skill-names.md`), commit `feat!`, release 3.0.0, sezione di migrazione in `CHANGELOG.md` e nei due README.

---

## 3. Parte B — `references/`, `scripts/`, `assets/` per skill

### 3.1 Stato attuale

| Cosa | Dove sta | Problema |
| --- | --- | --- |
| 16 reference condivise | `templates/devflow/references/` | Alcune hanno un solo utente e appartengono a quella skill |
| Script di runtime (`board.sh`, `metrics.sh`, `doctor.sh`, `devflow-state.sh`, `verify-stamp.sh`, `review-packet.sh`, `agy-statusline.sh`) | `templates/devflow/scripts/`, mischiati con gli script di sviluppo (`validate-*`, `test-*`, `run-*`) | Nessuna skill ha una sua `scripts/`; nel plugin distribuito finiscono anche i tool di sviluppo |
| Asset | `templates/devflow/assets/logo.svg`; `skills/devflow-board/assets/board-template.html` | Solo `devflow-board` ha `assets/` |
| Template di output | in `references/` (`plan-template.md`, `task-template.md`, `blueprint-template.md`, `brief-template.md`, `adr-template.md`, `config-template.md`, `notify-template.md`×3, `registry-update-template.md`, `data-model-template.md`) e in `skills/devflow-setup/templates/` | Sono file che finiscono nell'output → per la spec sono **asset** |
| File sciolti | `skills/devflow-task/examples.md`, `skills/devflow-task/refinement-hints.md` | Fuori da `references/` |
| Bash inline | `devflow-learn` (10 blocchi: init store, log, search, list, promote con yq/jq), `devflow-pr` (5), `devflow-worktree` (3: calcolo port offset, add/remove) | Logica deterministica che il modello ricopia a ogni esecuzione → candidata a `scripts/` |
| Skill degli adapter senza `references/` | `angular-animations`, `common-caveman`, `common-clean-code`, `common-state-patterns`, `flutter-form`, `flutter-layout`, `flutter-supabase-migrations` | Va bene se restano corte (33–74 righe): `references/` va creata solo se c'è contenuto da spostare |

### 3.2 Regola proposta

| Cartella | Contiene | Regola |
| --- | --- | --- |
| `skills/<skill>/references/` | Documenti che il modello legge quando servono (protocolli, criteri, catalogo anti-pattern) | Un livello di profondità da `SKILL.md`; TOC sopra le 100 righe; `SKILL.md` dice **quando** leggerli |
| `skills/<skill>/scripts/` | Codice eseguibile, deterministico | `SKILL.md` dice chiaramente "esegui" (non "leggi"); gestione errori dentro lo script; dipendenze verificate (`jq`, `yq`) all'inizio |
| `skills/<skill>/assets/` | File copiati o riempiti nell'output (template Markdown/HTML, icone, schemi) | Mai letti come istruzioni |
| `templates/devflow/references/`, `templates/devflow/scripts/` (livello plugin) | Solo ciò che usano **due o più** skill/agent/hook | Restano condivisi; ogni skill li cita con `@devflow/references/…` come oggi |

Non si crea una cartella vuota solo per avere la struttura: `validate-skills.sh --strict` deve segnalare cartelle vuote, non cartelle mancanti.

### 3.3 Cosa si sposta — reference condivise

| File | Utenti oggi | Destinazione |
| --- | --- | --- |
| `accessibility-checklist.md` | solo `beautify` | → `skills/devflow-beautifying/references/` |
| `status-schema.md` | solo `status` | → `skills/devflow-reporting-status/references/` |
| `verification-levels.md` | `hotfix`, `test` | resta condivisa (2 utenti) |
| `security-checklist.md` | agent `code-reviewer`, `security-auditor` | resta (la usano gli agent, non le skill) |
| `security-threat-model.md` | nessuna skill/agent; citata solo da `agent.yaml` e dai README | da decidere: collegarla a `ship`/`security-auditor` o toglierla |
| `adapter-resolution.md`, `state-machine.md`, `run-mode.md`, `escalation-ladder.md`, `model-selection.md`, `complexity-scoring.md`, `token-economy.md`, `design-skill.md`, `mcp-catalog.md`, `orientation.md`, `testing-patterns.md` | 3–14 utenti | restano condivise; da rompere le catene reference → reference (`run-mode` → `design-skill`, `state-machine` → `escalation-ladder`, `orientation` → `adapter-resolution`/`state-machine`) |

### 3.4 Cosa si sposta — template → `assets/`

| Skill | Da | A |
| --- | --- | --- |
| `task` | `references/task-template.md`, `references/notify-template.md` | `assets/` |
| `task` | `examples.md`, `refinement-hints.md` (radice della skill) | `references/` |
| `plan` | `references/plan-template.md`, `references/data-model-template.md` | `assets/` |
| `implement` | `references/notify-template.md`, `references/registry-update-template.md` | `assets/` |
| `setup` | `templates/*.template.md` (4), `references/config-template.md`, `references/notify-template.md` | `assets/` (la cartella `templates/` sparisce) |
| `blueprint` | `references/blueprint-template.md` | `assets/` |
| `brainstorm` | `references/brief-template.md` | `assets/` |
| `discover` | `references/adr-template.md` | `assets/` |

### 3.5 Cosa si sposta — script

| Script | Utenti | Destinazione |
| --- | --- | --- |
| `board.sh` | `board` + hook `post-edit-accumulate.sh` | → `skills/devflow-rendering-board/scripts/`; l'hook punta al nuovo path |
| `doctor.sh` | solo `doctor` | → `skills/devflow-diagnosing/scripts/` |
| `review-packet.sh` | solo `ship` | → `skills/devflow-shipping/scripts/` |
| `metrics.sh` | `metrics`, `ship` | resta condiviso (oppure in `metrics`, e `ship` lo cita via path di un'altra skill — sconsigliato) |
| `devflow-state.sh`, `verify-stamp.sh` | 14 e 6 utenti + hook + agent | restano condivisi |
| `agy-statusline.sh`, `measure-session-tokens.sh` | build/install, doctor | restano (non sono di una skill) |
| **nuovi** da bash inline | | `skills/devflow-learning/scripts/instincts.sh` (`init|log|search|list|promote`), `skills/devflow-managing-worktrees/scripts/worktree.sh` (`create|list|remove` + port offset), eventualmente `skills/devflow-opening-prs/scripts/open-pr.sh` (commit solo dei path attesi, push, `gh pr create --body-file`) |
| script di sviluppo (`validate-*`, `run-*`, `test-*`, `check-adapter-versions.sh`) | repo | fuori dal perimetro di questa analisi; nota: oggi finiscono in `dist/`, valutare `templates/devflow/scripts/dev/` escluso dal build |

Ogni nuovo script ha il suo test in `templates/devflow/scripts/test-*.sh` (come `test-board.sh`, `test-devflow-state.sh`).

### 3.6 Modifiche al build e ai validator

- `scripts/build-plugin.sh:41` — la lista `RUNTIME_SH` e il controllo "ogni script citato esiste" (righe 47-50) devono includere `skills/*/scripts/`.
- `build-claude.sh` / `build-antigravity.sh` — `PLUGIN_DIRS_RE` copre già `skills`; verificare che i bit di esecuzione degli script si conservino in `dist/` e nel wrapper Antigravity.
- `validate-skills.sh --strict` — nuovi controlli: file in radice della skill diversi da `SKILL.md` = errore; template in `references/` (nome `*-template.*`) = warning; cartelle vuote = errore; ogni file in `references/`/`scripts/`/`assets/` citato almeno una volta da `SKILL.md` = errore se orfano.
- `validate-doc-links.sh` dopo gli spostamenti.
- `CONTRIBUTING.md` — sezione "Struttura di una skill" con la tabella del §3.2.

---

## 4. Parte C — terza persona

### 4.1 Description: stato attuale

| Forma | Skill | Esempio |
| --- | --- | --- |
| ✅ Terza persona (verbo + s) | 15 core: `backprop`, `blueprint`, `board`, `brainstorm`, `discover`, `implement`, `init`, `plan`, `pr`, `resume`, `setup`, `status`, `task`, `worktree`, `test`¹ | "Transforms DevFlow task into…" |
| ❌ Imperativo | `devflow-learn` ("Manage…"), `devflow-metrics` ("Display…"), `common-caveman` ("Rewrite…"), `common-clean-code` ("Enforce…"), `common-web-interface-guidelines` ("Audit…") | |
| ❌ Sintagma nominale (nessun verbo) | `devflow-auto`, `devflow-beautify`, `devflow-doctor`, `devflow-hotfix`, `devflow-run`, `devflow-ship`; tutte le `angular-*` (10), `nestjs-*` (8), `nextjs-*` (9), `common-state-patterns`, `flutter-supabase` | "Angular v22+ HTTP with resource()…" |
| ❌ Apre con "Use when…" (manca il *cosa fa*) | `flutter-architecture`, `flutter-form`, `flutter-layout`, `flutter-models`, `flutter-riverpod`, `flutter-supabase-migrations`, `flutter-theme` | "Use when implementing or fixing Flutter widget layouts…" |

¹ `devflow-test` apre con "Writes/runs": da sistemare in "Writes and runs".

Totale da riscrivere: **52 su 67**. Lunghezze ok (max 452 caratteri, limite 1024).

### 4.2 Formato proposto

```text
<Verbo in terza persona> <cosa fa, con i termini chiave>. Use when <trigger concreti: comando, file, frase dell'utente>.
```

Esempi:

| Skill | Prima | Dopo |
| --- | --- | --- |
| `angular-http` | "Angular v22+ HTTP with resource(), httpResource(), HttpClient. Use for API calls…" | "Implements Angular v22+ data loading with resource(), httpResource() and HttpClient, including interceptors and loading/error states. Use when fetching data, integrating an API or migrating Observables to signals." |
| `flutter-layout` | "Use when implementing or fixing Flutter widget layouts, especially with overflows…" | "Builds and fixes Flutter widget layouts: overflows, unbounded constraints, nested scrollables, alignment, responsive breakpoints. Use when a layout overflows or must adapt to screen size." |
| `devflow-learn` | "Manage local and team instincts…" | "Manages local and team instincts (.devflow-instincts.yaml, .devflow-instincts.shared.yaml): logs, searches, lists, checks, prunes, boosts and promotes them. Use when…" |
| `devflow-ship` | "Pre-merge gate: dispatches code-reviewer…" | "Runs the pre-merge gate: dispatches code-reviewer (and security-auditor from the standard profile up) in parallel and writes one Ship Gate Report. Use when…" |

`"Use when …"` resta: lo richiede già `validate-skills.sh:159` ed è un'indicazione rivolta al modello, non un "you".

### 4.3 Corpo delle skill

Il corpo è già quasi impersonale: le occorrenze di `you/your/I'll/we` sono 0–2 per skill (in `beautify`, `brainstorm`, `implement`, `run`, `setup`, `angular-aria`, `common-caveman`, `nestjs-error-handling`). Regola proposta:

- **Istruzioni**: imperativo ("Read `plan.md`", "Run …"), come raccomanda la guida Anthropic. Non si convertono in terza persona: allungano il testo senza guadagno.
- **Parti descrittive** (`## Purpose`, `## Core Principles`, `## When NOT to Use`): terza persona ("This skill turns…", "The skill stops when…").
- **Mai** "I", "we", "you": il soggetto è la skill o il modello.

### 4.4 Enforcement

Nuovo controllo in `validate-skills.sh`:

- errore se la `description` inizia con `Use `, con un imperativo noto (`Manage|Display|Rewrite|Enforce|Audit|Create|Generate|Run|Write` senza `s`) o con `I |You |We `;
- warning se la prima parola non finisce in `s` (euristica per i sintagmi nominali, con allowlist);
- errore se nel corpo compaiono `\b(I|we|you|your)\b` fuori dai blocchi di codice e dalle citazioni.

Dopo la riscrittura: `run-evals.sh` (routing e collisioni tra description cambiano), poi `build-plugin.sh`.

---

## 5. Piano di lavoro

| Fase | Contenuto | Verifica | Breaking |
| --- | --- | --- | --- |
| **1** — C | Riscrittura delle 52 description + pulizia del corpo + controllo in `validate-skills.sh` | `validate-skills.sh --strict`, `run-evals.sh`, `build-plugin.sh` | No |
| **2** — B | Spostamento template → `assets/`, reference con un solo utente → skill, `doctor.sh`/`review-packet.sh`/`board.sh` → `scripts/` della skill, nuovi `instincts.sh`/`worktree.sh` con test, build e validator aggiornati, `CONTRIBUTING.md` | `validate-skills.sh --strict`, `run-hook-tests.sh` (hook di `board.sh`), test degli script, `validate-doc-links.sh`, `build-plugin.sh` | No |
| **3** — A adapter | Rinomina delle 44 skill degli adapter + `ADAPTER.md`/`steps`/template/`create-adapter.sh` | `validate-adapters.sh`, `validate-skills.sh --strict`, `build-plugin.sh` | No (non sono comandi) |
| **4** — A core | ADR 0029, mappa passo → skill in `manifest.json`, rinomina delle 23 skill e dei file di eval, build/validator/hook/`agent.yaml` che leggono la mappa, normalizzazione dei vecchi nomi in `metrics.sh`/`board.sh`, controllo in `doctor`, README + CHANGELOG di migrazione | tutto quanto sopra + `run-evals.sh` + `run-hook-tests.sh`; grep finale che non restino `devflow-<vecchio>` fuori dalla tabella alias | **Sì** → 3.0.0 |

Rischi principali:

1. **Riscrittura `/devflow.<passo>` nel build** (fase 4): oggi ricava i passi dai nomi delle cartelle. Se la mappa non è completa, il build fallisce (bene) oppure lascia testo misto. Il controllo `LEFT` di `build-claude.sh:83` va esteso.
2. **Routing**: description e nomi cambiano insieme → gli eval di trigger possono peggiorare. Fare la fase 1 da sola permette di separare le due cause.
3. **Telemetria storica** con i vecchi nomi di skill: senza la tabella alias, `devflow.metrics` mostra ogni skill due volte.
4. **Hook che puntano a script spostati** (`board.sh`): coperti da `run-hook-tests.sh` solo se il test esercita il path reale.
