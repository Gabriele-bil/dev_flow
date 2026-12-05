# 17 — Analisi: sottoagente per tenere aggiornata la documentazione (`doc-keeper`)

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `skills/devflow-implement/SKILL.md` (Step 7 registry), `skills/devflow-init/SKILL.md`, `skills/devflow-setup/SKILL.md`, `skills/devflow-pr/SKILL.md`, `skills/devflow-ship/SKILL.md`, `agents/code-reviewer.md`, `scripts/verify-stamp.sh`, `scripts/validate-doc-links.sh`, [11-analisi-adr.md](11-analisi-adr.md) §6 (ADR nel consumer).

Obiettivo: un sottoagente che mantiene allineata al codice la documentazione del **progetto consumer**, sia dentro la pipeline (ogni feature aggiorna i documenti che tocca) sia nel tempo (scansioni periodiche di drift).

Relazioni: nell'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) è un nodo del grafo dopo l'ultima wave; i suoi cambi entrano nello score di rischio di [18](18-analisi-pr-risk-scoring.md) (PR solo-docs = basso rischio).

## 0. Decisioni prese (2026-12-04)

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Quando gira nella pipeline | **A fine implement, prima di test** (dopo l'ultima wave e il registry). Mai dopo test: invaliderebbe gli stamp (§1.3). Nel fix loop di ship gira in delta dentro `implement --fix` |
| D2 | Cosa può scrivere | Solo i path dichiarati nella **doc map** in `devflow/config.md` (`## Docs`), più le sezioni `devflow-managed` dei file di contesto. Fuori map: solo proposte nel body della PR |
| D3 | ADR | **Mai modificare un ADR esistente né crearne uno.** Propone un nuovo ADR o un supersede in `docs-proposals.md` → body della PR |
| D4 | CHANGELOG | **Gestito quando il progetto non usa un generatore**: il doc-keeper aggiorna la sezione `## [Unreleased]` (formato Keep a Changelog). Con release-please / changesets / conventional-changelog rilevati da setup → `Mode: off` |
| D5 | Manutenzione nel tempo | Comando `devflow.docs` con `audit` (read-only) e `sync` (branch `doc/…` → PR). **Esclusi**: workflow CI di esempio e avviso in `session-start.sh` |
| D6 | Run mode | Scritture nei doc `sync`/`managed` della doc map ammesse in `run` e `auto` |

Conseguenze sul resto del documento: la riga `CHANGELOG.md` dell'esempio di doc map (§2.2) diventa `Kind: changelog · Mode: sync` quando non c'è un generatore; §4.3 riduce la periodicità a `devflow.docs audit` lanciato a mano o da schedulazioni dell'host; spariscono dalle modifiche per file `hooks/session-start.sh` e il template GitHub Actions.

ADR da registrare: `0030-doc-keeper.md`.

---

## 1. Stato attuale

### 1.1 Cosa viene già mantenuto

| Documento | Chi lo scrive | Chi lo aggiorna dopo |
| --- | --- | --- |
| `REGISTRY.md` | `devflow.setup` / `devflow.init` | `devflow.implement` Step 7 (obbligatorio per elementi condivisi), `devflow.learn promote` |
| `AGENTS.md`, `constitution.md` | `devflow.setup` / `devflow.init` (sezioni `devflow-managed`) | `devflow.setup --force` (rigenerazione, non incrementale) |
| `docs/product.md` | `devflow.setup` / `devflow.init` (tabella `devflow-managed:feature-status`, tutte `status: planned`) | **nessuno** |
| `docs/adr/*` | `devflow.discover`, `devflow.init` | nessun flusso di supersede ([11](11-analisi-adr.md) §6) |
| `README.md`, `docs/**` scritti dal team | — | **nessuno** |
| `## Deviations`, `## Decision flags` | implement / run mode | riportati nel body della PR, poi restano nella cartella della feature |

### 1.2 Lacune

1. **`docs/product.md` invecchia subito.** `devflow.init` popola la tabella feature-status con tutto `planned`; nessuno step la porta a `in progress` / `shipped`. Eppure `devflow.brainstorm`, `devflow.blueprint` e `devflow.auto` la leggono per decidere ("implemented vs planned features", "idea maps to existing/planned feature"). Un dato vecchio qui produce decisioni sbagliate a monte.
2. **Nessuno step aggiorna README e docs utente.** Una feature che aggiunge una variabile d'ambiente, un comando, un endpoint o cambia un flusso non lascia traccia nella documentazione, solo nel codice e nella PR.
3. **Il controllo c'è solo a valle e solo in parte.** `code-reviewer` ha la regola "Contract omissions" (Required): quando un contratto cambia, cerca le controparti incluse le docs. Ma è un reviewer read-only: segnala, e il fix torna indietro con un giro di `implement --fix → test → re-review`. Costoso per un problema prevedibile.
4. **Nessuna misura del drift nel tempo.** Il plugin ha `validate-doc-links.sh` per sé stesso (path e script citati nei doc esistono davvero), ma niente di equivalente per il consumer.
5. **Le decisioni prese durante la feature non diventano documentazione.** I decision flag finiscono nel body della PR; se una scelta è architetturale (es. nuova dipendenza, nuovo pattern), non nasce un ADR né una voce in `constitution.md`.

### 1.3 Vincolo tecnico: gli stamp

`verify-stamp.sh` calcola l'hash del working tree escludendo solo `devflow/` e `.devflow-*` (`git add -A -- . ':(exclude)devflow' ':(exclude).devflow-*'`). Quindi **ogni modifica a `README.md` o `docs/**` dopo `devflow.test` rende vecchi gli stamp e `verification.md`**, e `devflow.ship` / `devflow.pr` si fermano (`**Tree:**` non coincide, `check-shipped` esce 2). Due strade:

| Opzione | Pro | Contro |
| --- | --- | --- |
| **A — doc-keeper prima di test** (raccomandata) | Nessuna modifica agli stamp; le docs vengono anche lette dai reviewer di ship | Se il fix loop di ship cambia codice, le docs possono restare indietro → serve un passaggio leggero nel fix loop (§3.3) |
| B — escludere i path di documentazione dall'hash | Il doc-keeper può girare in qualsiasi momento | Allarga un'esclusione che oggi garantisce "verificato = quello che va in PR"; un `.md` può essere codice (MDX, docs eseguite da test, snippet compilati) |

---

## 2. Il `doc-keeper`

### 2.1 Definizione

Nuovo agente `agents/doc-keeper.md`:

- **Tool**: Read, Grep, Glob, Edit, Write, Bash in sola lettura (git, ls, grep). Nessun comando di check: niente format/test, lo fa la pipeline.
- **Modello**: `sonnet` (scrittura tecnica con giudizio su cosa includere); `haiku` per la sola modalità `status` (aggiornare la tabella feature-status, deterministica).
- **Scope di scrittura**: solo i path della doc map (§2.2). Un path fuori map → lo segnala come proposta, non lo scrive.
- **Regola principale**: documenta **solo** ciò che il diff e gli artefatti della feature dimostrano. Ogni frase nuova deve poter citare un `path:line` del diff, un AC di `task.md` o una voce di `plan.md`. Niente "migliorie" di prosa su parti non toccate dalla feature (stesso principio di scope fidelity di implement).

### 2.2 Doc map in `devflow/config.md`

Scritta da `devflow.setup` (proposta automatica + conferma), letta dal doc-keeper e dagli hook. Formato tabellare, leggibile da bash come le altre sezioni (vedi ADR 0024 per `## Commands`):

```markdown
## Docs

| Doc | Covers (glob) | Kind | Mode |
| --- | --- | --- | --- |
| README.md | package.json, .env.example, src/cli/** | readme | sync |
| docs/api.md | src/**/*.controller.ts | api | sync |
| docs/product.md | devflow/features/** | product-status | managed |
| docs/architecture.md | src/core/** | architecture | propose |
| docs/adr/ | — | adr | propose |
| CHANGELOG.md | — | changelog | off |
```

Modi:

- `sync` — il doc-keeper aggiorna le sezioni pertinenti;
- `managed` — aggiorna solo dentro i marker `devflow-managed`;
- `propose` — scrive una proposta in `devflow/features/[NNN]_[name]/docs-proposals.md` che va nel body della PR, senza toccare il documento;
- `off` — ignorato.

Il campo `Covers` serve a due cose: decidere quali doc sono "toccati" da una feature (intersezione con i file del diff) e misurare il drift nel tempo (§4).

### 2.3 Input e output

Input (packet costruito da uno script, sul modello di `review-packet.sh`, per non far leggere al doc-keeper file interi):

- file cambiati nella feature e diff ridotto alle sole parti "pubbliche" (export, route, comandi, chiavi di config, env var, schemi);
- `task.md` (Goal, AC), `plan.md` (Architecture decisions, `## Deviations`, `## Decision flags`);
- per ogni doc toccato dalla map: solo le sezioni rilevanti (per heading), non il file intero.

Output (ultimo messaggio, formato fisso):

```text
DOCS: ok | nothing-to-do | proposals-only · updated: <n> · proposed: <n>
UPDATED:
- README.md §Configuration — added `PETS_API_URL` (src/config/env.ts:14)
- docs/product.md feature-status — 004_pet-profile: planned → in progress
PROPOSED:
- docs/adr: new ADR candidate "Use TanStack Query for server state" (plan.md Decision flags F2)
```

Le righe `UPDATED`/`PROPOSED` finiscono nella nuova sezione `## Documentation` del body della PR, così il reviewer umano vede subito cosa è cambiato nelle docs e perché.

### 2.4 Cosa cerca (checklist)

| Segnale nel diff | Documento tipico |
| --- | --- |
| Nuova/rimossa env var, chiave di config, flag CLI | README §Configuration / §Usage, `.env.example` (se in map) |
| Nuovo/rimosso endpoint, cambio di DTO | `docs/api.md`, OpenAPI se generato a mano |
| Nuovo comando npm/pnpm/make, nuovo prerequisito | README §Getting started |
| Nuovo modulo condiviso / pattern | `REGISTRY.md` (già implement Step 7: il doc-keeper verifica, non duplica) |
| Decision flag con impatto architetturale | proposta di ADR (`propose`) |
| Feature avviata / PR aperta | `docs/product.md` feature-status |
| Path o simbolo citato in un doc e rimosso dal diff | correzione del riferimento (o proposta se il doc è `propose`) |

---

## 3. Integrazione con la pipeline

### 3.1 Interattivo

`devflow.implement`, dopo Step 7 (registry) e 7b (deviations), nuovo **Step 7c — Docs**: dispatch del doc-keeper (il contesto principale può lanciare sottoagenti). L'utente vede le modifiche nel notify block di implement. Profilo `quick`: solo `product-status` e correzione di riferimenti rotti, niente prosa nuova.

### 3.2 Run mode

Con l'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) il doc-keeper è l'ultimo nodo di implement, dopo l'ultima wave e prima del format finale (così le docs passano anche dal formatter, es. prettier su markdown). Senza l'orchestratore (fase intermedia), lo step-runner di implement non può lanciarlo: in quel caso lo lancia `devflow.run` / `devflow.auto` tra lo step-runner di implement e quello di test, stesso schema dei reviewer nell'ADR 0022.

Nuova riga in `run-mode.md` → Autonomy policy:

| Action | `run` | `auto` |
| --- | --- | --- |
| Aggiornare documenti `sync`/`managed` della doc map | ✅ | ✅ |
| Modificare ADR esistenti, documenti `propose` | ❌ (proposta) | ❌ (proposta) |

### 3.3 Fix loop di ship

Se `implement --fix` cambia un contratto pubblico, il doc-keeper va rilanciato in modalità delta (solo i file della fix). Si aggancia alla regola esistente: è `implement --fix` che lo lancia, quindi resta prima di `test --changed` e gli stamp restano coerenti.

### 3.4 `devflow-pr`

- La riga `docs/product.md` passa a `shipped` / `pr-opened` nello Step 6 (insieme a `set plan pr-opened`), dentro il commit di status che già esiste. È un aggiornamento deterministico: lo fa lo script (`devflow-state.sh product-status <feature> <status>`), non l'agente.
- Nuova sezione `## Documentation` nel body della PR (righe `UPDATED`/`PROPOSED`).
- Il checklist item già presente ("Ship Gate report (architecture, conventions, docs…)") ottiene un'evidenza concreta: l'output del doc-keeper.

### 3.5 `code-reviewer`

La regola "Contract omissions" resta, ma il doc-keeper a monte dovrebbe farla scattare raramente. Se scatta su una doc in map, è un segnale di qualità del doc-keeper da tracciare nella telemetria (§5).

---

## 4. Manutenzione nel tempo: `devflow.docs`

Nuovo comando (skill `devflow-docs`), indipendente dalle feature.

### 4.1 `devflow.docs audit` (read-only)

Due livelli, il primo deterministico:

1. **Script `docs-drift.sh`** (port per il consumer dell'idea di `validate-doc-links.sh`):
   - path citati nei doc che non esistono più;
   - comandi citati (`npm run X`, `make Y`) che non esistono in `package.json` / `Makefile`;
   - env var citate nel README assenti da `.env.example` o dal codice, e viceversa;
   - doc il cui `Covers` è cambiato molto dall'ultima modifica del doc (`git log` sul glob vs `git log` sul doc: N commit o N giorni di distacco);
   - righe feature-status di `docs/product.md` incoerenti con lo stato reale delle feature (`plan.md` Status).
2. **Doc-keeper in modalità audit** sui soli doc segnalati dallo script: verifica semantica (la descrizione corrisponde ancora al comportamento?), con citazioni `path:line`.

Output: `devflow/docs-audit.md` con un punteggio di freschezza per doc e le azioni proposte. Nessuna modifica.

### 4.2 `devflow.docs sync`

Applica le azioni dell'audit su un branch `doc/NNN_docs-sync`, poi segue la pipeline breve (task compatto → modifica → `devflow-pr`). È il caso tipico di PR **docs-only a basso rischio** che in [18](18-analisi-pr-risk-scoring.md) può essere automergiabile.

### 4.3 Periodicità

DevFlow non ha uno scheduler proprio (vincolo markdown + bash). Opzioni, tutte opzionali e lato consumer:

- un workflow GitHub Actions di esempio (`adapters/common/templates/docs-audit.yml`) che lancia `docs-drift.sh` (solo la parte deterministica, nessun LLM) e apre una issue se il drift supera una soglia;
- un hook leggero: `session-start.sh` mostra una riga "docs audit vecchio di N giorni" se `devflow/docs-audit.md` è più vecchio di una soglia;
- schedulazioni dell'host (es. task programmati di Claude Code) per lanciare `devflow.docs audit`.

---

## 5. Telemetria

| Evento | Campi |
| --- | --- |
| `docs.update` | `feature`, `docs_updated`, `docs_proposed`, `duration_ms` |
| `docs.audit` | `stale_docs`, `broken_refs`, `freshness_score` |
| `review.contract_omission_docs` | conteggio delle regole "Contract omissions" su doc in map (misura cosa il doc-keeper ha mancato) |

---

## 6. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Prosa inventata o gonfiata | Regola "ogni frase cita una fonte"; divieto delle parole vuote già in uso in `devflow-pr` (PR prose fidelity); modalità `propose` per i doc di alto livello |
| Diff rumorosi su doc grandi | Scrittura per sezione (heading), mai riscrittura del file intero; marker `devflow-managed` dove possibile |
| Conflitti con generatori di docs (TypeDoc, Compodoc, dartdoc, OpenAPI generato) | Mai scrivere output generato: nella map con `Kind: generated` e `Mode: off`; il doc-keeper al massimo segnala che va rigenerato |
| Costo in token per feature piccole | `quick` → solo product-status e riferimenti rotti; packet con sole sezioni rilevanti |
| ADR modificati a posteriori | D3: gli ADR si propongono, non si modificano |

---

## 7. Modifiche per file

| File | Modifica |
| --- | --- |
| `agents/doc-keeper.md` | Nuovo agente |
| `skills/devflow-docs/SKILL.md` (+ `references/`) | Nuovo comando `audit` / `sync` |
| `scripts/docs-packet.sh`, `scripts/docs-drift.sh` (+ test) | Packet per il doc-keeper; controllo deterministico del drift |
| `scripts/devflow-state.sh` | `product-status <feature> <status>` (aggiorna la tabella managed di `docs/product.md`) |
| `skills/devflow-implement/SKILL.md` | Step 7c |
| `skills/devflow-pr/SKILL.md` | Step 6 aggiorna product-status; sezione `## Documentation` nel body |
| `skills/devflow-setup/SKILL.md` + `references/config-template.md` | Sezione `## Docs` (proposta automatica della map) |
| `references/run-mode.md` | Nuova riga di autonomia |
| `hooks/session-start.sh` | (opzionale) riga di audit vecchio |
| `agent.yaml`, `evals/` | Trigger del nuovo comando; controllo collisioni con `devflow.discover` e `devflow.learn` |

## 8. Roadmap

1. **Product status** — `devflow-state.sh product-status` chiamato da implement (in progress) e pr (shipped). Deterministico, nessun agente: chiude subito la lacuna più costosa (§1.2 punto 1).
2. **Doc map + doc-keeper in implement** (interattivo), modalità `sync`/`managed`/`propose`.
3. **Run mode** — nodo nell'orchestratore o dispatch tra step-runner; riga di autonomia; ADR 0030.
4. **`devflow.docs audit`/`sync`** + `docs-drift.sh` + template GitHub Actions.
