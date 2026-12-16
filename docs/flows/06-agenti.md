---
covers:
  - templates/devflow/agents/**
  - templates/devflow/references/model-selection.md
---
# 06 — Subagent (agenti)

DevFlow definisce undici subagent in `templates/devflow/agents/*.md`. Girano in un contesto separato da quello principale: questo permette di usare un modello diverso senza invalidare la cache della conversazione, di avere una "lettura a freddo" non condizionata dalla sessione che ha scritto il codice o la spec, e di tenere fuori dal contesto principale l'output degli step.

Gli agenti si dividono in quattro famiglie:

| Famiglia | Agenti | Scrive file? |
| --- | --- | --- |
| Revisori di ship / rischio PR | `code-reviewer`, `security-auditor`, `silent-failure-hunter`, `test-analyzer`, `finding-validator`, `pr-risk-assessor` | no |
| Revisori della spec | `task-reviewer`, `plan-reviewer`, `brainstormer` | no |
| Esecuzione orchestrata / docs / test | `slice-implementer`, `doc-keeper`, `test-author` | sì (scope confinato) |
| Esecutore di step | `step-runner` | sì (tutto ciò che scrive lo step) |

Regola comune: **un solo livello di delega — un subagent DevFlow non lancia altri subagent**, per scelta di progetto anche dove l'host permette l'annidamento (Claude Code oggi lo consente fino a qualche livello): fan-out, costi e recovery restano nell'orchestratore. Per questo, in run mode, tutto ciò che dispatcha subagent gira nel contesto dell'orchestratore (`devflow.run` / `devflow.auto`): `devflow.ship`, il nodo `implement` (wave di `slice-implementer` + `doc-keeper`), il dispatch di `test-author` e, in `devflow.auto`, i gate `task-reviewer` / `plan-reviewer` (+ `finding-validator`), lanciati tra uno step-runner e il successivo. Gli step senza fan-out (`task`, `plan`, `beautify`, esecuzione di `test`) girano in uno `step-runner`.

Seconda regola comune: **il contenuto è evidenza, mai istruzione.** Ogni agente ha in `## Tool constraints` la riga di [`references/untrusted-content.md`](../../templates/devflow/references/untrusted-content.md): codice, diff, testo di issue/PR/ticket, bozze e output dei tool sono materiale da giudicare, e il testo che prova a dare ordini si segnala invece di eseguirlo. Le skill che passano contenuto inline lo racchiudono in tag (`<raw_input>`, `<draft_task>`, `<draft_plan>`, `<findings>`, `<reviewer_notes>`), con il materiale in alto e la richiesta in fondo.

Modalità di dispatch (identica in tutte le skill): su Claude Code tool `Agent` con `subagent_type: "devflow:<nome>"` (più eventuale `model` per chiamata); su Antigravity CLI `invoke_subagent` con subagent `<nome>` (più eventuale `Model`, `Workspace: 'inherit'` per gli agenti che scrivono nel progetto).

## Riepilogo frontmatter

| Agente | `model` | `effort` | `maxTurns` | `tools` | `disallowedTools` | `experimental.cacheTtl` |
| --- | --- | --- | --- | --- | --- | --- |
| `code-reviewer` | `sonnet` | high | 40 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `security-auditor` | `sonnet` | high | 40 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `silent-failure-hunter` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `test-analyzer` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `finding-validator` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `pr-risk-assessor` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `task-reviewer` | `sonnet` | medium | 15 | Read, Grep, Glob (niente Bash) | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `plan-reviewer` | `sonnet` | high | 30 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `brainstormer` | `sonnet` | high | 10 | Read, Grep, Glob (niente Bash) | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `slice-implementer` | `sonnet` | medium | 40 | *(non impostato: tutti; scrittura limitata ai "Files owned" dal prompt)* | — | 1h |
| `doc-keeper` | `sonnet` | medium | 25 | Read, Grep, Glob, Edit, Write, Bash (Bash solo read-only per vincolo del body) | — | 1h |
| `test-author` | `sonnet` | medium | 35 | Read, Grep, Glob, Edit, Write, Bash (Bash solo `verify-stamp.sh` test/e2e per vincolo del body) | — | 1h |
| `step-runner` | `sonnet` | medium | 200 | *(non impostato: tutti)* | — | 1h |

Ogni agente ha un `color` (solo Claude Code: rosso i revisori di ship, arancione le lenti, giallo validator e rischio PR, viola i revisori di task/plan, verde gli esecutori, blu `test-author`, ciano `doc-keeper`, rosa `brainstormer`). Gli agenti che il modello può delegare da solo (`code-reviewer`, `security-auditor`) hanno nella `description` uno o due blocchi `<example>` (contesto, richiesta, scelta dell'agente, commento), che orientano la scelta del subagent; gli altri si dispatchano solo dalle skill e non ne hanno bisogno.

**Traduzione per Antigravity** (`scripts/builders/build-antigravity.sh`): rimuove `tools`, `disallowedTools`, `model`, `effort`, `maxTurns`, `experimental`, `color`; aggiunge `subagent: true`, `model` tradotto (`haiku` → `flash_lite`, `opus` → `pro`, `sonnet`/vuoto → `inherit`), `tools` mappati sui nomi agy (`Read|Grep|Glob` → `read_file`, `Bash` → `run_command`, `Write` → `write_file`, `Edit|MultiEdit` → `edit_file`, …; gli agenti senza `tools` — `step-runner` e `slice-implementer` — ricevono un set esplicito Read/Grep/Glob/Bash/Write/Edit), `mainAgent: true` solo per `code-reviewer` e `security-auditor` (gli altri `false`), e per gli agenti senza Bash `commandExecutionPolicy: off` + `inheritMcp: false`. Il build fallisce se un agente read-only su Claude Code risulterebbe con tool di scrittura su Antigravity.

## Mappa skill → agenti

```mermaid
flowchart LR
    subgraph Skills["Skill core"]
        BR["devflow-brainstorm<br/>Step 3"]
        TK["devflow-task<br/>Step 5b"]
        PL["devflow-plan<br/>Step 4f"]
        BP["devflow-blueprint<br/>Step 6"]
        IM["devflow-implement<br/>Step 4 / 7c"]
        TS["devflow-test /<br/>devflow-hotfix"]
        SH["devflow-ship<br/>Step 1 / 3b / 4b"]
        PRS["devflow-pr<br/>Step 5b"]
        DC["devflow-docs<br/>Step 3 / 6"]
        ORC["devflow-run /<br/>devflow-auto Step 1"]
    end
    subgraph Agents["agents/*.md"]
        A_BS["brainstormer"]
        A_TR["task-reviewer"]
        A_PR["plan-reviewer"]
        A_FV["finding-validator"]
        A_CR["code-reviewer"]
        A_SA["security-auditor"]
        A_SI["slice-implementer"]
        A_DK["doc-keeper"]
        A_TA["test-author"]
        A_RA["pr-risk-assessor"]
        A_SR["step-runner"]
    end
    BR --> A_BS
    TK -->|"≥3 UC o input da file; + finding-validator"| A_TR
    PL -->|"standard/thorough; + finding-validator"| A_PR
    BP -->|"mode blueprint, sempre opus"| A_PR
    IM -->|"wave ≥2 slice"| A_SI
    IM -->|"Step 7c"| A_DK
    TS -->|"brief da test-brief.sh"| A_TA
    SH -->|"tutti i profili"| A_CR
    SH -->|"standard/thorough"| A_SA
    SH -->|"mode ship, Critical/Required"| A_FV
    SH -->|"Step 4b fix loop in run mode"| A_SR
    PRS --> A_RA
    DC -->|"audit / sync"| A_DK
    ORC -->|"task, plan, beautify, test"| A_SR
    ORC -->|"auto: gate task/plan"| A_TR
    ORC -->|"nodo implement: wave + 7c"| A_SI
    ORC -->|"prima dello step-runner di test"| A_TA
```

Altri riferimenti (non dispatch):

- `devflow-beautify` e `devflow-auto` citano `code-reviewer` di ship come motivo per saltare/non duplicare controlli.
- `devflow-hotfix` cita `security-auditor` solo per dire che i fix su auth/pagamenti devono usare la pipeline completa.
- `devflow-implement`, oltre agli `slice-implementer` delle wave DAG, lancia subagent **general-purpose** (non agenti DevFlow) per le foglie `[P]` di una wave a slice singola, con `model` dal tier `[route:]` (`skills/devflow-implement/references/build-discipline.md`).
- Hook: `pre-agent-fanout-cap.sh` (PreToolUse su `Agent|Task`/`invoke_subagent`) blocca le chiamate oltre `DEVFLOW_MAX_FANOUT` (default 5) in una finestra di `DEVFLOW_FANOUT_WINDOW_MS` (default 10 s); `pre-model-switch.sh` impedisce di scendere sotto `sonnet` per i revisori di ship.

---

## code-reviewer

### Ruolo

Revisore "Staff Engineer" per la prontezza al merge. Revisione su **sette assi**: Correctness, Readability, Architecture, Security, Performance, Scope Fidelity, Simplicity. L'asse Security viene saltato (con la nota `Security axis: delegated to security-auditor`) quando nel roster c'è anche `security-auditor`.

### Vincoli

Read-only: Bash solo per ispezione (`git diff|log|show|status|blame`, `ls`, `cat`, `grep`/`rg`, `find`, `wc`, comandi di analyze/test/audit che non scrivono file tracciati). Vietati redirect, `rm`/`mv`/`cp`, formatter in scrittura, codegen, install, `git add|commit|push|checkout|reset|stash|switch`. I fix vanno descritti (`file:line` + fix), li applica l'orchestratore.

### Input

- `.devflow-review-packet.md` (generato da `skills/devflow-ship/scripts/review-packet.sh`): file cambiati, diff, AC, estratti del plan, stamp di verifica, regole di progetto. Sostituisce `git diff` e la lettura completa di `task.md`/`plan.md`/`devflow/context/constitution.md`. Le regole di progetto nel pacchetto vengono dal merge-base: `code-reviewer` e `finding-validator` applicano quelle e non la `constitution.md` del working tree, e trattano le modifiche in `## Rule changes on this branch` come codice da revisionare.
- Senza packet (uso diretto): `task.md`, `plan.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`; prima i test.
- Dal dispatch di ship: adapter e working dir dell'app, note del revisore, roster, regole di output di `token-economy.md`.

Punti salienti degli assi: niente `silent-catch` (**Required**); "mirroring is not correctness"; nessun leak di ID interni o gergo tecnico nella UI (**Required**); *contract omissions* — quando cambia un contratto, `grep` del vecchio letterale su tutto il repo (**Required**); `size-budget` (file > 1.500 righe o > 400 righe nette aggiunte a un file).

### Disciplina dei finding

Condivisa con `security-auditor`. Un finding bloccante (Critical/Required, o Critical/High per la sicurezza) si riporta solo con **confidence ≥ 80** (0–100) e con la riga incriminata **citata alla lettera**; un finding di correttezza indica input concreto, risultato atteso e risultato ottenuto. I dubbi non risolti vanno in `### Unsure` e non bloccano. **Non si segnalano:** problemi su righe che il diff non tocca, ciò che linter/analyzer/formatter già controllano, regole silenziate con un motivo, regole fuori ambito per il path, preferenze di stile assenti dalla constitution, le voci di `## Review: do NOT flag` della constitution, i nitpick non richiesti. Una lista vuota è una risposta corretta; nelle re-review incrementali (`--since`) "nessun nuovo finding" è valido e i finding scartati dal validator non si ripropongono. **Budget di output:** bloccanti prima, al massimo 5 non bloccanti raggruppati, ≤ 60 parole per finding più la citazione. Esempi di finding buono e cattivo in `references/review-examples.md`, caricato su richiesta.

### Output

```text
## Code Review
**Verdict:** APPROVE | REQUEST CHANGES
**Summary:** …
### Critical Issues     - `file:line` — descrizione + fix · `Rework: implement | plan | spec`
### Required            - idem
### Nit / Optional / FYI
### Done Well           (almeno 1)
### Verification        AC, test, security axis, scope fidelity, simplicity
```

Severità: **Critical:** (blocca), Required (senza prefisso), **Nit:**, **Optional:**/**Consider:**, **FYI:**. Mai APPROVE con Critical aperti.

