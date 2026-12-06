# Orchestratori e recovery

Questo documento descrive gli skill che **concatenano** altri step della pipeline (orchestratori) e quelli che **riparano o rientrano** in una pipeline interrotta o difettosa:

> **Aggiornamento v3.1.0 (Fase 4 — block 4.7):** in `devflow.run` e `devflow.auto` l'orchestratore esegue nel proprio contesto le wave di `devflow.implement` (`slice-implementer` + chiusura `doc-keeper`) e il dispatch di `test-author` prima dello `step-runner` di `devflow.test`; ogni `step-runner` riceve/consuma `Handoff:` quando presente e l'orchestratore aggiorna un handoff di recovery `planned-boundary` dopo ogni nodo completato. `devflow.hotfix` delega il test di regressione a `test-author`; `devflow.backprop` cattura voci `candidate` per `devflow/playbook.md`.
>
> **Aggiornamento v3.2.0 (Fase 5 — 5.2, 5.6):** l'orchestratore di `devflow.implement` passa allo scheduling a coda DAG per disponibilità (`.ready_slices` da `devflow-state.sh waves --json`, fallback `scheduling: wave` in `## Parallelism`), sbloccando ogni slice dipendente al completamento dei soli `deps:` diretti, ed estrae `Playbook:` per singola slice / `step-runner`.

| Skill | Ruolo | Invocabile dal modello? |
| --- | --- | --- |
| `devflow.run` | Esegue in modalità non presidiata la pipeline centrale `implement → beautify → test` (opzionalmente fino a `ship`) per un piano approvato | No (`disable-model-invocation: true`) |
| `devflow.auto` | Consegna autonoma end-to-end: da idea grezza a PR aperta (`task → plan → implement → [beautify] → test → ship → pr`) | No (`disable-model-invocation: true`) |
| `devflow.hotfix` | Fast-track per bugfix critici: spec compatte, test di regressione rosso→verde, fix minimo, verifica, PR | No (`disable-model-invocation: true`) |
| `devflow.resume` | Rientro in una sessione interrotta/bloccata: cross-check stato, resync cache, sblocco, re-entry | Sì (con `disallowed-tools: Write, Edit, NotebookEdit`) |
| `devflow.backprop` | Riporta un bug sfuggito nella spec: AC → classe di gap → AC rinforzato + test di regressione + instinct | Sì |

Fonti: `templates/devflow/skills/devflow-{run,auto,hotfix,resume,backprop}/SKILL.md` e `references/`, `templates/devflow/references/{run-mode,state-machine,escalation-ladder,complexity-scoring,model-selection}.md`, `templates/devflow/agents/step-runner.md`, `templates/devflow/scripts/devflow-state.sh`.

---

## Concetti condivisi: run mode

### Run marker `.devflow-run.json`

La **presenza** del file nella root del progetto attiva la *run mode*; in assenza valgono le regole interattive, qualunque cosa l'utente abbia detto prima. Schema (`state-machine.md` → **Run marker**, generato da `devflow-state.sh run arm`):

```json
{
  "active": true,
  "feature": "003_user-profile",
  "from": "task",
  "until": "pr",
  "orchestrator": "devflow.auto",
  "started_at": "2026-07-17T10:00:00Z",
  "ship_grader_iterations": 2,
  "ship_grader_iteration_count": 0
}
```

| Sottocomando `devflow-state.sh run …` | Effetto | Exit code rilevanti |
| --- | --- | --- |
| `arm --orchestrator devflow.run\|devflow.auto --from X --until Y [--feature F] [--iterations N]` | crea il marker (`ship_grader_iterations` default 2), aggiunge il file a `.gitignore` | 2 = marker stale già presente; 1 = argomenti mancanti o `jq` assente |
| `feature <NNN_name>` | imposta `feature` (usato da `devflow.auto` dopo il task step) | 1 = nessun marker |
| `bump` | incrementa `ship_grader_iteration_count` (fix loop di ship) | 3 = cap raggiunto |
| `status` | stampa `run: <orch> <from> → <until> · feature · grader n/cap` | 2 = marker corrotto |
| `disarm` | `rm -f .devflow-run.json` | — |

Ciclo di vita del marker:

```mermaid
flowchart TD
    A["Nessun marker<br/>(regole interattive)"] -- "Step 0 orchestratore<br/>run arm" --> B["Marker armato"]
    B -- "devflow.auto: run feature NNN_name<br/>(dopo devflow-task)" --> B
    B -- "ship Step 4b: run bump" --> B
    B -- "qualsiasi uscita: complete, contract fail,<br/>major discrepancy, handoff - run disarm" --> A
    B -- "sessione morta senza disarm" --> C["Marker stale"]
    C -- "devflow.resume: continua interattivo" --> A
    C -- "devflow.resume: ri-arma orchestratore" --> B
    C -- "run arm su marker stale" --> D["exit 2: chiedere all'utente<br/>disarm o devflow.resume"]
```

### Autonomy policy (`run-mode.md`)

| Azione | `run` | `auto` |
| --- | --- | --- |
| Scrivere/modificare file nello scope della File List di `plan.md` | ✅ | ✅ |
| Scrivere `task.md` / `plan.md` (step task, clarify, plan) | — | ✅ |
| Comandi adapter format/analyze/codegen/test | ✅ | ✅ |
| `plan.md` Status, `[done]`, `## Deviations`, `## Decision flags`; `.checkpoint.json`; state | ✅ | ✅ |
| `**Lessons:**` + ≤3 instinct `auto:<feature>` (`confidence: 0.5`) in ship Step 5 | `--until ship` | ✅ |
| Switch/creazione branch feature | ✅ | ✅ |
| Beautify solo miglioramenti **certi** (opinabili → flag) | ✅ | ✅ |
| Ship fan-out + fix loop solo-Required (bounded) | `--until ship` | ✅ |
| `git commit` / `push` / apertura PR — solo via `devflow-pr` | ❌ | ✅ |
| Modificare `devflow/config.md`, config CI/tooling | ❌ | ❌ |
| Installare dipendenze fuori piano; cancellare file fuori scope | ❌ | ❌ |

### Decision flags

Dove uno step si fermerebbe (ambiguità, conflitto con codice/registry, miglioramento opinabile, domanda aperta) si sceglie il default più difendibile e si aggiunge una voce in `plan.md`:

