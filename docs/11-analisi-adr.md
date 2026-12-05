# 11 — Analisi: ADR per le funzionalità core e l'architettura

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: i documenti in [`flows/`](flows/01-panoramica.md), `docs/architecture.md`, `templates/devflow/references/*.md`, `templates/devflow/skills/devflow-discover/references/adr-template.md` e la cronologia git (325 commit).

L'analisi tocca due livelli distinti, da non confondere:

| Livello | Di cosa parla | Dove vivono gli ADR | Chi li scrive |
| --- | --- | --- | --- |
| **A — ADR del plugin** | Le decisioni con cui è costruito DevFlow (state machine, hook, adapter, build, telemetria…) | `dev_flow/docs/adr/` (repo del plugin, **non** distribuito in `dist/`) | i maintainer, a mano |
| **B — ADR nel progetto consumer** | Le decisioni architetturali del progetto che usa DevFlow | `<progetto>/docs/adr/` | `devflow.discover`, `devflow.init` |

La parte principale (sezioni 1–5) riguarda il livello A; la sezione 6 riguarda il livello B.

## 0. Decisioni prese (2026-12-04)

Tutti i punti aperti di questa analisi sono chiusi. Le decisioni sono registrate come ADR `Accepted` in `dev_flow/docs/adr/` (indice: `docs/adr/README.md`). Sono ancora da implementare: ogni ADR ha una sezione `## Implementation`.

| Punto | Decisione | ADR |
| --- | --- | --- |
| Dove stanno gli ADR del plugin | `dev_flow/docs/adr/`, numerazione a 4 cifre, fuori da `dist/` | 0000 |
| ADR retroattivi | Tutti e 19 (0001–0019), in 4 fasi | 0000 (backlog nel README) |
| `validate-adrs.sh` | Bloccante, come gli altri validator | 0000 |
| Obbligo di ADR per i cambi di contratto | Obbligatorio, ma controllato solo da checklist (CONTRIBUTING + template PR), non in CI | 0000 |
| 0020 `clarified` | Si legge e non si scrive: `devflow-state.sh` rifiuta `draft>clarified`, resta `clarified>done` per le feature legacy | 0020 |
| 0021 commit in `devflow.auto` | `auto` fa commit **e push** sul branch della feature a ogni confine di step; alla fine chiama `devflow-pr`, che committa solo se il tree è sporco, pusha solo se il branch è avanti e apre la PR. `devflow.run` da solo resta senza commit | 0021 |
| 0022 reviewer in autonomia | Li lancia l'orchestratore tra due step-runner (il gruppo task→plan viene diviso in due) | 0022 |
| 0023 ruolo di `resume` | Diagnostica e passaggio di mano, resta read-only; il livello L5 dell'escalation scrive lo stuck-report in `handoff.md` | 0023 |
| 0024 comandi di stack negli hook | Da una sezione `## Commands` in `devflow/config.md` scritta da setup; chiave mancante = skip | 0024 |
| 0025 async su Antigravity | Il builder genera un wrapper che lancia in background gli hook `async`; le guardie restano sincrone | 0025 |
| 0026 scope workspace su Antigravity | Path risolti a runtime, un solo build per entrambi gli scope | 0026 |
| 0027 metriche | Vedi [12-analisi-metriche.md](12-analisi-metriche.md) §0 | 0027 |
| Livello B (consumer) | Tutti e 8 i punti B1–B8 | 0028 |
| Test di privacy per 0014 | Esiste già: `hooks/tests/test-metrics-collect.sh` T2b ("prompt text never stored") | — |

Verifica fatta per 0021: i commit non invalidano i gate di verifica, perché `verify-stamp.sh` calcola l'hash sul contenuto del working tree (`git write-tree` su un indice temporaneo), non sul commit.

---

## 1. Stato attuale

### Livello A — il plugin non ha ADR

Le decisioni di architettura esistono ma sono **sparse e implicite**:

| Dove sta oggi la decisione | Esempio | Limite |
| --- | --- | --- |
| `docs/architecture.md` → "Design constraints" | Markdown + bash/jq, user-gated, adapter come verità di stack | Dice *cosa*, quasi mai *perché* né le alternative scartate |
| `references/*.md` | `state-machine.md`, `run-mode.md`, `model-selection.md`, `escalation-ladder.md` | Sono specifiche normative: descrivono la regola corrente, non la storia né le opzioni |
| Commit `feat!` | `2026-11-05 feat!: remove clarify, analyze, rollback, recovery commands` · `feat!: make beautify an optional step` | Il razionale vive solo nel messaggio di commit/PR |
| Commit `feat` strutturali | `2026-12-02 bind verification.md and shipped state to working tree hash` · `2026-11-11 replace serena with code-review-graph` · `2026-10-30 session model in the main context, per-step models in subagents` | Nessuna traccia delle alternative valutate |
| `flows/10-stato-attuale.md` | F1–F15, C1–C20 | Molte voci sono in realtà **decisioni aperte**, non bug (es. `clarified` sì/no, hook sincroni su Antigravity) |

Conseguenze già visibili nei doc di analisi:

- **Drift**: reference che citano skill rimosse (C1: `clarify`/`analyze`) — un ADR "rimozione di clarify/analyze" con la lista dei punti da aggiornare avrebbe reso il cleanup verificabile.
- **Decisioni contraddittorie non risolte**: `state-machine.md` dice che `clarified` non si scrive mai, `devflow-state.sh` accetta `draft>clarified` (C2). Manca un posto dove dichiarare "deciso X, il codice deve seguire".
- **Contratti impliciti tra componenti**: es. "lo step-runner non può lanciare subagent" (F2) è un vincolo dell'host che cambia il comportamento di `devflow.auto`, ma non è scritto da nessuna parte come decisione con conseguenze.

### Livello B — supporto ADR nella pipeline consumer

Già presente: `devflow.discover` (Step 6) e `devflow.init` (Step 3.3) scrivono `docs/adr/ADR-NNN-*.md` + `README.md` indice; `devflow.task` e `devflow.plan` leggono `docs/adr/`; il consistency check del plan ha l'asse **F — ADR alignment** (Critical/Required); `devflow.board` mostra gli ADR; `post-edit-accumulate.sh` risincronizza la board quando cambia `docs/adr/`.

Lacune (dettaglio in sezione 6): status iniziale dell'ADR non specificato ([02](flows/02-setup-e-ideazione.md) nota 20), nessun flusso di *supersede*, nessun lint deterministico dei riferimenti ADR, nessun ponte tra `## Decision flags` (decisioni prese in run mode) e ADR.

---

## 2. Proposta per il livello A: formato e collocazione

### 2.1 Dove

```text
dev_flow/
└── docs/
    ├── architecture.md          ← resta la vista d'insieme; ogni vincolo linka il suo ADR
    └── adr/
        ├── README.md            ← indice: NNN | Titolo | Status | Data | Area | Enforced by
        ├── 0001-markdown-bash-jq-only.md
        └── ...
```

- Fuori da `templates/devflow/`: gli ADR del plugin non devono finire in `dist/` né essere letti dalle skill a runtime (costo di contesto nel consumer).
- Numerazione a 4 cifre per distinguerli a colpo d'occhio dagli ADR consumer (`ADR-NNN`).
- `validate-doc-links.sh` copre già i path citati nei doc: va esteso a `docs/adr/` (vedi 4.3).

### 2.2 Template (più leggero di quello consumer)

Il template di `devflow-discover` è pensato per architetture applicative (assi scale/performance, data & consistency, blueprint ASCII). Per il plugin serve un formato MADR ridotto, con due campi in più che oggi mancano ovunque: **Evidence** (da dove viene la decisione) e **Enforced by** (quale check meccanico la protegge).

