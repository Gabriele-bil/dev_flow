---
covers:
  - templates/devflow/skills/devflow-run/**
  - templates/devflow/skills/devflow-auto/**
  - templates/devflow/skills/devflow-hotfix/**
  - templates/devflow/skills/devflow-resume/**
  - templates/devflow/skills/devflow-backprop/**
  - templates/devflow/references/run-mode.md
  - templates/devflow/references/escalation-ladder.md
  - templates/devflow/references/state-machine.md
  - "!templates/devflow/skills/*/scripts/test-*"
---
# Orchestratori e recovery

Questo documento descrive gli skill che **concatenano** altri step della pipeline (orchestratori) e quelli che **riparano o rientrano** in una pipeline interrotta o difettosa:

| Skill | Ruolo | Invocabile dal modello? |
| --- | --- | --- |
| `devflow.run` | Esegue in modalità non presidiata la pipeline centrale `implement → beautify → test` (opzionalmente fino a `ship`) per un piano approvato | No (`disable-model-invocation: true`) |
| `devflow.auto` | Consegna autonoma end-to-end fino alla PR aperta: da idea grezza (`task → plan → implement → [beautify] → test → ship → pr`) o da un `task.md` / `plan.md` esistente (dallo step successivo) | No (`disable-model-invocation: true`) |
| `devflow.hotfix` | Fast-track per bugfix critici: spec compatte, test di regressione rosso→verde (scritto da `test-author`), fix minimo, verifica, PR | No (`disable-model-invocation: true`) |
| `devflow.resume` | Diagnosi e rientro in una sessione interrotta/bloccata: cross-check stato, resync cache, sblocco, consumo handoff, stampa del prossimo comando (mai esecuzione inline) | Sì (con `disallowed-tools: Write, Edit, NotebookEdit`) |
| `devflow.backprop` | Riporta un bug sfuggito nella spec: AC → classe di gap → AC rinforzato + test di regressione + instinct (+ candidato playbook) | Sì |

Fonti: `templates/devflow/skills/devflow-{run,auto,hotfix,resume,backprop}/SKILL.md` e `references/`, `templates/devflow/references/{run-mode,state-machine,escalation-ladder,complexity-scoring,model-selection}.md`, `templates/devflow/agents/{step-runner,slice-implementer,doc-keeper,test-author}.md`, `templates/devflow/scripts/devflow-state.sh`, `templates/devflow/hooks/{stop-handoff-state,session-start}.sh`.

Tutti e cinque gli skill richiedono nell'input contract `devflow/config.md` con `**Layout version:** 3` (mancante o `< 3` → stop: `Obsolete DevFlow layout → run /devflow.setup to upgrade`).

---

## Concetti condivisi: run mode

### Run marker `.devflow-run.json`

La **presenza** del file nella root del progetto attiva la *run mode*; in assenza valgono le regole interattive, qualunque cosa l'utente abbia detto prima. Schema (`run-marker.md`, generato da `devflow-state.sh run arm`):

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
| `arm --orchestrator devflow.run\|devflow.auto --from X --until Y [--feature F] [--iterations N]` | crea il marker (`ship_grader_iterations` default 2), aggiunge il file a `.gitignore` | 2 = marker stale già presente; 1 = argomenti mancanti o `jq` assente (gli skill si fermano con `brew install jq`) |
| `feature <NNN_name>` | imposta `feature` (scritto dallo step-runner di `devflow-task` in `devflow.auto`) | 1 = nessun marker |
| `bump` | incrementa `ship_grader_iteration_count` (fix loop di ship; parte da 0 a ogni `run arm`, un marker nuovo per run) | 3 = cap raggiunto |
| `status` | stampa `run: <orch> <from> → <until> · feature · grader n/cap` | 2 = marker corrotto |
| `disarm` | `rm -f .devflow-run.json` | — |

Ogni `arm`/`bump`/`disarm` aggiunge anche una riga a `.devflow-metrics/runs.jsonl` (telemetria del ciclo di vita del run).

Ciclo di vita del marker:

```mermaid
flowchart TD
    A["Nessun marker<br/>(regole interattive)"] -- "Step 0 orchestratore<br/>run arm" --> B["Marker armato"]
    B -- "devflow.auto: run feature NNN_name<br/>(dopo devflow-task)" --> B
    B -- "ship Step 4b: run bump" --> B
    B -- "compattazione host: session-start<br/>lo tratta come run in corso" --> B
    B -- "qualsiasi uscita: complete, contract fail,<br/>major discrepancy, handoff - run disarm" --> A
    B -- "sessione morta senza disarm" --> C["Marker stale"]
    C -- "devflow.resume: continua interattivo (run disarm)" --> A
    C -- "utente rilancia devflow.run / devflow.auto" --> B
    C -- "run arm su marker stale" --> D["exit 2: chiedere all'utente<br/>disarm o devflow.resume"]
```

Dopo una compattazione (`source: compact`) `hooks/session-start.sh` non segnala il marker come stale ma inietta `run in progress (.devflow-run.json) — orchestrator: continue the run from its last boundary`; in una sessione nuova lo segnala come incoerenza (`stale .devflow-run.json marker`).

### Autonomy policy (`run-mode.md`)

| Azione | `run` | `auto` |
| --- | --- | --- |
| Scrivere/modificare file nello scope della File List di `plan.md` | ✅ | ✅ |
| Scrivere `task.md` / `plan.md` (step task, plan) | — | ✅ |
| Comandi adapter format/analyze/codegen/test | ✅ | ✅ |
| `plan.md` Status, `[done]`, `## Deviations`, `## Decision flags`; `.checkpoint.json`; state | ✅ | ✅ |
| `**Lessons:**` + ≤3 instinct `auto:<feature>` (`confidence: 0.5`) in ship Step 5 | `--until ship` | ✅ |
| Append di ≤3 voci `candidate` verificate/feature in `devflow/playbook.md` (`ship`/`backprop`/ladder); `promote`/`retire` restano umani | `--until ship` | ✅ (solo `candidate`) |
| Aggiornare i doc `sync`/`managed` di `## Docs` (`doc-keeper`); modificare ADR o doc `propose` (`ARCHITECTURE.md`, `devflow/adr/`) | ✅ `sync`/`managed` · ❌ `propose` | ✅ `sync`/`managed` · ❌ `propose` |
| Modificare test di proprietà di `test-author` (`.test-owned`) durante `implement --fix` | ❌ (negato da hook; arbitrato) | ❌ (negato da hook; arbitrato) |
| Switch/creazione branch feature | ✅ | ✅ |
| Beautify solo miglioramenti **certi** (opinabili → flag) | ✅ | ✅ |
| Ship fan-out + fix loop solo-Required (bounded) | `--until ship` | ✅ |
| `git commit` / `push` sul branch feature ai confini di step (solo orchestratore `devflow.auto`, dopo `RESULT: ok`) | ❌ | ✅ |
| Apertura PR (commit-if-dirty, push-if-ahead, commit/push degli status terminali) via `devflow-pr` | ❌ | ✅ |
| Risk score PR, commento, label `risk:*`, `gh pr merge --auto` nativo su PR idonee a basso rischio — `docs` / `tests` / `ui` piccole di default, secondo `automerge.allowed_types` della risk policy (`devflow-pr` Step 5b) | — (nessuna PR) | ✅ |
| `gh pr merge` diretto senza `--auto` (bloccato da `pre-bash-destructive-guard.sh`) | ❌ | ❌ |
| Modificare `devflow/config.md`, config CI/tooling | ❌ | ❌ |
| Installare dipendenze fuori piano; cancellare file fuori scope | ❌ | ❌ |