```markdown
## Decision flags

- **F1** — decision: [chosen]; alternatives: [rejected options]; rationale: [why defensible]; files: `path/a`, `path/b`
```

Precedenza: repo precedent > `devflow/context/constitution.md` > convenzione adapter (per `devflow.task`: repo precedent > `devflow/context/product.md` > lettura conservativa → `## Assumptions & Risks`). Nessun precedente per comportamento di prodotto → comportamento più conservativo (fail closed / no-op) + flag. I flag emergono in `devflow.ship` (**Open Decision Flags**) e nel body della PR.

### Discrepancy classes

| Major — hard stop (entrambi gli orchestratori) | Minor — flag + continua |
| --- | --- |
| Constitution Gate Critical/Required (`devflow-plan` Step 0b) | Ambiguità / comportamento non specificato |
| `devflow-plan` Step 5b consistency check Critical | Step 5b Required / Nit (`auto`: waiver flag) |
| `escalation-ladder.md` Level 4 (in run mode → Level 5) e Level 5 block | Proposta opinabile di beautify |
| `devflow.ship` Critical confermato o finding `Rework: plan \| spec` (budget: 1 rework `plan`/feature; il 2° → `set plan blocked`) | Ship Required (target `implement`) al cap del loop — `run`: report; `auto`: exceptions flag → PR body |
| Input contract di uno step fallito | Mismatch idea vs codebase → `## Deviations` + flag |
| App monorepo mancante; idea brainstorm-scale (`auto`) | |

### Profili di complessità

`plan.md` porta `**Complexity:** N (quick|standard|thorough)` (`complexity-scoring.md`: 0–6 `quick`, 7–13 `standard`, 14–20 `thorough`; floor `standard` per auth/pagamenti/security/migrazioni/input utente; tag mancante = `standard`). Effetti sugli orchestratori:

- `devflow.run`: profilo `quick` → beautify **saltato** (⏭), test segue implement.
- `model-selection.md` → Decision Table (colonna run/auto): step-runner `sonnet`; `devflow-plan` e `devflow-implement` su `thorough` → `opus`; gruppo `task → plan` di `devflow.auto` sempre `sonnet` (complessità ancora ignota).
- `devflow.hotfix` scrive sempre `**Complexity:** N (quick)`.
- Ship: `security-auditor` solo su `standard`/`thorough`.

### Step dispatch e agente `step-runner`

| Orchestratore | Dispatch (un step-runner per voce) |
| --- | --- |
| `devflow.auto` | `task → plan` · `implement` · (`beautify`, solo con `--beautify`) · `test` |
| `devflow.run` | `implement` · `beautify` · `test` |
| `devflow.ship` Step 4b fix loop | `implement --fix → test --changed` |

- Prompt del dispatch: `Skills: <path assoluto SKILL.md> [<args>] [→ <next path> [<args>]] · Feature: <NNN_name | "none yet"> · Orchestrator: <...>`.
- Claude Code: Agent `subagent_type: "devflow:step-runner"` con `model` per-call; Antigravity: `invoke_subagent` subagent `step-runner`, `Workspace: 'inherit'`, tier (`haiku` → `flash_lite`, `sonnet` → `inherit`, `opus` → `pro`).
- **Restano nel contesto dell'orchestratore:** `devflow.ship` (perché dispatcha i reviewer e i subagent non possono dispatchare subagent) e `devflow.pr`.
- Host senza subagent → step inline, in ordine, report con `Mode: single context`.
- Lo step-runner: mai domande all'utente, mai dispatch di subagent, mai skill non nominate; check solo via `verify-stamp.sh` (i comandi raw sono negati da `hooks/pre-bash-stamp-guard.sh`); scrive ogni status boundary via `devflow-state.sh set`; output finale:

```text
RESULT: <ok | stopped | failed | human> · status: <plan.md Status> · feature: <NNN_name> · <reason>
[Action required: <...>]
REPORT:
<notify block di ogni skill, max 25 righe per skill>
```

Gestione del risultato da parte dell'orchestratore:

```mermaid
flowchart TD
    R{"RESULT del step-runner"}
    R -- "ok" --> R1{"devflow-state.sh status:<br/>plan.md ha lo status di uscita atteso?"}
    R1 -- "sì" --> NX["Prossimo step"]
    R1 -- "no" --> ST
    R -- "human" --> HU["Stop + disarm<br/>surface Action required<br/>(decisione pendente, non failure)"]
    R -- "stopped / failed" --> ST["Stop + disarm<br/>REPORT nel report finale"]
    R -- "nessuna riga RESULT<br/>(troncato, max-turns, crash)" --> R2{"devflow-state.sh status:<br/>exit status raggiunto?"}
    R2 -- "sì" --> NX
    R2 -- "no" --> ST2["Trattato come stopped<br/>MAI redispatch automatico"]
```

---

## devflow.run

### Scopo, trigger, quando non usarlo

- **Scopo:** autonomia opt-in e gated. Esegue la pipeline centrale (implement → beautify → test) come un'unica sessione concatenata non presidiata, poi si ferma con un report consolidato. I gate a monte (approvazione task/plan) e a valle (verdetti ship, PR) restano umani.
- **Trigger:** `/devflow.run [--from implement|beautify|test] [--until beautify|test|ship]`, o richiesta di eseguire la pipeline centrale senza pause.
- **Quando NON usarlo:**
  - `task.md` / `plan.md` non ancora approvati → `devflow.task` / `devflow.plan`;
  - prima feature su stack poco familiare o piano a bassa confidenza → step interattivi;
  - l'utente vuole rivedere ogni proposta di beautify → `devflow.implement` interattivo;
  - run interrotto, stato bloccato o corrotto → `devflow.resume`;
  - Status di `plan.md` già oltre `--until` → `devflow.status`.

### Input contract

