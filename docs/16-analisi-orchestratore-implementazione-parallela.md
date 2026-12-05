# 16 — Analisi: orchestratore per l'implementazione parallela

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `skills/devflow-implement/SKILL.md`, `skills/devflow-run/SKILL.md`, `skills/devflow-auto/SKILL.md`, `agents/step-runner.md`, `references/run-mode.md`, `references/model-selection.md`, `skills/devflow-plan/references/plan-template.md`, `hooks/pre-agent-fanout-cap.sh`, `skills/devflow-worktree/SKILL.md`, [10-stato-attuale.md](flows/10-stato-attuale.md).

Obiettivo: far sì che `devflow.implement` (interattivo) e i due orchestratori (`devflow.run`, `devflow.auto`) eseguano in parallelo le parti indipendenti di un `plan.md`, invece di implementare tutto il File List in sequenza in un solo contesto.

Relazioni con le altre analisi: l'orchestratore è il punto in cui si agganciano il `test-author` ([19](19-analisi-test-author-e2e.md)) e il `doc-keeper` ([17](17-analisi-doc-keeper.md)), che diventano nodi dello stesso grafo. Va quindi implementato per primo.

## 0. Decisioni prese (2026-12-04)

Tutti i punti aperti sono chiusi; tutte le raccomandazioni sono state accettate.

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Unità di parallelismo | La **slice** (`**Slice N**` con `deps:`); i file `[P]` dentro una slice solo se restano posti liberi |
| D2 | Isolamento dei sottoagenti | **Working tree condiviso con proprietà disgiunta dei file**, verificata dal lint del plan. Worktree per slice solo come opzione futura (§4.3) |
| D3 | Chi scrive `plan.md` e lo stato | **Solo l'orchestratore.** I sottoagenti restituiscono un risultato, non toccano `plan.md` né `.devflow-state.json` |
| D4 | Dove vive l'orchestratore in run mode | Nel contesto dell'orchestratore (`devflow.run` / `devflow.auto`), come oggi `devflow.ship`: implement non va più in uno `step-runner` |
| D5 | Parallelismo massimo | Default 3, configurabile in `devflow/config.md` (`## Parallelism`), mai sopra il cap di `pre-agent-fanout-cap.sh` |
| D6 | Check (format/analyze/codegen) | Serializzati e lanciati dall'orchestratore **una volta per wave**, non dai sottoagenti |
| D7 | Parallelismo tra feature (più `plan.md` insieme) | Fuori scope; analisi separata, si appoggia a `devflow.worktree` (§7) |

Effetto delle decisioni di [19](19-analisi-test-author-e2e.md): il `test-author` **non** gira in parallelo alle slice; scrive tutti i test dopo l'implementazione. Nell'orchestratore resta quindi un solo nodo "dopo l'ultima wave" per il `doc-keeper`; il test-author appartiene a `devflow.test`.

Le decisioni vanno registrate come ADR (proposta: `0029-parallel-slice-orchestration.md`), perché cambiano il contratto di `run-mode.md` → **Step dispatch** e la tabella di `model-selection.md`.

---

## 1. Stato attuale

### 1.1 Cosa esiste già

Il plan ha già quasi tutto il materiale per un grafo di dipendenze:

| Elemento | Dove | Cosa dice |
| --- | --- | --- |
| Slice con dipendenze | `plan-template.md` → "Slice dependency annotations" | `**Slice N — [name]** (deps: none \| N, M) [route: light \| mid \| strong]` |
| Contracts First | `plan-template.md` → "Contracts First rule" | I contratti condivisi tra ≥2 slice o file `[P]` stanno in `Slice 1` (`deps: none`) |
| Marker `[P]` | `plan-template.md` → "Parallelism markers" | File foglia indipendenti, che non toccano contratti, migrazioni o state contract |
| Routing per modello | `model-selection.md` → "Subtask & Slice Routing Tiers" | `light → haiku`, `mid → sonnet`, `strong → opus`, con auto-escalation di tier |
| Brief in 4 parti | `plan-template.md` | `Change`, `Contract`, `Test`, `Out of scope` — obbligatorio per `[route: light]` |
| Esecuzione `--slice N` | `devflow-implement` Quick Start | Implementa una sola slice dopo aver verificato che le `deps:` siano `[done]` |
| Dispatch `[P]` | `devflow-implement/SKILL.md:143` | In sessione interattiva i `[P]` dello stesso batch vanno in parallelo, un sottoagente ciascuno |

