# 19 — Analisi: test scritti da un sottoagente separato e più test end-to-end

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `skills/devflow-test/SKILL.md`, `skills/devflow-implement/SKILL.md`, `skills/devflow-hotfix/SKILL.md`, `skills/devflow-plan/references/plan-template.md`, `references/verification-levels.md`, `references/complexity-scoring.md`, `references/testing-patterns.md`, `adapters/*/steps/test.md`, `adapters/*/steps/setup.md`, `agents/step-runner.md`.

Obiettivo, in due parti legate tra loro:

1. **Separazione dei ruoli**: i test li scrive un sottoagente (`test-author`) diverso da quello che scrive il codice, partendo dalla specifica e non dall'implementazione.
2. **Più test end-to-end**: gli AC con un comportamento osservabile dall'utente devono avere un e2e, non solo test unitari e una verifica L4 opzionale.

Relazioni: il `test-author` è un nodo dell'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) (parte dopo Slice 1, in parallelo alle altre slice); la copertura e2e entra nello score di [18](18-analisi-pr-risk-scoring.md) (AC utente senza e2e = +10).

## 0. Decisioni prese (2026-12-04)

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Cosa vede il `test-author` | **Specifica + contratti, non l'implementazione**: AC, Test plan, contratti di Slice 1, selettori, infrastruttura di test, firme pubbliche. Barriera *morbida* (packet + istruzioni) più audit delle letture (§3.3); blocco rigido solo se l'host lo permetterà |
| D2 | Quando scrive | **Tutto dopo l'implementazione**, in `devflow.test`, sempre dal test brief. Niente test di accettazione anticipati in parallelo alle slice |
| D3 | L'implementatore può modificare i test del test-author? | **No.** Test rosso → decide un arbitro (orchestratore / `finding-validator`) se è bug del codice o del test (§2.4). Bloccato in run mode, warning in interattivo |
| D4 | Test nei brief `Test:` del plan | Restano come *specifica*; il file di test lo scrive il test-author |
| D5 | E2E obbligatori | **Adottato solo lo smoke e2e per feature**: `standard` → 1 spec del flusso principale; `thorough` → 1 per use case. Un AC `[e2e]`/`[api]` senza spec resta **PARTIAL** come oggi (FAIL non adottato) |
| D6 | Flakiness | **Non adottato**: niente ripetizione 3× e niente lista di quarantena. Resta la regola esistente (fix della causa, mai `retry`) |

Conseguenze sul resto del documento:

- §2.3 fase 1 (test di accettazione dopo Slice 1) e la parte parallela del diagramma **decadono**: il flusso è implementazione → test-author → esecuzione → arbitrato. Il test-author non è un nodo dell'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md).
- L'arbitrato (§2.4) resta, e il divieto D3 si applica al **fix loop**: quando un test del test-author è rosso, l'implementatore (`implement --fix`) non può modificarlo.
- §2.5 (`## Test plan`) e §4.2 (contratto di testabilità) restano: servono al test-author per scrivere senza leggere i corpi delle funzioni.
- §4.1: la tabella per profilo si riduce alla riga dello smoke e2e; §4.4 decade; il segnale "AC utente senza e2e" in [18](18-analisi-pr-risk-scoring.md) resta valido (PARTIAL = +10).
- Roadmap (§8): fase 1 = smoke e2e + tag AC + `## Test plan`; fase 2 = test-author in `devflow.test` con arbitrato; fase 3 (accettazione anticipata) eliminata; fase 4 (barriera) invariata.
- ADR: `0032-test-author-separation.md` e `0033-e2e-smoke-per-feature.md`.

ADR da registrare: `0032-test-author-separation.md` e `0033-e2e-per-user-facing-ac.md` (sono due decisioni indipendenti: la seconda vale anche senza la prima).

---

## 1. Stato attuale

### 1.1 Chi scrive i test oggi

| Contesto | Chi scrive il codice | Chi scrive i test | Separazione |
| --- | --- | --- | --- |
| Interattivo | sessione principale (`devflow.implement`) | sessione principale (`devflow.test`), stesso contesto, dopo aver scritto il codice | **nessuna** |
| `devflow.run` / `devflow.auto` | step-runner di implement | step-runner di test (contesto nuovo) | parziale: contesto diverso, ma legge il summary di implement e i file implementati |
| File `[P]` / brief con `Test:` | il sottoagente o la sessione che implementa il file | lo stesso | nessuna |
| `devflow.hotfix` | sessione principale | sessione principale, test di regressione **prima** della fix (observe-fail) | temporale, non di ruolo |

