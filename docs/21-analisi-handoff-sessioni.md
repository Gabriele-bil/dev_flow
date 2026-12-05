# 21 — Analisi: handoff tra sessioni nei flussi lunghi

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `references/state-machine.md` (Handoff file, Checkpoint file, Run marker), `skills/devflow-resume/SKILL.md`, `skills/devflow-implement/SKILL.md` (Long sessions, Context-pressure handoff), `skills/devflow-run/SKILL.md`, `skills/devflow-auto/SKILL.md`, `skills/devflow-pr/SKILL.md` (Step 2), `references/run-mode.md` (Step dispatch), `agents/step-runner.md`, `hooks/session-start.sh`, `hooks/pre-compact.sh`, `hooks/pre-scope-guard.sh`, `docs/adr/0023-resume-diagnoses-and-hands-off.md`, [04-orchestratori-e-recovery.md](flows/04-orchestratori-e-recovery.md).

Obiettivo: nei flussi lunghi, per risparmiare token, **spezzare il lavoro in più sessioni vuote all'interno dello stesso flusso**. Alla fine di ogni sessione si scrive un file markdown con quello che è stato fatto e con come proseguire; la sessione successiva parte pulita, legge quel file e continua da lì.

Relazioni: l'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) lavora nel contesto di `devflow.run`/`devflow.auto`, che diventa il contesto più lungo della pipeline (§4.2); le voci aggiunte al playbook di [20](20-analisi-playbook-anti-pattern.md) vengono riportate nell'handoff; la misura del risparmio usa la telemetria di [12](12-analisi-metriche.md).

## 0. Decisioni prese (2026-12-04)

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Nuovo meccanismo o estensione di `handoff.md` | **Estendere `handoff.md`**, che oggi esiste solo per la pressione di contesto. Stesso path, schema più ricco, nuovi momenti di scrittura, campo `Reason` |
| D2 | Quando si scrive | **A ogni uscita di step della pipeline** + **ai confini di slice** in implement sui plan oltre 8 file + pressione di contesto (come oggi) + Level 5 + **su richiesta in chat** ("fermiamoci qui"), scritto dallo skill in corso. **Nessun nuovo comando** `devflow.handoff` |
| D3 | Quando si consiglia `/clear` | Ai confini "pesanti": plan → implement, tra slice nei plan grandi, implement → test, test → ship. Configurabile in `devflow/config.md` → `## Sessions` |
| D4 | Chi compone il file | **Uno script scrive le parti deterministiche** (stato, progress, file pending, stamp, decisioni del checkpoint); il modello scrive solo le sezioni narrative. Budget ~60 righe / ~800 token, controllato da `handoff lint` |
| D5 | Un file o uno storico | **Un solo `handoff.md`, riscritto a ogni sessione**, con le domande aperte e le strade scartate non risolte ricopiate dalla sessione precedente. Archivio facoltativo, spento per default |
| D6 | Cancellazione dopo la lettura | **Non più cancellato alla lettura**: viene marcato `Consumed`, la sessione successiva lo riscrive, `devflow.pr` lo cancella. Emenda ADR 0023 |
| D7 | Come parte la sessione nuova | Dopo `/clear`, `session-start.sh` mostra il comando dello step. **Se l'handoff è coerente con `plan.md` si lancia direttamente lo step**, che legge e consuma l'handoff da sé; `devflow.resume` serve solo per drift, blocco o marker di run stantio. Emenda ADR 0023 |
| D8 | Run/auto | **Canale + salvagente**: il prompt di ogni step-runner riceve il path dell'handoff (lo legge entrando, lo riscrive uscendo); l'orchestratore scrive un handoff dopo ogni dispatch per il recovery |
| D9 | `devflow.auto` a contesto pieno | **Prosegue** fino a pr, affidandosi alla compattazione dell'host. Nessuna uscita dedicata |
| D10 | Fallback | Fallback deterministico che scrive il solo blocco State se la sessione chiude senza handoff dopo l'ultimo cambio di stato; mai sopra un handoff narrativo più recente. Vincolo dell'host (§3.4): SessionEnd ha un budget di 1,5 s che gli hook di plugin non possono alzare, quindi il fallback deve essere sincrono e leggerissimo, oppure spostato nello Stop hook |