### Decision flags

Dove uno step si fermerebbe (ambiguità, conflitto con codice/registry, miglioramento opinabile, domanda aperta) si sceglie il default più difendibile e si aggiunge una voce in `plan.md`:

```markdown
## Decision flags

- **F1** — decision: [chosen]; alternatives: [rejected options]; rationale: [why defensible]; files: `path/a`, `path/b`
```

Precedenza: repo precedent > `devflow/context/constitution.md` > convenzione adapter (per `devflow.task`: repo precedent > `devflow/context/product.md` > lettura conservativa → `## Assumptions & Risks`; `devflow.discover` tiene le nuove ADR `Proposed` + flag). Nessun precedente per comportamento di prodotto → comportamento più conservativo (fail closed / no-op) + flag. Se un instinct ha guidato la scelta si cita `[instinct:<id>]` nel `rationale`. I flag emergono in `devflow.ship` (**Open Decision Flags**, con tag `[adr-candidate]` se toccano confini, contratti o dipendenze) e nel body della PR (**Suggested ADRs**).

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
- `model-selection.md` → Decision Table (colonna run/auto): step-runner `sonnet` per `task`, `plan` (complessità ancora ignota), `beautify`, `test`; `implement` gira nel contesto dell'orchestratore con `slice-implementer` per tier `[route:]` (`light` → `haiku`, `strong` → `opus`); `test-author` `sonnet` (`thorough` → `opus`, subset `light` → `haiku`); `plan-reviewer` in `devflow.auto` con `model: opus` su `thorough`.
- `devflow.hotfix` scrive sempre `**Complexity:** N (quick)`.
- Ship: `security-auditor` solo su `standard`/`thorough`.

### Step dispatch: step-runner vs contesto dell'orchestratore

Gli step a responsabilità singola senza fan-out girano in uno `step-runner`; gli step che a loro volta dispatchano subagent o gestiscono wave DAG parallele girano nel **contesto dell'orchestratore**: DevFlow tiene un solo livello di delega, quindi uno step-runner non dispatcha mai subagent, anche sugli host che permettono l'annidamento (fan-out, costi e recovery restano nell'orchestratore).

| Orchestratore | Dispatch `step-runner` (uno per voce) | Esecuzione nel contesto dell'orchestratore |
| --- | --- | --- |
| `devflow.auto` | `task` · `plan` · (`beautify`, solo con `--beautify`) · `test` (esecuzione + Step 6b) | `task-reviewer` / `plan-reviewer` / `finding-validator` · `implement` (wave `slice-implementer` + Step 7c `doc-keeper`) · `test-author` (+ arbitrato) · `ship` · `pr` |
| `devflow.run` | `beautify` (saltato su `quick`) · `test` (esecuzione + Step 6b) | `implement` (wave `slice-implementer` + Step 7c `doc-keeper`) · `test-author` (+ arbitrato) · `ship` (solo `--until ship`, mai `pr`) |
| `devflow.ship` Step 4b fix loop | `implement --fix → test --changed` | `code-reviewer` / `security-auditor` / `finding-validator` + arbitrato `test-author` (max 2 round/test) |

- **Nodo `implement` coordinato:** l'orchestratore non apre mai i corpi dei sorgenti (solo File List, contratti di Slice 1, riepiloghi `SLICE:`/`DOCS:`). Slice 1 gira nell'orchestratore o in uno `slice-implementer` `strong`; le slice a valle si schedulano con `devflow-state.sh waves --json` — coda per disponibilità `.ready_slices` di default (ogni slice si sblocca appena i suoi `deps:` diretti sono `[done]`), barriera `wave` se `## Parallelism` imposta `scheduling: wave` (`skills/devflow-implement/references/orchestration.md`, ADR 0032). Lo Step 7c dispatcha `doc-keeper` (`docs-packet.sh`) come nodo di chiusura prima dello stamp `format` finale e di `set plan implemented`.
- **Dispatch `test-author` coordinato (ADR 0034):** prima dello step-runner di `devflow-test` l'orchestratore costruisce `.devflow-test-brief.md` (`test-brief.sh`), dispatcha `test-author`, registra i path scritti (`test-brief.sh register`), poi lancia lo step-runner (`devflow-test`: suite, `test-brief.sh audit`, Step 6b `verification.md`). Le dispute su test falliti si arbitrano nell'orchestratore / `finding-validator` (max 2 round/test); `pre-scope-guard.sh` nega le modifiche ai file `.test-owned` mentre il run è armato.
- **Shell non presidiata (P3-8):** con `bash-allowlist` in `## Commands` (o `DEVFLOW_BASH_ALLOWLIST`) e il run armato, `pre-bash-stamp-guard.sh` nega i programmi fuori lista e i costrutti illeggibili (`$(…)`, backtick, `eval`, `bash -c`); il sandbox di Claude Code (`sandbox.enabled`) è il livello successivo, suggerito da setup. Entrambi opzionali (`references/run-mode.md` → Unattended shell).
- Prompt dello step-runner: `Skills: <path assoluto SKILL.md> [<args>] [→ <next path> [<args>]] · Feature: <NNN_name | "none yet"> · Orchestrator: <devflow.run | devflow.auto | devflow.ship fix loop>[ · Handoff: devflow/features/<NNN>/handoff.md][ · Playbook: <≤3 righe da playbook.sh query --max 3>]` (`Handoff:` quando `handoff.md` esiste; `Playbook:` quando `devflow/playbook.md` esiste e `playbook.sh query --paths … --step … --max 3` trova regole). Il testo libero che viene dall'utente o da un ticket (l'idea di `devflow.auto`) va in un blocco `<raw_input>` dopo la riga `Skills:`, mai dentro la riga (`references/untrusted-content.md`).
- Claude Code: Agent `subagent_type: "devflow:<agent>"` con `model` per-call; Antigravity: `invoke_subagent` subagent `<agent>`, `Workspace: 'inherit'`, tier (`haiku` → `flash_lite`, `sonnet` → `inherit`, `opus` → `pro`).
- Host senza subagent → step inline, in ordine (rispettando la barriera di `.devflow-test-brief.md`), report con `Mode: single context` (`verification.md`: `Mode: single context — test author not separated`).
- Lo step-runner: mai domande all'utente, mai dispatch di subagent, mai skill non nominate; check solo via `verify-stamp.sh` (i comandi raw sono negati da `hooks/pre-bash-stamp-guard.sh`); consuma l'eventuale `Handoff:` (`handoff consume --via step`), scrive ogni status boundary via `devflow-state.sh set` e l'handoff di uscita `planned-boundary`; output finale:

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
    R1 -- "sì" --> LB["Lifebuoy: handoff refresh<br/>o handoff write planned-boundary"]
    LB --> NX["Prossimo step"]
    R1 -- "no" --> ST
    R -- "human" --> HU["Stop + disarm<br/>surface Action required<br/>(decisione pendente, non failure)"]
    R -- "stopped / failed" --> ST["Stop + disarm<br/>REPORT nel report finale"]
    R -- "nessuna riga RESULT<br/>(troncato, max-turns, crash)" --> R2{"devflow-state.sh status:<br/>exit status raggiunto?"}
    R2 -- "sì" --> LB
    R2 -- "no" --> ST2["Trattato come stopped<br/>MAI redispatch automatico"]
