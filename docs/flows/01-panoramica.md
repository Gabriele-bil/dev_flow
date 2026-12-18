---
covers:
  - templates/devflow/references/state-machine.md
  - templates/devflow/references/orientation.md
  - templates/devflow/references/complexity-scoring.md
  - templates/devflow/references/project-layout.md
---
# 01 — Panoramica del plugin DevFlow

DevFlow (`templates/devflow/manifest.json`, versione **3.2.0**) è un plugin per **Claude Code** e **Antigravity CLI** che implementa una pipeline di sviluppo *spec-driven*:
idea → task → plan → implement → [beautify] → test → ship → PR.

Vincoli di design (da [`docs/architecture.md`](../architecture.md)):

1. **Solo Markdown + bash/jq** — nessun runtime: le skill sono prompt che l'agente segue, gli hook sono script shell.
2. **User-gated** — ogni step è un comando lanciato dall'utente; le skill non si invocano a vicenda, salvo eccezioni esplicite (`init` → `setup` per il contesto, `implement` → beautify opzionale, `ship` → `pr`, gli orchestratori `run`/`auto`/`hotfix`).
3. **Gli adapter possiedono la verità sullo stack** — le skill core sono agnostiche; comandi, layout e skill tecnologiche stanno in `adapters/<stack>/`.

## Inventario componenti

Tabella generata dai sorgenti con `bash templates/devflow/scripts/docs-inventory.sh` (in CI: `--check`): non modificarla a mano. Gli agenti sono descritti in [06-agenti.md](06-agenti.md); la build (`scripts/build-plugin.sh` + `scripts/builders/*` → `dist/devflow`, `dist/devflow-antigravity`) in [09-build-distribuzione-qualita.md](09-build-distribuzione-qualita.md).

<!-- generated:inventory-counts -->
| Component | Count | Source |
| --- | ---: | --- |
| Core skills | 25 | `templates/devflow/skills/devflow-*` |
| Stack adapters | 5 | `templates/devflow/adapters/<stack>/` |
| Adapter skills (stack + common) | 44 | `templates/devflow/adapters/*/skills/*` |
| Agents | 13 | `templates/devflow/agents/` |
| Hook scripts | 27 | `templates/devflow/hooks/*.sh` |
| Hook handlers in `hooks.json` | 35 | `templates/devflow/hooks/hooks.json` |
| Hook events in `hooks.json` | 11 | `templates/devflow/hooks/hooks.json` |
| Hook test suites | 27 | `templates/devflow/hooks/tests/` |
| Shared references | 29 | `templates/devflow/references/` |
| Shared scripts (excl. tests) | 28 | `templates/devflow/scripts/` |
| Eval case files | 25 | `templates/devflow/evals/cases/` |
| Plugin ADRs | 54 | `docs/adr/` |
<!-- /generated:inventory-counts -->

## Indice dei documenti

| File | Contenuto |
| --- | --- |
| [01-panoramica.md](01-panoramica.md) | questo file: mappa globale, macchina a stati, file di progetto |
| [02-setup-e-ideazione.md](02-setup-e-ideazione.md) | `setup`, `init`, `brainstorm`, `mockup`, `discover`, `blueprint` |
| [03-pipeline-core.md](03-pipeline-core.md) | `task`, `plan`, `implement`, `beautify`, `test`, `ship`, `pr` |
| [04-orchestratori-e-recovery.md](04-orchestratori-e-recovery.md) | `run`, `auto`, `hotfix`, `resume`, `backprop` |
| [05-utility.md](05-utility.md) | `status`, `doctor`, `metrics`, `board`, `learn`, `docs`, `worktree` |
| [06-agenti.md](06-agenti.md) | gli 11 subagent e chi li lancia |
| [07-hooks.md](07-hooks.md) | eventi, guardie bloccanti, file di stato toccati dagli hook |
| [08-adapter.md](08-adapter.md) | architettura adapter e i singoli stack |
| [09-build-distribuzione-qualita.md](09-build-distribuzione-qualita.md) | build `dist/`, Antigravity, script di validazione e risultati attuali |

## Mappa globale dei comandi

Albero decisionale di orientamento (`references/orientation.md`), usato a inizio sessione per suggerire il comando giusto (first match wins):