- Argomenti: default `--from implement --until test`; `--from` ∈ `implement|beautify|test`; `--until` ∈ `beautify|test|ship`.
- Feature risolta: argomento `NNN_name` esplicito, altrimenti `devflow-state.sh resolve` (exit 1 → chiedere).
- `task.md` + `plan.md` esistono in `devflow/features/[NNN]_[feature-name]/`.
- `plan.md` **Status** compatibile con `--from`: `implement` → `ready`; `beautify` → `implemented`; `test` → `beautified` o `implemented`.
- Nessun `.devflow-run.json` attivo (stale → conferma cancellazione o `devflow.resume`).
- Qualsiasi check fallisce → stop, run mode **non** armata.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: riporta check, non arma"]
    IC -- "sì" --> S0["Step 0 - Parse argomenti + default<br/>mostra run plan + policy"]
    S0 --> S0C{"Utente conferma?<br/>(yes / no)"}
    S0C -- "no" --> X1["Fine, nessun marker"]
    S0C -- "sì" --> ARM["run arm --orchestrator devflow.run<br/>--from --until --feature"]
    ARM --> ARMC{"exit 2?<br/>(marker stale)"}
    ARMC -- "sì" --> ARMQ["Chiede: run disarm o devflow.resume"]
    ARMC -- "no" --> L1
    L1["Step 1 - Chain da --from a --until"] --> I1{"implement nello span?"}
    I1 -- "sì" --> IMP["step-runner: devflow-implement"]
    I1 -- "no" --> B1
    IMP --> CHK1{"RESULT ok + status atteso?"}
    CHK1 -- "no" --> S3
    CHK1 -- "sì" --> B1
    B1{"beautify nello span?"}
    B1 -- "no" --> T1
    B1 -- "sì" --> BQ{"Profilo quick?"}
    BQ -- "sì" --> BSK["beautify saltato (⏭)"] --> T1
    BQ -- "no" --> BEA["step-runner: devflow-beautify<br/>(solo certi, opinabili → flag)"]
    BEA --> CHK2{"RESULT ok + status atteso?"}
    CHK2 -- "no" --> S3
    CHK2 -- "sì" --> T1
    T1{"test nello span?"}
    T1 -- "no" --> S3
    T1 -- "sì" --> TST["step-runner: devflow-test<br/>(incl. Step 6b goal-backward)"]
    TST --> CHK3{"RESULT ok + status atteso?"}
    CHK3 -- "no" --> S3
    CHK3 -- "sì" --> U1{"--until ship?"}
    U1 -- "no" --> S3
    U1 -- "sì" --> SHP["devflow-ship nel contesto orchestratore<br/>(fan-out + sintesi, MAI Step 5 → pr)"]
    SHP --> S3
    S3["Step 3 - run disarm (ogni uscita)<br/>devflow-state.sh report<br/>report consolidato"] --> NXT["Next umano: devflow.ship<br/>(o devflow.pr se ship passato)"]
```

**Step 2 — Decision flags** non è un passo sequenziale ma una regola valida per tutto lo Step 1: mai bloccarsi su ambiguità mentre armati; discrepanze major → stop.

Regole di chain (Step 1):

- Tra gli step nessun prompt all'utente; nel contesto entrano solo `RESULT:` e `REPORT:`.
- `RESULT: human` → stop, disarm, `Action required:` come decisione richiesta.
- Input contract di uno step fallisce → stop (Step 3), mai forzare.
- Fallimenti interni → `escalation-ladder.md`; Level 5 → stop con stuck-report.
- Pressione di contesto → handoff (`state-machine.md` → **Handoff file**), stop, l'utente riavvia + `devflow.resume`.

Report finale:

```text
🤖 devflow.run [complete | paused for human decision | stopped]: [from] → [last step executed]

Steps:         implement [✅/⏭/❌/⏸] · beautify [✅/⏭/❌/⏸] · test [✅/⏭/❌/⏸] [· ship [✅/❌/⏸]]
[report lines, as printed]
Pending:       [N] beautify proposals not applied (listed as flags)
...
Next (human): devflow.ship — reviews code AND open flags
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/features/[NNN]_[feature-name]/task.md`, `plan.md` | letti | input contract |
| `@devflow/references/adapter-resolution.md`, `@devflow/adapters/<adapter>/ADAPTER.md` | letti | input / 1 |
| `@devflow/references/run-mode.md`, `state-machine.md`, `escalation-ladder.md` | letti | 0–3 |
| `.devflow-run.json` | **scritto** (arm) / **cancellato** (disarm) | 0 / 3 |
| `.gitignore` | append di `.devflow-run.json` (da `run arm`) | 0 |
| `plan.md` → `## Decision flags` | **scritto** | 1–2 |
| `devflow/features/[NNN]_[name]/handoff.md` | scritto in caso di pressione di contesto | 1 |
| `plan.md`, `verification.md`, stamp di `verify-stamp.sh` | letti da `devflow-state.sh report` | 3 |
| Tutti i file scritti da implement/beautify/test/ship | via step-runner | 1 |

### Transizioni di stato

Indirette, eseguite dagli step concatenati via `devflow-state.sh set plan …`: `ready → implementing → implemented → [beautified] → tested [→ shipped]`. L'orchestratore verifica gli status con `devflow-state.sh status`; non scrive status direttamente.

### Agenti, script, skill

- **Agenti:** `step-runner` (implement, beautify, test — uno ciascuno); con `--until ship`, i reviewer di ship (`code-reviewer`, `security-auditor`, `finding-validator`) dispatchati da ship nel contesto dell'orchestratore.
- **Script:** `devflow-state.sh resolve | run arm | run disarm | status | report`.
- **Skill eseguite:** `devflow-implement`, `devflow-beautify`, `devflow-test`, `devflow-ship` (con `--until ship`).
- **Next step:** `devflow.ship` (umano) o `devflow.pr` se `--until ship` passato. Correlato: `devflow-resume`.

### references/*.md caricati

`skills/devflow-run/references/anti-patterns.md` (condizionale); globali `run-mode.md`, `state-machine.md`, `escalation-ladder.md`, `adapter-resolution.md`.

---

## devflow.auto

### Scopo, trigger, quando non usarlo

- **Scopo:** consegna autonoma end-to-end da idea grezza a PR aperta. Stesso contratto di `devflow.run` (colonna `auto` di `run-mode.md`) esteso a monte (task, plan) e a valle (ship → pr). Si ferma solo su discrepanze major; le minor diventano decision flag nel body della PR.
- **Trigger:** `/devflow.auto <idea> [--app <name>] [--beautify]`.
  - `--app` richiesto solo in monorepo (`## Apps` in `devflow/config.md`).
  - `--beautify` aggiunge lo step beautify (solo miglioramenti certi) tra implement e test — off di default.
