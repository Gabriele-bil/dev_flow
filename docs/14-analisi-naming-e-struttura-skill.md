# 14 — Analisi: struttura `references/ scripts/ assets/` e terza persona per le skill

Snapshot 2026-12-04 (aggiornato 2026-12-05), branch `next`, plugin 2.2.0. Fonti: `templates/devflow/skills/*`, `templates/devflow/adapters/*/skills/*`, `templates/devflow/{references,scripts,assets}/`, `scripts/builders/*.sh`, `templates/devflow/scripts/validate-skills.sh`, hook in `templates/devflow/hooks/`, linee guida Anthropic sulle skill (*Skill authoring best practices*) e specifica Agent Skills.

La richiesta ha due parti attive (più la parte A, scartata), implementabili senza rompere i consumer:

| # | Tema | Impatto | Breaking per chi usa il plugin |
| --- | --- | --- | --- |
| **B** | Ogni skill con le sue `references/`, `scripts/` e `assets/` | Medio: si spostano file, cambiano i path, cambia il build | No (il path è interno al plugin) |
| **C** | Skill scritte in terza persona | Basso: si riscrivono le `description` (e poche righe nel corpo) | No, ma cambia il routing: vanno rifatti gli eval |

Ordine consigliato: **C → B**. C non tocca la struttura dei file e permette agli eval di misurare solo il cambio di `description`; B sposta e riorganizza gli asset e gli script prima dell'arrivo delle nuove feature.

---

## 0. Decisioni prese (2026-12-05)

| Punto | Decisione |
| --- | --- |
| D1–D4 — Rinomina al gerundio | **Scartata.** Nessuna skill core o adapter viene rinominata al gerundio; nomi delle cartelle, `name:`, comandi slash e id dei passi restano invariati (nessun alias, nessun ADR) |
| D5 — Reference condivise (`templates/devflow/references/`) | Spostare dentro la singola skill **solo quelle con un solo utente**; le altre restano al livello del plugin (`adapter-resolution.md` ha 12 utenti, `devflow-state.sh` 14) |
| D6 — "Terza persona" | `description` sempre in terza persona + parti narrative del corpo (`## Purpose`, `## Core Principles`, `## When NOT to Use`) in terza persona; le istruzioni restano all'imperativo, ma senza `I`/`we`/`you` |

---

## 1. Riferimento: cosa chiedono le linee guida

