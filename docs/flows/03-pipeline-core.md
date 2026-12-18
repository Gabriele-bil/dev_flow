---
covers:
  - templates/devflow/skills/devflow-task/**
  - templates/devflow/skills/devflow-plan/**
  - templates/devflow/skills/devflow-implement/**
  - templates/devflow/skills/devflow-beautify/**
  - templates/devflow/skills/devflow-test/**
  - templates/devflow/skills/devflow-ship/**
  - templates/devflow/skills/devflow-pr/**
  - templates/devflow/references/lead-review.md
  - templates/devflow/references/verification-levels.md
  - "!templates/devflow/skills/*/scripts/test-*"
---
# Pipeline core: task → plan → implement → beautify → test → ship → pr

Questo documento descrive il percorso "happy path" della pipeline DevFlow, cioè le sette skill core in `templates/devflow/skills/` che portano un'idea grezza fino a una pull request aperta. Per ogni skill sono riportati: scopo e trigger, contratto di input, flusso degli Step (fedele al `SKILL.md`), file letti/scritti/cancellati, transizioni di stato, agenti/script/adapter coinvolti e reference caricate.

> Stato allineato a DevFlow **3.2.0**: include il protocollo di handoff di confine (ADR 0031), l'orchestrazione DAG delle slice (ADR 0032), gli smoke E2E per profilo con quarantena (ADR 0033/0039), `test-author` (ADR 0034), `doc-keeper` (ADR 0035), il playbook anti-pattern (ADR 0036), il PR risk scoring (ADR 0037/0040) e la telemetria v2 (ADR 0038), descritti nelle singole sezioni.

Fonti principali: `skills/devflow-{task,plan,implement,beautify,test,ship,pr}/SKILL.md` e relative `references/`, `agents/{task-reviewer,plan-reviewer,finding-validator,slice-implementer,doc-keeper,test-author,code-reviewer,security-auditor,pr-risk-assessor}.md`, più `references/state-machine.md`, `references/run-mode.md`, `references/escalation-ladder.md`, `references/verification-levels.md`, `references/complexity-scoring.md`, `scripts/devflow-state.sh`, `scripts/verify-stamp.sh`, `scripts/{playbook,docs-packet,test-brief,pr-risk}.sh`, `skills/devflow-ship/scripts/review-packet.sh`, `skills/devflow-pr/scripts/open-pr.sh`.

Convenzioni usate nei diagrammi:

- **Run mode** = presenza di `.devflow-run.json` nella root del progetto (armato solo da `devflow.run` / `devflow.auto`, vedi `references/run-mode.md`). In run mode le skill non attendono l'utente: scelgono un default difendibile e lo registrano in `plan.md` → `## Decision flags`.
- Tutti i cambi di `**Status:**` passano da `bash "@devflow/scripts/devflow-state.sh" set plan|task <status> [F]`, che rifiuta (exit 2) le transizioni illegali.
- Tutti i check (format, lint, analyze, codegen, test, e2e, build) passano da `scripts/verify-stamp.sh run <name> -- <cmd>`: un pass viene "timbrato" sull'hash dell'albero di lavoro e lo step successivo lo salta finché l'albero non cambia.
- **Handoff di confine (ADR 0031):** a fine step `task`, `plan`, `implement`, `beautify`, `test` e `ship` scrivono `handoff.md` con `devflow-state.sh handoff write [NNN] --step <step> --next <next> --reason planned-boundary` (salvo `## Sessions` `handoff: off|pressure` in `config.md`) e suggeriscono `/clear` secondo `suggest_clear` (default `heavy`). Lo step successivo, se trova un handoff con `**Consumed:** —`, lo legge per primo (`## Read first`, `## Carry forward`) e lo marca con `handoff consume [NNN] --via step`. Pausa a metà step → `handoff-file.md` → **Boundary & user-pause protocol**.
- **Input contract comune:** ogni skill verifica `devflow/config.md` con `**Layout version:** 3` (altrimenti stop → `/devflow.setup`).

## Panoramica della pipeline

```mermaid
flowchart TD
    IDEA(["Idea grezza / ticket"]) --> TASK["devflow.task"]
    TASK -->|"task.md Status: draft"| PLAN["devflow.plan"]
    PLAN -->|"plan.md Status: ready"| IMPL["devflow.implement"]
    IMPL -->|"ready → implementing<br/>(Step 4, primo file)"| IMPL
    IMPL -->|"implementing → implemented<br/>(Step 8)"| OFFER{"Offerta beautify<br/>(quick: default no)"}
    OFFER -->|"sì"| BEAU["devflow-beautify<br/>(non è slash command)"]
    BEAU -->|"implemented → beautified"| TEST["devflow.test"]
    OFFER -->|"no<br/>(implemented → tested è legale)"| TEST
    TEST -->|"→ tested<br/>(test verdi + verification.md senza FAIL + Tree fresco)"| SHIP["devflow.ship"]
    SHIP -->|"tested → shipped<br/>(+ Shipped tree)"| PR["devflow.pr"]
    PR -->|"shipped → pr-opened<br/>task.md: draft → done"| DONE(["PR aperta — pipeline completa"])

    SHIP -.->|"Rework: implement<br/>tested → implementing (--fix)"| IMPL
    SHIP -.->|"Rework: plan<br/>→ ready (--revise, confermato)"| PLAN
    SHIP -.->|"Rework: spec"| BACK["devflow.backprop"]
    TEST -.->|"FAIL di spec"| BACK
    IMPL -.->|"Escalation Level 5"| BLK["blocked → devflow.resume"]
    TEST -.->|"Escalation Level 5"| BLK
    BEAU -.->|"Escalation Level 5"| BLK
```

