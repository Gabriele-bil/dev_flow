# 13 — Analisi: architettura, DESIGN.md e documentazione indicizzata nel progetto consumer

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: [`flows/01-panoramica.md`](flows/01-panoramica.md), [`flows/02-setup-e-ideazione.md`](flows/02-setup-e-ideazione.md), [`11-analisi-adr.md`](11-analisi-adr.md), `templates/devflow/references/design-skill.md`, `references/token-economy.md`, le SKILL.md di `setup`/`init`/`discover`/`task`/`plan`/`implement`/`beautify`/`ship`, i template in `adapters/*/templates/`, `hooks/pre-scope-guard.sh`, `hooks/post-edit-accumulate.sh`, `scripts/board.sh`, `scripts/doctor.sh`, il README di [impeccable](https://github.com/pbakaus/impeccable).

Tre richieste, tutte relative a **cosa DevFlow produce dentro il progetto consumer** (livello B di [11](11-analisi-adr.md)):

| # | Richiesta | Sintesi della proposta |
| --- | --- | --- |
| 1 | File di architettura con diagramma Mermaid | `ARCHITECTURE.md` in root (+ uno nella cartella di ogni app in monorepo), creato da `setup`/`init`, aggiornato da `discover` e automaticamente da `ship`; diagrammi controllati in bash, e con `mmdc` quando è installato |
| 2 | `DESIGN.md` scritto anche con impeccable | `DESIGN.md` e `PRODUCT.md` **sempre presenti** in root e in ogni app UI: scritti da impeccable quando possibile, altrimenti da DevFlow; più un file DevFlow con le regole di implementazione UI legate allo stack |
| 3 | Tutti i Markdown in `devflow/` con `README.md` indice per cartella | In root restano solo `AGENTS.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md`, `DESIGN.md`, `PRODUCT.md`, `ARCHITECTURE.md`; tutto il resto in `devflow/` con indici generati da script; migrazione dentro `setup`, nessun supporto ai vecchi path |

Ordine di lavoro: **3 → 1 → 2**. Il layout è il prerequisito: architettura e design si costruiscono direttamente sui path nuovi.

---

## 0. Decisioni prese

| # | Tema | Decisione |
| --- | --- | --- |
| D1 | File in root | Solo `AGENTS.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md`, `DESIGN.md`, `PRODUCT.md`, `ARCHITECTURE.md`. Niente `CLAUDE.md` né `GEMINI.md`: Claude Code e Antigravity leggono `AGENTS.md` come fallback (verificato) |
| D2 | Design in monorepo | `DESIGN.md` e `PRODUCT.md` generali in root + `DESIGN.md` e `PRODUCT.md` nella cartella di ogni app UI (§4.2) |
| D3 | Architettura in monorepo | `ARCHITECTURE.md` generale in root (architettura complessiva e comunicazione tra app) + `ARCHITECTURE.md` nella cartella di ogni app (§3.1) |
| D4 | Esistenza di `DESIGN.md` | Deve **sempre** esistere per le app con UI: lo scrive impeccable se può, altrimenti DevFlow (§4.3) |
| D5 | Migrazione | Dentro `devflow.setup`: rileva una versione vecchia del plugin → chiede l'aggiornamento e migra; nessuna installazione → genera tutto da zero. In entrambi i casi fa tutte le domande necessarie (§2.5) |
| D6 | Vecchi path | **Non supportati**. Nessun fallback nelle skill: la versione del layout è registrata in `devflow/config.md` da `setup`, e una skill che trova un layout vecchio si ferma e rimanda a `/devflow.setup` (§2.5) |
| D7 | Nomi in `devflow/context/` | Minuscolo (`constitution.md`, `registry.md`, `product.md`) |
| D8 | Frontmatter | `summary`, `read_when`, `updated` obbligatori; `owner` facoltativo (§2.2) |
| D9 | Profondità di `devflow/docs/` | Ogni sottocartella ha il suo `README.md` indice, a qualsiasi profondità (§2.2) |
| D10 | Riassunti dei documenti migrati | Li propone l'agente leggendo ogni file, l'utente conferma (§2.5) |
| D11 | Versionamento | Tutti i file di documentazione, indici compresi, sono versionati in git (§2.7) |
| D12 | `ARCHITECTURE.md` in `ship` | Aggiornamento automatico nella stessa PR, **prima** del calcolo dello stamp di verifica (§3.2) |
| D13 | Validazione Mermaid | Controllo minimo in bash sempre; `mmdc` usato solo se installato (§3.5) |
| D14 | Domande per progetti nuovi | Brand/tono in Phase A e libreria di componenti in Phase C dell'intervista di `init` (§4.3) |
| D15 | Audit dei path | Analisi completa e verificata di tutti i path prima del rilascio, non una ricerca-e-sostituzione (§2.6) |
| D16 | ADR del plugin | Le decisioni sul plugin si registrano come ADR in `dev_flow/docs/adr/` (proposta del report [11](11-analisi-adr.md) adottata); fase 0 della roadmap (§6) |
| D17 | Formato dei file di impeccable | Ricavato da un progetto di prova monorepo come primo task della fase 4; non blocca le fasi 1–3 (§6) |
| D18 | Rilascio | Fasi 2–4 tutte nella 3.0.0: una sola migrazione per i progetti (§6) |
| D19 | Stamp di verifica | `ARCHITECTURE.md` (root e app) e gli indici `devflow/**/README.md` esclusi dall'hash di `verify-stamp.sh` (§3.2) |

---

## 1. Stato attuale

### 1.1 Documenti che DevFlow scrive oggi nel progetto consumer

| File | Dove oggi | Scritto da | Letto da | Indice? |
| --- | --- | --- | --- | --- |
| `AGENTS.md` | root | `setup`, `init` | host (sempre in contesto) | — |
| `constitution.md` | root | `setup`, `init` | `plan` (Constitution Gate), `discover`, `blueprint`, `plan-reviewer` | no |
| `REGISTRY.md` | root | `setup`; aggiornato da `implement`, `ship`, `learn` | quasi tutte le skill | no |
| `docs/product.md` | `docs/` | `setup`, `init` | `task` (obbligatorio), `brainstorm`, `blueprint`, `discover`, 3 agenti | no |
| `docs/design.md` | `docs/` | **nessuno** (solo fallback letto) | `task`, `plan`, `implement`, `beautify` | no |
| `docs/adr/ADR-NNN-*.md` | `docs/adr/` | `discover`, `init` | `task`, `plan`, consistency check asse F, `board` | **sì** — `docs/adr/README.md` |
| `PRODUCT.md`, `DESIGN.md` (+ `.impeccable/design.json`) | root | impeccable (`init`, `document`), offerti da `setup` Step 7d | impeccable; `DESIGN.md` anche da `plan`/`implement`/`beautify` | no |
| `devflow/config.md`, `devflow/ideas/`, `devflow/plans/`, `devflow/features/`, `devflow/board/` | `devflow/` | varie | varie | no |

### 1.2 Architettura: nessun artefatto dedicato

L'informazione architetturale esiste ma è **sparsa in quattro posti** e nessuno ha un diagramma:

| Dove | Cosa contiene | Limite |
| --- | --- | --- |
| `ADR-001-initial-architecture.md` (solo `init`, greenfield) | opzioni valutate, scelta, "component layout" | è una decisione datata, non una descrizione viva; non esiste in progetti brownfield |
| `constitution.md` | `layer-order`, regole di layering | regole, non struttura; niente moduli né flussi |
| `REGISTRY.md` → Patterns | componenti/pattern riusabili | elenco piatto, niente relazioni |
| `AGENTS.md` → rules | "Follow layer order: migrations → domain → data → providers → UI" | una riga |

Conseguenze: in un progetto brownfield `setup` non produce nulla di architetturale (Step 3b fa uno scan solo per dedurre naming); ogni sessione ricostruisce la mappa del sistema leggendo codice o interrogando `code-review-graph`; `plan` controlla l'allineamento con gli ADR (asse F) ma non con una vista d'insieme; il `plan-reviewer` non ha un riferimento per individuare dipendenze tra moduli che violano il disegno.

### 1.3 DESIGN.md: dipende interamente da un'offerta opzionale

Il flusso attuale (`references/design-skill.md`):

```mermaid
flowchart TD
    A["devflow.setup Step 7d<br/>adapter UI?"] -- no --> Z["nessun design context"]
    A -- sì --> B{"run mode?"}
    B -- sì --> Z
    B -- no --> C{"impeccable<br/>installabile?"}
    C -- "no (Antigravity senza node,<br/>install fallito)" --> Z2["fallback DESIGN.md-only<br/>ma DESIGN.md non esiste"]
    C -- sì --> D{"skill visibile<br/>in sessione?"}
    D -- "no (serve /reload-plugins)" --> Z3["notify: rilancia a mano"]
    D -- sì --> E["offerta una volta:<br/>/impeccable init + document?"]
    E -- rifiuta --> Z2
    E -- accetta --> F["PRODUCT.md + DESIGN.md (root)"]
```

Lacune:

1. **Nessuna garanzia di esistenza.** Su 5 dei 6 rami il progetto finisce senza `DESIGN.md`, e `plan`/`implement`/`beautify` lavorano con "generic guidelines".
2. **Greenfield (`init`) non è coperto.** `init` non esegue lo Step 7d; e `/impeccable document` "cattura il sistema visivo esistente" — su un progetto appena scaffoldato non c'è niente da catturare.
3. **Doppio path** `DESIGN.md` / `docs/design.md`: il secondo è letto in 9 punti (5 file) ma nessuna skill lo scrive.
4. **Monorepo**: un solo `DESIGN.md` e un solo `PRODUCT.md` in root anche quando le app UI hanno sistemi visivi e pubblici diversi.
5. **Manca la parte "come implementare la UI in questo stack".** `DESIGN.md` descrive palette, tipografia, spacing, componenti; non dice dove vivono i token nel codice (Tailwind config, SCSS, `ThemeData`), quale libreria di componenti usare, come trattare stati vuoto/loading/errore, i18n, accessibilità. Questa conoscenza è di DevFlow/adapter (esiste già `references/accessibility-checklist.md`) ma non arriva in un file del progetto.
6. **Nessun aggiornamento.** Dopo che `implement` introduce nuovi componenti UI, nessuno step propone di rigenerare `DESIGN.md`.

### 1.4 Documentazione: nessun indice tranne gli ADR

- I documenti di contesto sono divisi tra root (`constitution.md`, `REGISTRY.md`, `PRODUCT.md`, `DESIGN.md`), `docs/` e `devflow/`.
- Solo `docs/adr/README.md` fa da indice, ed è il modello giusto: `plan` e `consistency-check.md` leggono l'indice e aprono solo gli ADR citati.
- Per il resto le skill aprono i file interi. `references/token-economy.md` ha una regola *index-first* per il **codice** (code-review-graph), non per la documentazione.
- `doctor.sh` misura i token di `CLAUDE.md`, `AGENTS.md`, `constitution.md`, `REGISTRY.md`, `docs/product.md` e suggerisce "move reference detail to docs/" — cioè proprio verso una cartella che oggi non ha indice.

---

## 2. Proposta 3 (prerequisito) — layout `devflow/` con indici

### 2.1 Layout target

Root consentita (D1):

| File | Proprietario | Perché in root |
| --- | --- | --- |
| `AGENTS.md` | DevFlow (blocchi managed) + utente | unico file di contesto per gli agenti; Claude Code e Antigravity lo leggono come fallback, quindi `CLAUDE.md` e `GEMINI.md` non servono |
| `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md` | utente | convenzioni di GitHub, dei registri dei pacchetti e degli strumenti di release |
| `DESIGN.md`, `PRODUCT.md` | impeccable, altrimenti DevFlow | impeccable li cerca nella root del progetto (§2.4) |
| `ARCHITECTURE.md` | DevFlow | vista d'insieme del sistema, visibile a chi apre il repo (§3) |

Tutto il resto (`constitution.md`, `REGISTRY.md`, `docs/**`, `SECURITY.md`, `CLAUDE.md`, `GEMINI.md`) va in `devflow/` o viene eliminato (§2.5). I Markdown dentro `.github/` (template di issue/PR) non sono in root e restano dove GitHub li richiede; se serve la scheda "Security policy" di GitHub, `SECURITY.md` va in `.github/SECURITY.md` invece che in `devflow/docs/`.

**Nota sui nomi**: `PRODUCT.md` (root, di impeccable: brand, pubblico, piattaforma) e `devflow/context/product.md` (DevFlow: feature, dominio, stato) sono file diversi con contenuti diversi, come già stabilito da `design-skill.md`. Il nome quasi identico può confondere gli agenti: gli indici e `AGENTS.md` devono dire in una riga cosa contiene ciascuno.

Single app:

```text
<progetto>/
├── AGENTS.md
├── README.md, CHANGELOG.md, LICENSE, CONTRIBUTING.md
├── DESIGN.md, PRODUCT.md          ← impeccable o DevFlow (§4)
├── ARCHITECTURE.md                ← DevFlow (§3)
└── devflow/
    ├── README.md                  ← indice radice: una riga per sezione
    ├── config.md                  ← include **Layout version:** (D6)
    ├── context/
    │   ├── README.md
    │   ├── constitution.md        ← da /constitution.md
    │   ├── registry.md            ← da /REGISTRY.md
    │   └── product.md             ← da /docs/product.md
    ├── architecture/
    │   └── README.md              ← indice: punta a /ARCHITECTURE.md
    ├── design/
    │   ├── README.md              ← indice: punta a /DESIGN.md, /PRODUCT.md e ui-guidelines.md
    │   └── ui-guidelines.md       ← nuovo (Proposta 2)
    ├── adr/
    │   ├── README.md              ← da /docs/adr/README.md (formato attuale esteso)
    │   └── ADR-NNN-*.md
    ├── docs/                      ← altri Markdown del progetto; ogni sottocartella con README.md (D9)
    │   ├── README.md
    │   └── runbooks/README.md …
    ├── ideas/      README.md + [slug].md
    ├── plans/      README.md + *-blueprint.md
    ├── features/   README.md + NNN_name/…   ← indice generato, non un README per feature
    └── board/
```

Monorepo — differenze rispetto alla single app (D2, D3):

```text
<progetto>/
├── DESIGN.md, PRODUCT.md          ← generali: principi, brand e token condivisi
├── ARCHITECTURE.md                ← generale: sistema e comunicazione tra app
├── apps/web/                      ← app UI
│   ├── ARCHITECTURE.md            ← architettura interna dell'app
│   ├── DESIGN.md                  ← sistema visivo dell'app
│   └── PRODUCT.md                 ← design brief dell'app (pubblico, piattaforma)
├── apps/admin/                    ← app UI: stessi tre file
├── apps/api/                      ← app non UI
│   └── ARCHITECTURE.md            ← solo architettura
└── devflow/
    ├── architecture/README.md     ← indice: /ARCHITECTURE.md + ARCHITECTURE.md di ogni app
    └── design/
        ├── README.md              ← indice: DESIGN.md/PRODUCT.md di root e di ogni app UI
        ├── ui-guidelines.md       ← regole comuni
        └── apps/
            ├── README.md
            └── <app>.md           ← regole di implementazione per app (stack diverso → regole diverse)
```

I file nella cartella di ogni app non violano D1, che riguarda la root del repo. Stanno lì per due ragioni: impeccable tratta ogni app come un progetto e cerca `DESIGN.md`/`PRODUCT.md` nella sua root; e chi lavora dentro un'app trova la sua architettura accanto al codice. Le cartelle `devflow/architecture/` e `devflow/design/` contengono gli indici che li collegano, così l'agente parte sempre da `devflow/README.md`.

Altre scelte:

- **`AGENTS.md` punta a `devflow/README.md`** e alle due letture obbligatorie (`devflow/context/constitution.md`, `devflow/context/registry.md`). Niente più elenchi di path sparsi nel template.
- **Dentro `features/NNN_name/` non si aggiunge un README per cartella**: `task.md` e `plan.md` sono già il contenuto e hanno header strutturati. Basta l'indice `features/README.md` (numero, titolo, status, branch) generato dallo stato.

### 2.2 Contratto dell'indice

Ogni documento sotto `devflow/` (esclusi `features/NNN_*/*` e `board/`) ha questo frontmatter (D8) e una riga di ritorno all'indice:

```markdown
---
summary: Regole per implementare la UI nello stack: token nel codice, componenti, stati, a11y.
read_when: Prima di scrivere o modificare file UI ([ui] nel plan).
updated: 2026-12-04
owner: devflow            # facoltativo: devflow | impeccable | user
---
> Indice: [design/README.md](README.md)

# UI guidelines
...
```

Ogni `README.md` di cartella è **generato** e ha sempre la stessa forma:

```markdown
<!-- devflow-managed:start:index -->
# Architecture — indice

| File | Contenuto | Leggere quando | ~Token |
| --- | --- | --- | --- |
| [/ARCHITECTURE.md](../../ARCHITECTURE.md) | Sistema e comunicazione tra le app | Feature che tocca più app o una nuova integrazione | 900 |
| [apps/web/ARCHITECTURE.md](../../apps/web/ARCHITECTURE.md) | Architettura interna di web | Feature con **App:** web | 800 |
| [apps/api/ARCHITECTURE.md](../../apps/api/ARCHITECTURE.md) | Architettura interna di api | Feature con **App:** api | 700 |
<!-- devflow-managed:end:index -->

<!-- note libere dell'utente sotto questa riga, mai toccate -->
```

Un indice elenca i file della propria cartella e una riga per ogni sottocartella, che punta al `README.md` della sottocartella. Così ogni sottocartella, a qualsiasi profondità, ha il suo indice (D9) e l'agente scende un livello alla volta. L'indice radice `devflow/README.md` ha una riga per sezione — ~150–250 token in tutto.

Regole:

1. **L'indice si genera, non si scrive a mano.** Nuovo script `scripts/docs-index.sh` (bash + awk): legge i frontmatter, stima i token (parole × 1,33, come già fa `doctor.sh`), riscrive solo il blocco managed, ricorsivamente. Per gli indici di `architecture/` e `design/` ricava i file in root e nelle cartelle delle app dalla tabella Apps di `devflow/config.md`. `--check` esce ≠ 0 se trova file senza frontmatter o senza backlink, file non indicizzati, sottocartelle senza `README.md`, un indice non aggiornato o un'app senza i file attesi.
2. **Rigenerazione automatica**: hook `PostToolUse` su `Write|Edit` con path `devflow/**/*.md`, `ARCHITECTURE.md`, `DESIGN.md`, `PRODUCT.md` (root o app) → `docs-index.sh <cartella>` (e cartella padre se nasce una sottocartella), `async: true` con timeout (regola del repo per gli hook di I/O). Si può estendere `post-edit-accumulate.sh`, che già osserva `devflow/`.
3. **`summary` e `read_when` li scrive la skill che crea il documento**, non lo script: sono giudizio, non meccanica. Lo script li riporta e segnala quando mancano.
4. **`features/README.md`** è generato da `.devflow-state.json` + header di `task.md`/`plan.md` (riuso del parser di `board.sh`), non dal frontmatter.
5. **File fuori da `devflow/`**: `ARCHITECTURE.md` (scritto da DevFlow) e i `DESIGN.md`/`PRODUCT.md` scritti da DevFlow hanno il frontmatter ma non il backlink (non stanno in una cartella con indice). Quelli scritti da impeccable non vengono toccati: l'indice li descrive con una riga scritta da `setup`.

### 2.3 Regola *index-first* per gli agenti

Da aggiungere in `references/token-economy.md` (che oggi copre solo il codice) e richiamata da `AGENTS.md`:

> Documentazione di progetto → leggi `devflow/README.md`, poi il `README.md` della sezione. Apri un file solo se la colonna "Leggere quando" corrisponde al compito, o se `task.md`/`plan.md` lo cita esplicitamente.

Impatto realistico sui token:

| Tipo di documento | Risparmio | Perché |
| --- | --- | --- |
| `constitution.md`, `registry.md`, `product.md` | **nessuno** per `task`/`plan` | sono letture obbligatorie: l'indice aggiungerebbe ~200 token invece di toglierne |
| ADR | già ottenuto oggi | `docs/adr/README.md` esiste; la proposta lo generalizza |
| `ARCHITECTURE.md`, `DESIGN.md`, `ui-guidelines.md` | **medio**, più alto in monorepo | una feature confinata in un'app legge solo i file di quell'app (+ i generali se tocca più app) |
| `devflow/docs/**` (guide, runbook dell'utente), `ideas/`, `plans/` | **alto** | oggi un agente che cerca contesto li apre a tentativi; con l'indice decide da una riga |
| Sessioni di orientamento (`status`, `resume`, domande libere) | **alto** | `devflow/README.md` sostituisce la scansione di root + `docs/` |

Le skill core **non** passano dall'indice per i file che leggono sempre: li aprono direttamente, con il path nuovo. L'indice serve per tutto il resto.

### 2.4 `DESIGN.md` e `PRODUCT.md`

Il README di impeccable dice che `init` scrive `PRODUCT.md`, `document` scrive `DESIGN.md` e "every later command reads it"; nel repo di impeccable entrambi stanno in root. Restano quindi nella root del progetto e, in monorepo, nella cartella di ogni app UI (D2). Compaiono nell'indice `devflow/design/README.md`.

### 2.5 `devflow.setup`: installazione e migrazione (D5, D6, D10)

`setup` diventa l'unico punto di ingresso sia per i progetti nuovi sia per l'aggiornamento:

```mermaid
flowchart TD
    S["/devflow.setup"] --> V{"devflow/config.md esiste?"}
    V -- no --> L{"file DevFlow legacy?<br/>constitution.md, REGISTRY.md,<br/>docs/product.md, docs/adr/"}
    L -- no --> N["Installazione da zero:<br/>questionario completo,<br/>genera tutti i file nel layout nuovo"]
    L -- sì --> U
    V -- sì --> LV{"Layout version<br/>&lt; versione del plugin?"}
    LV -- no --> R["Refresh (come oggi):<br/>solo sezioni managed"]
    LV -- sì --> U["Chiede l'aggiornamento"]
    U -- rifiuta --> X["STOP: le skill non funzionano<br/>sul layout vecchio"]
    U -- accetta --> P["Piano di migrazione mostrato<br/>(file → nuovo path, file eliminati,<br/>riassunti proposti)"]
    P --> M["git mv + riscrittura link<br/>+ frontmatter + indici"]
    M --> Q["Domande mancanti per i file nuovi<br/>(ARCHITECTURE, DESIGN, PRODUCT, ui-guidelines)"]
    Q --> C["Scrive Layout version in config.md"]
    N --> C
```

- **Rilevamento della versione**: `setup` scrive `**Layout version:** <n>` in `devflow/config.md` (n = versione del layout, che cambia solo quando cambia la struttura dei file, non a ogni release). Un progetto senza questo campo, o con file nei path legacy, è una versione vecchia.
- **Nessun supporto ai vecchi path (D6)**: le skill leggono solo i path nuovi. Ogni skill che richiede il contesto controlla `Layout version` nel suo input contract; se manca o è vecchia si ferma con `Layout DevFlow obsoleto → esegui /devflow.setup per aggiornare`. Lo stesso messaggio arriva dall'orientamento a inizio sessione (`references/orientation.md`). Niente doppi path nelle skill.
- **Domande**: in entrambi i casi `setup` fa tutte le domande necessarie. In aggiornamento salta quelle già risolte dai file esistenti, ma pone sempre quelle sui file nuovi (architettura, design, regole UI).
- **Spostamenti**: `git mv` per preservare la storia; riscrittura di tutti i link relativi nei file spostati e nei file che li citano (`README.md` del progetto compreso); i riferimenti `**ADRs:** docs/adr/…` dentro `task.md`/`plan.md` delle feature esistenti vengono aggiornati.
- **`CLAUDE.md`/`GEMINI.md` esistenti**: `setup` li confronta con `AGENTS.md`; il contenuto non duplicato viene proposto come aggiunta ad `AGENTS.md` (se breve e sempre necessario) o come file in `devflow/docs/` con voce d'indice (se di riferimento); poi `git rm` previa conferma. `CLAUDE.local.md` non viene toccato.
- **Markdown dell'utente** (`docs/**/*.md` non generati da DevFlow, `SECURITY.md`, altri `.md` in root fuori dall'elenco): spostati in `devflow/docs/` mantenendo la struttura delle sottocartelle. L'agente legge ogni file e propone `summary` e `read_when`; l'utente conferma o corregge, anche in blocco (D10).
- **Mai in run mode**: la migrazione richiede conferme.

### 2.6 Audit dei path (D7, D15)

Il cambio dei path è la parte più rischiosa del lavoro. Senza fallback (D6), un solo riferimento dimenticato fa cercare a una skill un file che non esiste più: nel caso migliore la skill si ferma, nel peggiore prosegue senza contesto e produce un piano che ignora constitution o ADR, senza che nessuno se ne accorga. L'audit è quindi un'attività a sé, con un inventario completo prima di modificare qualunque file e una verifica meccanica dopo.

**Inventario di partenza** (grep su `templates/devflow/` e `scripts/`, 2026-12-04):

| Path vecchio | Path nuovo | Occorrenze | File |
| --- | --- | --- | --- |
| `docs/product.md` | `devflow/context/product.md` | 72 | 26 |
| `constitution.md` | `devflow/context/constitution.md` | 119 | 53 |
| `REGISTRY.md` | `devflow/context/registry.md` | 111 | 48 |
| `docs/adr/…` | `devflow/adr/…` | 45 | 18 |
| `docs/design.md` | rimosso (§4.5) | 9 | 5 |
| `CLAUDE.md` / `GEMINI.md` | rimossi (solo `AGENTS.md`) | 13 | 7 |
| — | `ARCHITECTURE.md`, `<app>/ARCHITECTURE.md`, `<app>/DESIGN.md`, `<app>/PRODUCT.md`, `devflow/design/ui-guidelines.md` | nuovi | da aggiungere dove servono |

Distribuzione dei file coinvolti: skill 35, adapter 25 (template e step), script 6, agenti 5, reference 3, hook 3, eval 2, più `templates/devflow/README.md`, `CONTRIBUTING.md`, `agent.yaml`, `scripts/create-adapter.sh`, e nel repo `README.md` e `docs/architecture.md`. Il conteggio va ripetuto all'inizio della fase 2: il plugin cambia nel frattempo.

**Procedura**:

1. **Inventario per occorrenza, non per file**: uno script produce una tabella con file, riga, testo e path trovato per ogni occorrenza dei pattern sopra, più varianti (`./docs/`, `@docs/`, path tra backtick, in link Markdown, in glob, in stringhe bash, in JSON).
2. **Classificazione di ogni riga**, a mano o con revisione: *path da aprire o scrivere* (cambia), *concetto* (es. "Constitution Gate", "aggiorna il REGISTRY": resta), *testo di migrazione* (resta, va in allowlist), *esempio/fixture* (cambia anche lui).
3. **Modifica** guidata dalla tabella, area per area (skill, agenti, reference, adapter, hook, script, eval, documentazione).
4. **Verifica meccanica**: `validate-consumer-paths.sh` deve passare con zero occorrenze fuori allowlist.
5. **Verifica di comportamento**: test end-to-end su due progetti fixture (single app e monorepo, layout 2.x) migrati da `setup`, poi una pipeline `task → plan → implement → test → ship → pr` completa su ciascuno, controllando che ogni file di contesto sia letto dal path nuovo.

Casi che una sostituzione meccanica sbaglia:

| Caso | Esempio | Cosa fare |
| --- | --- | --- |
| Nome usato come concetto, non come path | "aggiorna il REGISTRY", "Constitution Gate" | non cambiare il concetto; cambiare solo dove è un path da aprire |
| Path relativi in esempi e template | `**ADRs:** docs/adr/ADR-001-…` in `task-template.md`, `roadmap-generation.md`, `test-board.sh` | aggiornare anche fixture e test |
| Pattern nei glob e nei `case` degli hook | `docs/*\|REGISTRY.md\|CLAUDE.md` in `pre-scope-guard.sh`; `docs/adr/` in `post-edit-accumulate.sh` | aggiornare e coprire con un test del hook |
| Path costruiti in bash | `$WORKSPACE_ROOT/docs/adr` in `board.sh`; lista documenti in `doctor.sh` | aggiornare e coprire con test |
| Maiuscolo → minuscolo | `REGISTRY.md` → `registry.md` | su macOS (filesystem case-insensitive) un errore non si vede in locale; i test devono girare anche su Linux (CI) |
| Path per app in monorepo | file di architettura/design nella cartella di ogni app | risolti sempre dalla tabella Apps di `config.md`, mai scritti a mano nelle skill |
| Messaggi e testi utente | "Per CLAUDE.md Git Safety Protocol" in `pre-bash-destructive-guard.sh` | riformulare in modo neutro |
| Documentazione del plugin | `flows/01-panoramica.md` (albero file, matrice skill × artefatti), `docs/architecture.md`, README | aggiornare nello stesso PR |
| Build | `dist/devflow/`, `dist/devflow-antigravity/` | rigenerati da `build-plugin.sh`, mai modificati a mano; ricontrollare il grep anche su `dist/` dopo la build |

**Garanzia permanente**: `scripts/validate-consumer-paths.sh`, eseguito in CI e aggiunto ai comandi di `CLAUDE.md` del repo, fallisce se in `templates/devflow/` compare un path legacy usato come path. Le eccezioni legittime (la tabella di migrazione in `references/project-layout.md`, i messaggi del rilevamento legacy in `setup`) stanno in una allowlist esplicita. `references/project-layout.md` è l'unico proprietario dei path consumer: tabella file → path → owner → letto da.

Dopo le modifiche: `validate-skills.sh --strict`, `run-evals.sh`, `run-hook-tests.sh`, `validate-doc-links.sh`, `validate-consumer-paths.sh`, `build-plugin.sh`, e i test end-to-end del punto 5.

### 2.7 Versionamento (D11)

Tutti i file di documentazione sono versionati: `devflow/**/*.md` compresi gli indici generati, `ARCHITECTURE.md`, `DESIGN.md`, `PRODUCT.md` (root e app), `.impeccable/design.json`. `setup` verifica che `.gitignore` non li escluda. Restano esclusi solo i file di stato e runtime già ignorati oggi (`.devflow-state.json`, `.devflow-metrics/`, `.devflow-run.json`, …). Gli indici versionati rendono visibile in PR ogni documento aggiunto o modificato.

### 2.8 Altre modifiche al plugin

| Componente | Modifica |
| --- | --- |
| Template `adapters/*/templates/*.template.md` e `skills/devflow-setup/templates/` (5 set) | `AGENTS.template.md` punta a `devflow/README.md`; gli altri template ricevono il frontmatter; nuovi template `ARCHITECTURE` (generale e per app), `ui-guidelines`, `DESIGN` e `PRODUCT` (usati quando impeccable non può) |
| `hooks/post-edit-accumulate.sh` | osserva `devflow/adr/` invece di `docs/adr/`; lancia la rigenerazione degli indici |
| `hooks/pre-scope-guard.sh` | le esenzioni in root diventano esattamente gli otto file consentiti, più `ARCHITECTURE.md`/`DESIGN.md`/`PRODUCT.md` nelle cartelle delle app |
| `scripts/board.sh`, `scripts/test-board.sh` | ADR da `devflow/adr/` |
| `scripts/doctor.sh` + `skills/devflow-doctor/SKILL.md` | misura solo `AGENTS.md` (non più `CLAUDE.md`); nuovi check: layout version, `docs-index.sh --check`, Markdown in root fuori dall'elenco, `CLAUDE.md`/`GEMINI.md` presenti, `ARCHITECTURE.md` mancante (root o app), `DESIGN.md`/`PRODUCT.md` mancanti per un'app UI, `mmdc` (`OPTIONAL`) |
| `plan` SKILL + `plan-anti-patterns.md`, `mcp-catalog.md` | riferimenti a `CLAUDE.md` rimossi |
| `evals/cases/*.json` | casi che citano i path vecchi; nuovi casi per `setup` in modalità aggiornamento |
| Antigravity builder | nessun impatto atteso (riscrive solo `@devflow/`), da verificare con `build-antigravity.sh` |
| Versione | **3.0.0** (breaking) |

---

## 3. Proposta 1 — architettura con Mermaid

### 3.1 Contenuto

Single app: un file, `ARCHITECTURE.md` in root. Monorepo (D3): `ARCHITECTURE.md` generale in root + `ARCHITECTURE.md` nella cartella di ogni app.

| Sezione | `ARCHITECTURE.md` root | `<app>/ARCHITECTURE.md` (monorepo) | Diagramma |
| --- | --- | --- | --- |
| Sistema | attori, app, servizi esterni (C4 "context") | — | `flowchart LR` |
| App e comunicazione | monorepo: app, librerie condivise, protocolli tra app (REST, eventi, code), contratti condivisi | dipendenze dell'app verso le altre (solo un rimando, il dettaglio è nel generale) | `flowchart TB` con `subgraph` |
| Layer | single app: ordine dei layer e direzione ammessa delle dipendenze | ordine dei layer dell'app (dallo stack) | `flowchart TB` |
| Moduli / feature | single app: moduli, layer di appartenenza, dipendenze | moduli dell'app | tabella (oltre ~10 nodi è più compatta di un grafo) |
| Flussi chiave | 1–3 flussi critici (in monorepo: quelli che attraversano più app) | 1–3 flussi interni | `sequenceDiagram` |
| Dati | store, ownership (per app in monorepo) | modelli dell'app | tabella; `erDiagram` solo se ≤ 8 entità |
| Integrazioni | API esterne, auth, code, osservabilità | quelle usate dall'app | tabella |
| Decisioni | link agli ADR | link agli ADR dell'app | — |
| Metadati | `**Verified at:** <git sha>` | idem | — |

Budget: ~900 token per file. Esempio della sezione "App e comunicazione" del file generale, monorepo Next.js + NestJS:

```mermaid
flowchart TB
    U([Utente]) --> WEB
    subgraph apps
      WEB["web (nextjs)"]
      API["api (nestjs)"]
    end
    subgraph libs
      CONTRACTS["shared-contracts"]
    end
    WEB -- "REST /api/*" --> API
    WEB -.-> CONTRACTS
    API -.-> CONTRACTS
    API --> DB[("PostgreSQL")]
    API --> AUTH["Supabase Auth"]
```

Vincoli: massimo ~20 nodi per diagramma; nomi reali di cartelle/moduli, non concetti generici; ogni nodo riconducibile a un path del repo o a un servizio in `config.md`.

### 3.2 Chi lo scrive e quando

```mermaid
flowchart LR
    INIT["devflow.init<br/>Step 3.3"] -- "da ADR-001 + scaffold" --> A[("ARCHITECTURE.md<br/>root + app")]
    SETUP["devflow.setup<br/>nuovo Step 3c"] -- "scan brownfield" --> A
    DISC["devflow.discover<br/>Step 6"] -- "ADR Accepted che cambia la forma" --> A
    SHIP["devflow.ship"] -- "automatico se Architecture impact,<br/>prima dello stamp" --> A
    A --> PLAN["devflow.plan<br/>consistency check"]
    A --> REV["plan-reviewer"]
    A --> BP["devflow.blueprint"]
    DOC["devflow.doctor"] -. "drift check" .-> A
```

| Momento | Azione |
| --- | --- |
| `devflow.init` (greenfield) | genera i file dall'ADR-001 (component layout) e dallo scaffold appena creato, nello Step 3.3 |
| `devflow.setup` (brownfield o migrazione), nuovo Step 3c dopo lo scan | con `code-review-graph` disponibile → `get_minimal_context_tool` / `query_graph_tool` per moduli e dipendenze; altrimenti scan delle cartelle feature dell'adapter (già fatto in 3b) + import principali. In monorepo: un file per app più il generale. Bozza mostrata all'utente prima di scriverla |
| `devflow.discover` Step 6 | ADR `Accepted` con scope "Greenfield System Architecture" o "Major Refactor" → aggiorna le sezioni toccate (file generale e/o dell'app `--app`) e aggiunge il link in "Decisioni" |
| `devflow.plan` | nuovo campo `**Architecture impact:** none \| <file e sezioni>` in `plan-template.md`, valorizzato quando la File List crea moduli, nuove dipendenze tra moduli o tra app, o integrazioni |
| `devflow.ship` (D12) | `Architecture impact` ≠ `none` → aggiorna **automaticamente** i file indicati nella stessa PR, aggiorna `Verified at`, esegue il controllo dei diagrammi (§3.5). L'aggiornamento entra nel review packet come ogni altra modifica |
| `devflow.doctor` | `Verified at` vs `git log`: commit che aggiungono cartelle di primo livello sotto le directory feature dell'adapter dopo quel SHA → `DEGRADED: architecture may be stale` |

**Ordine dentro `ship`**: oggi lo stato `shipped` registra `**Shipped tree:** <hash>` e `verification.md` è legato all'hash dell'albero (`scripts/verify-stamp.sh`); `devflow.pr` esegue `check-shipped` e si ferma se l'albero è cambiato dopo lo ship. L'aggiornamento dei file di architettura avviene quindi **prima** del calcolo dello stamp e della transizione a `shipped`. Siccome tocca solo documentazione, non invalida `verification.md`: `verify-stamp.sh` esclude dall'hash `ARCHITECTURE.md` (root e app) e `devflow/**/README.md` (D19), altrimenti ogni aggiornamento costringerebbe a rifare la verifica dei test. L'esclusione è una lista esplicita di path, non un pattern generico su `*.md`: un Markdown che fa parte del prodotto (es. contenuti renderizzati dall'app) deve continuare a contare. Va coperta da un test in `run-hook-tests.sh` / test dello script, perché `pre-bash-stamp-guard.sh` si basa sullo stesso hash.

### 3.3 Chi lo legge

- `devflow.plan` → nuovo controllo nel consistency check (accanto all'asse F "ADR alignment"): la File List introduce una dipendenza che il diagramma dei layer o della comunicazione tra app non ammette? → Required. In monorepo legge il file generale + quello dell'app del task (`**App:**`).
- `plan-reviewer` e `devflow.blueprint` → per contracts-first e lane ownership: i confini delle lane si ricavano dai moduli e dalle app.
- **Non** `task`: lavora a livello di prodotto.
- Sessioni libere → attraverso l'indice (`read_when`).

### 3.4 Adapter

Coerente con "gli adapter possiedono la verità sullo stack": nuovo template per adapter `adapters/<stack>/templates/ARCHITECTURE.template.md`, con il diagramma dei layer precompilato dal `layer-order` dello stack e i punti di scan (`lib/features/*/`, `src/app/*/`, `app/*/`, `src/modules/*/`). In single app è il template di `ARCHITECTURE.md`; in monorepo è il template del file di ogni app, mentre il file generale usa un template comune in `skills/devflow-setup/templates/`. `ADAPTER.schema.md` va aggiornato.

### 3.5 Validazione dei diagrammi (D13)

Due livelli, entrambi nello stesso script `scripts/validate-mermaid.sh`:

| Livello | Quando | Cosa controlla |
| --- | --- | --- |
| Controllo minimo in bash | sempre | ogni blocco ```` ```mermaid ```` inizia con un tipo noto (`flowchart`, `sequenceDiagram`, `erDiagram`, `stateDiagram-v2`); parentesi, quadre e virgolette bilanciate; nessuna riga vuota dentro una definizione di nodo; numero di nodi sotto soglia (~20) |
| `mmdc` (`@mermaid-js/mermaid-cli`) | solo se `mmdc` è sul PATH | parse reale di ogni blocco |

- Lo script è usato da `setup`, `init`, `discover`, `ship` dopo ogni scrittura e da `doctor`.
- `mmdc` non viene mai installato da DevFlow: `doctor` lo riporta come `OPTIONAL` ("Missing — Mermaid checked by bash lint only"), come oggi fa con impeccable.
- Il vincolo "solo Markdown + bash/jq" del plugin resta intatto.
- Il controllo in bash non intercetta tutti gli errori di sintassi (es. una freccia scritta male): un diagramma può passare il controllo e non essere disegnato. È il prezzo di non avere dipendenze obbligatorie.

---

## 4. Proposta 2 — `DESIGN.md` per le app UI

### 4.1 Divisione delle responsabilità

| File | Scritto da | Contenuto |
| --- | --- | --- |
| `DESIGN.md` (+ `.impeccable/design.json`) | **impeccable**, altrimenti **DevFlow** (D4) | sistema visivo: palette, tipografia, spacing, componenti, tono |
| `PRODUCT.md` | **impeccable** (`init`), altrimenti **DevFlow** | design brief: brand, pubblico, piattaforma |
| `devflow/design/ui-guidelines.md` (+ `apps/<app>.md` in monorepo) | **DevFlow + adapter** | come si implementa il sistema in questo stack: dove vivono i token nel codice (Tailwind config / CSS variables / SCSS / `ThemeData`), libreria di componenti e quando estenderla, stati vuoto/loading/errore obbligatori, i18n, checklist di accessibilità (da `references/accessibility-checklist.md`), responsive/breakpoint, divieti (valori hardcoded quando esiste un token) |

`ui-guidelines.md` è breve (~500 token) e rimanda a `DESIGN.md` per ogni valore: nessun token duplicato, come già prescrive `design-skill.md` ("one source, no duplicate tokens in context").

### 4.2 Monorepo (D2)

| File | Contenuto |
| --- | --- |
| `DESIGN.md` (root) | principi, brand, tono e token condivisi da tutte le app UI |
| `PRODUCT.md` (root) | brand e pubblico dell'intero prodotto |
| `<app-path>/DESIGN.md` | sistema visivo dell'app: eredita dal generale e dichiara solo le differenze (palette propria, densità, componenti specifici) |
| `<app-path>/PRODUCT.md` | pubblico e piattaforma dell'app (es. `admin` per operatori interni su desktop, `web` per clienti su mobile) |

Ogni file di app inizia con un rimando al generale (`Extends: ../../DESIGN.md`, `Extends: ../../PRODUCT.md`), così chi legge quello dell'app sa che deve considerare anche l'altro. impeccable si lancia nella root per i file generali e nella cartella di ogni app per quelli dell'app. App non UI (`nestjs`) → né `DESIGN.md` né `PRODUCT.md`.

Lettura nella pipeline: per un task con `**App:** web` si leggono i file di root + quelli di `apps/web/`; se impeccable è disponibile, è lui a leggerli quando lavora nella cartella dell'app.

### 4.3 `DESIGN.md` sempre presente (D4)

```mermaid
flowchart TD
    A["app UI in setup / init"] --> B{"impeccable disponibile<br/>e sessione interattiva?"}
    B -- sì --> C{"UI esistente?"}
    C -- "sì (brownfield)" --> D["impeccable init → PRODUCT.md<br/>impeccable document → DESIGN.md"]
    C -- "no (greenfield)" --> E["impeccable init → PRODUCT.md<br/>DESIGN.md scritto da DevFlow<br/>dalle risposte dell'intervista"]
    B -- "no (non installabile,<br/>run mode, rifiuto)" --> F["DESIGN.md e PRODUCT.md<br/>scritti da DevFlow"]
    D --> G["ui-guidelines.md dall'adapter"]
    E --> G
    F --> G
    G --> H["indice devflow/design/README.md"]
    F -. "impeccable disponibile in seguito" .-> D2["doctor / ship: proponi<br/>impeccable init / document"]
    E -. "prima feature UI completata" .-> D2
```

In monorepo il flusso si ripete per la root e per ogni app UI.

- **Quando scrive DevFlow**: in tutti i casi in cui impeccable non può (non installato, Antigravity senza Node, run mode, l'utente rifiuta l'interazione) e nei progetti nuovi, dove `document` non ha niente da catturare. La regola attuale di `design-skill.md` ("Never write `DESIGN.md` from DevFlow templates") va sostituita con "DevFlow writes `DESIGN.md` / `PRODUCT.md` only when they do not exist and impeccable cannot".
- **Contenuto scritto da DevFlow**: token dedotti dal codice (config Tailwind, `ThemeData`, variabili CSS/SCSS, tema della libreria di componenti) nei progetti esistenti; dalle risposte dell'intervista (D14) nei progetti nuovi. Il formato deve essere quello che impeccable produce, così che impeccable possa leggerlo e poi sostituirlo: va ricavato da file reali generati da `/impeccable init` e `/impeccable document` prima di scrivere i template (§7).
- **Provenienza**: frontmatter `owner: devflow` per distinguerli da quelli di impeccable. `doctor` e `ship` propongono `/impeccable init` / `/impeccable document` quando impeccable è disponibile e il file è ancora di DevFlow; una volta che impeccable lo ha riscritto, DevFlow non lo tocca più.
- **Progetti nuovi (D14)**: `init` aggiunge alla Phase A una domanda su brand e tono (es. sobrio/professionale, caldo/amichevole, tecnico/denso) e alla Phase C una sulla libreria di componenti (opzioni per stack: shadcn/ui, Angular Material, PrimeNG, Material 3 per Flutter, nessuna). In monorepo la domanda sulla libreria si ripete per ogni app UI. Con impeccable disponibile lancia anche `init` per `PRODUCT.md`.
- **Run mode**: impeccable `init`/`document` restano esclusi (sono interattivi); DevFlow scrive i file mancanti e registra una voce in `## Decision flags`.

### 4.4 Uso nella pipeline

| Step | Oggi | Proposta |
| --- | --- | --- |
| `plan` Step 4e | tagga `[ui]` se esiste `DESIGN.md` o impeccable | `DESIGN.md` esiste sempre per le app UI → tagging sempre attivo; aggiunge `ui-guidelines.md` (e il file dell'app) alle letture quando ci sono entry `[ui]`; `DESIGN.md` mancante → stop con rimando a `/devflow.setup` (layout incompleto) |
| `implement` | impeccable per i batch `[ui]`; altrimenti `DESIGN.md` | il brief a impeccable include i vincoli di `ui-guidelines.md` (dove vanno i token, componenti da riusare); in monorepo lavora nella cartella dell'app |
| `beautify` asse UI | conformità ai token di `DESIGN.md` | + conformità a `ui-guidelines.md` (stati, a11y, i18n); in monorepo usa generale + app |
| `ship` | — | componenti UI nuovi in `registry.md` → notify: "valuta `/impeccable document` per aggiornare `DESIGN.md`" (o aggiornamento da DevFlow se il file è `owner: devflow` e impeccable non c'è) |
| `doctor` | `impeccable` assente → `DEGRADED` | + `DESIGN.md`/`PRODUCT.md` assenti per un'app UI → `FAIL`; file `owner: devflow` con impeccable disponibile → suggerimento |

### 4.5 Pulizia

Rimuovere il fallback `docs/design.md` (9 riferimenti in 5 file): nessuna skill lo scrive.

---

## 5. Rischi e vincoli

| Rischio | Mitigazione |
| --- | --- |
| Path dimenticati nel plugin, senza fallback (D6) | procedura di audit di §2.6 (inventario per occorrenza, classificazione, verifica meccanica, test end-to-end), `validate-consumer-paths.sh` in CI, test su Linux per il cambio maiuscolo/minuscolo |
| Migrazione che rompe link e strumenti dell'utente | `git mv`, riscrittura dei link relativi, piano mostrato prima, conferma; mai in run mode |
| Progetti non migrati bloccati dopo l'aggiornamento del plugin | messaggio chiaro in ogni skill e nell'orientamento: "esegui /devflow.setup"; nota di rilascio della 3.0.0 |
| Confusione tra `PRODUCT.md` (impeccable) e `devflow/context/product.md` (DevFlow) | una riga che li distingue in `AGENTS.md` e negli indici |
| Indici obsoleti (peggio di nessun indice: l'agente si fida di una riga sbagliata) | indice generato da script + hook async + `--check` in `doctor` |
| File di architettura che divergono dal codice | `Verified at` + drift check; aggiornamento automatico in `ship` legato a `Architecture impact` |
| Aggiornamento in `ship` che invalida lo stamp di verifica | scrittura prima dello stamp + documentazione esclusa dall'hash in `verify-stamp.sh` (§3.2) |
| Diagrammi con errori di sintassi non intercettati senza `mmdc` | controllo in bash sempre; `mmdc` quando presente; `doctor` lo segnala come opzionale |
| Più contesto caricato invece di meno | letture obbligatorie dirette; file di architettura e design caricati solo da `plan`/reviewer/batch `[ui]`, e in monorepo solo quelli dell'app del task; budget controllati da `doctor` |
| `DESIGN.md`/`PRODUCT.md` di DevFlow incompatibili con impeccable | ricavare il formato da file reali prima di scrivere i template |
| Hook sincroni | rigenerazione indice `async: true` + timeout |

---

## 6. Roadmap

| Fase | Contenuto | Tocca | Note |
| --- | --- | --- | --- |
| 0 | Creare `dev_flow/docs/adr/` con indice `README.md` e template leggero (report [11](11-analisi-adr.md) §2); scrivere due ADR `Accepted`: `0029` ("Layout consumer 3.0 senza supporto ai vecchi path") e `0030` ("DevFlow scrive `DESIGN.md`/`PRODUCT.md` quando impeccable non può") (D16) | `docs/adr/` del plugin (non distribuito in `dist/`) | prima di toccare il codice |
| 1 | `references/project-layout.md`, `scripts/docs-index.sh` (+ `--check`, ricorsivo), `scripts/validate-consumer-paths.sh`, script di inventario dei path, test degli script, regola index-first in `token-economy.md` | references, scripts | nessun cambiamento visibile al consumer |
| 2 | Audit e cambio path (§2.6), `Layout version` in `config.md`, controllo nelle skill, flusso installazione/migrazione in `setup` (§2.5), check in `doctor`, hook di rigenerazione, eval aggiornati, fixture single app e monorepo | tutto il plugin | **3.0.0**; aggiornare `flows/01` (albero file, matrice skill × artefatti) |
| 3 | Template di architettura (generale + per adapter), Step 3c in `setup`, generazione in `init`, `Architecture impact` nel plan, aggiornamento in `discover` e automatico in `ship` prima dello stamp, esclusione dei documenti in `verify-stamp.sh`, controllo nel consistency check, drift check, `validate-mermaid.sh` | setup, init, discover, plan, ship, doctor, adapter, scripts | |
| 4 | **Primo task (D17):** progetto di prova monorepo con due app UI; `/impeccable init` + `/impeccable document` in root e nelle cartelle delle app; si registrano formato dei file e comportamento per app. Se impeccable non funziona nella cartella di un'app, si torna sul layout di §2.1 prima di proseguire. Poi: template DevFlow ricavati da quei file; `ui-guidelines.md` per adapter UI; file per app in monorepo; domande in `init`; gate in `plan`; check in `beautify`/`doctor`; suggerimento in `ship`; rimozione `docs/design.md`; nuova regola in `design-skill.md` | design-skill, setup, init, plan, implement, beautify, ship, doctor, adapter UI | |

Le fasi 2–4 escono insieme nella **3.0.0** (D18): `setup` fa una sola migrazione e `Layout version` cambia una volta sola. Le fasi si possono sviluppare e unire su `next` in sequenza, ma il rilascio su `main` avviene solo quando sono complete tutte e tre.

---

## 7. Punti aperti

Nessuno. Tutte le decisioni sono nella sezione 0 (D1–D19). L'unica verifica rimasta è tecnica e ha già una collocazione: il comportamento di impeccable nelle cartelle delle app, primo task della fase 4 (D17). Se l'esito è negativo, va riaperta la decisione D2.