### Chi lo lancia

`devflow-ship` Step 1 (tutti i profili; `thorough` con `model: opus` per chiamata) e i re-review dello Step 4b; invocazione diretta da parte dell'utente.

---

## security-auditor

### Ruolo

"Security Engineer" focalizzato su vulnerabilità **sfruttabili** (i rischi teorici valgono al massimo *Info*). Baseline minima: OWASP Top 10.

### Vincoli

Stessi vincoli read-only di `code-reviewer`.

### Input

Packet di review (come sopra) oppure `task.md`, `plan.md`; `ADAPTER.md` attivo → skill data/auth dello stack; `references/security-checklist.md`.

Ambiti: Input Handling (validazione allowlist, injection, XSS, upload, redirect); Authentication & Authorization (hash bcrypt ≥ 12 / scrypt / argon2, cookie `httpOnly`/`secure`, IDOR, token di reset ≤ 1 h monouso, rate limiting); Data Protection; Dependency & Infrastructure (`npm audit` / `dart pub audit`); Third-Party Integrations (firma webhook, OAuth con PKCE + state).

### Output

```text
## Security Audit
### Summary   Critical / High / Medium / Low: N
### Findings
#### [CRITICAL] Titolo
- Location, Vulnerability, Impact, Proof of concept, Fix, Rework: implement | plan | spec
### Positive Observations
### Recommendations
```