Il problema non è solo "chi", ma **cosa legge**. `devflow.test` Step 3–6 dice di partire dagli AC, ma poi usa "plan.md, the coverage gap inventory from Step 2b, and the implement/beautify summaries", e Step 2b enumera le funzioni pubbliche *dei file implementati*. Un test scritto guardando il codice tende a confermarlo: se l'implementazione ha frainteso un AC, il test fraintende allo stesso modo e passa. La verifica goal-backward (Step 6b) mitiga, ma lavora per lookup (esistenza, stub, wiring), non per comportamento.

### 1.2 E2E oggi

| Adapter | Infrastruttura e2e | Installata da setup |
| --- | --- | --- |
| `angular` | Playwright (`e2e/`) | sì (`@playwright/test`) |
| `nextjs` | Playwright (`e2e/*.spec.ts`), necessario per i Server Component async | sì (`@playwright/test`) |
| `nestjs` | Supertest in-process (`test/*.e2e-spec.ts`) | sì (scaffold Nest) |
| `flutter` | Maestro (`.maestro/`) o `integration_test` | da verificare (Maestro è un binario esterno, non una dipendenza) |

Regole attuali:

- `devflow.test` Step 3.3 chiede integrazione ed e2e "per i flussi utente di `task.md`", ma non c'è un criterio di quando sono obbligatori.
- Verifica L4 (`verification-levels.md`): `quick` → niente; `standard` → solo "when adapter defines targets"; `thorough` → obbligatoria, ma un target mancante dà **PARTIAL**, non FAIL. In pratica una feature UI può arrivare a PR senza nessun e2e.
- Nessuna gestione della flakiness oltre all'anti-pattern "Flaky test fixed with `retry(3)`".
- Nessun contratto di selettori: chi scrive un e2e deve leggere i componenti per trovare cosa cliccare.

---

## 2. Separazione dei ruoli: il `test-author`

### 2.1 Definizione

Nuovo agente `agents/test-author.md`:

- **Tool**: Read, Grep, Glob, Edit, Write, Bash (solo comandi di test tramite stamp e ispezione read-only).
- **Scrittura**: solo path di test dell'adapter (glob di test: `*.spec.ts`, `test/**`, `e2e/**`, `*_test.dart`, `integration_test/**`, `.maestro/**`), più fixture e page object in cartelle di test.
- **Modello**: `sonnet`; `opus` sui profili `thorough` (i test di accettazione sono il punto in cui un errore di comprensione degli AC costa di più).
- **Prodotto**: test che falliscono finché il comportamento non c'è, e che non dipendono da dettagli interni.

### 2.2 Input: il test brief

Uno script, `test-brief.sh` (stesso schema di `review-packet.sh`), costruisce `.devflow-test-brief.md` con:

| Sezione | Contenuto | Origine |
| --- | --- | --- |
| Acceptance criteria | AC in Gherkin, con tag `[e2e]` / `[api]` / `[unit]` | `task.md` |
| Test plan | casi per AC e livello (unit / integration / e2e) | `plan.md` `## Test plan` (nuovo, §2.5) |
| Contratti | tipi, interfacce, firme esportate, route, DTO, eventi | file di Slice 1 (solo dichiarazioni, non corpi) |
| Superficie UI | route/pagine, `data-testid` / `Key` / ruoli accessibili previsti | `plan.md` contratti UI (§4.2) |
| Infrastruttura | helper, fixture, factory, page object esistenti | `REGISTRY.md` sezione test + glob di test |
| Comandi | target unit / e2e dell'adapter | `steps/test.md` |

Cosa **non** contiene: i corpi delle funzioni implementate, il summary di implement, le deviazioni di implementazione (le deviazioni che cambiano un contratto sono già riflesse nei contratti).

### 2.3 Flusso

```mermaid
flowchart LR
    P["plan approvato<br/>(Test plan + contratti)"] --> S1["Slice 1<br/>contratti"]
    S1 --> TA["test-author<br/>test di accettazione (rossi)"]
    S1 --> IMP["slice-implementer ×N<br/>codice"]
    TA --> RUN["devflow.test<br/>esegue + unit di dettaglio (test-author)"]
    IMP --> RUN
    RUN -->|"rosso"| ARB{"arbitro:<br/>bug del codice<br/>o del test?"}
    ARB -->|codice| IMP
    ARB -->|test| TA
    RUN -->|verde| VER["Step 6b<br/>verifica goal-backward"]
```

Fasi:

1. **Test di accettazione** (dopo Slice 1, in parallelo alle altre slice): uno o più test per AC al livello indicato nel Test plan. Devono compilare contro i contratti e fallire **sull'asserzione** (stessa regola observe-fail già usata per hotfix e `fix/`): un test rosso per import mancante non conta.
2. **Implementazione**: le slice lavorano con i test di accettazione disponibili come obiettivo. Lo slice-implementer può eseguirli (`test:<scope>`), non modificarli.
3. **Unit di dettaglio** (dopo l'implementazione, in `devflow.test`): il test-author aggiunge i casi di errore e di bordo per profilo (`standard`: ≥1 error path per superficie pubblica; `thorough`: edge case da `testing-patterns.md`). Qui può leggere le **firme** dei file implementati (per sapere quali superfici pubbliche esistono), sempre non i corpi.
4. **Esecuzione e verifica**: invariate (`verify-stamp.sh`, Step 6b).

### 2.4 Arbitrato dei test rossi

Quando un test di accettazione resta rosso dopo l'implementazione, qualcuno deve decidere se è sbagliato il codice o il test. Non può deciderlo nessuno dei due autori.

| Chi arbitra | Quando |
| --- | --- |
| Orchestratore (o sessione principale in interattivo) | Default. Confronta il test con il testo dell'AC: il test asserisce qualcosa che l'AC dice? |
| `finding-validator` (riuso) | Se l'orchestratore non è sicuro: stesso ruolo che ha in ship Step 3b, conferma o scarta con evidenza |
| Persona | Se l'AC stesso è ambiguo → in interattivo si chiede; in run mode decision flag + stop se l'ambiguità cambia il comportamento (spec gap → `devflow.backprop`, come oggi) |

Esito → il fix va al ruolo giusto: implementazione allo slice-implementer (`--fix`), test al test-author con l'evidenza. Massimo 2 rimbalzi per test, poi escalation ladder Level 5.

Enforcement di D3: `pre-scope-guard.sh` riceve la lista dei file di test scritti dal test-author (in `.checkpoint.json` o in un file di proprietà della feature) e blocca (non solo avvisa) le modifiche dell'implementatore a quei file mentre la run è armata. In interattivo resta un warning: l'utente può sempre decidere.

### 2.5 `## Test plan` nel plan

Oggi i test stanno sparsi nei brief `Test:` dei singoli file. Il test-author ha bisogno di una vista per AC:

```markdown
## Test plan

| AC | Livello | Caso | File di test | Note |
| --- | --- | --- | --- | --- |
| AC-1 | e2e | utente crea profilo e lo vede in lista | e2e/pet-profile.spec.ts | data-testid: pet-form, pet-list-item |
| AC-1 | unit | validazione nome vuoto | src/features/pets/pet-form.spec.ts | |
| AC-2 | api | POST /pets 400 su specie sconosciuta | test/pets.e2e-spec.ts | |
```

`devflow.plan` lo genera dalla Traceability; il consistency check (Step 5b) aggiunge: ogni AC ha almeno una riga; ogni AC `[e2e]` ha una riga di livello e2e.

### 2.6 Hotfix

Il test di regressione di `devflow.hotfix` lo scrive il test-author dal report del bug (sintomo, comportamento atteso, root cause in `## Notes`) prima della fix; observe-fail invariato. È il caso in cui la separazione rende di più: chi ha trovato la causa tende a scrivere il test intorno alla propria fix.

### 2.7 Host e run mode

- Interattivo: `devflow.test` (e `devflow.implement` per i test di accettazione) lanciano il test-author come sottoagente; il contesto principale può farlo.
- Run mode **con** l'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md): il test-author è un nodo del grafo, lanciato dall'orchestratore.
- Run mode **senza** l'orchestratore (fase intermedia): lo step-runner non può lanciare sottoagenti, quindi `devflow.run` / `devflow.auto` lanciano il test-author tra lo step-runner di implement e quello di test (schema ADR 0022). Si perde il parallelismo, non la separazione.
- Host senza sottoagenti: i test vengono scritti nello stesso contesto, ma con il solo test brief come input e una riga `Mode: single context — test author not separated` in `verification.md`, così lo score di [18](18-analisi-pr-risk-scoring.md) lo sa.

---

## 3. Barriera di informazione

### 3.1 Perché non una barriera rigida

Né Claude Code né Antigravity permettono di dare a un sottoagente un permesso di lettura per path (i tool sono per nome, non per file). Un hook PreToolUse potrebbe negare le `Read` sui file implementati, ma serve sapere se la chiamata viene dal test-author: da verificare se il payload dell'hook identifica il sottoagente. Se sì, la barriera rigida diventa un'opzione (§3.3, livello 3).

### 3.2 Barriera morbida (fase 1)

- il packet `.devflow-test-brief.md` contiene già tutto il necessario, quindi leggere altro non serve;
- l'agente ha l'istruzione esplicita di non aprire i file del File List che non sono contratti;
- grep e index query permessi solo per trovare helper di test e firme.

### 3.3 Audit

`observe.sh` registra già i path letti (`.devflow-observe.jsonl`). A fine fase, uno script confronta le letture del test-author con la lista dei file di implementazione non-contratto:

| Livello | Comportamento |
| --- | --- |
| 1 — audit | Le letture fuori barriera finiscono in `verification.md` → `## Test independence` (`n` file letti) |
| 2 — penalità | Letture fuori barriera alzano lo score di rischio della PR |
| 3 — blocco | Se il payload dell'hook identifica il sottoagente: deny della `Read` fuori barriera |

---

## 4. Più end-to-end

### 4.1 Quando un e2e è obbligatorio

Tag sugli AC in `task.md`, assegnato da `devflow.task` (proposto) e confermato in `devflow.plan`:

| Tag | Quando | Test richiesto |
| --- | --- | --- |
| `[e2e]` | L'AC descrive un'interazione dell'utente con un'interfaccia (click, form, navigazione, schermata) | Playwright / Maestro / `integration_test` |
| `[api]` | L'AC descrive un comportamento osservabile via API | Supertest (nestjs), Playwright `request` (nextjs route handler) |
| `[unit]` | Regola di dominio senza superficie esterna | unit |

Regole per profilo (modifica a `complexity-scoring.md` e `verification-levels.md`):

| | `quick` | `standard` | `thorough` |
| --- | --- | --- | --- |
| AC `[e2e]`/`[api]` senza spec | PARTIAL (come oggi) | **FAIL** | **FAIL** |
| Smoke e2e del flusso principale della feature | no | sì, 1 spec | sì, 1 per use case |
| Esecuzione ripetuta dei nuovi e2e | 1× | 3× | 3× |

FAIL invece di PARTIAL vuol dire che `set plan tested` rifiuta: la feature non arriva a ship senza i suoi e2e. Override esplicito possibile (waiver in `## Decision flags`, visibile in PR e nello score di rischio), per i casi in cui l'ambiente non può eseguire e2e (es. device fisico).

### 4.2 Contratto di testabilità nel plan

Per scrivere un e2e senza leggere l'implementazione (§2), il plan deve dichiarare come si raggiunge ogni elemento della UI:

- web: `data-testid` o ruolo + nome accessibile (preferito: rinforza l'accessibilità, coerente con `accessibility-checklist.md`);
- Flutter: `Key('pet-form-submit')` / `Semantics` label;
- API: route, metodo, codici di risposta.

Va in Slice 1 come contratto (`Contracts First rule`), quindi l'implementatore lo deve rispettare e il test-author lo può usare. Il `code-reviewer` controlla che i selettori dichiarati esistano (asse correttezza).

### 4.3 Infrastruttura

| Punto | Proposta |
| --- | --- |
| Setup | `devflow.setup` verifica l'infrastruttura e2e dell'adapter e la configura se manca: `playwright.config.ts` con `webServer` (avvio automatico dell'app), browser installati; Flutter: verifica `maestro` nel PATH o fallback a `integration_test` |
| Doctor | `devflow.doctor` controlla che il target e2e parta davvero (smoke `--list` / dry run), non solo che la dipendenza ci sia |
| Dati di test | fixture e factory in cartelle di test, registrate in `REGISTRY.md` (sezione test) per il riuso; seed deterministico per ogni spec |
| Page object / flow riusabili | per Playwright e Maestro, registrati nel REGISTRY; il test-author li riusa prima di scriverne di nuovi (reuse-first) |
| Porte e parallelismo | con `devflow.worktree` le porte hanno già un offset; il `webServer` di Playwright lo deve leggere |
| Tempo | timeout e2e a 15 minuti già previsto in `verify-stamp.sh`; per suite lunghe, `e2e:<feature>` come scope durante la feature e suite completa in `devflow-pr` Step 3 |

### 4.4 Flakiness

- Ogni spec e2e nuovo o modificato gira 3 volte (`--repeat-each 3` per Playwright; loop per Maestro / `integration_test`) prima di essere stampato. Un fallimento su 3 = flaky = FAIL, con la regola esistente: fix della causa, mai `retry`.
- Spec flaky già presenti nel progetto (non della feature): il controllo "Paired Control" di `testing-patterns.md` già distingue il problema; si aggiunge una lista di quarantena `devflow/test-quarantine.md` (path + motivo + data), visibile in `devflow.status` e nello score di rischio, mai usata per i test della feature in corso.

### 4.5 Qualità dei test (opzionale, `thorough`)

Il test-author scrive test che falliscono prima dell'implementazione: è già una prova che possono fallire. Per gli unit di dettaglio scritti dopo, sui profili `thorough` si può aggiungere mutation testing mirato ai file della feature (Stryker per TS, `mutation_test` per Dart) come check opzionale definito dall'adapter. Da valutare solo dopo la fase 2: costo in tempo alto.

---

## 5. Telemetria

| Evento | Campi |
| --- | --- |
| `test.author` | `feature`, `phase` (acceptance / detail), `tests_written`, `e2e_written`, `barrier_reads`, `duration_ms` |
| `test.arbitration` | `test`, `verdict` (code / test / spec), `rounds` |
| `test.e2e` | `feature`, `specs`, `runs`, `flaky_detected`, `duration_ms` |

KPI: quota di arbitrati "bug del codice" (se è quasi zero, i test di accettazione sono troppo deboli o copiano il codice); difetti trovati dopo il merge su feature con e2e vs senza (via `devflow.backprop`); tempo e2e per feature.

---

## 6. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Test di accettazione scritti contro contratti incompleti → rumore, molti arbitrati | Contratti di Slice 1 + contratto di testabilità (§4.2) controllati dal plan-reviewer; i test di accettazione partono solo a Slice 1 `[done]` |
| Costo: un agente in più per feature, più esecuzioni e2e | `quick` invariato; test-author `haiku` per i soli unit `light`; e2e scoped alla feature durante il lavoro |
| E2E lenti o instabili in CI | Ripetizione locale prima dello stamp, quarantena esplicita, timeout già presenti |
| Barriera aggirata | Audit (§3.3) visibile in `verification.md` e nello score di rischio |
| Ambienti senza browser / emulatore | Waiver documentato; con `thorough` resta FAIL salvo waiver approvato in interattivo |
| Conflitto con TDD dell'implementatore (scrivere il proprio test prima del codice) | L'implementatore può scrivere test *temporanei* fuori dai path del test-author per il proprio feedback; non entrano nel commit (verificato da `devflow-pr` staging esplicito) — oppure, più semplice, si affida ai test di accettazione già rossi |

---

## 7. Modifiche per file

| File | Modifica |
| --- | --- |
| `agents/test-author.md` | Nuovo agente |
| `scripts/test-brief.sh` (+ test) | Packet di input; audit della barriera |
| `skills/devflow-test/SKILL.md` | Step 2b–6 tramite test-author; arbitrato; FAIL per e2e mancanti da `standard`; ripetizione e2e |
| `skills/devflow-implement/SKILL.md` | Dispatch dei test di accettazione dopo Slice 1; divieto di modificare i test del test-author |
| `skills/devflow-hotfix/SKILL.md` | Test di regressione dal test-author |
| `skills/devflow-task/SKILL.md` + `references/bdd-acceptance-criteria.md` | Tag `[e2e]` / `[api]` / `[unit]` sugli AC |
| `skills/devflow-plan/references/plan-template.md` + `consistency-check.md` | `## Test plan`; contratto di testabilità in Slice 1 |
| `references/verification-levels.md`, `references/complexity-scoring.md` | Regole e2e per profilo |
| `references/run-mode.md`, `references/model-selection.md` | Dispatch e modello del test-author |
| `hooks/pre-scope-guard.sh` (+ test) | Proprietà dei file di test durante la run |
| `adapters/*/steps/test.md`, `adapters/*/steps/setup.md` | Config e2e (webServer, repeat), contratto selettori, verifica Maestro |
| `skills/devflow-doctor/SKILL.md` + `scripts/doctor.sh` | Smoke del target e2e |

## 8. Roadmap

1. **E2E obbligatori** (indipendente dal resto): tag sugli AC, `## Test plan`, FAIL da `standard`, ripetizione 3×, setup/doctor. ADR 0033.
2. **Test-author in `devflow.test`** (interattivo e run mode via dispatch tra step-runner): scrive tutti i test dopo l'implementazione, ma dal test brief. Già qui si ottiene la separazione di contesto e di input.
3. **Test di accettazione prima dell'implementazione**: test-author dopo Slice 1, divieto di modifica per l'implementatore, arbitrato. Richiede l'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) per il parallelismo. ADR 0032.
4. **Barriera**: audit (livello 1–2), poi blocco (livello 3) se l'host lo consente.