```

### Handoff di sessione (ADR 0031)

`devflow/features/[NNN]_[name]/handoff.md` (≤60 righe) unisce un blocco `## State` generato dallo script (`Plan status`, `Progress`, `Stamps`, `Checkpoint decisions`) a sezioni narrative `Done this session`, `Next action`, `Read first`, `Carry forward`, `Open questions`, `Dead ends`. Header: `**Written:** · **Step:** from → to · **Reason:**` + `**Consumed:** —`. `Reason` ∈ `planned-boundary` · `slice-boundary` · `context-pressure` · `user-pause` · `blocked` (stuck-report Level 5) · `auto-fallback`.

| Comando `devflow-state.sh handoff …` | Effetto |
| --- | --- |
| `write [F] --step <from> --next <to> --reason <r> --body <file\|->` | genera `## State`, riporta `Open questions` / `Dead ends` non risolti dal file precedente; validato da `handoff lint` |
| `refresh [F]` | rigenera solo `## State` + `**Refreshed:** <ts>`, lasciando intatti header, `Consumed` e narrativa (Stop fallback, lifebuoy dell'orchestratore); un handoff già consumato non viene mai rinfrescato |
| `consume [F] [--via resume\|step\|session-start]` | imposta `**Consumed:** <ts>` — il file **non** viene cancellato |
| `show` / `lint` | lettura / validazione |

Protocollo:

- **Ingresso step:** se `handoff.md` ha `**Consumed:** —`, leggerlo per primo, caricare `## Read first` prima dei documenti generali, rispettare `## Carry forward` come la constitution, poi `handoff consume --via step`.
- **Uscita step:** salvo `handoff: off|pressure`, `handoff write --reason planned-boundary` e suggerimento `/clear` secondo `suggest_clear` (`heavy`: su `plan → implement`, slice boundary oltre `slice_break_files`, `implement/beautify → test`, `test → ship`).
- **Pausa utente:** marca il lavoro `[done]` (+ `checkpoint` in implement), `handoff write --reason user-pause`, stampa il comando di ripartenza.
- **Lifebuoy dell'orchestratore:** dopo ogni dispatch/wave completato, `handoff refresh` se lo step-runner ha lasciato un handoff non consumato, altrimenti `handoff write --reason planned-boundary` con `from`/`until`, step completati e contatore grader.
- **Pressione di contesto:** dentro uno step (step-runner o skill armata) si scrive un handoff `context-pressure` e si torna all'orchestratore; l'orchestratore `devflow.auto` prosegue attraverso la compattazione dell'host (`pre-compact.sh` + ultimo handoff di confine), mentre `devflow.run` e il fallback single-context si fermano.
- **Stop fallback:** `hooks/stop-handoff-state.sh` (Stop) rinfresca `## State` se lo stato è cambiato dopo l'ultima scrittura; su un handoff già consumato scrive un nuovo handoff solo-stato `auto-fallback`; non sovrascrive mai un handoff narrativo più recente.
- **Config opzionale** `## Sessions` in `devflow/config.md`: `handoff` (`step` default \| `pressure` \| `off`), `suggest_clear` (`heavy` default \| `always` \| `never`), `slice_break_files` (default `8`), `archive` (`off` default \| `on` → `.handoffs/`). Gli handoff `blocked` del Level 5 restano obbligatori.
- **Cancellazione:** solo `devflow-pr` Step 2, prima dello staging (con `.handoffs/`); mai committato.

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

- `devflow/config.md` con `**Layout version:** 3`.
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
    IC -- "sì" --> S0["Step 0 - Parse argomenti + default<br/>run plan + policy (run-report.md)"]
    S0 --> S0C{"Utente conferma?"}
    S0C -- "no" --> X1["Fine, nessun marker"]
    S0C -- "sì" --> ARM["run arm --orchestrator devflow.run<br/>(jq assente → stop; exit 2 → chiede)"]
    ARM --> I1{"implement nello span?"}
    I1 -- "sì" --> IMP["devflow-implement nell'orchestratore<br/>wave slice-implementer + doc-keeper 7c"]
    I1 -- "no" --> B1
    IMP --> B1{"beautify nello span<br/>e profilo non quick?"}
    B1 -- "sì" --> BEA["step-runner: devflow-beautify<br/>(solo certi, opinabili → flag)"]
    B1 -- "no" --> T1
    BEA --> T1{"test nello span?"}
    T1 -- "sì" --> TA["test-author (brief + register)<br/>→ step-runner: devflow-test + Step 6b"]
    T1 -- "no" --> S3
    TA --> U1{"--until ship?"}
    U1 -- "no" --> S3
    U1 -- "sì" --> SHP["devflow-ship nell'orchestratore<br/>(fan-out, fix loop, playbook candidate;<br/>MAI Step 5 → pr)"]
    SHP --> S3
    S3["Step 2 - run disarm (ogni uscita)<br/>devflow-state.sh report → report consolidato"] --> NXT["Next umano: devflow.ship<br/>(o devflow.pr se ship passato)"]
```

Dopo ogni nodo: se `RESULT`/status non è quello atteso → Step 2 (stop); altrimenti lifebuoy handoff `planned-boundary` e nodo successivo.

**Decision flags (forward-motion)** — regola della sezione *Autonomy policy* dello skill, valida per tutto lo Step 1: mai bloccarsi su ambiguità mentre armati; discrepanze major → stop.

Regole di chain (Step 1):

- Tra gli step nessun prompt all'utente; nel contesto entrano solo `RESULT:`/`REPORT:` o i riepiloghi `SLICE:`/`DOCS:`/`TESTS:`.
- Dopo ogni dispatch/wave completato: handoff di recovery `planned-boundary` (`from`/`until`, step completati, contatore grader).
- `RESULT: human` → stop, disarm, `Action required:` come decisione richiesta.
- Riga `RESULT:` mancante → `devflow-state.sh status`; mai ridispatchare automaticamente lo stesso step.
- Input contract di uno step fallisce → stop (Step 2), mai forzare.
- Fallimenti interni → `escalation-ladder.md`; Level 5 → stop con stuck-report.
- Pressione di contesto (single-context, o step-runner che riporta un handoff) → `devflow-state.sh handoff write … --reason context-pressure`, stop, l'utente riavvia + `devflow.resume`.

Report finale (`@devflow/assets/run-report.md`; righe Feature/Files/Checks/Verification/Flags incollate da `devflow-state.sh report`, mai ricontate a mano):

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
| `devflow/config.md` (`**Layout version:**`), `devflow/features/[NNN]_[feature-name]/task.md`, `plan.md` | letti | input contract |
| `@devflow/references/adapter-resolution.md`, `@devflow/adapters/<adapter>/ADAPTER.md` | letti | input / 1 |
| `@devflow/references/run-mode.md`, `state-machine.md`, `escalation-ladder.md`, `@devflow/assets/run-report.md` | letti | 0–3 |
| `.devflow-run.json` | **scritto** (arm) / **cancellato** (disarm) | 0 / 2 |
| `.gitignore` | append di `.devflow-run.json` (da `run arm`, dichiarato nell'I/O) | 0 |
| `plan.md` → `## Decision flags` | **scritto** | 1 |
| `devflow/features/[NNN]_[name]/handoff.md` | scritto/rinfrescato dopo ogni dispatch (`planned-boundary`) e su pressione di contesto | 1 |
| `.devflow-test-brief.md`, `.test-owned` | scritti da `test-brief.sh` (dispatch `test-author`) | 1 |
| `devflow/playbook.md` | voci `candidate` (con `--until ship`) | 1 |
| `plan.md`, `verification.md`, stamp di `verify-stamp.sh` | letti da `devflow-state.sh report` | 3 |
| Tutti i file scritti da implement/beautify/test/ship | via orchestratore, subagent e step-runner | 1 |

### Transizioni di stato

Indirette, eseguite dagli step concatenati via `devflow-state.sh set plan …`: `ready → implementing → implemented → [beautified] → tested [→ shipped]`. L'orchestratore verifica gli status con `devflow-state.sh status`; il nodo `implement` (nel suo contesto) scrive `implementing`/`implemented` e i `[done]` delle slice.

### Agenti, script, skill

- **Agenti:** `slice-implementer` (wave di implement), `doc-keeper` (Step 7c), `test-author` (prima del test), `step-runner` (beautify, test); `finding-validator` per l'arbitrato delle dispute di test; con `--until ship`, i reviewer di ship (`code-reviewer`, `security-auditor`, `finding-validator`) e lo step-runner del fix loop.
- **Script:** `devflow-state.sh resolve | run arm | run disarm | status | waves --json | handoff write|refresh | report`; `test-brief.sh` (`register`, `audit`); `docs-packet.sh`; `playbook.sh query`.
- **Skill eseguite:** `devflow-implement`, `devflow-beautify`, `devflow-test`, `devflow-ship` (con `--until ship`).
- **Next step:** `devflow.ship` (umano) o `devflow.pr` se `--until ship` passato. Correlato: `devflow-resume`.

### references/*.md caricati

`skills/devflow-run/references/anti-patterns.md` (condizionale); globali `run-mode.md`, `state-machine.md`, `escalation-ladder.md`, `adapter-resolution.md`; `skills/devflow-implement/references/orchestration.md` (nodo implement).

---

## devflow.auto

### Scopo, trigger, quando non usarlo

- **Scopo:** consegna autonoma end-to-end fino alla PR aperta, da un'idea grezza oppure da un `task.md` / `plan.md` già scritto. Stesso contratto di `devflow.run` (colonna `auto` di `run-mode.md`) esteso a monte (task, plan) e a valle (ship → pr). Si ferma solo su discrepanze major; le minor diventano decision flag nel body della PR.
- **Trigger:** `/devflow.auto <idea | task.md | plan.md> [--app <name>] [--beautify]`.
  - Tre modalità d'ingresso, decise da `skills/devflow-auto/scripts/resolve-entry.sh` sul primo argomento (`skills/devflow-auto/references/entry-points.md`):
    1. **Idea grezza** (exit 1, nessun riferimento a `task.md`/`plan.md`): comportamento storico, catena completa da `task`.
    2. **`task.md`** (path relativo o assoluto, link `file://`, link web GitHub/GitLab che termina in `devflow/features/NNN_slug/task.md`; il file deve esistere nel checkout): richiede `**Status:** draft`, parte da `plan` (`plan → implement → [beautify →] test → ship → pr`). Se esiste già `plan.md` si passa alla modalità 3.
    3. **`plan.md`**: legge `plan.md` e il `task.md` accanto e parte dallo step coerente con lo `**Status:**` di `plan.md`: `ready`/`implementing` → implement, `implemented` → test (beautify con `--beautify`), `beautified` → test, `tested` → ship, `shipped` → pr.
  - Exit 2 = feature che auto non può proseguire (`pr-opened`, `blocked`, `task.md` `done`, file mancante o fuori da `devflow/features/`, `**Branch:**` assente): stop prima di armare con il motivo.
  - `--app` richiesto solo in monorepo (`## Apps` in `devflow/config.md`).
  - `--beautify` aggiunge lo step beautify (solo miglioramenti certi) tra implement e test — off di default.
- **Quando NON usarlo:**
  - l'idea corrisponde a una feature esistente/pianificata → passare il path del suo `task.md` / `plan.md` al posto dell'idea;
  - `plan.md` già `pr-opened` o `blocked` → niente da proseguire / `devflow.resume`;
  - si vuole arrivare solo ai test senza commit né PR → `devflow.run`;
  - idea brainstorm-scale → `devflow-task` Step 3 la respinge; auto non va avanti con default;
  - l'utente vuole review step-by-step → comandi singoli;
  - run interrotto/bloccato/corrotto → `devflow.resume`.

### Input contract

Tutto raccolto **prima** di armare (nessun prompt dopo lo Step 0):

- `devflow/config.md` con `**Layout version:** 3`.
- `$ARGUMENTS` non vuoto (vuoto → chiedere), classificato con `resolve-entry.sh`.
- Nessun `.devflow-run.json` attivo — stale → chiedere: `run disarm` o `devflow.resume`.
- Monorepo → idea: `--app` valido, o chiederlo ora (mai indovinato dopo); `task.md`/`plan.md`: l'app è il `**App:**` dei file, un `--app` diverso ferma il run.
- Solo per ingresso da `task.md`/`plan.md`, sempre prima di armare: marker `[NEEDS CLARIFICATION]` risolti (risposta dell'utente, oppure default conservativo annotato `[auto-default]` in `## Assumptions & Risks`, che finisce nel body della PR); file sporchi estranei alla feature gestiti (commit, stash o stop); checkout del `**Branch:**` dichiarato (`git switch --track origin/<branch>` se esiste solo sul remote, altrimenti `devflow-state.sh branch <branch>`); `devflow-state.sh sync <feature>`. Poi `run arm --from <from> --until pr --feature <feature>` e lo Step 1 salta le voci precedenti a `from`.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: riporta, non arma"]
    IC -- "sì" --> EN{"resolve-entry.sh"}
    EN -- "idea" --> S0["Step 0 - run arm --from task --until pr<br/>(feature null, cap 2) NESSUNA conferma"]
    EN -- "task.md" --> SE["pre-arm: marker, tree, checkout Branch, sync<br/>run arm --from plan --feature F"] --> P1
    EN -- "plan.md" --> SP["pre-arm + run arm --from implement|beautify|test|ship|pr"] --> IMP
    S0 --> T1["1. step-runner devflow-task<br/>(Feature: none yet) → run feature"]
    T1 --> TR["task-reviewer se ≥3 UC o input da file<br/>(+ finding-validator) → commit + push"]
    TR --> P1["2. step-runner devflow-plan<br/>(Step 0b gate, Step 5b sempre in run mode)"]
    P1 --> PR1["plan-reviewer se standard/thorough<br/>(max 2 round) → commit + push"]
    PR1 --> IMP["3. devflow-implement nell'orchestratore<br/>wave slice-implementer + doc-keeper"]
    IMP --> BZ{"--beautify?"}
    BZ -- "sì" --> BEA["step-runner devflow-beautify"] --> TST
    BZ -- "no" --> TST["test-author → step-runner devflow-test<br/>(commit + push dopo ogni fase)"]
    TST --> SHP["devflow-ship nell'orchestratore<br/>(fix loop 4b, playbook candidate)"]
    SHP --> PR["4. ship Step 5 → devflow-pr<br/>(risk 5b, pr-opened + done, commit status)"]
    PR --> S2["Step 2 - verifica tree pulito<br/>(nessun commit duplicato; elenca dirty)"]
    S2 --> DIS["run disarm (ogni uscita) + report<br/>(nessun task.md: Feature none + motivo)"]
```

Se il run si ferma prima che esista `task.md`, `devflow-state.sh report` (che richiede una feature) viene saltato e il report contiene `Feature: none (stopped before task.md)` più il motivo dello stop.

Ogni nodo esce verso lo Step 2 su `RESULT` non `ok`, discrepanza major (Constitution Gate, Step 5b Critical, `plan-reviewer` critical confermato, ship Critical o `Rework: plan|spec`) o `RESULT: human`. Dopo ogni dispatch l'orchestratore aggiorna l'handoff di recovery; sotto pressione di contesto prosegue attraverso la compattazione dell'host.

**Staging** di ogni commit di confine: `git add -- devflow/features/<feature>/` escludendo `handoff.md`, `.handoffs` e `.test-*` (file di runtime), più file della File List, target `## Docs` `sync`/`managed` e test `.test-owned`; mai `git add .` né `--no-verify` (hook pre-commit fallito → `escalation-ladder.md`).

### Sequence diagram end-to-end

```mermaid
sequenceDiagram
    autonumber
    actor U as Utente
    participant A as devflow.auto (orchestratore)
    participant SS as devflow-state.sh
    participant SR as step-runner (subagent)
    participant SA as subagent (reviewer / slice / docs / test-author)
    participant GH as git / GitHub

    U->>A: /devflow.auto idea [--app] [--beautify]
    A->>SS: run arm --orchestrator devflow.auto --from task --until pr
    A->>SR: Skills: devflow-task · Feature: none yet
    SR->>SS: resolve + run feature NNN_name
    SR-->>A: RESULT ok · feature NNN_name
    opt ≥3 UC o input da file
        A->>SA: task-reviewer (+ finding-validator)
    end
    A->>GH: commit + push feature folder
    A->>SR: Skills: devflow-plan · Handoff
    SR->>SS: set plan ready
    SR-->>A: RESULT ok · status ready
    opt standard / thorough
        A->>SA: plan-reviewer (+ finding-validator)
    end
    A->>GH: commit + push
    A->>SS: waves --json (.ready_slices)
    A->>SA: slice-implementer per slice pronta, poi doc-keeper
    A->>SS: set plan implemented
    A->>GH: commit + push
    A->>SA: test-author (test-brief.sh + register)
    A->>SR: Skills: devflow-test
    SR->>SS: set plan tested (verification.md, Tree)
    A->>GH: commit + push
    A->>SA: devflow-ship: code-reviewer / security-auditor / finding-validator
    alt Critical o Rework plan/spec
        A->>SS: run disarm
        A-->>U: stopped at ship + azione richiesta
    else Required (no Critical)
        loop finché run bump non ritorna exit 3
            A->>SS: run bump
            A->>SR: implement --fix → test --changed
            A->>SA: nuova review
        end
    end
    A->>SS: set plan shipped (Shipped tree)
    A->>GH: devflow-pr: commit, push, gh pr create, risk score + label
    A->>SS: set plan pr-opened, set task done
    A->>GH: commit + push status finali (devflow-pr Step 6)
    A->>SS: run disarm + report
    A-->>U: complete: idea → PR opened (URL)
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/config.md` | letto (layout, monorepo `--app`) | input contract |
| `skills/devflow-auto/references/entry-points.md`; `task.md` / `plan.md` passati come argomento | letti (`resolve-entry.sh`); `task.md` aggiornato solo per risolvere i marker prima di armare | input contract |
| `@devflow/references/run-mode.md`, `state-machine.md`, `escalation-ladder.md`, `adapter-resolution.md`, `@devflow/assets/run-report.md` | letti | 0–2 |
| `.devflow-run.json` | **scritto** (Step 0), `feature` aggiornato dallo step-runner di task, `ship_grader_iteration_count` da ship; **cancellato** (Step 2) | 0, 1, 2 |
| `.gitignore` | append `.devflow-run.json` | 0 |
| `devflow/features/[NNN]_[name]/task.md`, `plan.md`, `devflow/context/product.md` | scritti dagli step task/plan | 1.1–1.2 |
| file della File List, doc `## Docs`, test, `verification.md`, `.checkpoint.json`, `.devflow-state.json`, `handoff.md` | scritti dagli step | 1.3 |
| `plan.md` `## Decision flags`, `## Deviations`, `**Lessons:**`; `devflow/playbook.md` (`candidate`) | scritti | 1 |
| `.checkpoint.json`, `handoff.md` | cancellati da `devflow-pr` prima dello staging | 1.4 |
| file di feature / status | commit + push ai confini di step e in `devflow-pr` Step 6 | 1 |

### Transizioni di stato

- `task.md`: creato `draft` → `done` (da `devflow-pr` Step 6).
- `plan.md`: `ready → implementing → implemented → [beautified] → tested → shipped → pr-opened`; nel fix loop di ship `tested|shipped → implementing → implemented → tested`.
- In caso di Level 5 o secondo rework `plan`: `→ blocked`.

### Agenti, script, skill

- **Agenti:** `step-runner` (`task`, `plan`, `beautify`, `test`, più il fix loop di ship); dall'orchestratore `task-reviewer`, `plan-reviewer`, `finding-validator`, `slice-implementer`, `doc-keeper`, `test-author`, i reviewer di ship e `pr-risk-assessor` (via `devflow-pr` Step 5b).
- **Script:** `skills/devflow-auto/scripts/resolve-entry.sh` (classificazione dell'ingresso), `devflow-state.sh branch|sync` (ingresso da task/plan), `devflow-state.sh run arm|feature|bump|disarm`, `status`, `waves`, `handoff`, `report`, `set`; `verify-stamp.sh` per ogni check; `test-brief.sh`, `docs-packet.sh`, `playbook.sh`, `pr-risk.sh`.
- **Skill eseguite:** `devflow-task` → `devflow-plan` → `devflow-implement` → (`devflow-beautify`) → `devflow-test` → `devflow-ship` → `devflow-pr`.
- **Output:** PR aperta con sezione `## Autonomous Decisions & Discrepancies` (da `## Decision flags`, `## Deviations`, `task.md` `## Assumptions & Risks`), commento di rischio e label `risk:*`.

### references/*.md caricati

`skills/devflow-auto/references/entry-points.md` (ingresso da `task.md`/`plan.md`), `skills/devflow-auto/references/anti-patterns.md` (condizionale); globali come sopra.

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
- `devflow/config.md` presente con `**Layout version:** 3`; monorepo → **App** target nota (chiedere, mai indovinare).
- Working tree senza modifiche non correlate (stash o commit prima).
- Fallisce → stop, nulla toccato.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP, nulla toccato"]
    IC -- "sì" --> S11["Step 1.1 - Diagnosi root cause read-only"]
    S11 --> S12["1.2 NNN = next_feature_number<br/>o max prefisso + 1<br/>dir NNN_hotfix-name"]
    S12 --> S13["1.3-1.4 task.md + plan.md da<br/>hotfix-spec-template.md (quick,<br/>File List 1–3, test prima)"]
    S13 --> S15["1.5 devflow-state.sh branch fix/NNN_hotfix-name"]
    S15 --> S21["Step 2.1 - adapter-resolution,<br/>steps/test.md + implement.md<br/>set plan implementing"]
    S21 --> S22["2.2 test-brief.sh → test-author scrive AC-2<br/>register, esecuzione tra red on / red off"]
    S22 --> S22C{"Fallisce sull'asserzione<br/>per il motivo riportato?"}
    S22C -- "no (passa o fallisce altrove)" --> S11
    S22C -- "sì" --> S23{"2.3 Fix minimo richiede<br/>più di 3 file o design?"}
    S23 -- "sì" --> RT["STOP: route devflow.task"]
    S23 -- "no" --> S24["2.4 Test verde, format + analyze puliti<br/>mark-done, set plan implemented"]
    S24 --> S31["Step 3.1 - Suite completa adapter"]
    S31 --> S31C{"Fallimenti?"}
    S31C -- "sì" --> ESC["escalation-ladder Level 1–4<br/>(Level 5 → blocked)"]
    ESC --> S31
    S31C -- "no" --> S32["3.2 verification.md (AC-1, AC-2, zero FAIL)<br/>set plan tested → set plan shipped"]
    S32 --> S4["Step 4 - Esegue devflow-pr<br/>(base detection, cleanup, commit, push,<br/>pr-opened + task done, commit status)"]
```

Host senza subagent: il test viene scritto inline da `.devflow-test-brief.md` e `verification.md` registra `Mode: single context — test author not separated`.

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| codebase | letto (diagnosi) | 1.1 |
| `.devflow-state.json` (`next_feature_number`), `devflow/features/` | letti | 1.2 |
| `skills/devflow-hotfix/assets/hotfix-spec-template.md` | letto | 1.3–1.4 |
| `devflow/features/[NNN]_hotfix-[name]/task.md`, `plan.md` | **scritti** | 1.3–1.4 |
| `@devflow/references/adapter-resolution.md`, adapter `adapters/<stack>/steps/test.md`, `adapters/<stack>/steps/implement.md` | letti | 2.1 |
| `.devflow-test-brief.md` (`test-brief.sh`), `.test-owned` (`register`) | **scritti** | 2.2 |
| test di regressione (da `test-author`), file del fix (1–3) | **scritti** | 2.2–2.3 |
| `@devflow/references/escalation-ladder.md` | letto | 3.1 |
| `@devflow/references/verification-levels.md` | letto | 3.2 |
| `verification.md` | **scritto** | 3.2 |
| `.devflow-state.json` | scritto via `devflow-state.sh` | ogni boundary |
| `.checkpoint.json`, `handoff.md` | cancellati da `devflow-pr` | 4 |

### Transizioni di stato

`ready → implementing → implemented → tested → shipped → pr-opened` (percorso "hotfix fast-track" di `state-machine.md`, senza `beautified`), ognuna con `bash "@devflow/scripts/devflow-state.sh" set plan <status>`; `set plan tested|shipped` viene rifiutato senza `verification.md` valido e `**Tree:**` corrispondente. `task.md`: `draft → done` (da `devflow-pr`). Branch `fix/*` creato da base aggiornato via `devflow-state.sh branch`.

### Agenti, script, skill

- **Agenti:** `test-author` (Step 2.2, test di regressione AC-2 senza leggere il fix); nessuna review di ship.
- **Script:** `devflow-state.sh branch | set | mark-done | red on|off`; `test-brief.sh` (brief + `register`).
- **Skill eseguita:** `devflow-pr` (Step 4), mai `gh pr create` a mano.
- Non usa la run mode e non arma `.devflow-run.json`.

### references/*.md caricati

`skills/devflow-hotfix/references/anti-patterns.md` (condizionale); globali `adapter-resolution.md`, `escalation-ladder.md`, `verification-levels.md`.

---

## devflow.resume

### Scopo, trigger, quando non usarlo

- **Scopo:** diagnosi e rientro read-only in una pipeline interrotta, con drift o `blocked`, esattamente dove si è fermata. Ripara il drift di stato (`devflow-state.sh sync`), sblocca i piani `blocked` (reset confermato dall'utente), marca `handoff.md` come consumato e **stampa** il comando `/devflow.<step>` da lanciare — non esegue mai un'altra skill inline.
- **Trigger:** ritorno dopo restart di sessione, compaction o pausa; step bloccato; stato incoerente; marker run stale.
- **Argomento:** `[optional-feature]`; vuoto → `devflow-state.sh resolve`.
- **Quando NON usarlo:**
  - serve solo uno snapshot → `devflow.status`;
  - nessuna pipeline mai avviata → `devflow.task` o `devflow.setup`;
  - avvio di una nuova feature.

### Input contract

- `devflow/config.md` esiste con `**Layout version:** 3` (adapter noto; monorepo: la App di `plan.md` risolve nella tabella `## Apps`).
- `.devflow-state.json` esiste OPPURE esiste almeno un `devflow/features/*/plan.md`.
- Entrambi assenti → stop: "Nothing to resume. Start with `/devflow.task` (or `/devflow.setup` on a new project)."

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: Nothing to resume"]
    IC -- "sì" --> S1["Step 1 - resume-position.sh<br/>(feature, Status, File List, drift,<br/>handoff, checkpoint, run marker)"]
    S1 --> S1B["handoff.md già consumato?<br/>usa comunque come contesto (flag outdated)"]
    S1B --> S1N["Marker run presente → annota per Step 3<br/>(mai ri-armare in silenzio)"]
    S1N --> S2["Step 2 - Cross-check (cross-check-rules.md)<br/>trust: plan.md > state > handoff"]
    S2 --> S2A{"Riga 'ask'?<br/>(status invalido, marker, blocked,<br/>tested senza verification.md)"}
    S2A -- "sì" --> S2B["Step 2b - step bloccante: stuck-report<br/>in handoff.md → checkpoint → marker<br/>reset da Unblock reset table"]
    S2B --> S2BQ{"Causa risolta<br/>e utente conferma?"}
    S2BQ -- "no" --> X2["STOP: propone devflow.plan<br/>o devflow.backprop"]
    S2BQ -- "sì" --> S2BF["set plan status --force"] --> S3
    S2A -- "no" --> S2S["sync su drift; drift codice"]
    S2S --> S2C["Step 2c - smoke di regressione (da implementing in poi)<br/>ac-check · stamp stale rieseguiti · test centrale<br/>regressione → hand-off implement --fix / backprop"]
    S2C --> S3["Step 3 - Resume position<br/>(resume-position.md)"]
    S3 --> S3C{"Utente conferma?<br/>(yes / no / different step)"}
    S3C -- "no" --> X4["Fine"]
    S3C -- "yes / different step" --> S4["Step 4 - handoff consume --via resume<br/>run disarm (salvo ri-armo)"]
    S4 --> S4P["Stampa il comando da lanciare:<br/>/devflow.implement [--fix], /devflow.test,<br/>/devflow.run|auto, /devflow.<step>"]
```

**Step 2c — smoke di regressione:** da `implementing` in poi, prima di proporre la ripresa, `devflow.resume` controlla gli AC (`devflow-state.sh ac-check`), riesegue con `verify-stamp.sh` gli stamp che erano passati e ora sono stale (prima `analyze`, mai `e2e`) e lancia una volta il test più centrale (il file della prima riga di `## Test plan`). Un check che prima passava e ora fallisce è una regressione: l'hand-off diventa `devflow.implement --fix` (o `devflow.backprop` se cambiano gli AC) invece del prossimo step salvato.

### Unblock reset table (`state-machine.md`, usata dallo Step 2b)

Si applica a `blocked`, status invalido, `implemented`+ con `[pending]` residui e `tested`/`shipped` senza `verification.md` valido (trattati come bloccati durante `devflow.test`).

| Bloccato durante | Reset `plan.md` Status a | Step di ripresa |
| --- | --- | --- |
| `devflow.implement` | `implementing` (`ready` se nessun `[done]`) | `devflow.implement` |
| beautify | `implemented` | `devflow-beautify` (ri-offerto; rifiuto → `devflow.test`) |
| `devflow.test` | `beautified` (`implemented` se beautify saltato) | `devflow.test` |
| `devflow.ship` | `tested` | `devflow.ship` |
| sconosciuto | `[pending]` rimasti → `implementing`; tutti `[done]` → `implemented` | per tabella status |

### Tabella di cross-check (Step 2, `skills/devflow-resume/references/cross-check-rules.md`)

| Check | Incoerente quando | Azione |
| --- | --- | --- |
| Status valido | valore non presente in `state-machine.md` | Step 2b (chiede) |
| Status vs marker | `implemented`+ ma restano `[pending]` | Step 2b, reset a `implementing` (chiede) |
| Status `blocked` | escalation Level 5 | Step 2b, unblock |
| Status vs state file | `plan_status` ≠ Status di `plan.md`, cache mancante/corrotta | fidarsi di `plan.md`; `sync` (corrotta → `rm` prima); annotare drift |
| `tested` / `shipped` | `verification.md` mancante o Result FAIL | Step 2b: reset (confermato) a `beautified` (`implemented` se beautify saltato) via `set --force`, poi `devflow.test` |
| Feature nello state file | `devflow/features/<feature>/` assente | `sync` sulla feature risolta |
| Coerenza handoff | `**Reason:** blocked`, `**Step:**` target ≠ `next_step`, o `**Written:**` più vecchio di `saved_at` | segnalare blocked o stale/incoerente allo Step 3 (`plan.md` vince) |
| Codebase drift | `drift` elenca file pianificati cambiati da `**Verified at:**` | annotare; ri-verificare simboli/contratti (contraddizione → `devflow.plan`) |

### Prossimo comando stampato (Step 4)

| Situazione | Comando |
| --- | --- |
| `implementing` con `[pending]` | `/devflow.implement` (primo `[pending]` di una slice sbloccata; mai rifare `[done]`; `## Deviations` non scartate prevalgono sul piano; applicare `Read first` e `Carry forward`) |
| `implementing` senza `[pending]` (re-entry `--fix` interrotta) | `/devflow.implement --fix <findings>` |
| `implemented` | `/devflow.test` (beautify non è un comando: è lo step opzionale offerto all'uscita di `devflow.implement`; citato solo se non `quick`) |
| Marker stale, utente vuole ri-armare | `/devflow.run` o `/devflow.auto` |
| Altri status | `/devflow.<step>` di `next_step` |

### Consumo di handoff, checkpoint e marker

```mermaid
sequenceDiagram
    actor U as Utente
    participant R as devflow.resume
    participant SS as devflow-state.sh
    participant FS as feature dir
    U->>R: /devflow.resume [feature]
    R->>R: resume-position.sh
    R->>FS: plan.md Status + marker File List
    R->>FS: .checkpoint.json (slice, decisions, errors_tried)
    R->>FS: handoff.md (Next action, Read first, Carry forward, stuck-report)
    R->>R: .devflow-run.json presente? (annota)
    R->>SS: sync / drift (se necessario)
    opt blocked o status incoerente
        R->>U: causa + errors_tried + reset proposto
        U-->>R: conferma
        R->>SS: set plan reset --force
    end
    R->>U: Resume position
    U-->>R: yes
    R->>SS: handoff consume --via resume
    R->>SS: run disarm (salvo ri-armo)
    R-->>U: comando /devflow.<step> da lanciare
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| `devflow/config.md`, `@devflow/references/adapter-resolution.md` | letti | input contract |
| `.devflow-state.json` | letto (hint), riscritto da `sync`, eventualmente cancellato se corrotto | 1, 2 |
| `devflow/features/[NNN]_[name]/plan.md` | letto; Status scritto via `set --force` | 1, 2, 2b |
| `.checkpoint.json` | letto | 1, 2b |
| `handoff.md` | letto; `**Consumed:**` scritto via `handoff consume` (mai cancellato: lo fa `devflow.pr`) | 1, 2b / 4 |
| `.devflow-run.json` | letto; **cancellato** via `run disarm` salvo ri-armo | 1 / 4 |
| `verification.md` | verificata esistenza / Result | 2 |
| `@devflow/references/state-machine.md`, `skills/devflow-resume/references/cross-check-rules.md`, `skills/devflow-resume/assets/resume-position.md` | letti | 2, 2b, 3 |

### Transizioni di stato

- Nessuna in avanti. Backward user-confirmed: `blocked → <reset status> | ready` o reset di status invalidi via `set plan <status> --force`.
- `sync` ricostruisce la cache da `plan.md`/`task.md`.

### Agenti, script, skill

- **Agenti:** nessuno.
- **Script:** `skills/devflow-resume/scripts/resume-position.sh`; `devflow-state.sh resolve | sync | drift | set plan … --force | handoff show | handoff consume | run disarm`.
- **Route:** stampa il comando della skill di `next_step`; su causa irrisolta propone `devflow.plan` o `devflow.backprop`; marker stale → l'utente può ri-armare `devflow.run` / `devflow.auto`.

### references/*.md caricati

`skills/devflow-resume/references/cross-check-rules.md`, `anti-patterns.md` (condizionale); globali `state-machine.md`, `escalation-ladder.md` (correlato: scrive lo stuck-report Level 5 in `handoff.md`), `adapter-resolution.md`.

---

## devflow.backprop

### Scopo, trigger, quando non usarlo

- **Scopo:** chiudere il ciclo tra failure a runtime e `task.md`: comportamento → acceptance criterion → classe di gap → criterio rinforzato + test di regressione nominato + instinct loggato (+ eventuale voce `candidate` nel playbook).
- **Trigger:** un bug trovato dopo implement rivela un gap nella spec. Argomento `[bug-description-or-test-path]` (vuoto → chiedere).
- **Quando NON usarlo:**
  - slip puramente implementativo già coperto da un AC corretto → fix + regression test diretti;
  - feature senza `task.md`/`plan.md` → `devflow.task`;
  - l'utente vuole nuovo comportamento → `devflow.task`;
  - pipeline bloccata o stato corrotto → `devflow.resume`.

### Input contract

- `devflow/config.md` con `**Layout version:** 3`.
- Descrizione del bug o test fallito (`$ARGUMENTS` o messaggio).
- `task.md` e `plan.md` della feature con tabella **Traceability**.

### Flowchart degli step

```mermaid
flowchart TD
    IC{"Input contract OK?"}
    IC -- "no" --> X0["STOP: riporta check"]
    IC -- "sì" --> S1["Step 1 - Cattura failure<br/>(osservato, atteso, trigger,<br/>esegue il test se dato) - nessun fix"]
    S1 --> S2["Step 2 - trace-ac.sh: test/file →<br/>Traceability / File List → AC-N, UC-N"]
    S2 --> S3["Step 3 - Classe del gap (missing criterion,<br/>incomplete criterion, missing requirement)<br/>+ gap family (slug, es. input-validation)"]
    S3 --> S4P["Step 4 - Propone modifica spec"]
    S4P --> S4L{"missing requirement<br/>di grande scope?"}
    S4L -- "sì" --> RT["Route devflow.task"]
    S4L -- "no" --> S4C{"Utente approva?"}
    S4C -- "no" --> S4P
    S4C -- "sì" --> S4A["Applica: AC in task.md, Traceability,<br/>Notes (gap-log-entry.md),<br/>devflow-state.sh backprop --ac --gap"]
    S4A --> S5["Step 5 - Nomina e scrive il test di regressione<br/>(deve fallire: red on / red off)"]
    S5 --> S5F{"Fix banale?"}
    S5F -- "sì" --> S5I["Fix inline<br/>(se plan oltre implemented: rilanciare devflow.test)"]
    S5F -- "no" --> S5RE["Re-entry confermata: devflow.implement --fix<br/>(slice + downstream deps) → beautify<br/>opzionale (offerto all'uscita) → test"]
    S5I --> S6
    S5RE --> S6
    S6["Step 6.1 - cause_key + devflow.learn log<br/>(domain backprop-family)"] --> S6R{"6.2 ≥ 2 occorrenze o --never-again?"}
    S6R -- "sì" --> S6P["Propone check_cmd (Red/Green, ratchet_max)<br/>o domanda standing (instinct clarify, 0.9);<br/>se approvato devflow.learn promote --force"]
    S6R -- "no" --> S6PB
    S6P --> S6PB["6.3 Anti-pattern AI ripetibile?<br/>playbook.sh add --status candidate --source backprop"]
    S6PB --> S7["Step 7 - Notify (report-template.md)"]
```

### File letti / scritti / cancellati

| Path | Operazione | Step |
| --- | --- | --- |
| test fallito (se passato) | eseguito | 1 |
| `devflow/features/[NNN]_[name]/plan.md` (Traceability, File List) | letto (`trace-ac.sh`); riga Traceability **scritta** | 2 / 4 |
| `devflow/features/[NNN]_[name]/task.md` | letto; AC (e Use Case `UC-N` se manca il requisito) + `## Notes` **scritti** | 2 / 4 |
| `skills/devflow-backprop/references/backprop-patterns.md`, `skills/devflow-backprop/assets/gap-log-entry.md`, `skills/devflow-backprop/assets/report-template.md` | letti | 3, 4, 7 |
| `.devflow-metrics/features.jsonl` | evento `backprop` via `devflow-state.sh backprop` | 4 |
| `plan.md` `**AC fingerprint:**` | riscritto da `devflow-state.sh backprop`: il backprop è il modo previsto per cambiare un AC dopo `plan ready` (ADR 0045), così `set plan tested`/`shipped` non lo rifiutano | 4 |
| `@devflow/adapters/<adapter>/steps/test.md` | letto | 5 |
| file di test di regressione | **scritto** | 5 |
| file sorgente del fix | scritto (inline o via `devflow.implement --fix`) | 5 |
| `.devflow-instincts.yaml` | scritto via `devflow.learn log` | 6.1 |
| `.devflow-instincts.shared.yaml` | scritto via `devflow.learn promote` (se approvato) | 6.2 |
| `devflow/playbook.md` | voce `candidate` (max 3/feature) via `playbook.sh add` | 6.3 |

### Transizioni di stato

- Fix non banale: backward `implemented|beautified|tested|shipped → implementing` (via `devflow.implement --fix`, confermato dall'utente), poi di nuovo `implemented → beautified → tested`.
- Fix banale su piano oltre `implemented`: rilancio di `devflow.test` (rigenera `verification.md`).
- `task.md` Status invariato.

### Agenti, script, skill

- **Agenti:** nessuno.
- **Script:** `skills/devflow-backprop/scripts/trace-ac.sh`, `devflow-state.sh backprop | red on|off`, `playbook.sh add`.
- **Skill concatenate:** `devflow.learn` (`log`, `promote`), `devflow.implement --fix` (con lo step beautify opzionale offerto alla sua uscita), `devflow.test`; route a `devflow.task` per scope grande. Riceve candidati da `devflow-test` (spec gap → backprop) e da `devflow.ship` (finding `spec`).

### references/*.md caricati

`backprop-patterns.md` (Step 3, tassonomia e famiglie), `anti-patterns.md` (condizionale).