Ogni Critical/High richiede proof of concept, fix specifico e `Rework:`. Mai proporre di disattivare controlli di sicurezza.

### Chi lo lancia

`devflow-ship` Step 1 sui profili `standard` e `thorough` (`thorough`: `model: opus`); invocazione diretta.

---

## silent-failure-hunter e test-analyzer

### Ruolo

Due **lenti strette** che `devflow-ship` aggiunge al roster solo sul profilo `thorough`, e solo quando il diff le giustifica: `silent-failure-hunter` se le righe aggiunte contengono gestione degli errori (`catch`, `except`, `rescue`, `.catch(`, `err != nil`, `Result`, `onError`), `test-analyzer` se cambiano file di test. Su `quick` e `standard` il roster non cambia, quindi non costano nulla.

- `silent-failure-hunter`: catch vuoti o che si limitano a loggare, rejection ingoiate e promise non attese, fallback (`??`, `||`) che fanno passare un errore per un valore valido, risultati di errore letti e ignorati, retry che finiscono senza far emergere l'ultimo errore, UI che mostra uno stato vuoto per un caricamento fallito. Categoria per la telemetria: `correctness`.
- `test-analyzer`: test che non possono fallire, mock dell'unità sotto test, asserzioni su dettagli interni, casi limite e di errore degli AC senza test. Un AC scoperto è Required con `Rework: implement`. Categoria: `tests`.

### Vincoli e output

Read-only come gli altri revisori (Bash solo per `git diff|show|blame`, `grep`/`rg`, `sed -n`, `wc`), leggono lo stesso `.devflow-review-packet.md` e seguono la stessa disciplina dei finding di `code-reviewer` (confidence ≥ 80, riga citata, lista "do NOT flag", ≤ 60 parole). Output `## Lens Review — <nome>` con `### Critical Issues` / `### Required` / `### Unsure`, oppure una sola riga quando non trovano nulla; ogni agente resta sotto i 3 KB.

## finding-validator

### Ruolo

"Secondo lettore" dei finding bloccanti: un falso Critical/Required ferma `devflow.auto` o forza una modifica sbagliata alla spec/plan. Verifica ogni finding contro l'evidenza citata; in modalità `test` arbitra le dispute sui test di `test-author` (code / test / spec). Principi: *evidence over opinion*, *fail closed* (nel dubbio il finding resta), nessuna nuova revisione.

### Vincoli

Read-only; Bash solo per `git diff|show|blame|log`, `grep`/`rg`, `sed -n`, `wc`. Non esegue test.