- **Quando NON usarlo:**
  - l'idea corrisponde a una feature esistente/pianificata con `task.md` → `devflow.plan` o `devflow.run`;
  - idea brainstorm-scale → `devflow-task` Step 3 la respinge; auto non va avanti con default;
  - l'utente vuole review step-by-step → comandi singoli;
  - run interrotto/bloccato/corrotto → `devflow.resume`.

### Input contract

Tutto raccolto **prima** di armare (nessun prompt dopo lo Step 0):

- Testo dell'idea (o contesto allegato) in `$ARGUMENTS` — vuoto → chiedere.
- Nessun `.devflow-run.json` attivo — stale → chiedere: `run disarm` o `devflow.resume`.
- Monorepo → `--app` valido, o chiederlo ora (mai indovinato dopo).

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?<br/>(idea, no marker, --app in monorepo)"}
    IC -- "no" --> X0["STOP: riporta, non arma"]
    IC -- "sì" --> S0["Step 0 - run arm --orchestrator devflow.auto<br/>--from task --until pr (feature null, cap 2)<br/>NESSUNA conferma"]
    S0 --> S0C{"exit 2?"}
    S0C -- "sì" --> X1["STOP, chiede all'utente"]
    S0C -- "no" --> AN["Annuncio: task → plan → implement →<br/>[beautify →] test → ship → pr"]
    AN --> G1["Step 1.1 - step-runner gruppo task → plan<br/>(Feature: none yet, model sonnet)"]
    G1 --> G1R{"RESULT ok?<br/>(Constitution Gate, Step 5b Critical → stop)"}
    G1R -- "no" --> S2
    G1R -- "sì" --> FEAT["feature = campo feature: del RESULT"]
    FEAT --> IMP["Step 1.2 - step-runner implement"]
    IMP --> C1{"ok?"}
    C1 -- "no" --> S2
    C1 -- "sì" --> BZ{"--beautify?"}
    BZ -- "sì" --> BEA["step-runner beautify"] --> C2{"ok?"}
    C2 -- "no" --> S2
    C2 -- "sì" --> TST
    BZ -- "no" --> TST["step-runner test (incl. Step 6b)"]
    TST --> C3{"ok?"}
    C3 -- "no" --> S2
    C3 -- "sì" --> SHP["devflow-ship nel contesto orchestratore"]
    SHP --> SG{"Gate ship"}
    SG -- "Critical o Rework plan/spec" --> S2
    SG -- "Required" --> FL["Step 4b fix loop: run bump +<br/>step-runner implement --fix → test --changed"]
    FL --> FLC{"exit 3 (cap)?"}
    FLC -- "no" --> SHP
    FLC -- "sì" --> EXC["Required residui → Decision flags<br/>(documented exceptions)"] --> PR
    SG -- "passato" --> PR["Step 1.3 - ship Step 5 esegue devflow-pr<br/>body: Autonomous Decisions & Discrepancies<br/>pr-opened + task done + commit/push status"]
    PR --> S2
    S2["Step 2 - Tree pulito? altrimenti commit<br/>'chore: update task and plan status to pr-opened' + push"] --> DIS["run disarm (ogni uscita)<br/>devflow-state.sh report (se task.md scritto)"]
    DIS --> REP["Report: complete / paused for human decision / stopped"]
```

### Sequence diagram end-to-end

```mermaid
sequenceDiagram
    autonumber
    actor U as Utente
    participant A as devflow.auto (orchestratore)
    participant SS as devflow-state.sh
    participant SR as step-runner (subagent)
    participant SH as devflow-ship (contesto orchestratore)
    participant RV as code-reviewer / security-auditor / finding-validator
    participant PR as devflow-pr
    participant GH as git / GitHub

    U->>A: /devflow.auto idea [--app] [--beautify]
    A->>A: verifica input contract (idea, marker, app)
    A->>SS: run arm --orchestrator devflow.auto --from task --until pr
    SS-->>A: run armed (feature null)
    A-->>U: annuncio pipeline unattended

    A->>SR: Skills: devflow-task (idea, --app) → devflow-plan · Feature: none yet
    SR->>SR: devflow-task: task.md, branch, product.md
    SR->>SS: resolve + run feature NNN_name
    SR->>SR: devflow-plan: Step 0b Constitution Gate, plan.md, Step 5b
    SR->>SS: set plan ready
    SR-->>A: RESULT ok · status ready · feature NNN_name

    A->>SR: Skills: devflow-implement · Feature NNN_name
    SR->>SS: set plan implementing / mark-done / set plan implemented
    SR-->>A: RESULT ok · status implemented

    opt --beautify
        A->>SR: Skills: devflow-beautify
        SR->>SS: set plan beautified
        SR-->>A: RESULT ok · status beautified
    end

    A->>SR: Skills: devflow-test
    SR->>SS: set plan tested (verification.md zero FAIL, Tree)
    SR-->>A: RESULT ok · status tested
    A->>SS: status (conferma exit status)

    A->>SH: esegue devflow-ship
    SH->>RV: fan-out parallelo
    RV-->>SH: findings
    alt Critical o Rework plan/spec
        SH-->>A: major discrepancy
        A->>SS: run disarm
        A-->>U: stopped at ship + azione richiesta
    else Required (no Critical)
        loop finché run bump non ritorna exit 3
            SH->>SS: run bump
            SH->>SR: implement --fix → test --changed
            SR-->>SH: RESULT
            SH->>RV: nuova review
        end
        SH->>SH: Required residui → Decision flags
    end
    SH->>SS: set plan shipped (Shipped tree)
    SH->>PR: Step 5 esegue devflow-pr
    PR->>GH: commit, push, gh pr create (body con decision flags)
    PR->>SS: set plan pr-opened, set task done
    PR->>GH: commit + push status finali
    A->>GH: Step 2 verifica tree pulito (eventuale commit/push)
    A->>SS: run disarm
    A->>SS: report
    A-->>U: complete: idea → PR opened (URL)
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/config.md` | letto (monorepo `--app`) | input contract |
| `@devflow/references/run-mode.md`, `state-machine.md`, `escalation-ladder.md`, `adapter-resolution.md` | letti | 0–2 |
| `.devflow-run.json` | **scritto** (Step 0), `feature` aggiornato dal step-runner, `ship_grader_iteration_count` da ship; **cancellato** (Step 2) | 0, 1, 2 |
| `.gitignore` | append `.devflow-run.json` | 0 |
| `devflow/features/[NNN]_[name]/task.md`, `plan.md`, `devflow/context/product.md` | scritti dagli step task/plan | 1.1 |
| file della File List, `verification.md`, `.checkpoint.json`, `.devflow-state.json` | scritti dagli step | 1.2 |
| `plan.md` `## Decision flags`, `## Deviations`, `**Lessons:**` | scritti | 1 |
| `.checkpoint.json`, `handoff.md` | cancellati da `devflow-pr` prima dello staging | 1.3 |
| status/pipeline file non committati | commit + push | 2 |