Impronta degli AC ([ADR 0045](../adr/0045-acceptance-criteria-fingerprint-locked-at-plan-ready.md)): `set plan ready` registra in `plan.md` `**AC fingerprint:**`, l'hash della sezione `## Acceptance Criteria` di `task.md` (le spunte non contano); `set plan tested` e `set plan shipped` rifiutano se gli AC sono cambiati, e i contratti d'ingresso di `devflow.test` e `devflow.ship` lo controllano con `devflow-state.sh ac-check`. Un AC si cambia solo con `devflow.backprop` (che riscrive l'impronta) o con `devflow.plan --revise`.

Transizioni legali (da `references/state-machine.md` e funzione `legal()` di `devflow-state.sh`):

```text
ready → implementing → implemented → beautified → tested → shipped → pr-opened
ready → implementing → implemented → tested → shipped → pr-opened     (beautify rifiutato / quick / hotfix)
any (tranne pr-opened) → blocked ; blocked → qualsiasi (reset di devflow.resume)
implemented | beautified | tested | shipped → implementing             (implement --fix)
implemented | beautified | tested | shipped → ready                    (plan --revise, confermato)
task.md: draft → done   (clarified = legacy, solo lettura)
```

---

## devflow.task

### Scopo, trigger, quando NON usarla

- **Scopo:** trasformare un'idea grezza in un `task.md` Agile orientato al prodotto (Goal, user story Connextra, use case verticali con Read/Write separati, acceptance criteria BDD Gherkin, stati async espliciti). Primo step della pipeline.
- **Trigger:** `/devflow.task`, richiesta di scrivere una task spec / user story per una nuova feature, avvio di una nuova pipeline. L'input può essere anche un riferimento a un ticket (URL, `KEY-12`, `#12`): Standalone l'utente incolla il testo, con `~~tracker` connesso lo si legge dal tracker come `<raw_input>`; in entrambi i casi `task.md` riceve `**Ticket:**` (ADR 0048). Non per richieste dirette di modifica codice ("aggiungi X al file Y").
- **Quando NON usarla:** esiste già un `task.md` non `done` per la feature (modificarlo); l'idea coincide con una feature già **implemented** in `devflow/context/product.md`; l'utente fornisce direttamente un piano/dettagli implementativi (→ `devflow.plan`); l'idea non ha ancora attore o problema concreto (→ `devflow.brainstorm`).

### Contratto di input

- Testo libero nel messaggio oppure file allegato (markdown, text, pdf). `$ARGUMENTS` vuoto → chiedere l'idea.
- Flag: `--app <name>` (solo monorepo, validato contro la tabella `## Apps` di `devflow/config.md`).

### Flusso

```mermaid
flowchart TD
    S0(["/devflow.task [--app name]"]) --> A{"$ARGUMENTS vuoto?"}
    A -->|"sì"| ASK0["Chiedi l'idea all'utente"] --> S1
    A -->|"no"| S1
    S1["Step 1 - Resolve target app<br/>legge devflow/config.md"] --> S1a{"## Apps presente?"}
    S1a -->|"no: single-app"| S2
    S1a -->|"sì"| S1b{"--app valido?"}
    S1b -->|"assente"| S1c["AskUserQuestion: quale app?"] --> S2
    S1b -->|"sconosciuto"| S1d["Elenca app valide, richiedi"] --> S1b
    S1b -->|"valido"| S2
    S2["Step 2 - Read context<br/>devflow/context/product.md, devflow/context/constitution.md, devflow/context/registry.md,<br/>devflow/adr/, DESIGN.md"] --> S3
    S3{"Step 3 - Classify input<br/>+ anti-hallucination"}
    S3 -->|"brainstorm-scale"| BR(["Stop → devflow.brainstorm"])
    S3 -->|"chiaro"| S5
    S3 -->|"contesto critico mancante"| S4
    S4{"Step 4 - Clarification<br/>run mode?"}
    S4 -->|"interattivo"| S4i["Smista unknown: evidence-resolved /<br/>safe-default / user-decision<br/>AskUserQuestion max 3 per round"] --> S5
    S4 -->|"run mode"| S4r["Default difendibile → ## Assumptions & Risks<br/>(App mancante in monorepo = hard stop)"] --> S5
    S5["Step 5 - Quick stress-test<br/>bozza da task-template.md + checklist Step 8<br/>(tag [e2e]/[api]/[unit] su ogni AC) + blind-spot scan"] --> S5b
    S5b{"Step 5b - PM review?<br/>≥3 UC o input da file/ticket<br/>e non run mode"}
    S5b -->|"no"| S6
    S5b -->|"sì"| RV["Dispatch task-reviewer"]
    RV -->|"LGTM"| S6
    RV -->|"required"| FV["Dispatch finding-validator (mode task)<br/>lead-review.md, gate --gate task-review"]
    FV -->|"DISCARDED"| S6
    FV -->|"CONFIRMED proven"| FIX["Correggi bozza"] --> S6
    FV -->|"CONFIRMED suspected"| ASKU["Chiedi all'utente (regole Step 4)"] --> S6
    S6["Step 6 - resolve-feature-id.sh: NNN, slug,<br/>tipo commit, branch<br/>(MAI chiedere all'utente)"] --> S7
    S7["Step 7 - devflow-state.sh branch type/NNN_name"] --> S8
    S8{"Step 8 - verification-checklist.md<br/>+ check-task.md.sh OK?"}
    S8 -->|"no"| EX["Leggi examples.md, correggi"] --> S8
    S8 -->|"sì"| S9["Step 9 - Scrivi task.md<br/>+ devflow-state.sh sync NNN"]
    S9 --> S10["Step 10 - Aggiorna devflow/context/product.md<br/>Feature status → in-progress"]
    S10 --> S11(["Step 11 - handoff write (confine)<br/>+ notify (notify-template.md) → devflow.plan"])
```

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | `devflow/config.md` (tabella `## Apps`) | 1 |
| Letto | `devflow/context/product.md` (sempre), `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/adr/`, `DESIGN.md` | 2 |
| Letto (cond.) | `.devflow-run.json` (switch run mode) | 4, 5b |
| Letto (cond.) | `.devflow-state.json` (`next_feature_number`), altrimenti scan di `devflow/features/` (via `resolve-feature-id.sh`) | 6 |
| Letto | `assets/task-template.md` | 5, 9 |
| Letto (cond.) | `@devflow/references/lead-review.md` | 5b |
| Letto | `skills/devflow-task/references/verification-checklist.md` | 8 |
| Letto (cond.) | `references/invest-criteria.md`, `references/story-splitting.md`, `skills/devflow-task/references/bdd-acceptance-criteria.md`, `skills/devflow-task/references/refinement-hints.md` | 5 |
| Letto (cond.) | `devflow/mockups/[slug]/spec.md` come file sorgente + `skills/devflow-task/references/mockup-source.md` (un gruppo di pagine per task; UC citano `P-NN.AN`; AC dai blocchi `### P-NN.AN`; subtask verificato da `mock-ledger.sh residual --ids`) | 3 |
| Letto (cond.) | `skills/devflow-task/references/interactive-interview.md` | 4 |
| Letto (cond.) | `examples.md` | 8 (checklist fallita) |
| Letto (cond.) | `skills/devflow-task/references/anti-patterns.md` | dubbio / retry |
| Scritto | `devflow/features/[NNN]_[feature-name]/task.md` | 9 |
| Scritto | `.devflow-state.json` (merge via `sync`) | 9 |
| Scritto | `devflow/context/product.md` (solo blocco `devflow-managed:feature-status`) | 10 |
| Scritto (cond.) | `devflow/features/[NNN]_[feature-name]/handoff.md` (confine, salvo `handoff: off\|pressure`) | 11 |
| Side effect | branch git `<type>/<NNN>_<name>` creato da `origin/<default>` (fallback `HEAD` offline) | 7 |

### Transizioni di stato

- `task.md` nasce con `**Status:** draft` (dal template; nessuna chiamata `set task`).
- `devflow-state.sh sync [NNN]` aggiorna la cache (`feature`, `branch`, `task_status`, `next_step` = `devflow.plan`, `app`).

### Agenti, script, adapter, routing

- **Agenti (condizionali, solo interattivo):** `task-reviewer` (Step 5b), `finding-validator` in mode `task`.
- **Script:** `skills/devflow-task/scripts/resolve-feature-id.sh` (6), `skills/devflow-task/scripts/check-task.md.sh` (8), `devflow-state.sh branch | sync | gate | handoff write`.
- **Routing:** `devflow.brainstorm` (idea troppo vaga), `devflow.plan` (step successivo). Sorgente da `devflow.mockup`: la spec del mockup (ADR 0053).

### Reference caricate

`assets/task-template.md`, `skills/devflow-task/assets/notify-template.md`, `skills/devflow-task/references/verification-checklist.md`; on demand: `@devflow/references/lead-review.md`, `references/invest-criteria.md`, `references/story-splitting.md`, `bdd-acceptance-criteria.md`, `interactive-interview.md`, `anti-patterns.md`, `refinement-hints.md`, `examples.md` (in `skills/devflow-task/references/`).

---

## devflow.plan

### Scopo, trigger, quando NON usarla

- **Scopo:** trasformare `task.md` in un `plan.md` orientato ai file (File List ordinata bottom-up, Traceability UC/AC → file, slice verticali, rischi, complessità), oppure revisionare un piano esistente a partire da finding di review (`--revise`). Secondo step. Fino alla scrittura di `plan.md` è **read-only** (nessuna modifica a codice/test/asset).
- **Trigger:** `/devflow.plan`, creazione di `plan.md`, revisione dopo review.
- **Quando NON usarla:** manca `task.md` (→ `devflow.task`); `task.md` ancora `draft` con domande aperte; esiste già un `plan.md` `ready` senza modifiche ai subtask (rilanciare solo con `--revise`).

### Contratto di input

- `task.md` esiste in `devflow/features/[NNN]_[feature-name]/`.
- Sezione goal non vuota (`## Goal & Value` o `## Summary`) e requisiti funzionali (`## Use Cases & Scenarios` o `## Subtasks`).
- `task.md` Status `draft` (o legacy `clarified`) senza marker `[NEEDS CLARIFICATION: ...]` (altrimenti → `devflow.task`).
- Argomenti: `[optional-task-path]`; senza path → `devflow-state.sh resolve` (exit 1 → chiedi). Feature risolta oltre `ready` senza `--revise` → stop.
- `--revise <findings>` (rientro da `devflow.ship` o reset a metà implement): conferma il reset con l'utente, poi `devflow-state.sh set plan ready [NNN]` se `plan.md` Status ∈ `implemented | beautified | tested | shipped` (con `--force` se Status è `implementing`).

### Flusso

```mermaid
flowchart TD
    S0(["/devflow.plan [task-path] [--revise findings]"]) --> IC{"Input contract OK?"}
    IC -->|"no"| STOP0(["Stop, report check fallito"])
    IC -->|"sì"| RV{"--revise?"}
    RV -->|"sì, Status implementing+"| CONF{"Utente conferma reset?"}
    CONF -->|"no"| STOP1(["Stop"])
    CONF -->|"sì"| SETR["devflow-state.sh set plan ready<br/>(--force da implementing)"] --> A0
    RV -->|"no"| A0
    A0["Step 0 - Resolve adapter + app<br/>adapter-resolution.md, ADAPTER.md, steps/plan.md<br/>(monorepo senza App → hard stop)"] --> A0b
    A0b{"Step 0b - Constitution Gate<br/>regole MUST / MUST NOT"}
    A0b -->|"Critical"| STOPC(["Stop prima di Step 1<br/>(anche in run mode)"])
    A0b -->|"Required"| OQ["Registra in Open questions<br/>stop prima di Step 5"] --> A1
    A0b -->|"nessuna violazione"| A1
    A1["Step 1 - Read docs<br/>handoff.md non consumato (prima), constitution, registry,<br/>ARCHITECTURE.md, common-clean-code, ADR,<br/>technology skills; esplorazione index-first"] --> A2
    A2["Step 2 - MCP usage (ADAPTER.md)"] --> A3
    A3["Step 3 - Reuse audit<br/>registry + shared folder; riusa se copre ≥70%<br/>+ playbook.sh query (se devflow/playbook.md)"] --> A4
    A4["Step 4 - Analysis<br/>UC/AC, async states, Read/Write, rischi,<br/>trade-off, ADR + ## Architecture impact, prior art, open PR"] --> A4q{"Più design validi?"}
    A4q -->|"sì"| A4ask["AskUserQuestion checkpoint<br/>(suggerisce /grill-me)"] --> A4b
    A4q -->|"no"| A4b
    A4b["Step 4b - Dependency pass & Contracts First<br/>## Test plan + contratto di testabilità in Slice 1<br/>4-part brief per entry, [route:] opzionale"] --> A4c
    A4c{"Step 4c - migration/DTO/schema/entità?"}
    A4c -->|"sì"| DM["Scrivi data-model.md"] --> A4d
    A4c -->|"no"| A4d
    A4d["Step 4d - Complexity score 0–20<br/>quick / standard / thorough (+ floor)"] --> A4e
    A4e{"Step 4e - feature con file UI?<br/>(angular / nextjs / flutter)"}
    A4e -->|"sì, DESIGN.md o ui-guidelines.md mancanti"| STOPD(["Stop: Incomplete design layout<br/>→ /devflow.setup"])
    A4e -->|"sì"| UI["Legge ui-guidelines.md + DESIGN.md<br/>(+ sezioni P-NN di pages.md citate nel task)<br/>tag [ui] + nota Design system"] --> A4f
    A4e -->|"no (nestjs)"| A4f
    A4f{"Step 4f - Lead review?<br/>standard/thorough e non run mode"}
    A4f -->|"no"| A5
    A4f -->|"sì"| PR1["Dispatch plan-reviewer<br/>(opus su thorough)"]
    PR1 -->|"LGTM"| A5
    PR1 -->|"critical/major"| FV["finding-validator (mode plan)"]
    FV -->|"proven → fix bozza<br/>suspected → chiedi utente<br/>discarded → nota"| R2{"Bozza cambiata e round < 2?"}
    R2 -->|"sì"| PR1
    R2 -->|"no, restano critical/major"| OQ2["Open questions + chiedi utente"] --> A5
    R2 -->|"no, risolto"| A5
    A5["Step 5 - Scrivi / aggiorna plan.md<br/>(--revise: [done]→[pending], ## Deviations, Plan reworks++)"] --> LINT{"check-plan.sh +<br/>devflow-state.sh lint plan<br/>exit 2?"}
    LINT -->|"sì"| FIXL["Correggi finding"] --> A5
    LINT -->|"no"| SYNC["waves → **Parallel waves:**<br/>devflow-state.sh sync"] --> RM{"Run mode?"}
    RM -->|"sì"| DF["Open questions genuine → ## Decision flags<br/>Status resta ready"] --> A5b
    RM -->|"no"| A5b
    A5b{"Step 5b - Consistency check"}
    A5b -->|"interattivo: utente sì"| CC["Passate A–K (consistency-check.md)<br/>gate --gate consistency"]
    A5b -->|"run mode: sempre"| CC
    A5b -->|"interattivo: no"| A6
    CC -->|"Critical/Required, interattivo"| FIXC["Fix plan.md / task.md, rilancia passate fallite"] --> A6
    CC -->|"Critical, run mode"| STOPM(["Stop: major discrepancy"])
    CC -->|"Required, run mode"| WV["Fix o waiver in ## Decision flags"] --> A6
    CC -->|"pass"| A6
    A6(["Step 6 - handoff write (confine) + notify<br/>→ /devflow.implement (/clear consigliato)"])
```

### Consistency check (Step 5b)

Definito in `skills/devflow-plan/references/consistency-check.md`. Read-only, report solo nella risposta (nessun file). Esegue sempre tutte le passate:

| Passata | Controllo | Severità |
| --- | --- | --- |
| A — Traceability | ogni UC/subtask ha una riga con path | Critical |
| B — AC testability | AC osservabili, falsificabili, un solo `When` | Required |
| C — Terminology | stesso termine per lo stesso concetto | Nit (Required se attraversa un domain boundary) |
| D — Constitution | path della File List rispettano layering/naming | Critical |
| E — Coverage balance | nessun AC con 0 file, nessuna entry con 0 righe Traceability | Required |
| F — ADR alignment (cond.) | nessuna contraddizione con ADR accettati | Critical / Required |
| G — Product fidelity | gap letterale-vs-intento, numerazione, copy che espone ID | Required |
| H — Self-containment | niente "as discussed", "we agreed"… | Required |
| I — Architecture impact | `## Architecture impact` presente (`none` o sezioni di `ARCHITECTURE.md`) e coerente con nuovi moduli/integrazioni | Required |
| J — Testability & Test plan | `## Test plan` copre ogni AC attivo (`[e2e]` → riga `e2e`; smoke E2E per profilo) e `Slice 1` dichiara selettori UI / contratti API | Critical se manca `## Test plan` su standard/thorough; Required se mancano selettori/contratti |
| K — Parallel slice disjointness | slice non antenate nel DAG `deps:` non condividono path (verificato anche da `lint plan`); barrel/router/DI condivisi in `Slice 1` | Critical |

Critical non è mai waivable; Required si corregge o si waiva in **Open questions** (run mode: `## Decision flags`).

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | `devflow/features/[NNN]_[feature-name]/task.md` | contract, 4 |
| Letto (cond.) | `devflow/features/[NNN]_[feature-name]/handoff.md` (non consumato → `handoff consume`) | 1 |
| Letto | `@devflow/references/adapter-resolution.md`, `adapters/<adapter>/ADAPTER.md`, `adapters/<adapter>/steps/plan.md` | 0 |
| Letto | `devflow/context/constitution.md` (intero), `skills/devflow-plan/references/constitution-gate.md` | 0b, 1 |
| Letto | `devflow/context/registry.md`, `ARCHITECTURE.md` (+ `<app>/`), `adapters/common/skills/common-clean-code/SKILL.md`, `devflow/adr/`, technology skills | 1, 3 |
| Letto (cond.) | `devflow/playbook.md` (via `playbook.sh query --step plan --max 5`) | 3 |
| Letto | `@devflow/references/token-economy.md` | 1 |
| Letto | `@devflow/references/complexity-scoring.md` | 4d |
| Letto (cond.) | `DESIGN.md` (+ `<app>/DESIGN.md`), `devflow/design/ui-guidelines.md` (`apps/<app>.md`), `devflow/design/pages.md` (solo le sezioni `P-NN` citate negli UC di `task.md`; se contraddice `task.md` vince `task.md`), `@devflow/references/design-skill.md` | 4e |
| Letto (cond.) | `@devflow/references/lead-review.md` | 4f |
| Letto (cond.) | `.devflow-run.json` | 4f, 5, 5b |
| Letto (cond.) | `skills/devflow-plan/assets/data-model-template.md`, `skills/devflow-plan/references/consistency-check.md`, `skills/devflow-plan/references/anti-patterns.md` | 4c, 5b, retry |
| Scritto | `devflow/features/[NNN]_[feature-name]/plan.md` (template `skills/devflow-plan/assets/plan-template.md`) | 5 |
| Scritto (cond.) | `devflow/features/[NNN]_[feature-name]/data-model.md` | 4c |
| Scritto | `.devflow-state.json` (merge) | 5 |
| Scritto (cond.) | `handoff.md` (confine) | 6 |

### Transizioni di stato

- Nuovo piano: `plan.md` scritto con `**Status:** ready` (template), cache via `sync`.
- `--revise`: `implemented | beautified | tested | shipped → ready` con `devflow-state.sh set plan ready [NNN]` dopo conferma utente (`implementing → ready` richiede `--force`); entry `[done]` toccate → `[pending]`, `**Plan reworks:** N` incrementato; `verification.md` invalidato meccanicamente dall'hash dell'albero.
- Header: `**Verified at:** <short-sha> (<data>)[, dirty tree]`, `**Complexity:** N (profile)`, `**App:**` copiato da `task.md`; sezioni nuove `## Test plan`, `## Architecture impact`, `**Parallel waves:**` (in Architecture decisions).

### Agenti, script, adapter, routing

- **Agenti (condizionali, solo interattivo):** `plan-reviewer` (Step 4f, profilo `standard`/`thorough`, max 2 round, `model: opus` su `thorough`; protocollo `lead-review.md`, log `gate --gate plan-review`), `finding-validator` in mode `plan`.
- **Follow-up ([ADR 0049](../adr/0049-follow-ups-registry.md)):** ciò che il piano lascia fuori va in `devflow/follow-ups.md` con `scripts/follow-ups.sh add --from plan` (Step 6); ship registra i finding Suspected e gli Optional da tenere (Step 5), pr le eccezioni documentate (Step 6, `skills/devflow-pr/references/follow-ups.md`); `devflow.task FU-NNN` parte da una voce e la promuove.
- **Bozze alternative (Step 4d+, solo `thorough`):** due File List con vincoli opposti — A minimo diff, B massimo riuso del registry — confrontate in una tabella di al massimo 10 righe; sceglie l'utente (o un mix), l'alternativa scartata resta come una riga in `## Architecture decisions`; in run mode si prende A e si registra B in `## Decision flags`. `plan-reviewer` rivede solo la bozza scelta.
- **Esplorazione:** domande strutturali index-first; senza MCP di indice e con più di un paio di ricerche, un subagent read-only restituisce una mappa ≤ 60 righe e il contesto principale apre solo le righe citate (`references/token-economy.md` → Delegated exploration).
- **Script:** `skills/devflow-plan/scripts/check-plan.sh` (lint strutturale; ogni voce `[route: light]`, propria o ereditata dalla slice, deve avere il brief in 4 parti con file o comando di test esatto tra backtick, altrimenti violazione; `--fix` la promuove a `[route: mid]`, così haiku non riceve brief ambigui); `devflow-state.sh resolve | set plan ready | lint plan | waves | gate | sync | handoff`; `playbook.sh query` (se esiste `devflow/playbook.md`); `gh pr list --search` (overlap check, se `gh` disponibile).
- **Adapter:** `ADAPTER.md` (Technology skills, MCP), `adapters/<stack>/steps/plan.md` (sezioni extra, dependency ordering, localization).
- **Routing:** `devflow.task` (marker di chiarimento), `devflow.implement`.

### Reference caricate

`skills/devflow-plan/assets/plan-template.md`, `skills/devflow-plan/references/consistency-check.md`, `skills/devflow-plan/assets/data-model-template.md`, `skills/devflow-plan/references/{constitution-gate,planning-rules,revise-and-run-mode,conditional-steps,anti-patterns}.md`, `skills/devflow-plan/assets/notify-template.md`; globali: `adapter-resolution.md`, `token-economy.md`, `complexity-scoring.md`, `design-skill.md`, `lead-review.md`, `model-selection.md` (tag `[route:]`), `run-mode.md`, `state-machine.md` (handoff).

---

## devflow.implement

### Scopo, trigger, quando NON usarla

- **Scopo:** implementare tutti i file della File List di `plan.md` secondo le convenzioni di architettura, nell'ordine dato, con validazione MCP. Terzo step.
- **Trigger:** `/devflow.implement`, esecuzione di `plan.md`.
- **Quando NON usarla:** manca `plan.md`; branch corrente non creato dal base branch (`devflow-state.sh base`); modifiche non committate estranee alla feature; errori irrisolti di un'implementazione parziale precedente. Gli artefatti DevFlow in `devflow/features/` non bloccano.

### Contratto di input

- `plan.md` esiste; **Status** ∈ `ready | implementing` (`implementing` = riprende dalla prima entry `[pending]`) — oppure `implemented | beautified | tested | shipped` **con** `--fix`.
- `## File List` non vuota (almeno un `###`) e `## Traceability` non vuota.
- `devflow-state.sh lint plan [NNN]` exit 0.
- `devflow-state.sh drift`: se file pianificati sono cambiati dopo `**Verified at:**`, riverificare solo quelle entry; contraddizione → `devflow.plan` (interattivo) o `## Decision flags` / blocco (run mode).
- Argomenti: `[optional-plan-path]`, `--slice <N>`, `--sequential`, `--fix <findings|files>`.

### Modalità

- **DAG orchestrato (ADR 0032, default su `standard`/`thorough` interattivo)** quando mancano `--sequential`/`--slice`, l'host supporta subagent e `devflow-state.sh waves [NNN] --json` ha ≥2 slice in almeno un'onda (`skills/devflow-implement/references/orchestration.md`): conferma del DAG una volta, `Slice 1` (contratti) nel contesto principale, poi coda per disponibilità sulle `.ready_slices` (`scheduling: availability` default, `wave` = barriera per onda; `max_slices` default 3, mai oltre `DEVFLOW_MAX_FANOUT`) con un subagent `slice-implementer` per slice (modello da `[route:]`, subset di playbook `--max 3`). Ogni slice completata viene marcata `[done]` subito (`mark-done` + `slice-log`) e sblocca le dipendenti; l'orchestratore riconcilia `DEVIATIONS:`/`FLAGS:`/`REGISTRY:`. Slice fallita → un salto di tier, poi ladder.
- **Sequenziale:** profilo `quick`, `--sequential`, piano senza slice, onde di una sola slice o host senza subagent — File List in ordine, entrando in una slice solo quando le sue `deps:` sono `[done]`. Le foglie `[P]` dopo `Slice 1` possono andare a subagent general-purpose nella capacità residua (`build-discipline.md`).
- **`--slice <N>`:** implementa solo `Slice <N>` (dopo aver verificato che le slice in `deps:` siano `[done]`), esegue Step 5–6 e checkpoint, marca le entry `[done]`, lascia `**Status:** implementing` finché restano slice `[pending]`, e si ferma per review umana proponendo un subject di commit (mai commit automatico).
- **`--fix` (re-entry):** chiamata da `devflow.ship` (fix loop), `devflow.backprop` Step 5 o dall'utente. Lista di finding vuota → stop. Entry: `set plan implementing`. Modifica solo i file citati (+ chiamanti diretti se cambia un contratto); nuovo file necessario → entry `[done]` + riga Traceability + `## Deviations`. Salta creazione branch (solo verifica) e Step 7 (salvo elemento condiviso cambiato). **Mai** modifica i test di `test-author` (`.test-owned`, ADR 0034). Esegue Step 5–6 sui file toccati (+ Step 7c in delta se cambiano contratti pubblici), esce con Step 8 (`implemented`). Non salta mai `devflow.test`. Regole complete: `skills/devflow-implement/references/reentry-and-docs.md`.

### Flusso

```mermaid
flowchart TD
    S0(["/devflow.implement [plan] [--slice N] [--sequential] [--fix findings]"]) --> IC{"Input contract OK?<br/>(status, File List, Traceability, lint, drift)"}
    IC -->|"no"| STOP0(["Stop, report"])
    IC -->|"drift contraddittorio"| DR{"Run mode?"}
    DR -->|"no"| RP(["→ devflow.plan"])
    DR -->|"sì"| DFL["## Decision flags o blocco"]
    IC -->|"sì"| FX{"--fix?"}
    FX -->|"sì"| FXE["set plan implementing<br/>scope = file dei finding"] --> I0
    FX -->|"no"| I0
    I0["Step 0 - Resolve adapter<br/>ADAPTER.md + steps/implement.md"] --> I1
    I1["Step 1 - Read docs<br/>handoff.md non consumato (prima), plan.md, constitution, registry,<br/>playbook.sh query; [ui]: ui-guidelines + impeccable o DESIGN.md"] --> RU{"Reuse pre-check:<br/>candidato ≥70% non deciso nel piano?"}
    RU -->|"sì"| SURF(["Stop, segnala all'utente"])
    RU -->|"no"| I2["Step 2 - MCP usage"]
    I2 --> I3{"Step 3 - Branch"}
    I3 -->|"già sul feature branch"| I4
    I3 -->|"altro branch"| SW["git switch type/NNN_name"] --> I4
    I3 -->|"non esiste"| DIRTY{"Modifiche bloccanti?"}
    DIRTY -->|"sì"| ASKS(["Chiedi stash/commit"])
    DIRTY -->|"no"| BR["devflow-state.sh branch type/NNN_name"] --> I4
    I4{"Step 4 - Status ready?"}
    I4 -->|"sì"| TAG["git tag -f devflow-checkpoint/branch/implement<br/>set plan implementing<br/>product-status in-progress"] --> MODE
    I4 -->|"implementing / re-entry"| MODE
    MODE{"DAG orchestrato?<br/>(standard/thorough, subagent,<br/>≥2 slice in un'onda)"}
    MODE -->|"sì"| ORC["Slice 1 nel main context →<br/>coda .ready_slices → slice-implementer per slice<br/>mark-done appena finisce; riconcilia DEVIATIONS/FLAGS/REGISTRY"] --> DEV
    MODE -->|"no"| LOOP
    LOOP["Implementa file in ordine File List<br/>(verify-criteria first; fix/: 001 deve fallire prima,<br/>tra red on / red off; [P] → subagent se c'è capacità)"] --> DEV
    DEV{"Deviazione?"}
    DEV -->|"confinata"| LOGD["Append a ## Deviations"] --> CK
    DEV -->|"shape-changing"| ESC(["Stop → escalation Level 4/5"])
    DEV -->|"nessuna"| CK
    CK{"Fine slice o 5 file?"}
    CK -->|"sì"| CKP["mark-done paths<br/>checkpoint --step devflow.implement --slice<br/>Step 5 codegen (cond.) + Step 6 format/analyze via verify-stamp"] --> PRESS
    CK -->|"no"| PRESS
    PRESS{"Context pressure?<br/>(warning compaction o >20 file)"}
    PRESS -->|"sì"| HO(["Scrivi handoff.md<br/>→ restart + devflow.resume"])
    PRESS -->|"no"| MORE{"Altri file?"}
    MORE -->|"sì"| LOOP
    MORE -->|"no"| SL{"--slice N con slice pending?"}
    SL -->|"sì"| SLS(["Stop per review umana<br/>propone commit subject; Status resta implementing"])
    SL -->|"no"| I56["Step 5 codegen + Step 6 format/analyze finali<br/>errori: max 3 tentativi → escalation ladder"]
    I56 --> PH["Pre-handoff checklist adapter<br/>(ogni voce con evidenza)"]
    PH --> I7["check-scope.sh<br/>Step 7 - Registry update<br/>(mandatory subito, proposte dopo conferma)"]
    I7 --> I7b["Step 7b - Riconcilia ## Deviations<br/>([discarded] per tentativi abbandonati)"]
    I7b --> I7c["Step 7c - docs-packet.sh → doc-keeper (se trigger)<br/>sync/managed in ## Docs, proposte → docs-proposals.md<br/>docs-index + format, docs-packet.sh log"]
    I7c --> I8["Step 8 - set plan implemented<br/>+ handoff write (confine) + notify"]
    I8 --> RM{"Run mode?"}
    RM -->|"sì"| ORCH(["Ritorna all'orchestratore"])
    RM -->|"no"| BO{"Offerta beautify<br/>(--fix: solo se UI/convenzioni)"}
    BO -->|"sì"| BEA(["Esegue devflow-beautify"])
    BO -->|"no"| TST(["→ devflow.test"])
```

### Gestione errori (escalation ladder)

Codegen/format/analyze: max 3 tentativi materialmente diversi (Level 1) → Level 2 debug mode (max 2 ipotesi) → Level 3 re-approach → Level 4 decompose (approvazione utente; in run mode si salta a Level 5) → Level 5 `set plan blocked` + stuck-report. Un workaround shape-changing salta direttamente a Level 4/5.

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | `plan.md`, `task.md` (`**Branch:**`), `.devflow-state.json` | contract, 1, 3 |
| Letto (cond.) | `handoff.md` (non consumato → `handoff consume`), `devflow/playbook.md` (via `playbook.sh query --step implement`) | 1 |
| Letto | `skills/devflow-implement/references/{context-loading,build-discipline,reentry-and-docs}.md`; `orchestration.md` (modalità DAG) | 1, 4 |
| Letto | `adapter-resolution.md`, `ADAPTER.md`, `adapters/<stack>/steps/implement.md` | 0 |
| Letto | `devflow/context/constitution.md`, `devflow/context/registry.md`, un esempio in-repo per pattern | 1 |
| Letto (cond.) | `devflow/design/ui-guidelines.md` (`apps/<app>.md`), `DESIGN.md` (+ `<app>/`), `design-skill.md` (batch `[ui]`) | 1 |
| Letto (cond.) | `.devflow-run.json` | 1, 4, 8 |
| Scritto | tutti i file della File List | 4 |
| Scritto | `plan.md`: marker `[done]`, `**Status:**`, `## Deviations`, `## Decision flags` (run mode) | 4, 7b, 8 |
| Scritto | `devflow/features/[NNN]_[feature-name]/.checkpoint.json` (via `checkpoint`) | bordo slice |
| Scritto (cond.) | `devflow/features/[NNN]_[feature-name]/handoff.md` | confine Step 8, pressione di contesto, `slice_break_files`, pausa utente |
| Scritto | `devflow/context/product.md` (riga `in-progress` via `product-status`) | 4 |
| Scritto | `devflow/context/registry.md` | 7 |
| Scritto (cond.) | doc `sync`/`managed` dichiarati in `config.md` `## Docs`, `docs-proposals.md`, `devflow/**/README.md` | 7c |
| Letto/scritto | `.devflow-docs-packet.md` (via `docs-packet.sh`) | 7c |
| Scritto | `.devflow-verify/<name>.log` + stamp (via `verify-stamp.sh`) | 6 |
| Side effect | tag git `devflow-checkpoint/<branch>/implement` | 4 |

### Transizioni di stato

- `ready → implementing` (Step 4, prima del primo file; non su resume/re-entry).
- `implemented | beautified | tested | shipped → implementing` (`--fix`, all'ingresso).
- `implementing → implemented` (Step 8). Con `--slice` lo Status resta `implementing` finché restano slice `[pending]`.
- `→ blocked` (escalation Level 5).

### Agenti, script, adapter, routing

- **Agenti:** `slice-implementer` (modalità DAG, interattivo), `doc-keeper` (Step 7c, se `docs-packet.sh` trova target), subagent general-purpose per le foglie `[P]` nella capacità residua (in run mode / senza subagent tutto inline). Skill di design `impeccable` per batch `[ui]` se disponibile.
- **Script:** `devflow-state.sh resolve | base | branch | lint plan | waves | drift | set | product-status | mark-done | checkpoint | red | handoff | slice-log`; `verify-stamp.sh run format|analyze|lint|codegen`; `skills/devflow-implement/scripts/check-scope.sh`; `playbook.sh query`; `docs-packet.sh` (+ `log`); `docs-index.sh`.
- **Adapter:** `ADAPTER.md` (Technology skills, MCP), `adapters/<stack>/steps/implement.md` (skill load matrix, comandi, pre-handoff checklist).
- **Routing:** `devflow-beautify` (offerta Step 8), `devflow.test`, `devflow.learn` (idee "while I'm here"), `devflow.resume` (ripresa), `devflow.plan` (drift contraddittorio).

### Reference caricate

`skills/devflow-implement/assets/notify-template.md`, `skills/devflow-implement/assets/registry-update-template.md`, `skills/devflow-implement/references/{context-loading,build-discipline,reentry-and-docs,orchestration,branch-setup,ui-batches,anti-patterns}.md`; globali: `adapter-resolution.md`, `escalation-ladder.md`, `state-machine.md` (handoff), `token-economy.md`, `design-skill.md`, `model-selection.md`, `run-mode.md`.

---

## devflow-beautify

### Scopo, trigger, quando NON usarla

- **Scopo:** rifinire l'output di implement: leggibilità/semplificazione, convenzioni, consistenza dei design token, layout responsive, accessibilità di base. Correttezza, sicurezza e performance restano a `devflow.ship`. Step opzionale tra implement e test.
- **Trigger:** **non è uno slash command** (`user-invocable: false`). Entra dallo Step 8 di `devflow.implement` (l'utente accetta l'offerta) o è concatenata da `devflow.run` / `devflow.auto`.
- **Quando NON usarla:** implement non eseguito; analyze ancora in errore; scope su codice preesistente; profilo `quick` (→ `devflow.test`, `implemented → tested` è legale).

### Contratto di input

- `devflow.implement` eseguito con almeno un file creato/modificato.
- `plan.md` esiste.
- `verify-stamp.sh run analyze -- <cmd>` exit 0 (saltato se lo stamp di implement è fresco).
- Argomento: path di `plan.md` passato dal chiamante, altrimenti `resolve`. Senza summary di implement (nuova sessione) lo scope sono le entry `[done]` della File List.

### Flusso

```mermaid
flowchart TD
    S0(["Entrata da implement Step 8 / devflow.run / devflow.auto"]) --> IC{"Input contract OK?"}
    IC -->|"no"| STOP0(["Stop, report"])
    IC -->|"sì"| B0["Step 0 - Resolve adapter<br/>ADAPTER.md + steps/beautify.md"]
    B0 --> B1["Step 1 - handoff.md non consumato (prima),<br/>constitution, registry"]
    B1 --> B2["Step 2 - Scope = solo file di implement"]
    B2 --> B2b["Step 2b - Legge prima i test presenti"]
    B2b --> B2c["Step 2c - Salta blocchi<br/>devflow-beautify-ignore-start/end (solo FYI)"]
    B2c --> B3{"Step 3 - Profilo Complexity"}
    B3 -->|"quick"| SKIP(["Non gira → devflow.test"])
    B3 -->|"standard / thorough"| AX["Analizza tutti i file sui 5 assi<br/>(analysis-axes.md; DESIGN.md per token)"]
    AX --> B4["Step 4 - Applica miglioramenti certi<br/>(stile, token, import, naming, silent-catch, Critical)"]
    B4 --> OP{"Miglioramenti opinabili?"}
    OP -->|"run mode"| FLAG["Log in ## Decision flags<br/>(decision: not applied)"] --> DC
    OP -->|"interattivo"| ASK["Una sola AskUserQuestion multiSelect<br/>(max 4 domande per tipo)"] --> APP["Applica solo le opzioni scelte"] --> DC
    OP -->|"nessuno"| DC
    DC{"Dead code nei file toccati"}
    DC -->|"sicuro"| RMV["Rimuovi"] --> B5
    DC -->|"impatta chiamanti esterni o barrel"| ASKD["Chiedi: remove now?"] --> B5
    DC -->|"nessuno"| B5
    B5["Step 5 - verify-stamp run format / analyze / codegen"] --> ERR{"Errori?"}
    ERR -->|"sì"| LAD["Max 3 tentativi → escalation ladder"] --> B5
    ERR -->|"no"| B6["Step 6 - set plan beautified<br/>+ handoff write (confine) + notify"]
    B6 --> RM{"Run mode?"}
    RM -->|"sì"| ORCH(["Ritorna all'orchestratore"])
    RM -->|"no"| NXT(["→ devflow.test"])
```

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | file del summary di implement (o entry `[done]`) | 2 |
| Letto | `plan.md` (`**Complexity:**`) | contract, 3 |
| Letto | `adapter-resolution.md`, `ADAPTER.md`, `adapters/<stack>/steps/beautify.md` | 0 |
| Letto | `devflow/context/constitution.md`, `devflow/context/registry.md` | 1 |
| Letto (cond.) | `DESIGN.md` / `DESIGN.md`, `.devflow-run.json`, `skills/devflow-beautify/references/analysis-axes.md`, `skills/devflow-beautify/references/anti-patterns.md` | 3, 4 |
| Scritto | miglioramenti ai soli file esistenti (nessun file nuovo) | 4 |
| Scritto | `plan.md` `**Status:** beautified`, `## Decision flags` (run mode) | 4, 6 |
| Letto / scritto (cond.) | `handoff.md` (consumo a Step 1, handoff di confine a Step 6) | 1, 6 |

### Transizioni di stato

- `implemented → beautified` (Step 6). Errore irrisolto → `blocked` via escalation ladder (reset di resume: `implemented`).

### Agenti, script, adapter, routing

- **Agenti:** nessuno.
- **Script:** `devflow-state.sh resolve | set plan beautified | handoff`; `verify-stamp.sh run format|analyze|codegen` (e `check analyze` nella completion checklist).
- **Adapter:** `adapters/<stack>/steps/beautify.md` (comandi, assi stack-specific) + technology skills.
- **Routing:** `devflow.test`.

### Reference caricate

`skills/devflow-beautify/references/{analysis-axes,improvement-rules,anti-patterns}.md`; globali: `adapter-resolution.md`, `escalation-ladder.md`, `complexity-scoring.md`, `run-mode.md`.

---

## devflow.test

### Scopo, trigger, quando NON usarla

- **Scopo:** scrivere ed eseguire test unit + integration/E2E per la feature secondo la sezione Test dell'adapter, con retry limitati, poi verifica goal-backward degli AC e scrittura di `verification.md` legato all'albero. Quinto step.
- **Trigger:** `/devflow.test`, validazione dopo beautify.
- **Quando NON usarla:** analyze/typecheck ancora in errore; né implement né beautify eseguiti; test di feature preesistenti non toccate.

### Contratto di input

- `devflow.implement` (e opzionalmente beautify) eseguito; `plan.md` esiste.
- `verify-stamp.sh run analyze -- <cmd>` exit 0 (saltato se lo stamp di beautify è fresco).
- Argomenti: `[optional-plan-path]`, `--changed <files>` (fix loop di ship, profili `quick`/`standard`).

### Flusso

```mermaid
flowchart TD
    S0(["/devflow.test [plan] [--changed files]"]) --> IC{"Input contract OK?"}
    IC -->|"no"| STOP0(["Stop, nessun file di test scritto"])
    IC -->|"sì"| T0["Step 0 - Resolve adapter<br/>ADAPTER.md + steps/test.md"]
    T0 --> T1["Step 1 - handoff.md non consumato (prima),<br/>constitution, registry"]
    T1 --> T2["Step 2 - Scope per profilo<br/>quick: happy + 1 regressione per AC<br/>standard: + ≥1 error path per surface<br/>thorough: + edge case (testing-patterns.md)"]
    T2 --> T2b{"Step 2b - Coverage gap check<br/>+ ac-coverage.sh — run mode?"}
    T2b -->|"interattivo"| INV["Riporta inventario gap"] --> TB
    T2b -->|"run mode"| CG["Solo gap → verification.md ## Coverage gaps"] --> TB
    TB["Step 3 - test-brief.sh → .devflow-test-brief.md<br/>(solo AC, Test plan, contratti Slice 1, selettori)"] --> TA
    TA["Dispatch test-author (sonnet; opus su thorough)<br/>test-brief.sh register; senza subagent: inline<br/>solo dal brief + nota single context"]
    TA --> RUN["Step 5 - verify-stamp run test / test:scope<br/>smoke E2E per profilo: e2e:scope una volta, --input spec<br/>thorough + config-cmd mutation → run mutation"]
    RUN --> OK{"Test verdi?"}
    OK -->|"E2E rosso dopo 3 fix"| QUA["Append a devflow/test-quarantine.md<br/>AC → PARTIAL (L4b: quarantined), niente ladder"] --> T6b
    OK -->|"test-author vs codice vs spec"| ARB["Step 6 - Arbitrato su AC di task.md<br/>(finding-validator se ambiguo, max 2 round)<br/>→ implement --fix · test-author · backprop"] --> RUN
    OK -->|"no, tentativo < 3"| RETRY["Tentativo 1: analizza (Paired Control)<br/>2: mock/dipendenze 3: root cause<br/>+ checkpoint --error"] --> RUN
    OK -->|"no, 3 tentativi"| LAD["Escalation: L2 debug → L3 re-approach → L5 blocked"]
    OK -->|"pressione contesto"| HO(["handoff.md → restart + devflow.resume"])
    OK -->|"sì"| T6b
    T6b{"Step 6b - --changed e verification.md esistente<br/>e non thorough?"}
    T6b -->|"sì"| PART["Riverifica solo AC con file intersecati<br/>altre righe: carried over"] --> LV
    T6b -->|"no"| FULL["Verifica completa di tutti gli AC"] --> LV
    LV["Per AC: L1 Existence, L2 Substantive, L3 Wired<br/>L4a runtime, L4b UI/browser/mobile<br/>(+ clause pinning, break-it, canonical edges)"]
    LV --> TREE["Stamp format fresco, TREE = verify-stamp.sh tree<br/>verification.md con Tree + ## Test independence<br/>(test-brief.sh audit: barrier_reads)"]
    TREE --> FAIL{"Qualche FAIL?"}
    FAIL -->|"gap implementazione"| LAD1["Fix (ladder da Level 1) o report"]
    FAIL -->|"gap di spec"| BP(["Suggerisci devflow.backprop"])
    FAIL -->|"no"| T7["Step 7 - set plan tested<br/>(rifiuta se verification.md manca/FAIL/Tree stale)<br/>+ handoff write (confine)"]
    T7 --> RM{"Run mode?"}
    RM -->|"sì"| ORCH(["Ritorna all'orchestratore"])
    RM -->|"no"| NXT(["Notify con stamp lines → /devflow.ship"])
```

### Test author, smoke E2E e quarantena (Step 3–6)

- **Separazione dell'autore (ADR 0034):** `test-brief.sh [NNN]` scrive `.devflow-test-brief.md` con soli AC (+ tag `[e2e]`/`[api]`/`[unit]`), `## Test plan`, contratti e firme pubbliche di `Slice 1`, selettori UI e helper di test — mai corpi di implementazione o deviazioni. `test-author` scrive i test leggendo solo il brief; i path vengono registrati (`test-brief.sh register`, marker `.test-owned`). L'implementer non può riscrivere quei test (`pre-scope-guard.sh`: nega in run mode, avvisa in interattivo). Un conflitto codice/test/spec si arbitra sulle parole dell'AC e si registra con `test-brief.sh log --phase arbitration`.
- **Smoke E2E per profilo (ADR 0033):** `quick` opzionale; `standard` ≥1 spec sul flusso primario (`UC-1`); `thorough` 1 spec per UC attivo. Web: Playwright (`e2e/*.spec.ts`); NestJS: Supertest (`test/*.e2e-spec.ts`); Flutter: Maestro o `integration_test`. Un AC `[e2e]`/`[api]` senza spec o target eseguibile → `PARTIAL`, mai `FAIL`.
- **Politica di esecuzione E2E (ADR 0033 emendato / 0039):** ogni spec gira **una volta**, timbrata sui propri file (`verify-stamp.sh run e2e:<scope> --input <spec> [--input <page-object/fixture>]`) e non viene rilanciata finché quei file non cambiano. Su fallimento: fix della causa (mai `retry(N)`), al massimo **3 tentativi** per spec; poi riga `path | reason | date | feature` in `devflow/test-quarantine.md`, AC coperti `PARTIAL` (`L4b: quarantined`) e si prosegue, senza escalation ladder.
- **Mutation (opzionale):** su `thorough`, se `devflow-state.sh config-cmd mutation` restituisce un comando, `verify-stamp.sh run mutation -- <cmd>` dopo i test di dettaglio; chiave assente → skip.

### Step 6b — verifica goal-backward e tree stamp

Da `references/verification-levels.md`:

| Livello | Domanda | Come |
| --- | --- | --- |
| L1 Existence | file/simboli/route esistono? | lookup mirato (index o `grep -n`) |
| L2 Substantive | niente stub? | un `grep -nE 'TODO\|FIXME\|not implemented\|placeholder'` sui file della Traceability |
| L3 Wired | raggiungibile nell'app? | uso fuori dal file che lo definisce, registrazione route/provider (import da barrel non basta) |
| L4a Runtime | backend/CLI end-to-end | target `Verify (runtime)` dell'adapter; nessun target → `N/A` |
| L4b UI | UI/mobile end-to-end | Playwright / Maestro / agente browser-device; nessun runner → `N/A` |

Profondità per profilo: `quick` → L1–L3; `standard` → L1–L3 + L4 se definiti + clause pinning (`file:line`); `thorough` → L4 obbligatorio (target mancante → PARTIAL) + break-it probe e canonical edges. Verdetti: **PASS**, **FAIL** (L1–L3 falliti, L4 eseguito e fallito, o nessuna asserzione che pinni l'AC, o AC senza riga Traceability), **PARTIAL** (L1–L3 ok + pinned, L4 `N/A`). AC "none left" (rimozioni/rinomine): si esegue il comando di ricerca registrato e servono zero hit.

`verification.md` contiene `**Tree:**` = hash di `verify-stamp.sh tree` (albero tracked + untracked, esclusi `devflow/` e file `.devflow-*`). Prima di scriverlo lo stamp `format` deve essere fresco, così l'hook Stop non riformatta file dopo la scrittura. `set plan tested` e poi `set plan shipped` rifiutano un `**Tree:**` mancante o diverso: qualsiasi modifica al codice dopo il test invalida meccanicamente la verifica.

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | file del summary implement/beautify, `plan.md` (Complexity, Traceability), `task.md` (Acceptance criteria); allo Step 6b i file nominati dalla Traceability in un unico batch di letture parallele | 2, 3, 6b |
| Letto | `adapter-resolution.md`, `ADAPTER.md`, `adapters/<stack>/steps/test.md` | 0 |
| Letto | `devflow/context/constitution.md`, `devflow/context/registry.md`; `handoff.md` se non consumato | 1 |
| Letto (opt.) | `@devflow/references/testing-patterns.md`, `.devflow-test-summary.json` (solo cross-check) | 2, 3 |
| Scritto / letto | `.devflow-test-brief.md` (`test-brief.sh`; unica fonte di `test-author`) | 3 |
| Letto (cond.) | `verification.md` esistente (`--changed`) | 6b |
| Scritto | file di test (path per `adapters/<stack>/steps/test.md`), registrati in `.test-owned` | 3–6 |
| Scritto (cond.) | `devflow/test-quarantine.md` (spec E2E rosse dopo 3 fix) | 4 |
| Scritto | `.devflow-metrics/tests.jsonl` (via `test-brief.sh log`) | 6, 6b |
| Scritto | `.devflow-verify/<name>.log` + stamp | 3–6 |
| Scritto | `devflow/features/[NNN]_[feature-name]/verification.md` (incl. `## Coverage gaps` in run mode, `## Test independence`, `## Manual QA Steps` se UI o PARTIAL, nota single context se senza subagent) | 2b, 6b |
| Scritto | `.checkpoint.json` (`errors_tried` via `checkpoint --error`) | retry |
| Scritto (cond.) | `handoff.md` | pressione di contesto; confine a Step 7 |
| Scritto | `plan.md` `**Status:** tested` | 7 |

### Transizioni di stato

- `implemented → tested` oppure `beautified → tested` (Step 7, solo con test verdi + `verification.md` senza FAIL + `**Tree:**` corrispondente).
- `→ blocked` (Level 5).

### Agenti, script, adapter, routing

- **Agenti:** `test-author` (Step 3–6; `sonnet`, `opus` su `thorough`, `haiku` solo per subset unit `quick`/`light`), `finding-validator` (arbitrato ambiguo); eventuali agenti browser/device o MCP (Playwright, Chrome DevTools) per L4b.
- **Script:** `test-brief.sh` (senza sottocomando = genera il brief, `register`, `audit`, `log`); `skills/devflow-test/scripts/ac-coverage.sh`; `devflow-state.sh resolve | checkpoint | config-cmd | set plan tested | handoff`; `verify-stamp.sh run test|test:<scope>|e2e[:<scope>]|mutation|format|analyze`, `verify-stamp.sh tree`. Timeout: 15 min per `e2e*`, 30 min altrimenti (exit 124).
- **Adapter:** `adapters/<stack>/steps/test.md` (placement, framework, coverage, comandi, `test-coverage-threshold`), `Verify (runtime)`.
- **Routing:** `devflow.ship` (unico next step, "no menu"), `devflow.backprop` (gap di spec o AC ambiguo in arbitrato), `devflow.implement --fix` (arbitrato `code`), `devflow.resume`.

### Reference caricate

`skills/devflow-test/references/{goal-backward-verification,e2e-policy,failure-handling,anti-patterns}.md`, `skills/devflow-test/assets/report-template.md`; globali: `verification-levels.md`, `escalation-ladder.md`, `state-machine.md` (handoff), `complexity-scoring.md`, `token-economy.md`, `testing-patterns.md`, `adapter-resolution.md`, `run-mode.md`.

---

## devflow.ship

### Scopo, trigger, quando NON usarla

- **Scopo:** gate pre-merge. Dispatch in parallelo di 1–2 agenti di review secondo il profilo, un unico **Ship Gate Report** sintetizzato, gate sui finding, routing verso `devflow.pr`. La copertura test è già provata da `verification.md`: ship rivede il codice, non la copertura.
- **Trigger:** `/devflow.ship`, "ready to ship?", dopo `devflow.test` e prima di `devflow.pr`.
- **Quando NON usarla:** `plan.md` Status ≠ `tested`; hotfix (`devflow.hotfix` non ha ship gate).

### Contratto di input

- `task.md`, `plan.md` esistono; `plan.md` Status == `tested`.
- `verify-stamp.sh check 'test*'` passa (stale/fallito → codice cambiato dopo test → `devflow.test`).
- `verification.md` presente, zero FAIL, `**Tree:**` == `verify-stamp.sh tree`.
- `verify-stamp.sh run analyze` pulito (saltato se fresco).
- **Check di stack (solo warning):** `adapters/<adapter>/scripts/check-<adapter>.sh --warn <app-path>` se presente, per ogni app risolta; i finding entrano nel report come contesto non bloccante.
- Profilo da `**Complexity:**` (mancante → `standard`).
- **Rigor ratchet (cond.):** se `.devflow-instincts.shared.yaml` ha voci `check_cmd`, avvia `devflow.learn check` in background; check oltre `ratchet_max` (o exit ≠ 0 senza ratchet) = finding **Required**.
- Argomento: note opzionali per i reviewer.

### Profili e roster

| Profilo | Roster |
| --- | --- |
| `quick` | `code-reviewer` (tutti e sette gli assi, sicurezza inclusa) |
| `standard` | `code-reviewer` · `security-auditor` |
| `thorough` | `code-reviewer` · `security-auditor`, entrambi `model: opus` (Antigravity `Model: 'pro'`) |

### Flusso

```mermaid
flowchart TD
    S0(["/devflow.ship [note]"]) --> IC{"Input contract OK?<br/>(tested, stamp test*, verification.md + Tree, analyze)"}
    IC -->|"no"| STOP0(["Stop → devflow.test"])
    IC -->|"sì"| RAT["Check di stack --warn (advisory)<br/>Ratchet: devflow.learn check in background (cond.)<br/>handoff.md non consumato → consume"]
    RAT --> PRE{"Step 0b - review-packet.sh --precheck"}
    PRE -->|"stop: diff vuoto"| STOPE(["Niente da spedire"])
    PRE -->|"skip: già shipped a questo tree"| S5
    PRE -->|"light: solo docs"| P1
    PRE -->|"review"| P1
    P1["Step 1 - review-packet.sh NNN --profile p --roster agenti<br/>→ .devflow-review-packet.md, tree hash<br/>(light: solo code-reviewer)"]
    P1 --> FAN["Dispatch parallelo: code-reviewer (+ security-auditor)<br/>thorough: + silent-failure-hunter / test-analyzer se il diff li giustifica"]
    FAN --> S2["Step 2 - Collect report + ratchet"]
    S2 --> S3["Step 3 - Synthesize: merge, dedupe file:line,<br/>Rework più alto, Reviewer Disagreements,<br/>Open Decision Flags"]
    S3 --> BLK{"Critical o Required?"}
    BLK -->|"no"| S5
    BLK -->|"sì"| S3b["Step 3b - finding-validator<br/>DISCARDED → Discarded by validator<br/>CONFIRMED → mantiene Rework"]
    S3b --> S3c["Step 3c - test-author prove mode (ADR 0044)<br/>correttezza confermata → test che fallisce?<br/>sì = proven (blocca) · no = suspected"]
    S3c --> S4{"Step 4 - Gate (gate-and-fix-loop.md, review-log):<br/>Rework più alto confermato"}
    S4 -->|"spec"| BP(["Stop → devflow.backprop<br/>(run mode: major → hard stop)"])
    S4 -->|"plan"| RV{"Run mode e Plan reworks ≥ 1?"}
    RV -->|"sì"| BLKD(["set plan blocked + stuck-report"])
    RV -->|"no"| RVP(["Stop → devflow.plan --revise findings<br/>(run mode: hard stop)"])
    S4 -->|"implement + Critical"| CRIT{"Utente chiede fix?<br/>(run mode: mai)"}
    CRIT -->|"no"| STOPC(["Stop, presenta report"])
    CRIT -->|"sì"| LOOP
    S4 -->|"implement, solo Required"| REQ{"Run mode?"}
    REQ -->|"interattivo"| ASKR{"Fix prima del PR o eccezioni documentate?"}
    ASKR -->|"fix"| LOOP
    ASKR -->|"procedi"| EXC["Eccezioni → ## Decision flags"] --> S5
    REQ -->|"run mode"| BUMP{"devflow-state.sh run bump<br/>exit 3 = cap?"}
    BUMP -->|"cap, devflow.run"| STOPR(["Presenta report, ritorna controllo"])
    BUMP -->|"cap, devflow.auto"| EXC
    BUMP -->|"ok"| LOOP
    S4 -->|"solo Nit/FYI o nessuno"| S5
    LOOP["Step 4b - Fix loop<br/>1. devflow.implement --fix findings<br/>2. devflow.test --changed files (thorough: completo)<br/>(run mode: un solo step-runner)"]
    LOOP --> TOK{"Test verdi, zero FAIL?"}
    TOK -->|"no"| STOPF(["Stop loop, report + escalation; mai shipped"])
    TOK -->|"sì"| RR["Re-review delta: review-packet.sh --since tree precedente<br/>roster = code-reviewer + agenti con finding corretti<br/>(thorough: packet completo)"]
    RR --> S2
    S5["Step 5 - Lessons: run | skip<br/>(metrics.sh --retro; run → devflow.learn log ≤3 instinct,<br/>promote → ## Registry promotions, mai registry.md)"]
    S5 --> PB["Playbook: finding implement corretti → playbook.sh add candidate<br/>(max 3), recurrence / seen su [playbook:AP-NNN]<br/>+ advisory design sync (UI)"]
    PB --> AR["Architecture impact ≠ none → ARCHITECTURE.md<br/>+ validate-mermaid (prima dello stamp)"]
    AR --> SH["set plan shipped (+ Shipped tree)<br/>+ handoff write (confine)"]
    SH --> RT{"Modalità"}
    RT -->|"until ship / devflow.run"| STOPS(["Presenta report, stop: PR resta umana"])
    RT -->|"until pr / devflow.auto"| PRX(["Esegue devflow-pr"])
    RT -->|"interattivo"| PRI(["Ship gate passed → esegue devflow-pr"])
```

### Interazione con gli agenti

```mermaid
sequenceDiagram
    participant U as Utente
    participant S as devflow.ship
    participant RP as review-packet.sh
    participant CR as code-reviewer
    participant SA as security-auditor
    participant FV as finding-validator
    participant DS as devflow-state.sh
    S->>RP: NNN --profile p --roster "..."
    RP-->>S: .devflow-review-packet.md + tree hash
    par fan-out parallelo
        S->>CR: packet, adapter, note, roster
        S->>SA: packet, adapter, note, roster (standard/thorough)
    end
    CR-->>S: finding (read-only)
    SA-->>S: finding (read-only)
    S->>S: Synthesize Ship Gate Report
    alt Critical o Required presenti
        S->>FV: packet + lista numerata Critical/Required
        FV-->>S: CONFIRMED (rework) / DISCARDED
    end
    alt Rework implement con Required (interattivo)
        S->>U: Fix prima del PR o eccezioni?
        U-->>S: fix
        S->>S: implement --fix → test --changed
        S->>RP: --since tree precedente
    end
    S->>DS: set plan shipped
    DS-->>S: Shipped tree registrato
    S->>S: esegue devflow-pr
```

### Grader loop in run mode

Solo per verdetti Required-only con target `implement` (un Critical non entra mai nel loop autonomo). Ogni iterazione chiama `devflow-state.sh run bump`, che incrementa `ship_grader_iteration_count` in `.devflow-run.json` ed esce con 3 al raggiungimento di `ship_grader_iterations` (default 2). Al cap: sotto `devflow.run` presenta il report e restituisce il controllo; sotto `devflow.auto` i Required residui diventano eccezioni documentate in `## Decision flags` (poi nel corpo del PR) e si passa allo Step 5. Un Critical in qualsiasi iterazione è hard stop. Budget di rework `plan`: uno per feature; il secondo esegue `set plan blocked`.

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | `task.md`, `plan.md` (`**Complexity:**`, `## Decision flags`, `**Plan reworks:**`), `verification.md` | contract, 3, 4 |
| Letto (cond.) | `.devflow-instincts.shared.yaml`, `.devflow-run.json`, `DESIGN.md` / `PRODUCT.md` (`owner:` per l'advisory UI) | contract, 4b, 5 |
| Scritto | `.devflow-review-packet.md` (gitignored, via `review-packet.sh`) | 1, 4b |
| Letto (merge-base) | `devflow/context/constitution.md`, `devflow/playbook.md`, `devflow/config.md` `## Commands`, con `git show <merge-base>:<path>`: le regole del pacchetto sono quelle del base branch, le modifiche fatte sul branch finiscono in `## Rule changes on this branch` come codice da revisionare | 1, 4b |
| Scritto | `.devflow-run.json` (`ship_grader_iteration_count`, run mode) | 4b |
| Scritto | `plan.md`: `## Decision flags` (eccezioni), `**Lessons:**`, `## Registry promotions`, `**Status:** shipped` + `**Shipped tree:**` | 4, 5 |
| Scritto (cond.) | `.devflow-instincts.yaml` / `.devflow-instincts.shared.yaml` (Lessons `run`, `promote`) — **mai** `devflow/context/registry.md`, che fa parte dell'albero verificato (lo scrive `devflow.pr` Step 6) | 5 |
| Scritto (cond.) | `devflow/playbook.md` (`candidate`, `seen`, recurrence) | 5 |
| Scritto (cond.) | `ARCHITECTURE.md` / `<app>/ARCHITECTURE.md` (escluso dagli stamp) | 5 |
| Letto / scritto (cond.) | `handoff.md` (consumo a Step 1, confine a Step 5) | 1, 5 |
| Scritto | `.devflow-state.json` (via `devflow-state.sh`) | 5 |

### Transizioni di stato

- `tested → shipped` (Step 5; registra `**Shipped tree:** <hash>`).
- Fix loop: `tested → implementing → implemented` (implement `--fix`) `→ tested` (test, beautify saltato).
- `→ ready` tramite `devflow.plan --revise` (confermato); `→ blocked` al secondo rework `plan` in run mode.

### Agenti, script, adapter, routing

- **Agenti:** `code-reviewer`, `security-auditor` (`standard`/`thorough`), le lenti `silent-failure-hunter` (diff con gestione degli errori) e `test-analyzer` (diff con test) solo su `thorough`, `finding-validator` (mode `ship`), `test-author` (prove mode, Step 3c), `step-runner` (fix loop in run mode). Report che dichiarano modifiche = invalidi, si ridispatcha.
- **Prova (Step 3c, [ADR 0044](../adr/0044-blocking-correctness-findings-are-proven-by-a-failing-test.md)):** i Critical/Required di correttezza confermati dal validator vanno a `test-author` in modalità prove (serve un comando `test` in `## Commands`), che scrive un test black-box dall'input e dal risultato atteso del finding e lo esegue sotto `red on`. Se fallisce sull'asserzione il finding è **proven**, resta bloccante e il test diventa la regressione del fix (`test-brief.sh register`); altrimenti è **suspected**: compare nel report, in interattivo decide l'utente, in run mode non blocca e finisce in `## Decision flags`. Gli altri assi seguono l'ADR 0009.
- **`--comment` (P2-12):** se il branch ha già una PR/MR aperta (`scripts/vcs.sh number`), dopo lo Step 3c ogni finding Critical/Required confermato (mai suspected, Nit o scartati) diventa un commento inline con `scripts/vcs.sh review-comment`: review comment sulla riga a HEAD su GitHub, nota con permalink `blob/<sha>/<path>#L…` su GitLab; blocco `suggestion` solo per fix che sostituiscono esattamente le righe commentate; un errore di pubblicazione non blocca il gate.
- **Precheck (Step 0b):** `review-packet.sh --precheck` non scrive nulla e decide prima del fan-out: `stop` con diff vuoto, `skip` (si va allo Step 5) se `plan.md` è già `shipped` allo stesso tree (`devflow-state.sh check-shipped`), `light` per un diff di sola documentazione senza file di istruzione per agenti (solo `code-reviewer`, sempre almeno `sonnet`), `review` altrimenti.
- **Sintesi (Step 3):** un finding bloccante senza citazione verbatim della riga o con confidence sotto 80 non blocca il gate e finisce tra gli FYI insieme agli `### Unsure` dei reviewer. Nelle re-review dello Step 4b il dispatch passa i finding corretti in `<findings>` e dice che "nessun nuovo finding" è una risposta valida.
- **Script:** `review-packet.sh` (anche `--since <tree>`), `verify-stamp.sh check|run|tree`, `devflow-state.sh review-log` (con `--by-reviewer` e `--discarded-categories` per la precisione dei reviewer) `| run bump | set plan shipped | set plan blocked | handoff`, `metrics.sh --retro`, `playbook.sh add|seen|recurrence`, `validate-mermaid.sh`, `check-<adapter>.sh --warn`.
- **Skill concatenate:** `devflow-implement --fix`, `devflow-test --changed`, `devflow-learn log/promote/check`, `devflow-pr`; propone `devflow.backprop`, `devflow.plan --revise`.
- **Adapter:** adapter + working dir passati ai reviewer (`adapter-resolution.md`).

### Reference caricate

`skills/devflow-ship/references/{gate-and-fix-loop,anti-patterns}.md`, `skills/devflow-ship/assets/ship-gate-report.md`; globali: `security-threat-model.md`, `untrusted-content.md`, `complexity-scoring.md`, `adapter-resolution.md`, `token-economy.md`, `model-selection.md`, `run-mode.md`, `escalation-ladder.md`.

---

## devflow.pr

### Scopo, trigger, quando NON usarla

- **Scopo:** committare le modifiche, pushare il feature branch e aprire una PR verso il branch di default del repo. Ultimo step. Con `**Ticket:**` in `task.md`, lo Step 6 (3b) collega la PR al ticket: Standalone stampa i due riferimenti insieme, con `~~tracker` connesso commenta l'URL della PR sul ticket e lo sposta nello stato di review; un errore del tracker non blocca.
- **Trigger:** passo finale della pipeline (eseguito da ship) o `/devflow.pr`.
- **Quando NON usarla:** test unit/integration ancora rossi; analyze con warning/errori; branch non ribasato sul base aggiornato; voci di checklist non verificabili; codice cambiato dopo lo ship gate (`check-shipped` exit 2 → rilanciare `devflow.test` + `devflow.ship`).

### Contratto di input

- Feature branch `feat|fix|chore|doc|perf/[NNN]_[feature-name]`, `task.md`, `plan.md` (Status `shipped` con `**Shipped tree:**`).
- Argomento: note opzionali per il corpo del PR (vuoto → derivato da `task.md` + `plan.md`).

### Flusso

```mermaid
flowchart TD
    S0(["devflow.pr [note]"]) --> P0["Step 0 - Resolve adapter + steps/pr.md<br/>BASE_BRANCH = devflow-state.sh base"]
    P0 --> P1["Step 1 - Tipo commit dal prefisso branch<br/>(doc → docs)"]
    P1 --> P1b{"Step 1b - Cambi UI e runtime grafico?"}
    P1b -->|"sì"| SHOT["Screenshot in /tmp/devflow-ui-preview-NNN-name.png"] --> P2
    P1b -->|"no / headless"| P2
    P2{"Step 2 - check-shipped exit 2?"}
    P2 -->|"sì"| STOP1(["Hard stop: rilancia test + ship (--since shipped tree)"])
    P2 -->|"no"| CLN["open-pr.sh commit: rm .checkpoint.json, handoff.md,<br/>.devflow-docs-packet.md; git add path attesi<br/>(mai add . / -A), inattesi lasciati unstaged"]
    CLN --> NS{"Albero pulito / qualcosa in stage?"}
    NS -->|"pulito"| P3
    NS -->|"attesi sporchi, niente in stage"| STOP2(["Stop, report"])
    NS -->|"sì"| CMT["git commit -m type: descrizione"]
    CMT --> P3["Step 3 - verify-stamp run lint / analyze / test / build<br/>(fresh → skipped; in parallelo)"]
    P3 --> X{"Qualche ✗?"}
    X -->|"sì"| FIX["Fix e rilancia"] --> P3
    X -->|"no"| P4{"Step 4 - check-shipped ancora exit 0?"}
    P4 -->|"no"| STOP1
    P4 -->|"sì"| PUSH["open-pr.sh push<br/>(solo se nessun remote o HEAD avanti)"]
    PUSH --> P5["Step 5 - Corpo PR in file temp (template repo,<br/>plan↔diff two-way, decision flags, docs-proposals,<br/>candidate del playbook) → open-pr.sh open (idempotente)"]
    P5 --> P5B["Step 5b - pr-risk.sh → .devflow-risk.json<br/>pr-risk-assessor (può solo alzare il rischio)<br/>commento devflow-risk + label risk:*"]
    P5B --> AM{"low, automerge_eligible,<br/>check non rossi?"}
    AM -->|"sì"| AMY["gh pr merge --auto (squash)"] --> P6
    AM -->|"no"| P6
    P6["Step 6 - Registry promotions differite → registry.md<br/>open-pr.sh finalize: pr-opened, task done,<br/>product-status implemented"]
    P6 --> SC["commit stato (+ registry, product, board-data) + push"]
    SC --> ANN["Annuncio: link PR, screenshot, path unstaged"]
    ANN --> FB{"Interattivo?"}
    FB -->|"sì"| ASK["Did this feature workflow go smoothly?<br/>→ devflow-state.sh feedback"] --> END1(["Pipeline completa"])
    FB -->|"run mode"| END1
```

### File letti / scritti / cancellati

| Tipo | Path | Step |
| --- | --- | --- |
| Letto | `task.md` (`**Branch:**`, `## Assumptions & Risks`, `## Notes`), `plan.md` (File List, `## Decision flags`, `## Deviations`, `## Open questions`) | 1, 5 |
| Letto | `adapter-resolution.md`, `ADAPTER.md`, `adapters/<stack>/steps/pr.md` | 0 |
| Letto (cond.) | template PR del repo (`<progetto>/.github/pull_request_template.md` ecc.), `docs-proposals.md`, `devflow/playbook.md` (voci `candidate`), `skills/devflow-pr/references/anti-patterns.md` | 5 |
| Letto (cond.) | `devflow/risk-policy.json`, `@devflow/references/risk-policy.default.json` | 5b |
| Scritto | `.devflow-risk.json`, `.devflow-metrics/risk.jsonl`; commento `<!-- devflow-risk -->`, label `risk:low\|normal\|high` / `automerge-candidate` sulla PR | 5b |
| Cancellato | `devflow/features/[NNN]_[feature-name]/.checkpoint.json`, `handoff.md`, `.devflow-docs-packet.md` | 2 |
| Cancellato | file temporaneo del corpo PR (`mktemp`) | 5 |
| Scritto (temp) | `/tmp/devflow-ui-preview-[NNN]-[feature-name].png` (mai nel repo) | 1b |
| Scritto | commit + push dei path attesi | 2, 4 |
| Scritto | `devflow/context/registry.md` (voci di `## Registry promotions` scritte da ship) | 6 |
| Scritto | `plan.md` `**Status:** pr-opened`, `task.md` `**Status:** done`, `devflow/context/product.md` (`implemented` via `product-status`) (+ `devflow/board/board-data.*` se presenti), commit e push di stato | 6 |

### Transizioni di stato

- `plan.md`: `shipped → pr-opened`; `task.md`: `draft → done` (stessa feature `F` risolta una volta sola, perché dopo `pr-opened` la feature è terminale). `set plan pr-opened` esegue anche `verify-stamp.sh prune`.

### Agenti, script, adapter, routing

- **Agenti:** `pr-risk-assessor` (Step 5b; `haiku` se il tipo primario è solo `docs`/`tests`, altrimenti `sonnet`; senza subagent → valutazione inline da `.devflow-risk.json`). La skill resta nel contesto dell'orchestratore anche in run mode.
- **Script:** `skills/devflow-pr/scripts/open-pr.sh commit|push|open|finalize|host|number|labels|automerge|comment|review-comment`; `devflow-state.sh base | check-shipped | resolve | set plan pr-opened | set task done | product-status | feedback`; `verify-stamp.sh run lint|analyze|test|build`; `pr-risk.sh`; `gh pr comment | edit --add-label | merge --auto`.
- **GitHub o GitLab ([ADR 0048](../adr/0048-connectors-by-category.md), `~~vcs`):** `open-pr.sh host` sceglie l'host da `DEVFLOW_VCS`, da `## Connectors` → `vcs` o dal remote `origin`; `open` crea la PR (`gh pr create`) o la MR (`glab mr create --yes`), e `number`, `labels`, `automerge` (`gh pr merge --auto` / `glab mr merge --auto-merge`) e `comment` (`gh pr comment` / `glab mr note`) rendono lo Step 5b uguale sui due host. Senza CLI (Standalone) si pusha e si stampa l'URL di confronto.
- **File di istruzione per agenti:** `pr-risk.sh` tratta come area critica (`core`, tag `agent-instructions`) e mai auto-mergiabile ogni diff sui path di `agent_instruction_paths` nella policy (default in `templates/devflow/references/risk-policy.default.json`: constitution, config, playbook e risk policy di DevFlow, i file AGENTS/CLAUDE/GEMINI, le cartelle di configurazione degli agenti come .claude e .agents, le istruzioni di Cursor e Copilot, la configurazione MCP e gli hook git come Husky, pre-commit e lefthook): il rischio sale almeno a `normal`.
- **Policy di rischio (ADR 0037/0040):** label attive di default; automerge nativo solo per classe `low` non alzata, `score <= max_score` (default 15), tipi ⊆ `allowed_types` (default `["docs", "tests", "ui"]`, `ui` limitato a ≤ 50 righe non-core) e zero veti; `+10` di penalità se `test-author` ha registrato `barrier_reads`. `gh pr merge` senza `--auto` è bloccato da `pre-bash-destructive-guard.sh`.
- **Adapter:** `adapters/<stack>/steps/pr.md` (comandi pre-push, voci della checklist PR).
- **Routing:** fine pipeline.

### Reference caricate

`skills/devflow-pr/references/{commit-types,ui-screenshots,anti-patterns}.md`, `skills/devflow-pr/assets/{pr-title.txt,pr-body-template.md}`; globali: `adapter-resolution.md`, `risk-policy.default.json`, `checkpoint-file.md`, `handoff-file.md`.