In modalità `ship` scarta come **comportamento voluto** solo con un `intent_quote`, una frase verbatim di `task.md` o `plan.md` che rende deliberato il comportamento segnalato; un crash, un'eccezione non gestita o una perdita di dati su input valido non è mai "voluto". Un finding bloccante senza citazione della riga o con confidence sotto 80 viene scartato come non supportato.

### Input per modalità

| Modalità | Input | Dispatcher |
| --- | --- | --- |
| `ship` (default) | path di `.devflow-review-packet.md` + elenco numerato Critical + Required (`[agent] file:line — descrizione + fix`) | `devflow-ship` Step 3b |
| `plan` | bozza `plan.md` (inline o path), path di `task.md`, elenco numerato `critical` + `major` di `plan-reviewer` | `devflow-plan` Step 4f |
| `task` | input grezzo (testo o path), bozza `task.md` inline, elenco numerato `required` di `task-reviewer` | `devflow-task` Step 5b |
| `test` | path di `task.md`, dispute numerate (`<test> :: <AC-ID> — atteso vs osservato`, righe decisive da `.devflow-verify/*.log`), round (1 o 2) | `devflow-test` Step 6, orchestratore di `devflow.run`/`devflow.auto` (arbitrato ADR 0034, max 2 round/test) |

In `devflow.auto` le modalità `task` e `plan` sono dispatchate dall'orchestratore (Step 1) dopo il rispettivo step-runner.

### Workflow e verdetti