```markdown
# 0004 — plan.md è la fonte autorevole dello stato

- **Status:** Accepted | Accepted (retroactive) | Proposed | Superseded by 00NN | Deprecated
- **Date:** 2026-MM-DD
- **Area:** state | hooks | adapters | build | autonomy | quality | telemetry | hosts
- **Supersedes:** —
- **Evidence:** commit abc1234, PR #NN, flows/03-pipeline-core.md
- **Enforced by:** `scripts/devflow-state.sh` (exit 2 su transizione illegale), `hooks/tests/…`

## Context
Problema e vincoli, 3–6 righe.

## Options considered
1. **Opzione scelta** — meccanismo concreto; limite più forte.
2. **Alternativa** — meccanismo; perché scartata.

## Decision
Una frase al presente.

## Consequences
- Positive / negative / obblighi per chi tocca skill, hook, adapter.
- Cosa si rompe se la decisione viene violata.

## Open questions
Solo per `Proposed`.
```

Regola chiave: **un ADR `Accepted` senza `Enforced by` è un'eccezione da motivare**. Il plugin è già pieno di gate meccanici (`validate-skills.sh`, `run-hook-tests.sh`, `run-evals.sh`, `devflow-state.sh lint`); il valore dell'ADR sta nel legare la decisione al test che la difende, così il drift diventa un test rosso e non un'incongruenza scoperta mesi dopo.

---

## 3. Backlog degli ADR candidati

### 3.1 Retroattivi (decisioni già prese, da documentare come `Accepted (retroactive)`)