### Transizioni di stato

- `task.md`: creato `draft` → `done` (da `devflow-pr` Step 6).
- `plan.md`: `ready → implementing → implemented → [beautified] → tested → shipped → pr-opened`; nel fix loop di ship `tested|shipped → implementing → implemented → tested`.
- In caso di Level 5 o secondo rework `plan`: `→ blocked`.

### Agenti, script, skill

- **Agenti:** `step-runner` (gruppi `task → plan`, `implement`, `beautify`, `test`, più il gruppo fix loop di ship); `code-reviewer`, `security-auditor`, `finding-validator` via ship. `task-reviewer` e `plan-reviewer` sono "spec agents, interactive only" (`model-selection.md`): non vengono dispatchati dentro uno step-runner.
- **Script:** `devflow-state.sh run arm|feature|bump|disarm`, `status`, `report`, `set`; `verify-stamp.sh` per ogni check.
- **Skill eseguite:** `devflow-task` → `devflow-plan` → `devflow-implement` → (`devflow-beautify`) → `devflow-test` → `devflow-ship` → `devflow-pr`.
- **Output:** PR aperta con sezione `## Autonomous Decisions & Discrepancies` (da `## Decision flags`, `## Deviations`, `## Assumptions & Risks`).

### references/*.md caricati

`skills/devflow-auto/references/anti-patterns.md` (condizionale); globali come sopra.

---

## devflow.hotfix

### Scopo, trigger, quando non usarlo

- **Scopo:** fast path per bug critici e regressioni: `task.md` + `plan.md` compatti, test di regressione rosso → verde, fix minimo, suite completa + `verification.md`, PR. Salta `beautify` e la review di `ship` — il gate è il test di regressione visto fallire e poi passare + la suite verde; la review della PR è quella umana.
- **Trigger:** `/devflow.hotfix <bug-or-issue-description>`, fix urgenti, patch rapide.
- **Quando NON usarlo:**
  - nuova feature o refactor → `devflow.task` / `devflow.auto`;
  - lavoro multi-PR o migrazioni → `devflow.blueprint`;
  - fix che tocca auth, pagamenti o confini di sicurezza → pipeline completa (gate `security-auditor` di ship);
  - già a metà pipeline su una feature → continuare gli step normali.

### Input contract

- Descrizione del bug in `$ARGUMENTS` (vuoto → chiedere).
- `devflow/config.md` presente; monorepo → **App** target nota (chiedere, mai indovinare).
- Working tree senza modifiche non correlate (stash o commit prima).
- Fallisce → stop, nulla toccato.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP, nulla toccato"]
    IC -- "sì" --> S11["Step 1.1 - Diagnosi root cause read-only"]
    S11 --> S12["1.2 NNN = next_feature_number<br/>o max prefisso + 1<br/>dir NNN_hotfix-name"]
    S12 --> S13["1.3 task.md compatto (draft,<br/>Branch fix/..., AC-1 fix, AC-2 regressione)"]
    S13 --> S14["1.4 plan.md compatto (ready,<br/>Complexity N quick, File List 1–3, test prima)"]
    S14 --> S15["1.5 devflow-state.sh branch fix/NNN_hotfix-name"]
    S15 --> S21["Step 2.1 - adapter-resolution,<br/>steps/test.md + implement.md<br/>set plan implementing"]
    S21 --> S22["2.2 Scrive test di regressione e lo esegue"]
    S22 --> S22C{"Fallisce sull'asserzione<br/>per il motivo riportato?"}
    S22C -- "no (passa o fallisce altrove)" --> S11
    S22C -- "sì" --> S23{"2.3 Fix minimo richiede<br/>più di 3 file o design?"}
    S23 -- "sì" --> RT["STOP: route devflow.task"]
    S23 -- "no" --> S24["2.4 Test verde, format + analyze puliti<br/>mark-done, set plan implemented"]
    S24 --> S31["Step 3.1 - Suite completa adapter"]
    S31 --> S31C{"Fallimenti?"}
    S31C -- "sì" --> ESC["escalation-ladder<br/>(max 3 tentativi → blocked)"]
    ESC --> S31
    S31C -- "no" --> S32["3.2 verification.md (AC-1, AC-2, zero FAIL)<br/>set plan tested → set plan shipped"]
    S32 --> S4["Step 4 - Esegue devflow-pr<br/>(base detection, cleanup, commit, push,<br/>pr-opened + task done, commit status)"]
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| codebase | letto (diagnosi) | 1.1 |
| `.devflow-state.json` (`next_feature_number`), `devflow/features/` | letti | 1.2 |
| `@devflow/assets/task-template.md` | letto | 1.3 |
| `devflow/features/[NNN]_hotfix-[name]/task.md` | **scritto** | 1.3 |
| `@devflow/skills/devflow-plan/assets/plan-template.md` | letto | 1.4 |
| `devflow/features/[NNN]_hotfix-[name]/plan.md` | **scritto** | 1.4 |
| `@devflow/references/adapter-resolution.md`, adapter `adapters/<stack>/steps/test.md`, `adapters/<stack>/steps/implement.md` | letti | 2.1 |
| test di regressione, file del fix (1–3) | **scritti** | 2.2–2.3 |
| `@devflow/references/escalation-ladder.md` | letto | 3.1 |
| `@devflow/references/verification-levels.md` | letto | 3.2 |
| `verification.md` | **scritto** | 3.2 |
| `.devflow-state.json` | scritto via `devflow-state.sh` | ogni boundary |
| `.checkpoint.json`, `handoff.md` | cancellati da `devflow-pr` | 4 |

### Transizioni di stato