```mermaid
flowchart TD
    S([Inizio sessione]) --> C{"devflow/config.md<br/>esiste?"}
    C -- "no, repo vuoto" --> INIT["/devflow.init"]
    C -- "no, codice esistente<br/>o layout v2" --> SETUP["/devflow.setup"]
    C -- "sì, senza Layout version: 3" --> SETUP
    C -- sì --> ARCH{"Stack/architettura indecisi<br/>o plan contro ADR accettato?"}
    ARCH -- sì --> DISC["/devflow.discover<br/>(--supersede ADR-NNN)"]
    ARCH -- no --> INT{".devflow-run.json, plan blocked,<br/>handoff.md incoerente<br/>o stato incoerente?"}
    INT -- sì --> RES["/devflow.resume"]
    INT -- no --> HOT{"Bug urgente,<br/>causa nota, ≤3 file?"}
    HOT -- sì --> HF["/devflow.hotfix"]
    HOT -- no --> IDEA{"Esiste task.md?"}
    IDEA -- "no, idea vaga" --> BS["/devflow.brainstorm"]
    IDEA -- "no, solo UI con azioni finte" --> MK["/devflow.mockup"]
    IDEA -- "no, 3+ PR" --> BP["/devflow.blueprint"]
    IDEA -- "no" --> TASK["/devflow.task"]
    IDEA -- "sì, NEEDS CLARIFICATION" --> TASK
    IDEA -- "sì, senza plan.md" --> PLAN["/devflow.plan"]
    IDEA -- "sì, con plan.md" --> ST{"plan.md Status"}
    ST -- "ready / implementing" --> IMP["/devflow.implement"]
    ST -- "implemented / beautified" --> TEST["/devflow.test"]
    ST -- tested --> SHIP["/devflow.ship"]
    ST -- shipped --> PR["/devflow.pr"]
    ST -- pr-opened --> NEXT["prossima feature<br/>o /devflow.task"]
    ST -- blocked --> RES
```

Un `handoff.md` **coerente e non consumato** (`**Consumed:** —`) non passa da `resume`: si entra direttamente nello step indicato, che lo legge e lo marca consumato (`devflow-state.sh handoff consume`). Un bug sfuggito a una pipeline verde → `devflow.backprop`; "dove sono?" → `devflow.status`.

Pipeline e comandi trasversali:

```mermaid
flowchart LR
    init["devflow.init"] -.-> task
    discover["devflow.discover"] -.-> setup
    setup["devflow.setup"] --> task["devflow.task"]
    brainstorm["devflow.brainstorm"] -.-> task
    mockup["devflow.mockup"] -. "spec.md" .-> task
    blueprint["devflow.blueprint"] -. "per step" .-> task
    task --> plan["devflow.plan"]
    plan --> implement["devflow.implement"]
    implement -. "opzionale" .-> beautify["beautify step"]
    beautify --> test
    implement --> test["devflow.test"]
    test --> ship["devflow.ship"]
    ship -- "gate OK" --> pr["devflow.pr"]
    ship -. "fix loop: --fix" .-> implement
    ship -. "Rework: plan → --revise" .-> plan
    backprop["devflow.backprop"] -. "stringe task.md + regression test" .-> implement

    subgraph Orchestratori
      run["devflow.run<br/>implement→[beautify]→test"]
      auto["devflow.auto<br/>idea→PR"]
      hotfix["devflow.hotfix"]
    end
    subgraph Utility
      status["devflow.status"]
      doctor["devflow.doctor"]
      metrics["devflow.metrics"]
      board["devflow.board"]
      learn["devflow.learn"]
      worktree["devflow.worktree"]
      resume["devflow.resume"]
    end
```

Solo `ship`, `run`, `auto`, `hotfix` concatenano altre skill. Durante `run`/`auto` ogni step gira in un subagent `step-runner` (vedi [04](04-orchestratori-e-recovery.md) e [06](06-agenti.md)).

## Macchina a stati (`references/state-machine.md`)

`plan.md` è la **fonte autorevole**; `.devflow-state.json` è una cache derivata. Gli status non si scrivono mai a mano: `scripts/devflow-state.sh set plan|task <status>` scrive markdown + cache e rifiuta (exit 2) le transizioni illegali.