| Regola | Fonte | Stato in DevFlow |
| --- | --- | --- |
| `name`: max 64 caratteri, solo minuscole/cifre/trattini, niente `anthropic`/`claude` | spec Agent Skills | ✅ già rispettato (`validate-skills.sh` controlla il kebab-case) |
| `name` uguale al nome della cartella | spec Agent Skills | ✅ in `templates/`; ❌ in `dist/devflow/` il build accorcia `name: devflow-plan` in `name: plan` (scelta voluta, per avere `/devflow:plan`) |
| `description`: max 1024 caratteri, **sempre in terza persona** ("Processes Excel files…", mai "I can help…" o "You can use…"), dice cosa fa **e** quando usarla | best practices Anthropic | ⚠ 15/67 in terza persona, vedi §3 (per l'inventario esatto di 62 skill vedi [doc 15](15-analisi-references-scripts-assets-per-skill.md)) |
| Corpo di `SKILL.md` sotto le 500 righe; il resto in file caricati a richiesta | best practices Anthropic | ✅ la più lunga è `devflow-setup` (249 righe) |
| Reference a un livello di profondità da `SKILL.md`; TOC nei file oltre 100 righe | best practices Anthropic | ⚠ catene esistono: `run-mode.md` → `design-skill.md`, `state-machine.md` → `escalation-ladder.md` |
| `scripts/` = codice eseguibile (deterministico, "solve, don't punt"); `references/` = documenti da leggere; `assets/` = file usati nell'output (template, immagini, dati) | spec Agent Skills | ⚠ nessuna skill ha `scripts/`; solo `devflow-board` ha `assets/`; i template di output stanno in `references/`; `devflow-setup` usa una cartella `templates/` fuori standard |

---

## 2. Parte B — `references/`, `scripts/`, `assets/` per skill

### 2.1 Stato attuale

| Cosa | Dove sta | Problema |
| --- | --- | --- |
| 16 reference condivise | `templates/devflow/references/` | Alcune hanno un solo utente e appartengono a quella skill |
| Script di runtime (`board.sh`, `metrics.sh`, `doctor.sh`, `devflow-state.sh`, `verify-stamp.sh`, `review-packet.sh`, `agy-statusline.sh`) | `templates/devflow/scripts/`, mischiati con gli script di sviluppo (`validate-*`, `test-*`, `run-*`) | Nessuna skill ha una sua `scripts/`; nel plugin distribuito finiscono anche i tool di sviluppo |
| Asset | `templates/devflow/assets/logo.svg`; `skills/devflow-board/assets/board-template.html` | Solo `devflow-board` ha `assets/` |
| Template di output | in `references/` (`plan-template.md`, `task-template.md`, `blueprint-template.md`, `brief-template.md`, `adr-template.md`, `config-template.md`, `notify-template.md`×3, `registry-update-template.md`, `data-model-template.md`) e in `skills/devflow-setup/templates/` | Sono file che finiscono nell'output → per la spec sono **asset** |
| File sciolti | `skills/devflow-task/examples.md`, `skills/devflow-task/refinement-hints.md` | Fuori da `references/` |
| Bash inline | `devflow-learn` (10 blocchi: init store, log, search, list, promote con yq/jq), `devflow-pr` (5), `devflow-worktree` (3: calcolo port offset, add/remove) | Logica deterministica che il modello ricopia a ogni esecuzione → candidata a `scripts/` |
| Skill degli adapter senza `references/` | `angular-animations`, `common-caveman`, `common-clean-code`, `common-state-patterns`, `flutter-form`, `flutter-layout`, `flutter-supabase-migrations` | Va bene se restano corte (33–74 righe): `references/` va creata solo se c'è contenuto da spostare |

### 2.2 Regola proposta

| Cartella | Contiene | Regola |
| --- | --- | --- |
| `skills/<skill>/references/` | Documenti che il modello legge quando servono (protocolli, criteri, catalogo anti-pattern) | Un livello di profondità da `SKILL.md`; TOC sopra le 100 righe; `SKILL.md` dice **quando** leggerli |
| `skills/<skill>/scripts/` | Codice eseguibile, deterministico | `SKILL.md` dice chiaramente "esegui" (non "leggi"); gestione errori dentro lo script; dipendenze verificate (`jq`, `yq`) all'inizio |
| `skills/<skill>/assets/` | File copiati o riempiti nell'output (template Markdown/HTML, icone, schemi) | Mai letti come istruzioni |
| `templates/devflow/references/`, `templates/devflow/scripts/` (livello plugin) | Solo ciò che usano **due o più** skill/agent/hook | Restano condivisi; ogni skill li cita con `@devflow/references/…` come oggi |

Non si crea una cartella vuota solo per avere la struttura: `validate-skills.sh --strict` deve segnalare cartelle vuote, non cartelle mancanti.

### 2.3 Cosa si sposta — reference condivise

| File | Utenti oggi | Destinazione |
| --- | --- | --- |
| `accessibility-checklist.md` | solo `beautify` | → `skills/devflow-beautify/references/` |
| `status-schema.md` | solo `status` | → `skills/devflow-status/references/` |
| `verification-levels.md` | `hotfix`, `test` | resta condivisa (2 utenti) |
| `security-checklist.md` | agent `code-reviewer`, `security-auditor` | resta (la usano gli agent, non le skill) |
| `security-threat-model.md` | nessuna skill/agent; citata solo da `agent.yaml` e dai README | da decidere: collegarla a `ship`/`security-auditor` o toglierla |
| `adapter-resolution.md`, `state-machine.md`, `run-mode.md`, `escalation-ladder.md`, `model-selection.md`, `complexity-scoring.md`, `token-economy.md`, `design-skill.md`, `mcp-catalog.md`, `orientation.md`, `testing-patterns.md` | 3–14 utenti | restano condivise; da rompere le catene reference → reference (`run-mode` → `design-skill`, `state-machine` → `escalation-ladder`, `orientation` → `adapter-resolution`/`state-machine`) |

### 2.4 Cosa si sposta — template → `assets/`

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

### 2.5 Cosa si sposta — script

| Script | Utenti | Destinazione |
| --- | --- | --- |
| `board.sh` | `board` + hook `post-edit-accumulate.sh` | → `skills/devflow-board/scripts/`; l'hook punta al nuovo path |
| `doctor.sh` | solo `doctor` | → `skills/devflow-doctor/scripts/` |
| `review-packet.sh` | solo `ship` | → `skills/devflow-ship/scripts/` |
| `metrics.sh` | `metrics`, `ship` | resta condiviso (oppure in `metrics`, e `ship` lo cita via path di un'altra skill — sconsigliato) |
| `devflow-state.sh`, `verify-stamp.sh` | 14 e 6 utenti + hook + agent | restano condivisi |
| `agy-statusline.sh`, `measure-session-tokens.sh` | build/install, doctor | restano (non sono di una skill) |
| **nuovi** da bash inline | | `skills/devflow-learn/scripts/instincts.sh` (`init|log|search|list|promote`), `skills/devflow-worktree/scripts/worktree.sh` (`create|list|remove` + port offset), eventualmente `skills/devflow-pr/scripts/open-pr.sh` (commit solo dei path attesi, push, `gh pr create --body-file`) |
| script di sviluppo (`validate-*`, `run-*`, `test-*`, `check-adapter-versions.sh`) | repo | fuori dal perimetro di questa analisi; nota: oggi finiscono in `dist/`, valutare `templates/devflow/scripts/dev/` escluso dal build |

Ogni nuovo script ha il suo test in `templates/devflow/scripts/test-*.sh` (come `test-board.sh`, `test-devflow-state.sh`).

### 2.6 Modifiche al build e ai validator

- `scripts/build-plugin.sh:41` — la lista `RUNTIME_SH` e il controllo "ogni script citato esiste" (righe 47-50) devono includere `skills/*/scripts/`.
- `build-claude.sh` / `build-antigravity.sh` — `PLUGIN_DIRS_RE` copre già `skills`; verificare che i bit di esecuzione degli script si conservino in `dist/` e nel wrapper Antigravity.
- `validate-skills.sh --strict` — nuovi controlli: file in radice della skill diversi da `SKILL.md` = errore; template in `references/` (nome `*-template.*`) = warning; cartelle vuote = errore; ogni file in `references/`/`scripts/`/`assets/` citato almeno una volta da `SKILL.md` = errore se orfano.
- `validate-doc-links.sh` dopo gli spostamenti.
- `CONTRIBUTING.md` — sezione "Struttura di una skill" con la tabella del §2.2.

---

## 3. Parte C — terza persona

### 3.1 Description: stato attuale

| Forma | Skill | Esempio |
| --- | --- | --- |
| ✅ Terza persona (verbo + s) | 15 core: `backprop`, `blueprint`, `board`, `brainstorm`, `discover`, `implement`, `init`, `plan`, `pr`, `resume`, `setup`, `status`, `task`, `worktree`, `test`¹ | "Transforms DevFlow task into…" |
| ❌ Imperativo | `devflow-learn` ("Manage…"), `devflow-metrics` ("Display…"), `common-caveman` ("Rewrite…"), `common-clean-code` ("Enforce…"), `common-web-interface-guidelines` ("Audit…") | |
| ❌ Sintagma nominale (nessun verbo) | `devflow-auto`, `devflow-beautify`, `devflow-doctor`, `devflow-hotfix`, `devflow-run`, `devflow-ship`; tutte le `angular-*` (10), `nestjs-*` (8), `nextjs-*` (9), `common-state-patterns`, `flutter-supabase` | "Angular v22+ HTTP with resource()…" |
| ❌ Apre con "Use when…" (manca il *cosa fa*) | `flutter-architecture`, `flutter-form`, `flutter-layout`, `flutter-models`, `flutter-riverpod`, `flutter-supabase-migrations`, `flutter-theme` | "Use when implementing or fixing Flutter widget layouts…" |

¹ `devflow-test` apre con "Writes/runs": da sistemare in "Writes and runs".

Totale da riscrivere: **52 su 67**. Lunghezze ok (max 452 caratteri, limite 1024).

### 3.2 Formato proposto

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

### 3.3 Corpo delle skill

Il corpo è già quasi impersonale: le occorrenze di `you/your/I'll/we` sono 0–2 per skill (in `beautify`, `brainstorm`, `implement`, `run`, `setup`, `angular-aria`, `common-caveman`, `nestjs-error-handling`). Regola proposta:

- **Istruzioni**: imperativo ("Read `plan.md`", "Run …"), come raccomanda la guida Anthropic. Non si convertono in terza persona: allungano il testo senza guadagno.
- **Parti descrittive** (`## Purpose`, `## Core Principles`, `## When NOT to Use`): terza persona ("This skill turns…", "The skill stops when…").
- **Mai** "I", "we", "you": il soggetto è la skill o il modello.

### 3.4 Enforcement

Nuovo controllo in `validate-skills.sh`:

- errore se la `description` inizia con `Use `, con un imperativo noto (`Manage|Display|Rewrite|Enforce|Audit|Create|Generate|Run|Write` senza `s`) o con `I |You |We `;
- warning se la prima parola non finisce in `s` (euristica per i sintagmi nominali, con allowlist);
- errore se nel corpo compaiono `\b(I|we|you|your)\b` fuori dai blocchi di codice e dalle citazioni.

Dopo la riscrittura: `run-evals.sh` (routing e collisioni tra description cambiano), poi `build-plugin.sh`.

---

## 4. Piano di lavoro

| Fase | Contenuto | Verifica | Breaking |
| --- | --- | --- | --- |
| **1** — C | Riscrittura delle description + pulizia del corpo + controllo in `validate-skills.sh` | `validate-skills.sh --strict`, `run-evals.sh`, `build-plugin.sh` | No |
| **2** — B | Spostamento template → `assets/`, reference con un solo utente → skill, `doctor.sh`/`review-packet.sh`/`board.sh` → `scripts/` della skill, nuovi `instincts.sh`/`worktree.sh` con test, build e validator aggiornati, `CONTRIBUTING.md` | `validate-skills.sh --strict`, `run-hook-tests.sh` (hook di `board.sh`), test degli script, `validate-doc-links.sh`, `build-plugin.sh` | No |

Rischi principali:

1. **Hook che puntano a script spostati** (`board.sh`): coperti da `run-hook-tests.sh` solo se il test esercita il path reale.
2. **Il modello smette di leggere** ciò che è stato spostato: ogni spostamento lascia in `SKILL.md` un'istruzione chiara su quando leggere il file.