ADR da registrare: `0035-session-handoff.md`. Emenda `0023-resume-diagnoses-and-hands-off.md` su due punti: l'handoff non viene più cancellato alla lettura (D6) e resume non è più il passaggio obbligato per ripartire (D7).

---

## 1. Stato attuale

### 1.1 Cosa esiste già

| Strumento | Contenuto | Scritto da | Letto da | Ciclo di vita |
| --- | --- | --- | --- | --- |
| `handoff.md` | Prosa in 4 sezioni: Current slice, Next action, Open decisions, Errors tried | implement / test / run **solo su pressione** (avviso di compattazione, o >20 file in un plan grande) | resume Step 1 (Next action prevale) | Cancellato da resume dopo la conferma di posizione; residui cancellati da pr |
| `.checkpoint.json` | `step`, `slice`, `decisions[]`, `constraints[]`, `errors_tried[]` | implement a ogni slice, test dopo ogni retry fallito (`devflow-state.sh checkpoint`, append) | resume Step 1, 2b | Cancellato da pr |
| `.devflow-state.json` | Cache di stato: feature, status, next_step, progress, file done/pending | skill via `devflow-state.sh`, `pre-compact.sh` | session-start, resume, status | Gitignored |
| `plan.md` | Status, File List con `[done]`/`[pending]`, Deviations, Decision flags | pipeline | tutti | Versionato |
| Stuck-report | Blocco Level 5 | ladder (ADR 0023: anche in `handoff.md`) | resume Step 2b | Con `handoff.md` |
| `session-start.sh` | Puntatore compatto (~150 token) a `next_step` se lo stato lo conosce | hook | — | — |
| Step-runner | Un sottoagente per step (run/auto): contesto pulito, ritorna solo `RESULT:` + `REPORT:` | orchestratore | orchestratore | — |

In sostanza devflow ha già quasi tutti i pezzi: lo **stato** è su file (`plan.md`, state, checkpoint) e la sessione successiva lo ritrova. Manca la parte che vive solo nella conversazione.

### 1.2 Lacune

1. **L'handoff è un'uscita d'emergenza, non una strategia.** Si scrive solo quando il contesto è già pieno. Il risparmio di token si ottiene invece interrompendo *prima*, ai confini naturali, quando il contesto accumulato (exploration, output di comandi, diff letti) non serve più allo step successivo.
2. **Coperti solo implement/test/run.** Task, plan, ship e pr non scrivono mai un handoff. Eppure plan → implement è il confine più conveniente: `plan.md` approvato contiene già quasi tutto, e la conversazione di pianificazione (spesso la più lunga, con discovery, grill e revisioni) è peso morto per implement.
3. **La conoscenza conversazionale si perde.** Preferenze espresse dall'utente in chat ("niente nuove dipendenze", "il componente X non va toccato"), ipotesi scartate durante l'esplorazione, comandi che non funzionano in questo ambiente, file già letti e giudicati irrilevanti: niente di questo sta in `plan.md` o nel checkpoint.
4. **Nessuna lista di "cosa leggere per primo".** La sessione nuova rifà l'orientamento da zero: legge plan, constitution, registry, adapter e riesplora il codice. Una sessione pulita che rilegge tutto risparmia meno del previsto.
5. **Cancellato alla lettura.** Resume elimina `handoff.md` appena l'utente conferma la posizione. Se la sessione nuova si interrompe prima di produrre un nuovo handoff, il contesto narrativo è perso.
6. **Nessun aggancio a `/clear`.** `session-start.sh` non distingue la sorgente della sessione: in `hooks.json` lo `SessionStart` non ha matcher e `hooks/lib/payload.sh` non legge il campo `source` del payload (legge `hook_event_name`, `session_id`, `cwd`, `transcript_path`). Il commento in `pre-compact.sh` ("SessionStart matcher compact") descrive quindi un comportamento che il codice non ha. Oggi l'hook inietta lo stesso puntatore in ogni caso e non segnala un handoff presente.
7. **In run/auto il contesto dell'orchestratore cresce comunque.** Gli step-runner isolano gli step, ma `devflow.ship` (fan-out dei reviewer, sintesi, fix loop) e `devflow.pr` girano nel contesto dell'orchestratore; con [16](16-analisi-orchestratore-implementazione-parallela.md) ci finisce anche implement. E il prompt dello step-runner contiene solo skill, feature e orchestratore: le decisioni prese dallo step precedente arrivano solo se sono finite in `plan.md`.