```mermaid
stateDiagram-v2
    [*] --> ready: devflow.plan Step 5
    ready --> implementing: devflow.implement Step 4
    implementing --> implemented: devflow.implement Step 8
    implemented --> beautified: beautify Step 6
    implemented --> tested: devflow.test Step 7<br/>(beautify saltato / quick)
    beautified --> tested: devflow.test Step 7
    tested --> shipped: devflow.ship Step 5
    shipped --> pr_opened: devflow.pr Step 6
    pr_opened --> [*]

    implemented --> implementing: implement --fix
    beautified --> implementing: implement --fix
    tested --> implementing: implement --fix
    shipped --> implementing: implement --fix
    implemented --> ready: plan --revise
    beautified --> ready: plan --revise
    tested --> ready: plan --revise
    shipped --> ready: plan --revise

    implementing --> blocked: escalation Level 5
    implemented --> blocked
    tested --> blocked
    blocked --> implementing: devflow.resume Step 2b<br/>(confermato, --force)
    blocked --> ready
```

Stati di `task.md`: `draft → done` (legacy `clarified` letto ma mai scritto). `devflow.pr` porta il task a `done`.

Gate meccanici sui passaggi:

- `tested` / `shipped` richiedono `verification.md` senza verdetti FAIL e con `**Tree:**` uguale all'hash corrente da `scripts/verify-stamp.sh`.
- `shipped` registra `**Shipped tree:** <hash>` in `plan.md`; `devflow.pr` esegue `devflow-state.sh check-shipped` e si ferma se l'albero è cambiato dopo lo ship.
- `pre-bash-stamp-guard.sh` blocca commit/push che aggirano questo controllo (vedi [07](07-hooks.md)).

### Profili di profondità (`references/complexity-scoring.md`)

`devflow.plan` calcola un punteggio 0–20 e scrive `**Complexity:** N (profile)` in `plan.md`. Se manca, vale `standard`. Auth, pagamenti, migrazioni DB e input utente impongono come minimo `standard`.

| Step | quick (0–6) | standard (7–13) | thorough (14–20) |
| --- | --- | --- | --- |
| beautify | saltato | 5 assi | 5 assi |
| test | happy path + 1 regression per AC; smoke E2E opzionale | + ≥1 error path per superficie pubblica; **≥1 smoke E2E** sul flusso primario (`UC-1`) | + edge case; **1 smoke E2E per UC attivo**; `mutation` se configurato |
| verifica (test 6b) | livelli 1–3 | 1–3 + livello 4 e smoke E2E del flusso primario (spec mancante per un AC `[e2e]`/`[api]` → `PARTIAL`) | 1–4; spec/target mancante → `PARTIAL`, mai `FAIL` |
| lead review in plan (4f) | saltata | `plan-reviewer` | `plan-reviewer` su `opus` |
| implement | sequenziale | DAG orchestrato (`slice-implementer`) se ≥2 slice in un'onda | idem |
| ship fan-out | `code-reviewer` | + `security-auditor` | entrambi su `opus` |

### Escalation ladder (`references/escalation-ladder.md`)

Usata da implement, beautify e test:

```mermaid
flowchart LR
    L1["L1 Retry<br/>max 3, ognuno cambia qualcosa"] --> L2["L2 Debug<br/>max 2 ipotesi"]
    L2 --> L3["L3 Re-approach<br/>rilegge task/plan, ## Deviations"]
    L3 --> L4["L4 Decompose<br/>split slice, approvazione utente"]
    L4 --> L5["L5 Block<br/>Status: blocked + stuck-report"]
    L1 -. "[route: light/mid]<br/>sale di tier modello" .-> L1
    L4 -. "run mode: nessuna approvazione" .-> L5
    X["workaround che cambia la forma"] -->|stop immediato| L4
```

## File nel progetto consumer

Albero v3 del progetto consumer (`**Layout version:** 3`, ADR 0029 — nessun fallback ai vecchi path):

