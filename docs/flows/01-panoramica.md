# 01 — Panoramica del plugin DevFlow

DevFlow (`templates/devflow/manifest.json`, versione **3.2.0**) è un plugin per **Claude Code** e **Antigravity CLI** che implementa una pipeline di sviluppo *spec-driven*:
idea → task → plan → implement → [beautify] → test → ship → PR.

Vincoli di design (da [`docs/architecture.md`](../architecture.md)):

1. **Solo Markdown + bash/jq** — nessun runtime: le skill sono prompt che l'agente segue, gli hook sono script shell.
2. **User-gated** — ogni step è un comando lanciato dall'utente; le skill non si invocano a vicenda, salvo eccezioni esplicite (`implement` → beautify opzionale, `ship` → `pr`, gli orchestratori `run`/`auto`/`hotfix`).
3. **Gli adapter possiedono la verità sullo stack** — le skill core sono agnostiche; comandi, layout e skill tecnologiche stanno in `adapters/<stack>/`.

## Inventario componenti

| Componente | Dove | Quantità |
| --- | --- | --- |
| Skill core della pipeline (`devflow.*`) | `templates/devflow/skills/devflow-*/SKILL.md` | 24 |
| Subagent | `templates/devflow/agents/*.md` | 11 (`code-reviewer`, `security-auditor`, `finding-validator`, `task-reviewer`, `plan-reviewer`, `brainstormer`, `step-runner`, `pr-risk-assessor`, `slice-implementer`, `doc-keeper`, `test-author`) |
| Hook lifecycle | `templates/devflow/hooks/*.sh` + `hooks.json` | 26 script + `lib/` |
| Reference condivise | `templates/devflow/references/*.md` | 20 (+ `risk-policy.default.json`) |
| Adapter di stack | `templates/devflow/adapters/{angular,flutter,nestjs,nextjs}` + `common` | 4 stack + 1 comune (39 skill di adapter) |
| Script di supporto | `templates/devflow/scripts/*.sh` | 24 (+ suite `test-*.sh`) |
| Eval di routing | `templates/devflow/evals/cases/*.json` | 24 (una per skill) |
| Build | `scripts/build-plugin.sh` + `scripts/builders/*` | → `dist/devflow`, `dist/devflow-antigravity` |

## Indice dei documenti

| File | Contenuto |
| --- | --- |
| [01-panoramica.md](01-panoramica.md) | questo file: mappa globale, macchina a stati, file di progetto |
| [02-setup-e-ideazione.md](02-setup-e-ideazione.md) | `setup`, `init`, `brainstorm`, `discover`, `blueprint` |
| [03-pipeline-core.md](03-pipeline-core.md) | `task`, `plan`, `implement`, `beautify`, `test`, `ship`, `pr` |
| [04-orchestratori-e-recovery.md](04-orchestratori-e-recovery.md) | `run`, `auto`, `hotfix`, `resume`, `backprop` |
| [05-utility.md](05-utility.md) | `status`, `doctor`, `metrics`, `board`, `learn`, `docs`, `worktree` |
| [06-agenti.md](06-agenti.md) | gli 11 subagent e chi li lancia |
| [07-hooks.md](07-hooks.md) | eventi, guardie bloccanti, file di stato toccati dagli hook |
| [08-adapter.md](08-adapter.md) | architettura adapter e i singoli stack |
| [09-build-distribuzione-qualita.md](09-build-distribuzione-qualita.md) | build `dist/`, Antigravity, script di validazione e risultati attuali |
| [10-stato-attuale.md](10-stato-attuale.md) | sintesi dello stato del plugin e incongruenze raccolte |

## Mappa globale dei comandi

Albero decisionale di orientamento (`references/orientation.md`), usato a inizio sessione per suggerire il comando giusto (first match wins):