### 1.2 Cosa manca

1. **Il parallelismo esiste solo per i file `[P]` e solo in interattivo.** In run mode implement gira dentro uno `step-runner`, che non può lanciare sottoagenti (`step-runner.md` → Tool constraints; vincolo dell'host: *subagents cannot dispatch subagents*). Risultato: proprio nei flussi autonomi, dove il parallelismo servirebbe di più, tutto torna sequenziale (`SKILL.md:143`: "Run mode … → implement `[P]` entries inline, in order").
2. **Le slice non sono mai parallele.** `deps:` viene usato solo come controllo di ingresso ("entra nella slice solo se le deps sono `[done]`"), mai per schedulare più slice insieme. Due slice con `deps: 1` vengono comunque fatte una dopo l'altra.
3. **`[route:]` vale solo nei sottoagenti**, quindi in pratica quasi mai: in interattivo è un suggerimento, in run mode lo step-runner prende un solo modello per tutto implement.
4. **Nessuna garanzia di disgiunzione.** Il plan dichiara le `deps:` ma niente verifica che due slice indipendenti non tocchino lo stesso file. Oggi non serve (esecuzione sequenziale); con il parallelismo diventa la condizione di correttezza.
5. **Scritture concorrenti non protette.** `devflow-state.sh mark-done`, `checkpoint`, `verify-stamp.sh` assumono un solo scrittore. Due sottoagenti che marcano `[done]` insieme possono perdere un aggiornamento di `plan.md`.
6. **Check globali.** Format, analyze e codegen (es. `build_runner` su Flutter, client generati) agiscono sull'intero progetto: lanciati da due sottoagenti in parallelo si pestano i piedi e invalidano i rispettivi stamp.

---

## 2. Modello proposto

### 2.1 Il grafo

L'orchestratore legge il File List e costruisce un DAG di slice:

```mermaid
flowchart LR
    S1["Slice 1 — contratti<br/>deps: none · strong"] --> S2["Slice 2 — API<br/>deps: 1 · mid"]
    S1 --> S3["Slice 3 — UI lista<br/>deps: 1 · mid"]
    S1 --> S4["Slice 4 — wiring<br/>deps: 1 · light"]
    S2 --> S5["Slice 5 — flusso end-to-end<br/>deps: 2, 3 · mid"]
    S3 --> S5
```

Esecuzione per **wave** (ordinamento topologico a livelli):

| Wave | Slice | Note |
| --- | --- | --- |
| 1 | 1 | Sempre da sola: contiene i contratti (Contracts First) |
| 2 | 2 ∥ 3 ∥ 4 | Parallele: dipendono solo da 1 e hanno file disgiunti |
| 3 | 5 | Parte quando 2 e 3 sono `[done]`; non aspetta la 4 |

Variante più fine (fase 2 della roadmap): scheduling **a disponibilità** invece che a wave — una slice parte appena le sue deps sono chiuse, senza aspettare la fine dell'intera wave. Più veloce, ma complica il punto in cui girano i check (§2.4). Partire dalle wave.

Dentro una slice, i file `[P]` possono a loro volta andare in parallelo (comportamento già descritto in `SKILL.md:143`), ma solo quando l'orchestratore ha ancora posti liberi rispetto a D5. Priorità: parallelismo tra slice prima che tra file.

### 2.2 Ruoli

| Ruolo | Chi | Contesto | Responsabilità |
| --- | --- | --- | --- |
| **Orchestratore** | `devflow-implement` (interattivo) o l'orchestratore di run mode (`devflow.run` / `devflow.auto`) | principale | Costruisce il DAG, assegna le slice, possiede `plan.md` e lo stato, lancia i check per wave, gestisce fallimenti ed escalation |
| **slice-implementer** | nuovo agente `agents/slice-implementer.md` | sottoagente, uno per slice | Scrive solo i file della propria slice, rispetta i contratti di Slice 1, restituisce un risultato strutturato |
| `test-author` | vedi [19](19-analisi-test-author-e2e.md) | sottoagente | Non fa parte di implement: scrive i test in `devflow.test`, dopo l'implementazione |
| `doc-keeper` | vedi [17](17-analisi-doc-keeper.md) | sottoagente | Aggiorna la documentazione a fine implementazione |

Perché un agente nuovo e non `step-runner`: lo step-runner esegue *una skill intera* con tutte le sue fasi (branch, registry, notify, status). Lo slice-implementer deve fare molto meno e, soprattutto, **non** deve scrivere status, marker o registry. Riusare lo step-runner con `--slice N` porterebbe dentro tutte le istruzioni della skill che poi andrebbero disattivate una per una.

### 2.3 Contratto dello slice-implementer

Prompt (costruito dall'orchestratore, come oggi per i `[P]`):

```text
Slice: 3 — UI lista · route: mid
Files you own (only these): src/features/pets/list/*.tsx, src/features/pets/list/pets-list.store.ts
Contracts (read, never edit): src/features/pets/pet.model.ts, src/features/pets/pets.api.ts
Briefs: <i 4-part brief dei file della slice, copiati dal plan>
Adapter: nextjs · app dir: apps/web · implement rules: <path di steps/implement.md>
Do not: write plan.md, run format/analyze/codegen/test suite, touch files outside "Files you own".
```

Risultato (ultima riga, formato fisso come `RESULT:` dello step-runner):

```text
SLICE: 3 · ok | failed | blocked · files: <n written> · <ragione in una frase>
DEVIATIONS:
- `path`: planned → actual — reason
FLAGS:
- decision: …; alternatives: …; rationale: …; files: …
REGISTRY:
- <candidati per REGISTRY.md, se ci sono>
```

Regole:

- Può eseguire **test mirati** della propria slice (`verify-stamp.sh run test:<scope>`): sono scope disgiunti e lo stamp `test:<scope>` non viene mai riusato come suite completa (regola già esistente in `devflow-test`).
- Non esegue format/analyze/codegen globali (vedi §2.4). Può eseguire l'analyze **sui soli file propri** se l'adapter lo consente (es. `eslint <files>`, `dart analyze <files>`), come feedback rapido non stampato.
- Deviazioni e decision flag non vengono scritti in `plan.md`: vengono restituiti, e l'orchestratore li appende in ordine di slice (niente scritture concorrenti, ordine deterministico).
- Modifica "shape-changing" (contratto diverso, file non previsti) → `blocked` con motivo; l'orchestratore applica l'escalation ladder Level 4/5 come oggi.

### 2.4 Check e stamp

`verify-stamp.sh` calcola l'hash sul contenuto del working tree. Con più scrittori attivi lo stamp di uno è subito vecchio per l'altro. Regola:

1. Durante una wave nessun sottoagente produce stamp globali (`format`, `analyze`, `lint`, `codegen`).
2. A fine wave l'orchestratore esegue, nell'ordine dell'adapter: codegen (se i file della wave matchano i trigger) → format → analyze. Un solo scrittore, stamp validi.
3. Analyze rosso a fine wave: l'orchestratore attribuisce gli errori alle slice tramite i path (`file:line` → proprietario della slice) e rilancia **solo** le slice coinvolte con `--fix` e la lista degli errori. Errori in file di contratto o non attribuibili → li corregge l'orchestratore stesso (sono pochi e richiedono la visione d'insieme).
4. Checkpoint (`devflow-state.sh checkpoint`) e `mark-done` a fine wave, sempre dall'orchestratore: è anche il punto naturale per l'handoff se il contesto è sotto pressione.

### 2.5 Fallimenti ed escalation

L'escalation ladder resta la stessa, ma si applica **per slice**:

| Evento | Comportamento |
| --- | --- |
| Slice `failed` (Level 1 esaurito dentro il sottoagente) | Auto-escalation di tier (`light → mid → strong`, regola già in `model-selection.md`) e un nuovo dispatch della sola slice |
| Slice `failed` anche a tier `strong` | Level 2–3 nell'orchestratore (debug mode, re-approach); le slice che **non** dipendono da quella continuano |
| Slice `blocked` (shape-changing) | Si fermano la slice e tutte le slice a valle nel DAG; le slice indipendenti finiscono la wave in corso, poi run stop con stuck-report |
| Sottoagente senza risultato (max turns, crash) | Come oggi per lo step-runner: si guarda il disco (file scritti, `git status`) e **non** si rilancia automaticamente la stessa slice più di una volta |

Novità rispetto a oggi: un fallimento non ferma tutto il lavoro indipendente. Questo cambia `run-mode.md` → "Discrepancy classes" solo nella formulazione (l'hard stop arriva a fine wave invece che subito).

### 2.6 Proprietà disgiunta dei file

È la condizione che rende sicuro il working tree condiviso. Va verificata **meccanicamente** prima di implementare:

- Nuovo controllo in `devflow-state.sh lint plan`: due slice che possono girare nella stessa wave (nessuna delle due è antenata dell'altra nel DAG) non devono avere path in comune nel File List. Errore → il plan non passa il lint, quindi l'input contract di implement fallisce.
- I file "condivisi per natura" (barrel `index.ts`, router, file di registrazione DI, `pubspec.yaml`, cataloghi di localizzazione) sono il caso tipico di collisione. Due opzioni, entrambe da prevedere nel template del plan:
  - finiscono in Slice 1 (contratti/wiring anticipato), oppure
  - finiscono in una **slice di integrazione** finale (`deps:` su tutte le slice che li toccherebbero).
- Il `pre-scope-guard.sh` esistente (soft-warn su edit fuori dal plan) può ricevere la lista dei file della slice: se il sottoagente tocca un file fuori dalla sua lista, warning nel suo contesto. Da verificare se il payload dell'hook distingue il sottoagente (campo agente nel payload PreToolUse); se non lo fa, il controllo si fa a posteriori dall'orchestratore con `git status` per wave confrontato con l'unione delle liste.

---

## 3. Integrazione con la pipeline

### 3.1 `devflow.plan`

Il plan diventa il vero input dello scheduler, quindi deve essere più rigoroso:

| Modifica | Dettaglio |
| --- | --- |
| `deps:` obbligatorio quando il plan ha ≥2 slice | Oggi opzionale. Senza `deps:` lo scheduler assume la catena sequenziale (comportamento attuale, retrocompatibile) |
| `[route:]` per slice | Consigliato da `standard`, perché ora viene applicato davvero |
| Anteprima delle wave | Il plan stampa nella sezione Architecture una riga `Parallel waves: 1 → {2,3,4} → 5` calcolata dallo script, così l'utente la vede al momento dell'approvazione |
| Consistency check (Step 5b) | Nuovo asse o voce: "slice parallele con file in comune" (Critical, perché rompe l'esecuzione) |
| `plan-reviewer` | Una riga nella checklist: le slice sono davvero indipendenti o la dipendenza è solo nascosta (es. due slice che leggono lo stesso store e ne assumono la forma)? |

### 3.2 `devflow.implement` (interattivo)

Step 4 si divide in due modalità:

- **Sequenziale** (default per `quick`, per plan senza slice, per host senza sottoagenti): comportamento attuale, invariato.
- **Orchestrata** (default da `standard` quando il DAG ha almeno una wave con ≥2 slice): Step 4 diventa lo scheduler di §2. Slice 1 si implementa **nel contesto principale** (è il pezzo che richiede la visione d'insieme, e i contratti servono poi all'orchestratore per giudicare i risultati); dalla wave 2 in poi dispatch.

Domanda all'utente al primo avvio della modalità orchestrata (solo interattivo): mostra le wave e chiede conferma, come `devflow.run` Step 0. `--sequential` per forzare il comportamento attuale.

### 3.3 `devflow.run` e `devflow.auto`

Qui sta il cambiamento di architettura più grosso: implement **esce dalla tabella degli step che girano in uno step-runner** ed entra in quella degli step che "restano nel contesto dell'orchestratore", come `devflow.ship`.

| | Oggi | Proposta |
| --- | --- | --- |
| `devflow.auto` | `task → plan` · `implement` · (`beautify`) · `test` — ognuno in uno step-runner | `task → plan` in step-runner · **implement orchestrato nel contesto principale** (dispatch di slice-implementer, test-author, doc-keeper) · (`beautify`) · `test` in step-runner |
| `devflow.run` | `implement` · `beautify` · `test` — uno step-runner ciascuno | idem |
| `devflow.ship` Step 4b | `implement --fix → test --changed` in uno step-runner | invariato: le fix sono piccole e mirate, il parallelismo non paga |

Costo: il contesto dell'orchestratore cresce. Mitigazioni:

- l'orchestratore legge solo il File List, i contratti di Slice 1 e i blocchi `SLICE:` dei risultati, mai i corpi dei file implementati;
- Slice 1 in run mode può andare comunque in un sottoagente `strong`, lasciando all'orchestratore il solo ruolo di scheduler (scelta da misurare con la telemetria, vedi §5);
- il blocco risultato ha un tetto di righe (come i 25 righe per skill del `REPORT:` dello step-runner).

Effetto collaterale positivo: chiude in parte il problema F2 di [10-stato-attuale](flows/10-stato-attuale.md) (reviewer saltati in auto perché lo step-runner non può lanciare sottoagenti), già trattato dall'ADR 0022: lo stesso schema "l'orchestratore lancia gli agenti tra uno step e l'altro" viene generalizzato.

### 3.4 Host

| | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Dispatch | Agent, `subagent_type: "devflow:slice-implementer"`, `model` da `[route:]` | `invoke_subagent`, subagent `slice-implementer`, `Model` da `[route:]` (`light → flash_lite`, `strong → pro`) |
| Workspace | condiviso (default) | `Workspace: 'inherit'` |
| Parallelismo | più chiamate Agent nello stesso messaggio | da verificare: se `invoke_subagent` è bloccante, l'orchestrazione su agy degrada a sequenziale con sottoagenti (resta il beneficio dei modelli per tier e del contesto pulito) |
| Senza sottoagenti | sequenziale inline, `Mode: single context` nel report (già previsto) | idem |

---

## 4. Concorrenza e stato

### 4.1 Lock su `devflow-state.sh`

Anche con D3 (solo l'orchestratore scrive), è prudente rendere atomiche le scritture di `plan.md` e `.devflow-state.json`:

- lock con `mkdir "$LOCKDIR"` (portabile su macOS senza `flock`) attorno a `set`, `mark-done`, `checkpoint`, `run bump`;
- scrittura su file temporaneo + `mv` (probabilmente già così per il JSON: da verificare per `plan.md`);
- test in `scripts/test-devflow-state.sh`: due `mark-done` concorrenti su path diversi → entrambi `[done]`.

### 4.2 Fan-out cap

`pre-agent-fanout-cap.sh` blocca oltre 5 dispatch in 10 s (default). Con D5 = 3 slice + `test-author` + eventuale `doc-keeper` si arriva a 5: al limite. Da fare:

- il messaggio dell'hook oggi parla solo di ship (C8 in [10-stato-attuale](flows/10-stato-attuale.md)): va generalizzato;
- l'orchestratore legge il cap effettivo (`DEVFLOW_MAX_FANOUT`) e non lo supera mai, invece di affidarsi all'hook come freno.

### 4.3 Worktree per slice (opzione futura)

Alternativa a D2: ogni slice in un worktree (Claude Code supporta l'isolamento `worktree` sui sottoagenti), poi merge. Vantaggi: stamp indipendenti, nessuna collisione possibile, check per slice. Svantaggi: merge da risolvere (proprio sui file "condivisi per natura"), `node_modules`/build cache da duplicare o linkare, porte dei dev server (problema già gestito da `devflow.worktree`), e su Antigravity un worktree "ramificato" tiene le modifiche fuori dal progetto (`run-mode.md` → Workspace). Da riconsiderare solo se la telemetria mostra molte collisioni con il working tree condiviso.

---

## 5. Telemetria

In linea con [12-analisi-metriche.md](12-analisi-metriche.md), eventi emessi da script deterministici:

| Evento | Campi |
| --- | --- |
| `implement.wave` | `feature`, `wave`, `slices`, `duration_ms`, `parallelism` |
| `implement.slice` | `slice`, `route`, `model_effettivo`, `result`, `escalations`, `files`, `duration_ms` |
| `implement.wave_fix` | errori di analyze a fine wave attribuiti a slice / non attribuiti |

KPI: tempo di implement vs plan sequenziale equivalente (somma delle durate delle slice), tasso di escalation per tier, tasso di errori di integrazione a fine wave. Se gli errori di integrazione sono alti, il problema è nel plan (contratti incompleti), non nell'orchestratore.

---

## 6. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Contratti di Slice 1 incompleti → le slice parallele inventano forme diverse | Il risultato `blocked` su modifica di contratto; il `plan-reviewer` controlla la completezza dei contratti; errori di integrazione misurati (§5) |
| Costo in token più alto (più contesti che rileggono `constitution.md`, adapter, registry) | Brief compatti (4 parti), packet della slice con estratti invece di file interi (stesso schema di `review-packet.sh`); slice `light` su `haiku` |
| Stile incoerente tra slice scritte da agenti diversi | Format a fine wave; beautify e `code-reviewer` invariati a valle |
| Contesto dell'orchestratore in run mode | §3.3: solo File List, contratti e blocchi risultato; handoff a fine wave |
| Regressione per i plan esistenti | Plan senza `deps:` → sequenziale; `quick` → sequenziale; flag `--sequential` |

---

## 7. Fuori scope: parallelismo tra feature

Più feature in parallelo (es. step indipendenti di un `devflow.blueprint`, che ha già il campo Lane) richiede: un worktree per feature (`devflow.worktree` esiste), un orchestratore sopra `devflow.auto` che lancia più auto in worktree diversi, e una gestione delle PR dipendenti. Si appoggia a tutto quanto sopra ma è un progetto a sé: da affrontare dopo aver misurato il parallelismo intra-feature.

---

## 8. Modifiche per file

| File | Modifica |
| --- | --- |
| `agents/slice-implementer.md` | Nuovo agente (frontmatter `model: sonnet`, `maxTurns`, tool completi, vincoli di §2.3) |
| `skills/devflow-implement/SKILL.md` | Step 4 sequenziale / orchestrato; Step 6 check per wave; sezione `[P]` riassorbita nello scheduler |
| `skills/devflow-implement/references/orchestration.md` | Nuova reference: DAG, wave, prompt e risultato dello slice-implementer, gestione fallimenti (tiene SKILL.md sotto la regola delle 100 righe di CONTRIBUTING per le sezioni lunghe) |
| `references/run-mode.md` | **Step dispatch**: implement esce dagli step-runner, entra in "restano nel contesto dell'orchestratore" |
| `references/model-selection.md` | Decision Table: riga implement in run/auto; riga `slice-implementer` |
| `skills/devflow-plan/references/plan-template.md` | `deps:` obbligatorio con ≥2 slice; slice di integrazione; riga `Parallel waves:` |
| `skills/devflow-plan/references/consistency-check.md` | Controllo "slice parallele con file in comune" |
| `scripts/devflow-state.sh` | `lint plan` con controllo di disgiunzione; nuovo `waves` (stampa le wave dal DAG); lock sulle scritture |
| `scripts/test-devflow-state.sh` | Test per `waves`, disgiunzione, scritture concorrenti |
| `hooks/pre-agent-fanout-cap.sh` | Messaggio generico; test aggiornati |
| `skills/devflow-run/SKILL.md`, `skills/devflow-auto/SKILL.md` | Step 1 allineati alla nuova tabella di dispatch |
| `docs/architecture.md` | Pipeline e modello di esecuzione |

Gate dopo le modifiche: `validate-skills.sh --strict`, `run-evals.sh` (nuovo agente → nessuna collisione di description), `run-hook-tests.sh`, `build-plugin.sh`, `validate-doc-links.sh`.

## 9. Roadmap

1. **Fondamenta** — lock in `devflow-state.sh`, `waves`, lint di disgiunzione. Nessun cambio di comportamento visibile.
2. **Interattivo** — `slice-implementer` + Step 4 orchestrato in `devflow.implement`, wave sequenziali. Misurare su 3–5 feature reali.
3. **Run mode** — implement nel contesto dell'orchestratore in `run`/`auto`; aggiornamento di `run-mode.md` e ADR 0029.
4. **Agganci** — `doc-keeper` ([17](17-analisi-doc-keeper.md)) come nodo finale del grafo. Il `test-author` ([19](19-analisi-test-author-e2e.md)) non è un nodo: gira in `devflow.test` dopo l'implementazione (decisione D2 di 19).
5. **Ottimizzazione** — scheduling a disponibilità invece che a wave, se la telemetria lo giustifica.