```text
<progetto>/
├── AGENTS.md                           ← devflow.setup / init (contesto agent unico; CLAUDE.md/GEMINI.md solo stub opzionali)
├── ARCHITECTURE.md                     ← panoramica tecnica (root; in monorepo anche <app>/ARCHITECTURE.md)
├── DESIGN.md                           ← design system (impeccable o fallback devflow owner: devflow; in monorepo per-app UI)
├── PRODUCT.md                          ← brief prodotto/design di impeccable o fallback devflow (distinto da devflow/context/product.md)
├── devflow/
│   ├── README.md                       ← indice root devflow/ (~token + descrizioni; docs-index.sh)
│   ├── config.md                       ← devflow.setup (**Layout version:** 3, adapter, comandi, MCP, ## Risk policy / ## Sessions / ## Docs)
│   ├── playbook.md                     ← playbook anti-pattern AI (ADR 0036): setup lo crea, plan/implement lo interrogano (playbook.sh), ship aggiunge `candidate`
│   ├── docs-audit.md                   ← report di drift documentale generato (ADR 0035, devflow.docs audit)
│   ├── test-quarantine.md              ← spec E2E ancora rosse dopo 3 fix (path | reason | date | feature) — devflow.test
│   ├── risk-policy.json                ← override opzionale della policy PR risk (ADR 0037/0040)
│   ├── context/                        ← contesto di progetto stabile (YAML frontmatter owner + index)
│   │   ├── README.md                   ← indice context/ (~token)
│   │   ├── constitution.md             ← principi non negoziabili, letto da plan (Constitution Gate)
│   │   ├── product.md                  ← devflow.setup / init (visione di prodotto, utenti, obiettivi)
│   │   └── registry.md                 ← setup; aggiornato da implement, ship, learn (--promote)
│   ├── architecture/README.md          ← indice che punta a /ARCHITECTURE.md (+ <app>/ARCHITECTURE.md)
│   ├── docs/ (+ README.md per sottocartella) ← documentazione utente/progetto, indicizzata da docs-index.sh
│   ├── design/                         ← linee guida UI per stack (letti da plan/implement/beautify)
│   │   ├── README.md                   ← indice design/ (+ puntatori a DESIGN.md e PRODUCT.md)
│   │   ├── ui-guidelines.md            ← regole UI stack (single-app; oppure apps/<app>.md in monorepo)
│   │   └── apps/<app>.md               ← linee guida UI per app UI (solo monorepo)
│   ├── adr/ADR-NNN-*.md (+ README.md)  ← devflow.discover / init
│   ├── ideas/[slug].md (+ README.md)   ← devflow.brainstorm
│   ├── mockups/[slug]/spec.md (+ site/) ← devflow.mockup (spec per pagina + mockup html)
│   ├── plans/project-blueprint.md      ← devflow.init (+ README.md)
│   ├── plans/[slug]-blueprint.md       ← devflow.blueprint
│   ├── board/index.html, board-data.*  ← devflow.board
│   └── features/NNN_name/ (+ README.md)
│       ├── task.md                     ← devflow.task
│       ├── plan.md                     ← devflow.plan (+ ogni step: status, [done], Deviations…)
│       ├── data-model.md               ← devflow.plan (condizionale)
│       ├── verification.md             ← devflow.test Step 6b (+ ## Test independence)
│       ├── docs-proposals.md           ← proposte doc-keeper (implement Step 7c), citate nel corpo PR
│       ├── .test-owned / .test-barrier.* ← marker test-author (ADR 0034), gitignored
│       ├── .checkpoint.json            ← implement/test; cancellato da pr
│       └── handoff.md                  ← handoff di confine scritto da task/plan/implement/beautify/test/ship (o per pressione di contesto); consumato dallo step successivo o da resume; cancellato da pr
├── .devflow-state.json                 ← cache derivata (hook + devflow-state.sh)
├── .devflow-observe-state.json         ← contatori degli hook
├── .devflow-observe.jsonl              ← log osservazioni degli hook di learning
├── .devflow-run.json                   ← marker run mode (run/auto), mai committato
├── .devflow-worktrees.json             ← devflow.worktree
├── .devflow-instincts.yaml / .shared.yaml ← devflow.learn (+ hook di learning)
├── .devflow-learnings.jsonl            ← hook di learning
├── .devflow-metrics/*.jsonl            ← telemetria v2 (hook metrics-collect / stop-metrics; tests.jsonl da test-brief.sh, risk.jsonl da pr-risk.sh — ADR 0038)
├── .devflow-review-packet.md           ← scripts/review-packet.sh per ship
├── .devflow-test-brief.md              ← brief solo-specifica per test-author (test-brief.sh)
├── .devflow-docs-packet.md             ← packet per doc-keeper (docs-packet.sh); cancellato da pr
├── .devflow-risk.json                  ← punteggio PR risk (pr-risk.sh, devflow.pr Step 5b)
├── .devflow-test-summary.json          ← hook post-bash-output-filter (conteggi, solo cross-check)
└── .devflow-verify/ , .devflow-verify.json ← stamp di verifica
```