| # | Titolo | Area | Decisione | Alternative plausibili da documentare | Evidenze | Enforced by (oggi / proposto) |
| --- | --- | --- | --- | --- | --- | --- |
| 0001 | Solo Markdown + bash/jq, nessun runtime | foundation | Skill = prompt, hook = shell; dipendenze `jq` (+ `yq` per instincts) | Runtime Node/Python, MCP server proprio, binario Go | `docs/architecture.md` §Design constraints | `validate-skills.sh` (parziale); **proposto**: check che `hooks/` e `scripts/` non introducano interpreti fuori lista |
| 0002 | Pipeline user-gated; skill che non si invocano a vicenda | foundation | Ogni step è un comando; eccezioni enumerate: implement→beautify, ship→pr, `run`/`auto`/`hotfix` | Pipeline auto-concatenata di default; grafo dichiarativo | `architecture.md`, `01-panoramica.md` | **proposto**: lint che cerca invocazioni `devflow.*` fuori dalle eccezioni dichiarate |
| 0003 | Gli adapter possiedono la verità di stack | adapters | Core agnostico; comandi/layout in `adapters/<stack>/ADAPTER.md` | Stack-detection nelle skill core; config unica in `config.md` | `architecture.md` §Adapter contract | `validate-adapters.sh`. **Nota**: gli hook F6/F7 violano questa decisione (`stop-format-typecheck.sh` hardcoda `pnpm`/`tsc`) → l'ADR rende il bug un'eccezione esplicita |
| 0004 | `plan.md` fonte autorevole, `.devflow-state.json` cache derivata | state | Status scritti solo via `devflow-state.sh set`, che rifiuta transizioni illegali | Stato solo JSON; stato solo frontmatter YAML; DB SQLite | `references/state-machine.md` | `devflow-state.sh` exit 2 + `pre-compact.sh`; **proposto**: test che la mappa status→next_step di `pre-compact.sh` coincida con `state-machine.md` (gap segnalato in [10](flows/10-stato-attuale.md)) |
| 0005 | Verifica e ship legati all'hash dell'albero di lavoro | quality | `verification.md` `**Tree:**` = `verify-stamp.sh`; `**Shipped tree:**` in `plan.md`; `pr` fa `check-shipped` | Fidarsi dell'agente; ri-eseguire i test in `pr`; legare al commit SHA | commit 2026-12-02 "bind verification.md and shipped state to working tree hash" | `devflow-state.sh check-shipped`, `pre-bash-stamp-guard.sh` |
| 0006 | Profili di complessità 0–20 (quick/standard/thorough) | quality | Score in `plan.md` decide profondità di beautify/test/verifica/ship; auth/pagamenti/migrazioni ≥ standard | Profilo scelto dall'utente; profondità unica | `references/complexity-scoring.md` | **proposto**: `devflow-state.sh lint` verifica presenza di `**Complexity:**` e floor per keyword sensibili |
| 0007 | Escalation ladder a 5 livelli, bounded | autonomy | Retry(3) → Debug(2 ipotesi) → Re-approach → Decompose → Block + stuck-report | Retry illimitati; escalation all'utente immediata | `references/escalation-ladder.md` | `.checkpoint.json` `errors_tried`; **proposto**: stuck-report scritto su file (risolve F4) |
| 0008 | Verifica goal-backward a 4 livelli separata dalla review | quality | `devflow.test` 6b: existence/substantive/wired/runtime per AC; review in `ship` | Solo coverage; review unica che include verifica | `references/verification-levels.md` | `verification.md` + stamp |
| 0009 | Review di ship via fan-out di subagent + finding-validator | quality | `code-reviewer` (+ `security-auditor` da standard), sintesi unica, Critical blocca; cap al fan-out | Review inline nel thread principale; reviewer unico | `03-pipeline-core.md`, `06-agenti.md` | `pre-agent-fanout-cap.sh` (messaggio da correggere, C8) |
| 0010 | Run mode: marker file, step-runner, decision flags | autonomy | `.devflow-run.json` arma l'autonomia; ogni step in subagent `step-runner`; ambiguità → `## Decision flags` | Flag CLI per step; variabile d'ambiente; sessione unica senza subagent | `references/run-mode.md` | `devflow-state.sh run arm/bump`, `pre-bash-stamp-guard.sh` |
| 0011 | Modello di sessione nel main thread, modelli per step nei subagent | autonomy | Tabella `model-selection.md`; step-runner `sonnet`, plan/implement thorough → `opus` | Modello unico; scelta dinamica per costo | commit 2026-10-30 "per-step models in subagents" | **proposto**: lint frontmatter `model:` sugli agent (C7: manca su `step-runner.md`) |
| 0012 | Riduzione della superficie: rimossi clarify/analyze/rollback/recovery, beautify opzionale | foundation | Meno comandi, funzioni assorbite da task/plan/resume | Mantenerli come alias | `feat!` 2026-11-05 | **proposto**: `validate-doc-links.sh` fallisce se un doc cita una skill inesistente (chiude C1) |
| 0013 | Hook asincroni per default, sincroni solo le guardie | hooks | `async: true` + `timeout` per I/O; guardie PreToolUse sincrone | Tutto sincrono; demone esterno | CLAUDE.md "What NOT to do", `hooks.json` | **proposto**: test su `hooks.json` che ogni hook senza output decisionale sia `async` (chiude C20) |
| 0014 | Telemetria solo locale e senza contenuti | telemetry | `.devflow-metrics/` gitignored, solo dimensioni/nomi/conteggi | Export remoto; OpenTelemetry; nessuna telemetria | `telemetry-schema.md`, commit 2026-11-04 | `hooks/tests/test-metrics-collect.sh` T2b (il testo del prompt non viene mai salvato) |
| 0015 | Doppio host da un'unica sorgente | hosts | `templates/` → `dist/devflow` → `build-antigravity.sh` riscrive path, tool e tier | Sorgenti separate per host; layer di astrazione nelle skill | `09-build-distribuzione-qualita.md` | `agy plugin validate --strict`, diff dist/templates |
| 0016 | `dist/` committata | build | Build output versionato per installazione da GitHub | Release artefatti; build all'install | CLAUDE.md | **proposto**: CI che fallisce se `build-plugin.sh` produce diff |
| 0017 | Instincts locali/team con promozione a `REGISTRY.md` | learning | `.devflow-instincts.yaml` / `.shared.yaml`, confidence, prune `--stale` | Memoria esterna (claude-mem); solo REGISTRY | `05-utility.md` | **proposto**: allineare `scope` (F13: `project` vs `local`/`team`) |
| 0018 | Baseline MCP: code-review-graph al posto di serena | adapters | Catalogo `references/mcp-catalog.md` | serena; nessun MCP di default | commit 2026-11-11 | `devflow.doctor` (solo configurazione, C12) |
| 0019 | Eval di routing Tier-2 come gate sulle descrizioni | quality | `run-evals.sh`: top-k routing + collisioni | Solo review manuale delle description | `evals/README.md` | `run-evals.sh` |