```mermaid
flowchart TD
    S([Inizio sessione]) --> C{"devflow/config.md<br/>esiste?"}
    C -- "no, repo vuoto" --> INIT["/devflow.init"]
    C -- "no, codice esistente" --> SETUP["/devflow.setup"]
    C -- sì --> ARCH{"Stack/architettura<br/>indecisi?"}
    ARCH -- sì --> DISC["/devflow.discover"]
    ARCH -- no --> INT{"run marker, handoff.md,<br/>plan implementing/blocked<br/>o stato incoerente?"}
    INT -- sì --> RES["/devflow.resume"]
    INT -- no --> HOT{"Bug urgente,<br/>causa nota, ≤3 file?"}
    HOT -- sì --> HF["/devflow.hotfix"]
    HOT -- no --> IDEA{"Esiste task.md?"}
    IDEA -- "no, idea vaga" --> BS["/devflow.brainstorm"]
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

Pipeline e comandi trasversali:

```mermaid
flowchart LR
    init["devflow.init"] -.-> task
    discover["devflow.discover"] -.-> setup
    setup["devflow.setup"] --> task["devflow.task"]
    brainstorm["devflow.brainstorm"] -.-> task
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
| test | happy path + 1 regression per AC | + ≥1 error path per superficie pubblica | + edge case |
| verifica (test 6b) | livelli 1–3 | 1–3 (+4 se l'adapter ha target) | 1–4 obbligatori |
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
│   ├── config.md                       ← devflow.setup (**Layout version:** 3, adapter, comandi, MCP)
│   ├── context/                        ← contesto di progetto stabile (YAML frontmatter owner + index)
│   │   ├── README.md                   ← indice context/ (~token)
│   │   ├── constitution.md             ← principi non negoziabili, letto da plan (Constitution Gate)
│   │   ├── product.md                  ← devflow.setup / init (visione di prodotto, utenti, obiettivi)
│   │   └── registry.md                 ← setup; aggiornato da implement, ship, learn (--promote)
│   ├── design/                         ← linee guida UI per stack (letti da plan/implement/beautify)
│   │   ├── README.md                   ← indice design/ (+ puntatori a DESIGN.md e PRODUCT.md)
│   │   ├── ui-guidelines.md            ← regole UI stack (single-app; oppure apps/<app>.md in monorepo)
│   │   └── apps/<app>.md               ← linee guida UI per app UI (solo monorepo)
│   ├── adr/ADR-NNN-*.md (+ README.md)  ← devflow.discover / init
│   ├── ideas/[slug].md (+ README.md)   ← devflow.brainstorm
│   ├── plans/project-blueprint.md      ← devflow.init (+ README.md)
│   ├── plans/[slug]-blueprint.md       ← devflow.blueprint
│   ├── board/index.html, board-data.*  ← devflow.board
│   └── features/NNN_name/ (+ README.md)
│       ├── task.md                     ← devflow.task
│       ├── plan.md                     ← devflow.plan (+ ogni step: status, [done], Deviations…)
│       ├── data-model.md               ← devflow.plan (condizionale)
│       ├── verification.md             ← devflow.test Step 6b
│       ├── .checkpoint.json            ← implement/test; cancellato da pr
│       └── handoff.md                  ← implement/test sotto pressione di contesto; consumato da resume
├── .devflow-state.json                 ← cache derivata (hook + devflow-state.sh)
├── .devflow-observe-state.json         ← contatori degli hook
├── .devflow-run.json                   ← marker run mode (run/auto), mai committato
├── .devflow-worktrees.json             ← devflow.worktree
├── .devflow-instincts.yaml / .shared.yaml ← devflow.learn (+ hook di learning)
├── .devflow-learnings.jsonl            ← hook di learning
├── .devflow-metrics/*.jsonl            ← telemetria (hook metrics-collect / stop-metrics)
├── .devflow-review-packet.md           ← scripts/review-packet.sh per ship
├── .devflow-test-summary.json          ← devflow.test
└── .devflow-verify/ , .devflow-verify.json ← stamp di verifica
```

In un **monorepo**, ciascuna app ha il proprio namespace sotto `devflow/apps/<app>/` (`context/`, `features/`, `adr/`, `plans/`, `ideas/` e relativi `README.md`) oltre a `<app>/ARCHITECTURE.md`, `<app>/DESIGN.md` e `<app>/PRODUCT.md`.

### Matrice skill × artefatti

Legenda: **W** = crea/scrive, **U** = aggiorna, **R** = legge, **D** = cancella. Ricavata da grep sui riferimenti nelle SKILL.md e dai contratti in `state-machine.md`; i dettagli per step sono nei documenti 02–05.

| Skill | task.md | plan.md | verification.md | .checkpoint / handoff | .devflow-state.json | .devflow-run.json | registry.md | Altro |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| setup | | | | | | | W | config.md (`Layout version: 3`), AGENTS.md, context/*, ARCHITECTURE.md, DESIGN.md/PRODUCT.md/ui-guidelines.md, devflow/**/README.md |
| init | W (roadmap) | | | | W | | W | ADR-001 (`devflow/adr/`), project-blueprint.md, ARCHITECTURE.md, DESIGN.md/PRODUCT.md/ui-guidelines.md, scaffold |
| brainstorm | | | | | | | | devflow/ideas/ W (+ README.md) |
| discover | | | | | | | R | devflow/adr/ W (+ README.md), ARCHITECTURE.md U |
| blueprint | | | | | | | R | ARCHITECTURE.md R, devflow/plans/ W (+ README.md) |
| task | W | | | | U (sync) | | R | context/{constitution,product}.md R, DESIGN.md R |
| plan | R | W / U (--revise) | invalida | | U | | R | data-model.md W, ARCHITECTURE.md R, DESIGN.md & ui-guidelines.md R |
| implement | R | U (status, [done], Deviations) | | W | U | R | U | DESIGN.md & ui-guidelines.md R, codice |
| beautify | R | U | | | U | R | R | DESIGN.md & ui-guidelines.md R |
| test | R | U | W | W (retry) | U | R | R | test-summary W |
| ship | R | U (shipped, Lessons) | R | | U | R/U (bump) | U | review-packet W, instincts W, ARCHITECTURE.md U (prima dello stamp) |
| pr | U (done) | U (pr-opened) | | D | U | | R | board, commit/push/PR |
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