`ready → implementing → implemented → tested → shipped → pr-opened` (percorso "hotfix fast-track" di `state-machine.md`, senza `beautified`), ognuna con `bash "@devflow/scripts/devflow-state.sh" set plan <status>`; `set plan tested|shipped` viene rifiutato senza `verification.md` valido e `**Tree:**` corrispondente. `task.md`: `draft → done` (da `devflow-pr`). Branch `fix/*` creato da base aggiornato via `devflow-state.sh branch`.

### Agenti, script, skill

- **Agenti:** nessuno (nessuna review di ship).
- **Script:** `devflow-state.sh branch | set | mark-done`.
- **Skill eseguita:** `devflow-pr` (Step 4), mai `gh pr create` a mano.
- Non usa la run mode e non arma `.devflow-run.json`.

### references/*.md caricati

`skills/devflow-hotfix/references/anti-patterns.md` (condizionale); globali `adapter-resolution.md`, `escalation-ladder.md`, `verification-levels.md`.

---

## devflow.resume

### Scopo, trigger, quando non usarlo

- **Scopo:** riprendere una pipeline interrotta o bloccata esattamente dove si è fermata. Unico punto di rientro: ripara anche il drift di stato (`devflow-state.sh sync`) e sblocca i piani `blocked` (reset confermato dall'utente).
- **Trigger:** ritorno dopo restart di sessione, compaction o pausa; step bloccato; stato incoerente; marker run stale.
- **Argomento:** `[optional-feature]`; vuoto → `devflow-state.sh resolve`.
- **Quando NON usarlo:**
  - serve solo uno snapshot → `devflow.status`;
  - nessuna pipeline mai avviata → `devflow.task` o `devflow.setup`;
  - avvio di una nuova feature.

### Input contract

- `devflow/config.md` esiste (adapter noto; monorepo: la App di `plan.md` risolve nella tabella `## Apps`).
- `.devflow-state.json` esiste OPPURE esiste almeno un `devflow/features/*/plan.md`.
- Entrambi assenti → stop: "Nothing to resume. Start with `/devflow.task` (or `/devflow.setup` on a new project)."

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: Nothing to resume"]
    IC -- "sì" --> S1["Step 1 - devflow-state.sh resolve<br/>(exit 1 → chiede)<br/>legge plan.md Status → next_step"]
    S1 --> S1B["Legge .checkpoint.json e handoff.md<br/>(Next action prevale)"]
    S1B --> S1C{".devflow-run.json presente?"}
    S1C -- "sì" --> S1N["Annota marker stale per Step 3<br/>(mai ri-armare in silenzio)"] --> S2
    S1C -- "no" --> S2
    S2["Step 2 - Cross-check plan.md vs state file"] --> S2A{"Status valido, coerente<br/>con i marker, non blocked?"}
    S2A -- "no" --> S2B["Step 2b - Trova step bloccante<br/>(stuck-report → checkpoint step → marker)<br/>sceglie reset da Unblock reset table"]
    S2B --> S2BQ{"Causa risolta?"}
    S2BQ -- "no (si riproduce)" --> X2["STOP: propone devflow.plan<br/>o devflow.backprop"]
    S2BQ -- "sì" --> S2BC{"Utente conferma reset?"}
    S2BC -- "no" --> X3["STOP"]
    S2BC -- "sì" --> S2BF["set plan status --force"] --> S3
    S2A -- "sì" --> S2D{"Cache diversa / mancante /<br/>corrotta, o feature dir assente?"}
    S2D -- "sì" --> S2S["(corrotta: rm .devflow-state.json)<br/>devflow-state.sh sync"] --> S2V
    S2D -- "no" --> S2V
    S2V{"tested ma verification.md<br/>mancante o FAIL?"}
    S2V -- "sì" --> S2VD["Posizione retrocessa a devflow.test"] --> S2R
    S2V -- "no" --> S2R
    S2R["devflow-state.sh drift<br/>(file pianificati cambiati da Verified at)"] --> S3
    S3["Step 3 - Mostra Resume position<br/>(feature, status, progress, checkpoint,<br/>handoff, drift, unblock, marker stale)"] --> S3C{"Utente conferma?<br/>(yes / no / different step)"}
    S3C -- "no" --> X4["Fine"]
    S3C -- "different step" --> S4
    S3C -- "yes" --> S4
    S4{"Step 4 - next_step"}
    S4 -- "implementing" --> S4I["devflow.implement dal primo [pending]<br/>(rispetta deps: degli slice,<br/>nessun pending → chiede findings, --fix)"]
    S4 -- "implemented" --> S4B{"Offre beautify<br/>(quick: default no)"}
    S4B -- "sì" --> S4BY["devflow-beautify"]
    S4B -- "no" --> S4BN["devflow.test"]
    S4 -- "altri" --> S4O["Skill dal suo Step 0"]
    S4I --> CL
    S4BY --> CL
    S4BN --> CL
    S4O --> CL
    CL["Cleanup: rm handoff.md,<br/>rm .devflow-run.json salvo ri-armo<br/>devflow.run / devflow.auto"]
```

### Unblock reset table (`state-machine.md`, usata dallo Step 2b)

| Bloccato durante | Reset `plan.md` Status a | Step di ripresa |
| --- | --- | --- |
| `devflow.implement` | `implementing` (`ready` se nessun `[done]`) | `devflow.implement` |
| beautify | `implemented` | `devflow-beautify` (ri-offerto; rifiuto → `devflow.test`) |
| `devflow.test` | `beautified` (`implemented` se beautify saltato) | `devflow.test` |
| `devflow.ship` | `tested` | `devflow.ship` |
| sconosciuto | `[pending]` rimasti → `implementing`; tutti `[done]` → `implemented` | per tabella status |

### Tabella di cross-check (Step 2)

| Check | Incoerente quando | Azione |
| --- | --- | --- |
| Status valido | valore non presente in `state-machine.md` | Step 2b (chiede) |
| Status vs marker | `implemented`+ ma restano `[pending]` | Step 2b, reset a `implementing` (chiede) |
| Status `blocked` | escalation Level 5 | Step 2b, unblock |
| Status vs state file | `plan_status` ≠ Status di `plan.md`, cache mancante/corrotta | fidarsi di `plan.md`; `sync` (corrotta → `rm` prima); annotare drift |
| `tested` | `verification.md` mancante o Result FAIL | posizione retrocessa a `devflow.test` |
| Feature nello state file | `devflow/features/<feature>/` assente | `sync` sulla feature risolta |
| Codebase drift | `drift` elenca file pianificati cambiati da `**Verified at:**` | annotare; ri-verificare simboli/contratti (contraddizione → `devflow.plan`) |

### Consumo di handoff, checkpoint e marker

```mermaid
sequenceDiagram
    actor U as Utente
    participant R as devflow.resume
    participant SS as devflow-state.sh
    participant FS as feature dir
    participant SK as skill di next_step
    U->>R: /devflow.resume [feature]
    R->>SS: resolve
    SS-->>R: NNN_name
    R->>FS: plan.md Status + marker File List
    R->>FS: .checkpoint.json (slice, decisions, errors_tried)
    R->>FS: handoff.md (Next action)
    R->>R: .devflow-run.json presente? (annota)
    R->>SS: sync / drift (se necessario)
    opt blocked o status incoerente
        R->>U: causa + errors_tried + reset proposto
        U-->>R: conferma
        R->>SS: set plan reset --force
    end
    R->>U: Resume position
    U-->>R: yes
    R->>FS: rm handoff.md
    R->>FS: rm .devflow-run.json (salvo ri-armo)
    R->>SK: esegue next_step
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/config.md`, `@devflow/references/adapter-resolution.md` | letti | input contract |
| `.devflow-state.json` | letto (hint), riscritto da `sync`, eventualmente cancellato se corrotto | 1, 2 |
| `devflow/features/[NNN]_[name]/plan.md` | letto; Status scritto via `set --force` | 1, 2, 2b |
| `.checkpoint.json` | letto | 1, 2b |
| `handoff.md` | letto; **cancellato** dopo conferma posizione | 1, 2b / 4 |
| `.devflow-run.json` | letto; **cancellato** salvo ri-armo | 1 / 4 |
| `verification.md` | verificata esistenza / Result | 2 |
| `@devflow/references/state-machine.md` | letto | 2, 2b |

### Transizioni di stato

- Nessuna in avanti. Backward user-confirmed: `blocked → <reset status> | ready` o reset di status invalidi via `set plan <status> --force`.
- `sync` ricostruisce la cache da `plan.md`/`task.md`.

### Agenti, script, skill

- **Agenti:** nessuno.
- **Script:** `devflow-state.sh resolve | sync | drift | set plan … --force`.
- **Route:** skill corrispondente a `next_step` (`devflow.implement`, `devflow-beautify`, `devflow.test`, `devflow.ship`, ecc.); su causa irrisolta propone `devflow.plan` o `devflow.backprop`; marker stale → può ri-armare `devflow.run` / `devflow.auto`.

### references/*.md caricati

`skills/devflow-resume/references/anti-patterns.md` (condizionale); globali `state-machine.md`, `escalation-ladder.md` (correlato), `adapter-resolution.md`.

---

## devflow.backprop

### Scopo, trigger, quando non usarlo

- **Scopo:** chiudere il ciclo tra failure a runtime e `task.md`: comportamento → acceptance criterion → classe di gap → criterio rinforzato + test di regressione nominato + instinct loggato.
- **Trigger:** un bug trovato dopo implement rivela un gap nella spec. Argomento `[bug-description-or-test-path]` (vuoto → chiedere).
- **Quando NON usarlo:**
  - slip puramente implementativo già coperto da un AC corretto → fix + regression test diretti;
  - feature senza `task.md`/`plan.md` → `devflow.task`;
  - l'utente vuole nuovo comportamento → `devflow.task`;
  - pipeline bloccata o stato corrotto → `devflow.resume`.

### Input contract

- Descrizione del bug o test fallito (`$ARGUMENTS` o messaggio).
- `task.md` e `plan.md` della feature con tabella **Traceability**.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: riporta check"]
    IC -- "sì" --> S1["Step 1 - Cattura failure<br/>(osservato, atteso, trigger,<br/>esegue il test se dato) - nessun fix"]
    S1 --> S2["Step 2 - File implementanti →<br/>Traceability → AC più vicino"]
    S2 --> S3{"Step 3 - Classe del gap"}
    S3 -- "missing criterion" --> S3F
    S3 -- "incomplete criterion" --> S3F
    S3 -- "missing requirement" --> S3F
    S3F["+ gap family (input-validation, error-handling,<br/>concurrency, integration, state-lifecycle, auth, other)"] --> S4P
    S4P["Step 4 - Propone modifica spec"] --> S4L{"missing requirement<br/>di grande scope?"}
    S4L -- "sì" --> RT["Route devflow.task"]
    S4L -- "no" --> S4C{"Utente approva?"}
    S4C -- "no" --> S4P
    S4C -- "sì" --> S4A["Applica: AC in task.md,<br/>Traceability in plan.md,<br/>Notes: data backprop: classe/family"]
    S4A --> S5["Step 5 - Nomina e scrive il test di regressione<br/>(deve fallire sul codice attuale)"]
    S5 --> S5F{"Fix banale?"}
    S5F -- "sì" --> S5I["Fix inline<br/>(se plan oltre implemented: rilanciare devflow.test)"]
    S5F -- "no" --> S5R{"Utente conferma re-entry?"}
    S5R -- "sì" --> S5RE["devflow.implement --fix (entry/slice + downstream deps)<br/>→ devflow.beautify → devflow.test"]
    S5I --> S6
    S5RE --> S6
    S6["Step 6.1 - cause_key + devflow.learn log<br/>(domain backprop-family)"] --> S6R{"6.2 >= 2 occorrenze stesso cause_key/domain<br/>o --never-again?"}
    S6R -- "sì" --> S6P["Propone check_cmd (Red/Green, ratchet_max)<br/>o domanda standing per devflow.task Step 4"]
    S6P --> S6A{"Utente approva?"}
    S6A -- "sì" --> S6PR["devflow.learn promote →<br/>.devflow-instincts.shared.yaml"] --> S7
    S6A -- "no" --> S7
    S6R -- "no" --> S7
    S7["Step 7 - Notify (gap, AC, regressione,<br/>fix, instinct)"]
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| test fallito (se passato) | eseguito | 1 |
| `devflow/features/[NNN]_[name]/plan.md` (Traceability) | letto; riga Traceability **scritta** | 2 / 4 |
| `devflow/features/[NNN]_[name]/task.md` | letto; AC/sottotask + `## Notes` **scritti** | 2 / 4 |
| `skills/devflow-backprop/references/backprop-patterns.md` | letto | 3 |
| `@devflow/adapters/<adapter>/steps/test.md` | letto | 5 |
| file di test di regressione | **scritto** | 5 |
| file sorgente del fix | scritto (inline o via `devflow.implement --fix`) | 5 |
| `.devflow-instincts.yaml` | scritto via `devflow.learn log` | 6.1 |
| `.devflow-instincts.shared.yaml` | scritto via `devflow.learn promote` (se approvato) | 6.2 |

### Transizioni di stato

- Fix non banale: backward `implemented|beautified|tested|shipped → implementing` (via `devflow.implement --fix`, confermato dall'utente), poi di nuovo `implemented → beautified → tested`.
- Fix banale su piano oltre `implemented`: rilancio di `devflow.test` (rigenera `verification.md`).
- `task.md` Status invariato.

### Agenti, script, skill

- **Agenti:** nessuno.
- **Skill concatenate:** `devflow.learn` (`log`, `promote`), `devflow.implement --fix`, `devflow.beautify`, `devflow.test`; route a `devflow.task` per scope grande. Riceve candidati da `devflow-test` (spec gap → backprop) e da `devflow.ship` (finding `spec`).

### references/*.md caricati

`backprop-patterns.md` (Step 3, tassonomia e famiglie), `anti-patterns.md` (condizionale).

---

## Note e incongruenze rilevate

1. **auto — commit/push fuori da `devflow-pr`:** `run-mode.md` concede a `auto` commit/push/PR "**only via `devflow-pr`** (incl. terminal status commit/push)", ma lo Step 2 di `devflow.auto` fa direttamente stage, commit (`chore: update task and plan status to pr-opened`) e push del tree se non pulito.
2. **auto — commit di status duplicato:** lo Step 1.3 dice che `devflow-pr` Step 6 già fa il commit+push di follow-up con lo stesso messaggio; lo Step 2 ripete la stessa operazione come "verifica". Non è chiaro quando lo Step 2 debba scattare (es. su uscita con stop prima della PR, dove committare violerebbe la policy).
3. **auto — "skip report when no task.md was written":** `devflow-state.sh report` richiama `need_feature`, quindi senza feature fallisce; lo skill lo gestisce saltando, ma non specifica come comporre le righe del report in quel caso.
4. **auto — gate spec in task → plan:** `devflow-task` Step 5b (`task-reviewer`) e `devflow-plan` Step 4f (`plan-reviewer`) dispatchano subagent, ma lo step-runner non può dispatchare subagent e `model-selection.md` li dichiara "interactive only": in `devflow.auto` questi gate vengono di fatto saltati, senza che lo skill lo dichiari.
5. **auto — Step 5b "always runs":** `devflow-auto` dice che il consistency check di plan Step 5b gira sempre; in `devflow-plan` lo step è intitolato "(optional)".
6. **run — `Step 2` non è uno step sequenziale:** è una regola trasversale allo Step 1 (decision flags); la numerazione suggerisce un passo che non esiste nel flusso.
7. **run — side effect su `.gitignore` non documentato:** `run arm` appende `.devflow-run.json` a `.gitignore`, ma l'I/O Reference di `devflow.run`/`devflow.auto` non lo elenca.
8. **run/auto — dipendenza da `jq`:** `cmd_run` termina con `die "run marker needs jq"` (exit 1) se `jq` manca; gli skill trattano solo exit 2 (stale) e non prevedono questo caso.
9. **run — reset del contatore grader:** `state-machine.md` dice che `ship_grader_iteration_count` viene "reset to 0 whenever `devflow.run` re-arms"; in realtà `run arm` rifiuta un marker esistente, quindi il contatore è sempre nuovo a 0 (la frase è ridondante/fuorviante).
10. **resume — `disallowed-tools: Write, Edit, NotebookEdit` vs Step 4:** lo Step 4 esegue la skill di `next_step` (es. `devflow.implement`), che richiede `Write`/`Edit`; con i tool disabilitati nel frontmatter dello skill la re-entry inline potrebbe non riuscire a scrivere codice.
11. **resume — retrocessione `tested` senza cambio di status:** se `verification.md` manca, la posizione viene "downgraded" a `devflow.test` ma lo Status resta `tested`; l'input contract di `devflow.test` presuppone implement/beautify eseguiti, e la transizione `tested → tested` non è descritta.
12. **resume — causa del blocco:** lo Step 2b cerca lo stuck-report "in `handoff.md` or recent output", ma secondo `escalation-ladder.md` lo stuck-report è emesso a schermo, non scritto in `handoff.md` (che ha un formato a 4 sezioni diverso).
13. **hotfix — sezione `## Reproduction`:** il `task-template.md` ha una sezione `## Reproduction`, rilevante per un bug, ma `devflow.hotfix` la tratta tra le "Other sections: one line or none" e mette la root cause in `## Notes`.
14. **hotfix — escalation ridotta:** lo Step 3 riassume la ladder come "max 3 bounded attempts → block", mentre `escalation-ladder.md` prevede Level 2–4 (debug, re-approach, decompose) prima del Level 5.
15. **backprop — soglia di sistematicità:** lo Step 6 usa "2+ occurrences", `backprop-patterns.md` e gli anti-pattern parlano di regola "3+".
16. **backprop — destinazione dell'instinct sistemico:** `backprop-patterns.md` lo logga come instinct `domain: clarify` con confidence 0.9; lo SKILL lo promuove in `.devflow-instincts.shared.yaml` via `devflow.learn promote`. L'I/O Reference elenca solo `.devflow-instincts.yaml`.
17. **backprop — "subtask":** lo skill e `backprop-patterns.md` parlano di "subtask" in `task.md`, ma `task-template.md` è strutturato in Use Case (`UC-N`) e Acceptance Criteria; non esiste una sezione subtask.
18. **backprop — `devflow.beautify` come comando:** lo Step 5 concatena `devflow.beautify`, mentre `state-machine.md` precisa che beautify "is an optional step offered at implement exit, not a command" (gli altri skill usano `@devflow/skills/devflow-beautify/SKILL.md`).
19. **backprop — nomi delle famiglie:** lo SKILL scrive "input validation", "error handling", "state lifecycle" (con spazi); il reference usa `input-validation`, `error-handling`, `state-lifecycle`, che diventano il domain `backprop-[family]`.