In un **monorepo**, ciascuna app ha il proprio namespace sotto `devflow/apps/<app>/` (`context/`, `features/`, `adr/`, `plans/`, `ideas/` e relativi `README.md`) oltre a `<app>/ARCHITECTURE.md`, `<app>/DESIGN.md` e `<app>/PRODUCT.md`.

### Matrice skill × artefatti

Legenda: **W** = crea/scrive, **U** = aggiorna, **R** = legge, **D** = cancella. Ricavata da grep sui riferimenti nelle SKILL.md e dai contratti in `state-machine.md`; i dettagli per step sono nei documenti 02–05.

| Skill | task.md | plan.md | verification.md | .checkpoint / handoff | .devflow-state.json | .devflow-run.json | registry.md | Altro |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| setup | | | | | | | W | config.md (`Layout version: 3`), AGENTS.md, context/*, ARCHITECTURE.md, DESIGN.md/PRODUCT.md/ui-guidelines.md, playbook.md W, risk-policy.json (opz.), devflow/**/README.md, .gitignore |
| init | W (roadmap) | | | | W | | W | ADR-001 (`devflow/adr/`), project-blueprint.md, ARCHITECTURE.md, DESIGN.md/PRODUCT.md/ui-guidelines.md, scaffold |
| brainstorm | | | | | | | | devflow/ideas/ W (+ README.md) |
| mockup | | | | | | | | devflow/mockups/[slug]/spec.md W (+ README.md), site/ o mock layer nell'app W, DESIGN.md/PRODUCT.md/pages.md R |
| discover | | | | | | | R | devflow/adr/ W (+ README.md), ARCHITECTURE.md U |
| blueprint | | | | | | | R | ARCHITECTURE.md R, devflow/plans/ W (+ README.md) |
| task | W | | | W (handoff confine) | U (sync) | | R | context/constitution.md R, context/product.md U (feature-status), DESIGN.md R, devflow/mockups/*/spec.md R (sorgente) |
| plan | R | W / U (--revise) | invalida | R/consuma, W (handoff) | U | | R | data-model.md W, ARCHITECTURE.md R, DESIGN.md & ui-guidelines.md R, playbook R |
| implement | R | U (status, [done], Deviations) | | W (+ handoff) | U | R | U | DESIGN.md & ui-guidelines.md R, playbook R, context/product.md U (in-progress), docs `sync`/`managed` + docs-proposals.md (doc-keeper), codice |
| beautify | R | U | | R/consuma, W (handoff) | U | R | R | DESIGN.md & ui-guidelines.md R |
| test | R | U | W | W (retry + handoff) | U | R | R | .devflow-test-brief.md W, test-quarantine.md W, file di test (test-author) |
| ship | R | U (shipped, Lessons, Registry promotions) | R | R/consuma, W (handoff) | U | R/U (bump) | mai (differito a pr) | review-packet W, instincts W, playbook U (`candidate`), ARCHITECTURE.md U (prima dello stamp) |
| pr | U (done) | U (pr-opened) | | D | U | | U (promozioni differite) | context/product.md U (implemented), .devflow-risk.json W, label/commento risk, board, commit/push/PR |
| run / auto | (auto: via step) | via step | via step | | U | W / D | | |
| hotfix | W | W | W | | U | | | |
| resume | R | U (unblock, --force) | R | R / D (handoff) | U (sync) | R / D (stale) | | |
| backprop | U (AC) | U (--fix) | R | | U | | | instincts |
| status | R | R | | | R | R | | sola lettura (+ controllo Layout version) |
| doctor | | R | | | R | | R | diagnostica layout/indici (`--fix`) |
| board | R | R | R | | | | | devflow/board/ W |
| learn | | | | | | | U (promote) | instincts W |
| worktree | | | | | | | | .devflow-worktrees.json W, git worktree |
| metrics | | | | | | | | .devflow-metrics/ R |

## Host supportati

| | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Pacchetto | `dist/devflow/` (`.claude-plugin/plugin.json`) | `dist/devflow-antigravity/` (generato da `dist/devflow` con `build-antigravity.sh`) |
| Subagent | tool `Agent`, `subagent_type: devflow:<agent>` | `invoke_subagent`, tier `flash_lite` / `inherit` / `pro` |
| Path del plugin | `@devflow/` → `${CLAUDE_PLUGIN_ROOT}` | riscritto dal builder |

Dettagli in [09-build-distribuzione-qualita.md](09-build-distribuzione-qualita.md).