### 3.2 Decisioni aperte (da scrivere come `Proposed`, una per voce)

Sono le voci di [10-stato-attuale](flows/10-stato-attuale.md) che **non si correggono con una patch senza prima scegliere**. Scriverle come ADR `Proposed` forza la scelta e documenta il perché.

| # | Domanda | Opzioni da confrontare | Origine |
| --- | --- | --- | --- |
| 0020 | Lo stato `clarified` di `task.md` esiste o no? | (a) eliminarlo da `devflow-state.sh` mantenendo solo la lettura legacy; (b) reintrodurlo ufficialmente | C2 |
| 0021 | Chi fa commit/push in `devflow.auto`? | (a) solo `devflow-pr` (come dice `run-mode.md`); (b) commit intermedi per step con stato recuperabile | F1 |
| 0022 | Reviewer di task/plan in modalità autonoma | (a) l'orchestratore lancia `task-reviewer`/`plan-reviewer` tra gli step (fuori dallo step-runner); (b) review inline semplificata nello step-runner; (c) dichiarare lo skip e compensare in ship | F2 |
| 0023 | `devflow.resume`: diagnostica read-only o esecutore? | (a) resume diagnostica e passa la mano al comando successivo; (b) rimuovere `disallowed-tools` ed eseguire inline | F3, F4 |
| 0024 | Come gli hook conoscono i comandi di stack | (a) leggono `devflow/config.md`; (b) ogni adapter espone uno script `commands.sh`; (c) restano euristici | F6, F7, F15 |
| 0025 | Hook su Antigravity senza `async` | (a) emulare async con `nohup … &` nel wrapper; (b) ridurre gli hook registrati su agy; (c) batch a fine turno | F10, C11 |
| 0026 | Scope di installazione Antigravity workspace | (a) path relativi risolti a runtime; (b) build separate per scope | F9 |
| 0027 | Metriche di qualità ed esecuzione (schema eventi v2) | vedi [12-analisi-metriche.md](12-analisi-metriche.md) | C10 |

---

## 4. Processo: quando e come scrivere un ADR

### 4.1 Trigger

Un ADR è obbligatorio quando una modifica cambia almeno uno di questi **contratti**:

1. la state machine (`state-machine.md`, `devflow-state.sh`);
2. il layout dei file nel progetto consumer (nuovi artefatti, rinomina, cancellazione);
3. gli eventi o la natura sync/async degli hook in `hooks.json`;
4. l'interfaccia adapter (`ADAPTER.md`, `steps/*.md`);
5. il supporto a un host o il builder;
6. l'insieme dei comandi pubblici (`devflow.*` aggiunti/rimossi) → ogni commit `feat!`;
7. lo schema di telemetria.

Non serve per: nuove regole dentro una skill, fix, nuove skill di adapter, documentazione.

### 4.2 Integrazione nel flusso di contribuzione

- `templates/devflow/CONTRIBUTING.md`: sezione "Architecture decisions" con i trigger sopra e il link al template.
- Template PR del repo: checkbox "Cambia un contratto? → ADR `docs/adr/NNNN-*.md`".
- `docs/architecture.md`: ogni vincolo e ogni riga della hook map linka l'ADR che la motiva.
- Gli ADR `Proposed` della sezione 3.2 diventano il backlog di design: una PR che li risolve aggiorna status → `Accepted` e aggiunge `Enforced by`.

### 4.3 Validazione meccanica (nuovo `scripts/validate-adrs.sh`, solo repo)

| Check | Errore se |
| --- | --- |
| Header | manca `Status`, `Date`, `Area`, `Enforced by` (per `Accepted`) |
| Status | non è nell'enum |
| Supersede bidirezionale | `0030` dice `Supersedes: 0012` ma `0012` non è `Superseded by 0030` |
| Indice | `docs/adr/README.md` non elenca tutti i file o ha status diversi |
| Enforced by | il path citato non esiste (riusare la logica di `validate-doc-links.sh`) |
| Feat! senza ADR | (opzionale, in CI) commit `feat!` nel range senza nuovo file in `docs/adr/` |