---

## 2. Modello proposto

### 2.1 Principio

> Lo stato sta nei file della pipeline; l'handoff porta **solo il delta che non sta altrove**, più l'indice di cosa leggere. La sessione successiva legge l'handoff, i file indicati e nient'altro prima di agire.

### 2.2 Schema esteso di `handoff.md`

```markdown
# Handoff — [NNN]_[feature-name]

**Written:** 2026-12-04T15:20:00Z · **Step:** devflow.plan → devflow.implement · **Reason:** planned-boundary
**Consumed:** —

<!-- generated: devflow-state.sh handoff (do not edit) -->
## State
Plan status: ready → next: /devflow:implement
Progress: 0/14 files · Slices: 1 (deps: none) · 2 (deps: 1) · 3 (deps: 1)
Stamps: analyze ✅ (tree a1b2c3) · test — · Verified at: 2026-12-04
Checkpoint decisions: repository pattern over direct client (Slice 1)
<!-- /generated -->

## Done this session
- plan.md approvato (3 slice, complexity standard); 2 revisioni dopo grill: rimosso cache layer
- [playbook] AP-004 aggiunto (dal grill: niente fetch diretti nei componenti)

## Next action
/devflow:implement — Slice 1, primo file `src/shared/http/pets.client.ts`

## Read first
- `devflow/features/004_pet-profile/plan.md` §File List, §Architecture decisions
- `src/shared/http/api-client.ts` (da estendere, non duplicare)
- Non serve rileggere: `src/legacy/**` (esplorato, fuori scope)

## Carry forward
- Utente: niente nuove dipendenze npm in questa feature
- `pnpm test` va lanciato con `--filter web` (dalla root fallisce)

## Open questions
- [ ] Formato data nel profilo: chiedere prima della Slice 3

## Dead ends
- Provato `zod` transform per il DTO: rompe la serializzazione in SSR → scartato
```

Regole:

- **Generated** (State) viene scritto dallo script, mai dal modello. Si rigenera a ogni scrittura.
- **Done this session**: ≤ 8 righe, fatti con riferimento a file o artefatti, niente racconto.
- **Next action**: un solo comando, esatto, con il punto d'ingresso.
- **Read first**: la lista minima per ripartire, con sezione o file. È qui che si risparmia la riesplorazione (lacuna 4). Può dire esplicitamente cosa *non* rileggere.
- **Carry forward**: solo ciò che non sta in `plan.md`, `task.md`, checkpoint o playbook. Se una voce è una decisione di design va in `plan.md` (`## Deviations` / Architecture decisions), non qui.
- **Open questions** / **Dead ends**: ricopiate nella riscrittura finché non sono risolte (D5).
- Budget: ≤ ~60 righe / ~800 token. `devflow-state.sh handoff lint` lo controlla.
- `Reason` ∈ `planned-boundary` · `slice-boundary` · `context-pressure` · `user-pause` · `blocked` (stuck-report, ADR 0023) · `auto-fallback` (§3.4).

Lo schema sostituisce le 4 sezioni attuali di `state-machine.md` → Handoff file: Current slice confluisce in State, Errors tried in Dead ends, Open decisions in Open questions.

### 2.3 Scrittura: script + modello (D4)

```text
devflow-state.sh handoff write [F] --step <from> --next <to> --reason <r> --body <file|->
devflow-state.sh handoff show [F] [--section next|read|carry]
devflow-state.sh handoff consume [F]       # imposta **Consumed:** <ts>
devflow-state.sh handoff lint [F]
```

Lo script compone il blocco generated da `plan.md`, `.devflow-state.json`, stamp e `.checkpoint.json`, unisce le Open questions e i Dead ends non risolti dell'handoff precedente, e scrive in modo atomico (tmp + mv). Il modello passa solo il body narrativo. `pre-scope-guard.sh` già ammette `handoff.md`.

### 2.4 Quando si scrive (D2) e quando si consiglia `/clear` (D3)

| Momento | Scrive | Consiglia sessione nuova |
| --- | --- | --- |
| Uscita di `devflow.task` (task approvato) | sì | no (plan beneficia della conversazione di discovery) |
| Uscita di `devflow.plan` (plan approvato) | sì | **sì** |
| Uscita di slice in implement, plan > soglia (`slice_break_files`, default 8) | sì | **sì** |
| Uscita di `devflow.implement` / `beautify` | sì | **sì** prima di test |
| Uscita di `devflow.test` | sì | **sì** prima di ship |
| Uscita di `devflow.ship` (gate passato o fix richiesti) | sì | facoltativo (pr è breve) |
| Pressione di contesto (oggi) | sì, `context-pressure` | sì, obbligatorio |
| Level 5 | sì, `blocked` | sì |
| Richiesta in chat ("fermiamoci qui") | sì, `user-pause`, dallo skill in corso | sì |

Il consiglio è una riga nel notify block dello skill:

```text
🧹 Handoff scritto. Contesto non più necessario per test: /clear poi /devflow:resume
```

Configurazione in `devflow/config.md` (scritta da setup con i default, letta da bash come le altre sezioni):

```markdown
## Sessions

| Key | Value |
| --- | --- |
| handoff | step |        <!-- step | pressure | off -->
| suggest_clear | heavy |   <!-- heavy | always | never -->
| slice_break_files | 8 |
| archive | off |
```

`handoff: pressure` riproduce il comportamento attuale; `off` lo disattiva del tutto, tranne Level 5, che resta obbligatorio per ADR 0023.

### 2.5 Ripartenza (D6, D7)

1. L'utente fa `/clear` (oppure apre una sessione nuova).
2. `session-start.sh` (sorgenti `startup`, `clear`, `resume`, `compact`) trova `handoff.md` non consumato della feature attiva e fa un controllo di coerenza economico: `Step` dell'handoff = `next_step` dello stato, `**Written:**` più recente dell'ultimo cambio di `**Status:**`, nessun marker di run stantio, status diverso da `blocked`.
   - **Coerente** → inietta poche righe: `Next action` e il comando dello step (es. `/devflow:implement`).
   - **Incoerente** → inietta il motivo e `/devflow:resume`.
3. Lo step lanciato direttamente legge l'**handoff completo**, carica i file di `Read first` **prima** di quelli del proprio Step 1 e salta ciò che l'handoff segna come irrilevante. I `Carry forward` hanno lo stesso peso dei vincoli di `constitution.md` per quella feature. Poi esegue `handoff consume`. L'input contract dello step resta la verifica finale: se fallisce, lo step si ferma e indica `devflow.resume`.
4. `devflow.resume` resta il punto d'ingresso per drift, `blocked`, marker stantio o handoff incoerente: fa i cross-check di sempre, mostra la posizione con `Read first` e `Open questions`, esegue `handoff consume` (non più `rm`) e indica il comando da lanciare (resume continua a non eseguire lo step).
5. All'uscita, lo step riscrive l'handoff (§2.3), ricopiando ciò che è ancora aperto.

Rispetto a oggi si risparmia il turno "resume → comando" nel caso normale; resume resta per i casi in cui lo stato va diagnosticato.

---

## 3. Integrazione per skill

### 3.1 Skill della pipeline

Ogni skill di step (`task`, `plan`, `implement`, `beautify`, `test`, `ship`) riceve due aggiunte:

- **Entrata**: "handoff non consumato per questa feature → leggerlo (o leggere quello già mostrato da resume), caricare `Read first`, rispettare `Carry forward`, chiudere le `Open questions` pertinenti". Va aggiunta una riga nel contesto di Step 1.
- **Uscita** (nel notify, prima della route): `devflow-state.sh handoff write` secondo la policy + riga di consiglio `/clear`.

`implement` sostituisce il paragrafo "Context-pressure handoff" con il rimando allo schema nuovo e aggiunge il confine di slice: dopo `mark-done` e `checkpoint`, se il plan supera `slice_break_files`, scrive l'handoff `slice-boundary` e **si ferma** proponendo `/clear`. In pratica è il comportamento di `--slice <N>` applicato automaticamente ai plan grandi.

### 3.2 Pausa su richiesta (nessun nuovo comando)

Non si aggiunge uno skill `devflow.handoff` (D2). Quando l'utente chiede in chat di fermarsi a metà step, lo skill in corso applica una regola comune, scritta una volta in `state-machine.md` → Handoff file e richiamata da ogni skill di step:

1. marca `[done]` i file completati e scrive il checkpoint se si è in implement (stessa regola di "Long sessions");
2. compone il body narrativo e chiama `devflow-state.sh handoff write --reason user-pause`;
3. stampa il comando di ripartenza.

Fuori da uno step (nessuno skill attivo) l'handoff più recente resta valido; il fallback di SessionEnd (§3.4) aggiorna comunque il blocco State.

### 3.3 `devflow.resume`

- Ruolo: non più il passaggio obbligato dopo `/clear` (D7), ma il punto d'ingresso per drift, `blocked`, marker stantio e handoff incoerente. Va aggiornata la descrizione e quindi rilanciato `run-evals.sh`; anche `references/orientation.md` ("handoff.md → devflow.resume") va adeguato.
- Step 1: legge lo schema nuovo; mostra `Read first`, `Carry forward`, `Open questions` nel blocco "Resume position".
- Step 4: `handoff consume` al posto di `rm -f`.
- Handoff già consumato e nessuno più recente → lo usa comunque come contesto, segnalando "handoff della sessione precedente, non aggiornato".
- I/O Reference: da "Deletes handoff.md" a "Runs `devflow-state.sh handoff consume`".

### 3.4 Hook

| Hook | Modifica |
| --- | --- |
| `hooks/lib/payload.sh` | Leggere il campo `source` del payload SessionStart in una nuova variabile `DF_SOURCE` (prerequisito: oggi non viene letto) |
| `session-start.sh` | Con `DF_SOURCE` ∈ `startup`/`clear`/`resume`/`compact`: handoff non consumato della feature attiva → riga con Next action + comando |
| `pre-compact.sh` | Invariato. Facoltativo: se non c'è un handoff scritto in questa sessione, scrive un handoff `auto-fallback` con il solo blocco generated (nessun LLM: PreCompact non raggiunge il modello) |
| Fallback (D10) | Se c'è una feature attiva e nessun handoff è stato scritto dopo l'ultimo cambio di stato, scrive il blocco generated con `Reason: auto-fallback`. Mai sovrascrivere un handoff narrativo più recente. Due collocazioni possibili, vedi sotto |

Vincoli dell'host verificati sul riferimento ufficiale degli hook di Claude Code (code.claude.com/docs/en/hooks, sezioni SessionStart e SessionEnd):

- SessionStart riceve `source` ∈ `startup` · `resume` · `clear` · `compact` · `fork`; senza matcher scatta per tutti. Dopo `/clear` il prompt viene inviato solo quando gli hook SessionStart sincroni hanno finito, quindi il loro contesto arriva al modello. Il meccanismo di D7 è fattibile (serve `DF_SOURCE` in `payload.sh`).
- SessionEnd scatta anche su `/clear` (`reason` ∈ `clear` · `resume` · `logout` · `prompt_input_exit` · `other`) e non può bloccare né mandare output al modello.
- **SessionEnd ha un budget condiviso di 1,5 s; i `timeout` degli hook di plugin non lo alzano** (lo alza solo l'utente con `CLAUDE_CODE_SESSIONEND_HOOKS_TIMEOUT_MS` o con hook nei propri settings). `async: true` non è documentato per SessionEnd ed è inaffidabile (in `-p` gli async ancora in corso vengono cancellati).

Quindi il fallback va progettato così:

1. **Preferito: nello Stop hook.** Un nuovo `stop-handoff-state.sh` aggiorna solo il blocco generated di un handoff esistente, o crea un handoff `auto-fallback`, quando lo stato è cambiato dopo l'ultima scrittura. Lo Stop hook non ha il budget di 1,5 s e scatta a ogni fine turno, quindi lo State è sempre al massimo indietro di un turno. Deve restare leggero: confronto di `saved_at` di `.devflow-state.json` con `**Written:**`, poi una sola scrittura atomica.
2. **In aggiunta, facoltativo: SessionEnd sincrono**, solo `jq` + una scrittura, senza `git` né `verify-stamp.sh tree` (troppo lenti per 1,5 s): copre l'ultimo turno. Se va in timeout non succede nulla, perché lo Stop hook ha già scritto quasi tutto.

Nota collaterale: anche il `metrics-collect.sh session-end` esistente (async, timeout 10) è soggetto allo stesso budget e potrebbe essere cancellato. Da verificare nella telemetria se le righe `session-end` arrivano davvero.

Antigravity: il builder emula già gli hook async (ADR 0025). Va verificato quale evento corrisponde a `/clear` e a SessionEnd in agy; dove manca, resta resume come punto d'ingresso (nessuna regressione) e il fallback nello Stop hook copre comunque lo stato.

### 3.5 `devflow.pr`

Invariato nella sostanza: Step 2 cancella `handoff.md` (e l'eventuale archivio) prima dello stage. Con `archive: on` le versioni archiviate stanno in `devflow/features/[NNN]_[name]/.handoffs/` (gitignored) e vengono cancellate anch'esse.

---

## 4. Run mode e auto

### 4.1 Handoff come canale tra step-runner (D8)

Oggi il prompt dello step-runner è `Skills: … · Feature: … · Orchestrator: …`. Proposta: aggiungere `· Handoff: devflow/features/NNN/handoff.md` quando esiste. Lo step-runner:

- entrando, legge l'handoff (Read first, Carry forward) invece di riesplorare;
- uscendo, lo riscrive per lo step successivo (stessa regola §3.1).

`RESULT:` e `REPORT:` restano invariati verso l'orchestratore, che non legge l'handoff (il suo contesto resta piccolo). Il guadagno è nel contesto di ogni step-runner, che oggi ricostruisce da zero ciò che lo step precedente aveva già capito.

### 4.2 Salvagente dell'orchestratore

L'orchestratore (`devflow.run`, `devflow.auto`) scrive un handoff `planned-boundary` dopo ogni dispatch completato, con il blocco generated più una riga sullo stato del run (`from`/`until`, step completati, contatore del grader). Se la sessione dell'orchestratore muore, `devflow.resume` ha già la posizione, i flag e il comando per ri-armare (oggi trova solo il marker stantio). A contesto pieno `devflow.auto` **prosegue** fino a pr affidandosi alla compattazione dell'host (D9); `pre-compact.sh` e l'handoff scritto dopo l'ultimo dispatch coprono il recovery.

### 4.3 Fuori scope: sessioni headless per step

L'alternativa radicale è un orchestratore esterno che lancia ogni step come sessione `claude -p` separata, legata solo dall'handoff (lo schema di `auto-dev-run` del plugin dev-setup). Garantisce contesti puliti anche per ship e pr, ma esce dal vincolo "markdown + bash dentro l'host" e cambia il modello di permessi. Da trattare in un'analisi separata, eventualmente insieme a [16](16-analisi-orchestratore-implementazione-parallela.md) §7.

---

## 5. Telemetria e misura del risparmio

| Evento | Campi |
| --- | --- |
| `handoff.write` | `feature`, `step_from`, `step_to`, `reason`, `lines`, `bytes`, `writer` (`model` / `script-fallback`) |
| `handoff.consume` | `feature`, `age_s`, `via` (`resume` / `step` / `session-start`) |
| `session.boundary` | `feature`, `step`, `context_tokens_at_end` (da `metrics-collect.sh`), `followed` (l'utente ha aperto una sessione nuova entro N minuti) |

Misura per `devflow.metrics` (retro della feature): token totali per feature e contesto massimo per sessione, confrontati tra feature con `handoff: step` e con `handoff: pressure`. Serve anche a tarare `slice_break_files` e i confini "pesanti". Nessuna stima numerica qui: il risparmio dipende da quanto contesto si accumula per step nel progetto reale, e va misurato con la telemetria di [12](12-analisi-metriche.md).

---

## 6. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Handoff come log della sessione (anti-pattern già in `state-machine.md`) | Budget ~60 righe, `handoff lint`, blocco State generato dallo script, regola "solo ciò che non sta altrove" |
| Duplicazione con `plan.md` / checkpoint e successiva deriva | Il blocco generated si rigenera sempre dai file; le decisioni di design vanno in `plan.md`, non in Carry forward |
| Handoff vecchio che contraddice lo stato | Cross-check di resume (stato > handoff); `**Written:**` più vecchio dell'ultimo cambio di `**Status:**` → segnalato come non aggiornato |
| Troppe interruzioni proposte | `suggest_clear: heavy` di default, solo ai confini pesanti; l'utente può ignorare il consiglio senza conseguenze |
| Contesto perso se l'utente fa `/clear` senza handoff | Fallback deterministico nello Stop hook (e, facoltativo, SessionEnd entro 1,5 s) con il blocco State; il resto è comunque nei file della pipeline |
| Costo della scrittura a ogni step | Il modello scrive solo la parte narrativa (~10–20 righe); lo script fa il resto |
| Interazione con `verify-stamp.sh` | Nessuna: `handoff.md` sta in `devflow/`, escluso dall'hash |

---

## 7. Modifiche per file

| File | Modifica |
| --- | --- |
| `references/state-machine.md` | Handoff file: schema nuovo, `Reason`, `Consumed`, ciclo di vita (scritto a ogni step, consumato e non cancellato, cancellato da pr), anti-pattern aggiornati |
| `scripts/devflow-state.sh` (+ test) | `handoff write | show | consume | lint` |
| `skills/devflow-resume/SKILL.md` | Ruolo ridotto a drift/blocco (D7), schema nuovo, `consume` al posto di `rm`, blocco Resume position, descrizione, I/O |
| `references/orientation.md` | Routing: handoff coerente → step diretto; incoerente → resume |
| `skills/devflow-task`, `-plan`, `-implement`, `-beautify`, `-test`, `-ship` `/SKILL.md` | Entrata (leggi handoff + Read first) e uscita (scrivi + consiglio `/clear`); implement: confine di slice automatico |
| `skills/devflow-run/SKILL.md`, `skills/devflow-auto/SKILL.md` | Handoff dopo ogni dispatch (salvagente) |
| `references/run-mode.md`, `agents/step-runner.md` | Campo `Handoff:` nel prompt; lettura/scrittura nello step-runner |
| `skills/devflow-setup/SKILL.md` + `references/config-template.md` | Sezione `## Sessions` con i default |
| `hooks/lib/payload.sh` | `DF_SOURCE` dal campo `source` di SessionStart |
| `hooks/session-start.sh` | Rilevazione dell'handoff, controllo di coerenza, comando dello step o resume |
| `hooks/stop-handoff-state.sh` (+ opz. `session-end-handoff.sh` sincrono) + `hooks/hooks.json` | Fallback deterministico (§3.4) → `run-hook-tests.sh` |
| `hooks/pre-compact.sh` | (facoltativo) fallback |
| `skills/devflow-pr/SKILL.md` | Cancellazione dell'archivio `.handoffs/` |
| `scripts/metrics.sh`, `skills/devflow-metrics/SKILL.md` | Eventi e confronto tra policy |
| `evals/` | Descrizione di `devflow.resume` aggiornata → `run-evals.sh` |
| `docs/adr/0035-session-handoff.md` | Nuovo ADR; emenda 0023 (consume invece di delete) |

## 8. Roadmap

1. **Schema + script**: nuovo schema in `state-machine.md`, `devflow-state.sh handoff *`, resume con `consume`. Comportamento invariato (solo pressione), ma con il formato nuovo.
2. **Confini di step in interattivo**: scrittura all'uscita di ogni step, `Read first` all'entrata, consiglio `/clear`, `## Sessions` in config, `DF_SOURCE` + `session-start.sh` con step diretto se coerente. È il punto che porta il risparmio.
3. **Pausa su richiesta in chat** + confine di slice automatico in implement + fallback nello Stop hook.
4. **Run/auto**: campo `Handoff:` nel prompt degli step-runner, salvagente dell'orchestratore; telemetria e confronto tra policy in `devflow.metrics`.