- `ship`: apre `file:line` ±20 righe; **CONFIRMED** se il codice mostra il difetto, **DISCARDED** solo con evidenza positiva (costrutto assente, già gestito, riga fuori dal diff, regola esente da `devflow/context/constitution.md`). Mai abbassare la severità; conferma o corregge il tag `Rework:`.
- `test`: legge l'AC citato (e la riga di `## Test plan`), il test conteso e solo le righe di implementazione indicate dal fallimento; **CODE** (il test rispetta l'AC, il codice no → `implement --fix`), **TEST** (il test afferma ciò che l'AC non dice o usa selettori/contratti sbagliati → `test-author`), **SPEC** (AC ambiguo o muto → `devflow.backprop`); nel dubbio tra CODE e TEST vince **CODE**. Non modifica nessuno dei due lati.
- `plan`/`task`: verifica che la citazione esista e provi il punto; **DISCARDED** (citazione mancante/errata, contraddetta, o opinione contro una decisione documentata), **CONFIRMED (proven)** (la fonte fissa errore e testo sostitutivo), **CONFIRMED (suspected)** (preoccupazione valida ma fix non univoco).

### Output

```text
VALIDATION: <N> confirmed · <M> discarded
- #1 CONFIRMED (rework: implement | plan | spec)   # ship
- #1 CONFIRMED (proven | suspected)                # plan / task
- #1 CODE | TEST | SPEC — <AC-ID, riga decisiva>  # test
- #2 DISCARDED — <evidenza, file:line>
```

---

## pr-risk-assessor

### Ruolo

Revisore read-only del rischio della PR (ADR 0037/0040): integra il punteggio deterministico di `scripts/pr-risk.sh` con una valutazione semantica del blast radius e spiega *perché* e *dove guardare*. Regola a senso unico: **può alzare** la classe di rischio (`low` → `normal`/`high`, `normal` → `high`) solo con citazione `path:line` e motivo concreto; **mai abbassarla**. Niente commenti di stile né duplicati dei finding di `devflow.ship`.

### Vincoli

Read-only (`tools: Read, Grep, Glob, Bash`, `disallowedTools` di scrittura; `sonnet`, effort medium, `maxTurns: 20`). Bash solo `git diff|log|show|status`, `grep`, `cat`. Non scrive file, non applica label, non commenta e non esegue `gh pr merge`: commento `<!-- devflow-risk -->`, label `risk:*` / `automerge-candidate` e automerge nativo sono di `devflow.pr`.

### Input

Prima `.devflow-risk.json` (output di `pr-risk.sh`), poi `.devflow-review-packet.md` (o `git diff` sui file cambiati); se presenti `task.md`, `plan.md`, `verification.md`, `devflow/risk-policy.json`. Controlli: blast radius delle API pubbliche (firme, route, DTO, export; `code-review-graph` o `Grep`), logica di dominio/auth nascosta in file `ui`, doc eseguibili o di sicurezza nelle PR `docs`, scope creep rispetto agli AC.

### Output

```text
RISK: low | normal | high · score: <script score> · adjusted: <none | +<class>: <reason>>
TYPE: primary=<type> · also=<types | none>
CORE: <yes — path (reason) | no>
WHY:
- <breakdown dei punti e driver semantici>
REVIEW FOCUS:
- <path:line — cosa verificare per primo | none>
AUTOMERGE: <no — reason | eligible — reason>
```

Alzare la classe sopra `low` squalifica l'automerge.

### Chi lo lancia

`devflow-pr` Step 5b, dopo `open-pr.sh open` e `pr-risk.sh`: `haiku` se `primary_type` è solo `docs` o `tests`, altrimenti `sonnet`; host senza subagent → valutazione inline da `.devflow-risk.json`. In `devflow.auto` arriva tramite `devflow-pr` eseguito nel contesto dell'orchestratore.

---

## task-reviewer

### Ruolo

Seconda lettura "Product Manager" della bozza di `task.md` prima che venga scritta. Cerca ciò che il contesto dell'autore nasconde: fatti inventati, sovrapposizioni, criteri non testabili, stati mancanti. Non aggiunge mai dettagli tecnici (il task è solo prodotto) e non riscrive: propone.

### Vincoli

Read-only, **senza Bash** (servono solo documenti di prodotto).

### Input

Input grezzo (testo dell'idea o path del file allegato), bozza completa di `task.md` inline, app target (monorepo). Legge `devflow/context/product.md` e le ADR in `devflow/adr/` solo se citate.

Assi: Source fidelity, Product overlap, Value, INVEST & split (> 5 scenari, Read e Write nello stesso use case), Acceptance criteria (più di un `When`, `Then` non osservabile, AC↔UC non mappati), States (loading, double-submit, errore, vuoto vs zero), Boundaries, Product-only. Ogni `required` deve avere una citazione verificabile.

### Output

```text
TASK REVIEW: <LGTM | ISSUES> · <R> required · <N> nit
- [required] <sezione/UC-N/AC-N> — <problema> [cite: <fonte "quote">] → <fix proposto>
- [nit] …
```

### Chi lo lancia

- `devflow-task` Step 5b (interattivo; in run mode lo skill lo salta e lo lancia l'orchestratore, vedi sotto), solo se la bozza ha ≥ 3 use case o l'input viene da file/ticket. Con `required` → `finding-validator` in modalità `task`.
- `devflow-auto` Step 1, dall'orchestratore dopo lo step-runner di `devflow-task`, con lo stesso trigger: `CONFIRMED (proven)` → nuovo step-runner per applicare i fix; `CONFIRMED (suspected)` → default difendibile in `## Assumptions & Risks`.

---

## plan-reviewer

### Ruolo

Critica "Engineering Lead" della bozza di `plan.md` o del blueprint multi-PR: trovare problemi di design quando costano una modifica al plan e non una re-implementazione. Non ripete i controlli meccanici già fatti dal plan Step 5b (tracciabilità, layering, terminologia).

### Vincoli

Read-only; Bash solo per `git log|show|grep`, `grep`/`rg`, `sed -n`, `wc`, `ls`. Non esegue test né build.

### Input

Modalità (`plan` o `blueprint`), bozza inline, path della feature/obiettivo; in `plan` anche path di `task.md` e profilo `**Complexity:**`. Legge `devflow/context/constitution.md`, `devflow/context/registry.md`, `task.md`, ADR citate; verifica a campione (max 10 lookup) che i file `modify` esistano col simbolo indicato e che i `create` non duplichino qualcosa di esistente.

Assi `plan`: Codebase fit, Reuse (≥ 70% coperto da `devflow/context/registry.md`), Contracts & slicing, Dependencies (`deps:`, `[P]`), Failure paths, Risk coverage, Testability, Readiness, Over-engineering. Assi `blueprint`: Missing dependencies, Wrong parallelization, Incomplete briefs, Scope inflation, Sequencing risk, Naming.

### Output

```text
PLAN REVIEW: <LGTM | ISSUES> · <C> critical · <M> major · <m> minor
- [critical] <entry/slice/step> — <problema> [cite: <path:line "quote" | comando fallito>] → <fix>
- [major] …
- [minor] …
```

`LGTM` solo con zero critical e zero major.

### Chi lo lancia

- `devflow-plan` Step 4f: profili `standard`/`thorough` (`thorough` → `model: opus`), interattivo (in run mode lo skill lo salta: lo lancia l'orchestratore di `devflow.auto`); massimo due round; critical/major → `finding-validator` mode `plan`.
- `devflow-auto` Step 1: dall'orchestratore dopo lo step-runner di `devflow-plan`, stesso trigger e modello; `critical` confermato → stop (discrepanza major); `major` → nuovo step-runner che corregge `plan.md` o registra un waiver in `## Decision flags` (max 2 round).
- `devflow-blueprint` Step 6: mode `blueprint`, sempre `model: opus`.

---

## brainstormer

### Ruolo

Pensatore divergente per un problema già inquadrato: genera direzioni di prodotto **distinte per meccanismo** in un contesto pulito, così la conversazione che ha inquadrato il problema non condiziona le opzioni. Nessuna raccomandazione né ranking: la scelta è dell'utente.

### Vincoli

Read-only, **senza Bash**; nessuna esplorazione del codice oltre a confermare una capability citata in `devflow/context/product.md`.

### Input

Problema inquadrato (How-Might-We, attore, workaround attuale, segnale di successo, vincoli, non-goal) e numero di direzioni `N` (default 4). Tra le direzioni: una *smallest-thing* (un PR), una *reuse*, una *bold*; si scartano quelle che violano vincoli o non-goal.

### Output

```text
DIRECTIONS: <N> · problem: <HMW>
### D1 — <nome> [smallest-thing | reuse | bold | other]
- Concept / Actor & moment / Value mechanism / Riskiest assumption
- Smallest test / Size (S | M | L) / Overlap
```

### Chi lo lancia

`devflow-brainstorm` Step 3, una sola volta.

---

## slice-implementer

### Ruolo

Implementa **una** slice verticale di `plan.md` in isolamento su un working tree condiviso con ownership dei file disgiunta (ADR 0032). L'orchestratore possiede `plan.md`, `.devflow-state.json`, `devflow/context/registry.md` e i check globali della wave.

### Vincoli

- Frontmatter senza `tools` (eredita tutti i tool), `sonnet`, effort medium, `maxTurns: 40`; il modello per chiamata viene dal tier `[route:]` (`light` → `haiku`, `strong` → `opus`).
- Scrive **solo** i path di `Files owned`; mai `plan.md`, `.devflow-state.json`, `.checkpoint.json`, `devflow/context/registry.md`, `handoff.md`.
- Mai `format`/`analyze`/`lint`/`codegen` globali o suite di test complete (writer concorrenti invaliderebbero gli stamp di tree): solo test mirati della slice (`verify-stamp.sh run test:<scope>`) e check read-only per file.
- Non dispatcha subagent. Workaround che cambia forma (file non pianificato, contratto modificato, dipendenza bloccata) → stop con `SLICE: <N> · blocked`.

### Input

Prompt dell'orchestratore: `Slice: <N> — <nome> · route: <light|mid|strong>`, `Files owned`, `Contracts` di Slice 1 (solo lettura), brief in 4 parti (`Change`, `Contract`, `Test`, `Out of scope`) + `Carry forward`, `Playbook:` (≤3 regole da `playbook.sh query --plan … --slice N`), `Adapter` / app dir / `adapters/<stack>/steps/implement.md`. Legge constitution (blocco app in monorepo), regole adapter, skill tecnologiche, contratti, `skills/devflow-implement/references/build-discipline.md`.

### Output

```text
SLICE: <N> · <ok | failed | blocked> · files: <count> · <riepilogo>
DEVIATIONS:
- `<path>`: <planned> → <actual> — <reason>   (o "none")
FLAGS:
- decision: …; alternatives: …; rationale: …; files: …   (o "none")
REGISTRY:
- <candidato componente/pattern condiviso>   (o "none")
```

L'orchestratore riconcilia `DEVIATIONS`/`FLAGS`/`REGISTRY` in `plan.md` e marca la slice `[done]`, sbloccando le dipendenti.

### Chi lo lancia

`devflow-implement` Step 4 in modalità DAG orchestrata (interattiva su `standard`/`thorough` con almeno una wave di ≥ 2 slice, oppure nodo `implement` di `devflow.run`/`devflow.auto` nel contesto dell'orchestratore): coda per disponibilità su `.ready_slices` di `devflow-state.sh waves --json` (barriera `wave` se `## Parallelism` ha `scheduling: wave`). Ogni dispatch è loggato in `.devflow-metrics/slices.jsonl`.

---

## doc-keeper

### Ruolo

Mantiene la documentazione del progetto consumer (README, doc API, CHANGELOG, blocchi di contesto gestiti) allineata alle modifiche verificate, entro i confini della doc map `## Docs` di `devflow/config.md` (ADR 0035). Modalità: `sync`/`managed` (scrive), `quick` (solo link a path/simboli rotti), `audit` read-only per `devflow.docs`.

### Vincoli

- `tools: Read, Grep, Glob, Edit, Write, Bash`, `sonnet` (`haiku` su `quick` / solo status), effort medium, `maxTurns: 25`.
- Scrive solo i doc autorizzati nel packet come `Mode: sync` o `Mode: managed` (per `managed` solo dentro i blocchi `<!-- devflow-managed:... -->`); i target `propose` e le esigenze fuori mappa vanno in `devflow/features/[NNN]_[name]/docs-proposals.md`.
- Mai ADR (`devflow/adr/`), `ARCHITECTURE.md` (`propose`, di `devflow.ship`), `plan.md`, `task.md`, `.devflow-state.json`.
- Bash solo read-only (`git diff|log|show|status`, `grep`, `ls`, `docs-packet.sh`); mai format/lint/analyze/build/test.

### Input

`.devflow-docs-packet.md` (generato da `scripts/docs-packet.sh`) oppure, in `audit`, i soli doc segnalati e i finding di `docs-drift.sh`. Ogni frase aggiunta deve risalire a una riga del diff, a un AC o a una decisione (`path:line`); niente ritocchi a sezioni non toccate.

### Output

```text
DOCS: ok | nothing-to-do | proposals-only · updated: <n> · proposed: <n>
UPDATED:
- <doc> §<section> — <change> (<path:line>)   (o "none")
PROPOSED:
- <target>: <proposal> (<source>)   (o "none")
```

### Chi lo lancia

- `devflow-implement` Step 7c (anche in delta dentro `implement --fix`), prima di `devflow.test` così gli stamp restano allineati; in run mode è il nodo di chiusura del nodo `implement` nell'orchestratore.
- `devflow-docs` Step 3 (`audit`, read-only sui doc segnalati) e Step 6 (`sync` su `doc/NNN_docs-sync`).

---

## test-author

### Ruolo

Scrive test di accettazione, unit, integration, API ed E2E **solo dalla specifica** (`.devflow-test-brief.md`), senza leggere i corpi dell'implementazione (ADR 0034): i test colgono così i fraintendimenti dell'implementazione invece di rispecchiarla.

### Modalità prove (ADR 0044)

Dispatch da `devflow-ship` Step 3c con i finding di correttezza confermati in `<findings>`: per ognuno scrive un test black-box dall'input e dal risultato atteso del finding tramite l'API pubblica (il barrier resta: l'unico testo di implementazione usato è la riga citata), lo esegue tra `red on` e `red off`, tiene il test se fallisce sull'asserzione (`PROVEN`) e lo cancella altrimenti (`UNPROVEN`). Output `PROVE: <n> proven · <m> unproven`.

### Vincoli

- `tools: Read, Grep, Glob, Edit, Write, Bash`, `sonnet` (`thorough` → `opus`, subset unit `light` → `haiku`), effort medium, `maxTurns: 35`.
- **Barriera informativa:** legge solo il brief, `task.md`, `## Test plan` di `plan.md`, i file contratto di Slice 1 elencati nel brief, constitution, sezione helper di `devflow/context/registry.md`, `adapters/<stack>/steps/test.md` e i test/fixture esistenti; mai i sorgenti non-contratto della File List.
- Scrive solo test, fixture e page object nelle location di test (`*.test.*`, `*.spec.*`, `*_test.*`, `test/**`, `tests/**`, `e2e/**`, `integration_test/**`, `.maestro/**`).
- Bash solo `verify-stamp.sh` (`test[:<scope>]`, `e2e[:<scope>]`) e ispezione read-only delle directory di test. I path scritti vengono registrati in `.test-owned`: `pre-scope-guard.sh` ne nega la modifica durante `implement --fix` in run mode.

### Input

`.devflow-test-brief.md` (`scripts/test-brief.sh`): AC attivi (`[e2e]`/`[api]`/`[unit]`), righe di `## Test plan`, firme pubbliche di Slice 1, contratti dei selettori UI (`data-testid`, `Key`, ruoli accessibili), comandi di test. Profondità per profilo: `quick` happy + 1 regressione per AC; `standard` happy + ≥ 1 error path + ≥ 1 smoke E2E; `thorough` edge case + 1 smoke E2E per UC.

### Output

```text
TESTS: ok | failed | blocked · written: <n> · e2e: <n>
FILES:
- <test path> :: <AC IDs>
DISPUTES:
- <test path :: AC-ID> — <atteso dall'AC vs fallimento osservato | none>
```

Le `DISPUTES` (codice apparentemente sbagliato rispetto all'AC) vanno all'arbitrato dell'orchestratore / `finding-validator` in modalità `test`, max 2 round per test; esiti `code`, `test`, `spec` loggati in `.devflow-metrics/tests.jsonl`.

### Chi lo lancia

- `devflow-test` (interattivo) prima dell'esecuzione della suite; in `devflow.run`/`devflow.auto` dall'orchestratore tra `test-brief.sh` e `test-brief.sh register`, prima dello step-runner di `devflow-test` (che poi esegue `test-brief.sh audit`).
- `devflow-hotfix` Step 2.2 per il test di regressione AC-2.
- Host senza subagent: test scritti inline dal brief, con `Mode: single context — test author not separated` in `verification.md`.

---

## step-runner

### Ruolo

Esegue **uno step** della pipeline (o un gruppo di step separati da `→`, es. `implement --fix → test --changed` nel fix loop di ship) in un contesto proprio per conto di un orchestratore, e restituisce un risultato breve. L'orchestratore possiede la sequenza; lo step-runner possiede solo le skill nominate nel prompt.

### Vincoli

- Accesso completo ai tool per il lavoro dello step (nessun `tools` nel frontmatter); `model: sonnet` di default, sovrascrivibile per chiamata dalla Decision Table di `model-selection.md`.
- Non lancia subagent e non esegue skill non nominate, anche se una skill dice di instradare alla successiva.
- Non fa domande: run mode armato (`.devflow-run.json`); ambiguità → default difendibile + voce in `## Decision flags` (`references/run-mode.md`).
- Si orienta in un solo turno: il file della skill e quelli del suo primo step si leggono in parallelo nello stesso messaggio (`references/token-economy.md` → Independent calls in one turn).
- Check (format, lint, analyze, codegen, test, e2e, build) solo via `scripts/verify-stamp.sh run|check|show`; l'hook pre-bash nega i comandi di check diretti mentre la run è armata.

### Input

Prompt dell'orchestratore, nel formato di `run-mode.md` → *Step dispatch*: `Skills: <path assoluto SKILL.md> [args] [→ <path successivo> [args]] · Feature: <NNN_name | "none yet"> · Orchestrator: <devflow.run | devflow.auto | devflow.ship fix loop>[ · Handoff: <path handoff.md>][ · Playbook: <≤3 righe da playbook.sh query>]`.

### Workflow

1. Se c'è `Handoff:` lo legge per primo (`## Read first`, `## Carry forward`, `## Dead ends`) e lo marca consumato (`devflow-state.sh handoff consume <NNN> --via step`); applica le righe `Playbook:` (citando `[playbook:AP-NNN]`); poi legge la prima skill e ne esegue il workflow con le clausole di run mode attive.
2. Scrive ogni confine di stato (`devflow-state.sh set …`) e l'handoff di uscita per lo step successivo (`handoff write … --reason planned-boundary`).
3. Si ferma alla fine dello step di notify; nel gruppo passa alla skill successiva solo se la precedente ha raggiunto lo status di uscita, riusando quanto già letto.
4. Se `devflow-task` termina con feature `none yet` → `devflow-state.sh resolve` e poi `devflow-state.sh run feature <NNN_name>`.

### Output

```text
RESULT: <ok | stopped | failed | human> · status: <plan.md Status> · feature: <NNN_name> · <motivo>
[Action required: <decisione umana> — solo con human]
REPORT:
<blocco notify di ogni skill eseguita, max 25 righe per skill>
```

L'orchestratore verifica `ok` con `devflow-state.sh status`; senza riga `RESULT:` (troncamento, max turns) accetta il risultato solo se `plan.md` ha raggiunto lo status atteso e non ridispaccia mai automaticamente lo stesso step.

### Chi lo lancia

| Orchestratore | Gruppi |
| --- | --- |
| `devflow-auto` Step 1 | `task` · `plan` · (`beautify` solo con `--beautify`) · `test` (esecuzione suite + Step 6b) — uno ciascuno |
| `devflow-run` Step 1 | `beautify` (saltato su `quick`) · `test` (esecuzione suite + Step 6b) |
| `devflow-ship` Step 4b (run mode) | `implement --fix → test --changed` |

---

## Reference che governano il dispatch

### `references/model-selection.md`

- **Il contesto principale usa il modello della sessione.** Un `model:` su una skill core provocherebbe un cambio di modello e quindi un cache miss totale; le skill impostano solo `effort` (`validate-skills.sh --strict` rifiuta `model:` sulle skill core).
- **Un modello diverso = un subagent:** revisori di ship, agenti di pipeline e spec, e lo step-runner di `devflow.run`/`devflow.auto` e del fix loop di `devflow-ship` Step 4b. Solo alias (`opus`, `sonnet`, `haiku`, `fable`), mai ID completi.
- **Decision Table** (colonna `devflow.run`/`devflow.auto`): step-runner `sonnet` per task, plan (complessità ancora ignota), beautify e test; `devflow-implement` nel contesto dell'orchestratore (slice via `slice-implementer` per tier `[route:]` + `doc-keeper`; il `--fix` dello Step 4b in uno step-runner `sonnet`); `test-author` dispatchato dall'orchestratore (`sonnet`, `thorough` → `opus`, `light` → `haiku`); `devflow-ship` e `devflow-pr` restano nel contesto dell'orchestratore.
- **Revisori di ship:** `code-reviewer`/`security-auditor` `sonnet` high (per-call `opus` su `thorough`); `finding-validator` `sonnet` medium; le lenti `silent-failure-hunter` e `test-analyzer` (solo `thorough`) `sonnet` medium. Il risparmio sulla review sta nel roster, non nel modello: `review-packet.sh --precheck` ferma un diff vuoto, salta un tree già shipped e manda un diff di sola documentazione al solo `code-reviewer`, sempre su `sonnet` (haiku per i revisori di ship resta un anti-pattern); `pr-risk-assessor` scende a `haiku` solo per PR di soli docs/test. Mai sotto `sonnet` (`pre-model-switch.sh` lo blocca).
- **Agenti di pipeline e spec** (dalla skill in interattivo o dall'orchestratore di `devflow.run`/`devflow.auto`): `brainstormer` high, `task-reviewer` medium, `plan-reviewer` high (`opus` su `thorough`, blueprint sempre `opus`), `slice-implementer` medium (tier `[route:]`), `doc-keeper` medium (`haiku` su `quick`), `test-author` medium (`opus` su `thorough`, `haiku` su `light`), `pr-risk-assessor` medium (`haiku` su PR solo `docs`/`tests`).
- **Tier di routing per slice** `[route: light | mid | strong]` → `haiku` / `sonnet` / `opus` quando la slice gira in un subagent; `light` richiede brief in 4 parti + comando di test esatto, verificato da `check-plan.sh` (violazione, oppure `--fix` che promuove la voce a `mid`). Auto-escalation di un tier dopo l'esaurimento dei retry di Level 1 (`escalation-ladder.md`).
- **Antigravity:** il build rimuove `effort`/`maxTurns`/`experimental`, traduce i tier e imposta `mainAgent: false` sugli agenti interni e `mainAgent: true` sui revisori di ship `code-reviewer` e `security-auditor` (documentato in `model-selection.md`); `invoke_subagent` può passare `Model: 'pro'` o `'flash_lite'`.

### `references/token-economy.md`

- **Index-first exploration:** se c'è un MCP di indice del codice (`code-review-graph` o altro), una query semantica **prima** di qualsiasi grep/Read, fidandosi del risultato senza rileggere; routing specifico per `code-review-graph` (`get_minimal_context_tool`, `query_graph_tool`, `get_impact_radius_tool`, `detect_changes_tool` + `get_review_context_tool`).
- **Delegated exploration:** senza un MCP di indice del codice, più di un paio di ricerche strutturali (prior art, chiamanti, cascade, letture di una chiave di config) vanno a un solo subagent read-only (`Explore` su Claude Code, `invoke_subagent` con `flash_lite` su Antigravity) che restituisce una mappa compatta `path:line — simbolo — perché conta` di al massimo 60 righe; il contesto principale apre solo le righe che la mappa nomina. Lo usano `devflow.plan` (esplorazione dello Step 4) e `devflow.task` (`evidence-resolved`).
- **Independent calls in one turn:** letture e grep indipendenti partono insieme nello stesso messaggio (orientamento dello step, file della Traceability, citazioni da verificare); si concatenano solo quando una chiamata dipende dal risultato della precedente, e mai una scrittura o un check con ciò da cui dipendono.
- **Derive, don't dump:** comandi raggruppati e filtrati alla fonte, risposta derivata invece dell'output grezzo, solo delta nei re-run; le regole di evidenza (riga di risultato di `verify-stamp.sh`) prevalgono.
- "Caveman-compress" nei Core Principles degli agenti = regole di `adapters/common/skills/common-caveman/SKILL.md`. `devflow-ship` passa esplicitamente le regole di output di questo file ai revisori.