Da aggiungere ai "Useful commands" di `CLAUDE.md` come gli altri validator.

---

## 5. Ordine di stesura consigliato

| Fase | ADR | Perché prima |
| --- | --- | --- |
| 1 | 0001–0004, 0010 | Fondamenta: chi tocca il plugin le viola più facilmente (es. hook che hardcodano lo stack) |
| 2 | 0020–0024 (`Proposed`) | Sbloccano i fix F1–F7 e C2; ogni ADR chiude più voci di [10](flows/10-stato-attuale.md) |
| 3 | 0005–0009, 0011, 0013 | Gate di qualità e autonomia: servono a chi lavora sui flussi autonomi |
| 4 | resto + 0025–0027 | Host, build, telemetria |

Sforzo stimato: un ADR retroattivo richiede 20–40 minuti partendo dai doc di `flows/` (contesto e meccanismi sono già descritti lì, mancano alternative e conseguenze). Si può delegare la prima bozza a un agente fornendogli il doc di flow pertinente + i commit citati, con revisione umana obbligatoria sulle alternative scartate (è la parte che il codice non contiene).

---

## 6. Livello B: migliorare gli ADR prodotti per il progetto consumer

| # | Lacuna | Proposta | Componenti toccati |
| --- | --- | --- | --- |
| B1 | `devflow.discover` Step 6 non dice con quale `**Status:**` scrivere | `Proposed` alla scrittura; `Accepted` solo dopo conferma esplicita dell'utente nello stesso step (in run mode: resta `Proposed` + decision flag) | `skills/devflow-discover/SKILL.md` |
| B2 | Nessun flusso di sostituzione | `devflow.discover --supersede ADR-NNN`: nuovo ADR con `**Supersedes:**`, aggiorna il vecchio a `Superseded by`, aggiorna l'indice | discover + `adr-template.md` (campo `Supersedes`) |
| B3 | Il link task → ADR esiste solo nei task generati da `init` (`**ADRs:**`) | `devflow.task` Step 2 elenca gli ADR `Accepted` pertinenti e scrive `**ADRs:**` nell'header anche nei task manuali | `devflow-task`, template task |
| B4 | L'asse F del consistency check è solo LLM | `devflow-state.sh lint`: ogni `ADR-NNN` citato in task/plan esiste e non è `Superseded`/`Deprecated` | `scripts/devflow-state.sh`, test |
| B5 | Decisioni architetturali prese durante implement/run finiscono solo in `## Decision flags` / `## Deviations` e nel body PR | In `devflow.ship` (sintesi) marcare i flag che toccano confini, contratti o dipendenze come `adr-candidate`; `devflow.pr` li elenca come "ADR suggeriti" con comando `/devflow.discover` precompilato | ship, pr, `run-mode.md` |
| B6 | Template unico pesante anche per decisioni di feature | Variante `adr-template-lite.md` (Context, Options, Decision, Consequences) per `Scope: Feature`; template completo per greenfield/major refactor | discover references |
| B7 | `docs/adr/README.md` può divergere dai file | `devflow.doctor` verifica indice ↔ file e numerazione senza buchi/duplicati (`--fix` rigenera l'indice) | `scripts/doctor.sh` |
| B8 | `orientation.md` manda a discover solo se "stack/architettura indecisi" | Aggiungere il caso "il plan contraddice un ADR accettato" → discover `--supersede` | `references/orientation.md`, eval di routing |

Vincoli da rispettare (CLAUDE.md): ogni modifica a SKILL.md → `validate-skills.sh --strict`; modifiche a description/trigger (B8, B2 se cambia la description) → `run-evals.sh`; modifiche a `devflow-state.sh`/`doctor.sh` → `run-hook-tests.sh`; poi `build-plugin.sh`. Evitare una nuova skill `devflow.adr`: aumenterebbe le collisioni di routing con `discover`; meglio flag su `discover`.
