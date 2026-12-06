# 06 — Subagent (agenti)

DevFlow definisce undici subagent in `templates/devflow/agents/*.md`. Girano in un contesto separato da quello principale: questo permette di usare un modello diverso senza invalidare la cache della conversazione, di avere una "lettura a freddo" non condizionata dalla sessione che ha scritto il codice o la spec, e di tenere fuori dal contesto principale l'output degli step.

> **Aggiornamento v3.2.0 (Fase 5):** `doc-keeper` supporta modalità `audit` read-only per `devflow.docs` oltre al sync in `devflow.implement`; `slice-implementer` e `step-runner` ricevono il sottoinsieme filtrato del playbook (`playbook.sh query --plan --slice`); `pr-risk.sh` applica la penalità `+10` `barrier_reads` dai audit di `test-author`.

Gli agenti si dividono in quattro famiglie:

| Famiglia | Agenti | Scrive file? |
| --- | --- | --- |
| Revisori di ship / rischio PR | `code-reviewer`, `security-auditor`, `finding-validator`, `pr-risk-assessor` | no |
| Revisori della spec | `task-reviewer`, `plan-reviewer`, `brainstormer` | no |
| Esecuzione orchestrata / docs / test | `slice-implementer`, `doc-keeper`, `test-author` | sì (scope confinato) |
| Esecutore di step | `step-runner` | sì (tutto ciò che scrive lo step) |

Regola comune: **un subagent non può lanciare altri subagent.** Per questo `devflow.ship` resta sempre nel contesto dell'orchestratore, e i gate di revisione di `task`/`plan` vengono saltati in run mode, quando quegli step girano dentro uno `step-runner`.

Modalità di dispatch (identica in tutte le skill): su Claude Code tool `Agent` con `subagent_type: "devflow:<nome>"` (più eventuale `model` per chiamata); su Antigravity CLI `invoke_subagent` con subagent `<nome>` (più eventuale `Model`, `Workspace: 'inherit'` per lo step-runner).

## Riepilogo frontmatter

| Agente | `model` | `effort` | `maxTurns` | `tools` | `disallowedTools` | `experimental.cacheTtl` |
| --- | --- | --- | --- | --- | --- | --- |
| `code-reviewer` | `sonnet` | high | 40 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `security-auditor` | `sonnet` | high | 40 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `finding-validator` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `pr-risk-assessor` | `sonnet` | medium | 20 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | — |
| `task-reviewer` | `sonnet` | medium | 15 | Read, Grep, Glob (niente Bash) | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `plan-reviewer` | `sonnet` | high | 30 | Read, Grep, Glob, Bash | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `brainstormer` | `sonnet` | high | 10 | Read, Grep, Glob (niente Bash) | Write, Edit, MultiEdit, NotebookEdit | 1h |
| `slice-implementer` | `sonnet` | medium | 40 | *(scope: "Files owned" della slice)* | — | — |
| `doc-keeper` | `sonnet` | medium | 25 | Read, Grep, Glob, Edit, Write, Bash (read-only) | — | — |
| `test-author` | `sonnet` | medium | 35 | Read, Grep, Glob, Edit, Write, Bash (solo stamp test) | — | — |
| `step-runner` | `sonnet` | medium | 200 | *(non impostato: tutti)* | — | — |

**Traduzione per Antigravity** (`scripts/builders/build-antigravity.sh`): rimuove `tools`, `disallowedTools`, `model`, `effort`, `maxTurns`, `experimental`; aggiunge `subagent: true`, `model` tradotto (`haiku` → `flash_lite`, `opus` → `pro`, `sonnet`/vuoto → `inherit`), `tools` mappati sui nomi agy (`Read|Grep|Glob` → `read_file`, `Bash` → `run_command`, `Write` → `write_file`, `Edit|MultiEdit` → `edit_file`, …; lo `step-runner` riceve un set esplicito Read/Grep/Glob/Bash/Write/Edit), `mainAgent: true` solo per `code-reviewer` e `security-auditor` (gli altri `false`), e per gli agenti senza Bash `commandExecutionPolicy: off` + `inheritMcp: false`. Il build fallisce se un agente read-only su Claude Code risulterebbe con tool di scrittura su Antigravity.

## Mappa skill → agenti

```mermaid
flowchart LR
    subgraph Skills["Skill core"]
        BR["devflow-brainstorm<br/>Step 3"]
        TK["devflow-task<br/>Step 5b"]
        PL["devflow-plan<br/>Step 4f"]
        BP["devflow-blueprint<br/>Step 6"]
        SH["devflow-ship<br/>Step 1 / 3b / 4b"]
        RN["devflow-run<br/>Step 1"]
        AU["devflow-auto<br/>Step 1"]
    end
    subgraph Agents["agents/*.md"]
        A_BS["brainstormer"]
        A_TR["task-reviewer"]
        A_PR["plan-reviewer"]
        A_FV["finding-validator"]
        A_CR["code-reviewer"]
        A_SA["security-auditor"]
        A_SR["step-runner"]
    end
    BR --> A_BS
    TK -->|"≥3 UC o input da file, solo interattivo"| A_TR
    TK -->|"mode task, se required"| A_FV
    PL -->|"standard/thorough, solo interattivo"| A_PR
    PL -->|"mode plan, se critical/major"| A_FV
    BP -->|"mode blueprint, sempre opus"| A_PR
    SH -->|"tutti i profili"| A_CR
    SH -->|"standard/thorough"| A_SA
    SH -->|"mode ship, se Critical/Required"| A_FV
    SH -->|"Step 4b fix loop in run mode"| A_SR
    RN -->|"implement / beautify / test"| A_SR
    AU -->|"task→plan, implement, beautify, test"| A_SR
```

Altri riferimenti (non dispatch):

- `devflow-beautify` e `devflow-auto` citano `code-reviewer` di ship come motivo per saltare/non duplicare controlli.
- `devflow-hotfix` cita `security-auditor` solo per dire che i fix su auth/pagamenti devono usare la pipeline completa.
- `devflow-implement` lancia subagent **general-purpose** (non agenti DevFlow) per le voci `[P]` della File List, con `model` dal tier `[route:]`.
- Hook: `pre-agent-fanout-cap.sh` (PreToolUse su `Agent|Task`/`invoke_subagent`) blocca le chiamate oltre `DEVFLOW_MAX_FANOUT` (default 5) in una finestra di `DEVFLOW_FANOUT_WINDOW_MS` (default 10 s); `pre-model-switch.sh` impedisce di scendere sotto `sonnet` per i revisori di ship.

---

## code-reviewer

### Ruolo

Revisore "Staff Engineer" per la prontezza al merge. Revisione su **sette assi**: Correctness, Readability, Architecture, Security, Performance, Scope Fidelity, Simplicity. L'asse Security viene saltato (con la nota `Security axis: delegated to security-auditor`) quando nel roster c'è anche `security-auditor`.

### Vincoli

Read-only: Bash solo per ispezione (`git diff|log|show|status|blame`, `ls`, `cat`, `grep`/`rg`, `find`, `wc`, comandi di analyze/test/audit che non scrivono file tracciati). Vietati redirect, `rm`/`mv`/`cp`, formatter in scrittura, codegen, install, `git add|commit|push|checkout|reset|stash|switch`. I fix vanno descritti (`file:line` + fix), li applica l'orchestratore.

### Input

- `.devflow-review-packet.md` (generato da `skills/devflow-ship/scripts/review-packet.sh`): file cambiati, diff, AC, estratti del plan, stamp di verifica, regole di progetto. Sostituisce `git diff` e la lettura completa di `task.md`/`plan.md`/`devflow/context/constitution.md`.
- Senza packet (uso diretto): `task.md`, `plan.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`; prima i test.
- Dal dispatch di ship: adapter e working dir dell'app, note del revisore, roster, regole di output di `token-economy.md`.

Punti salienti degli assi: niente `silent-catch` (**Required**); "mirroring is not correctness"; nessun leak di ID interni o gergo tecnico nella UI (**Required**); *contract omissions* — quando cambia un contratto, `grep` del vecchio letterale su tutto il repo (**Required**); `size-budget` (file > 1.500 righe o > 400 righe nette aggiunte a un file).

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

## finding-validator

### Ruolo

"Secondo lettore" dei finding bloccanti: un falso Critical/Required ferma `devflow.auto` o forza una modifica sbagliata alla spec/plan. Verifica ogni finding contro l'evidenza citata. Principi: *evidence over opinion*, *fail closed* (nel dubbio il finding resta), nessuna nuova revisione.

### Vincoli

Read-only; Bash solo per `git diff|show|blame|log`, `grep`/`rg`, `sed -n`, `wc`. Non esegue test.

### Input per modalità

| Modalità | Input | Dispatcher |
| --- | --- | --- |
| `ship` (default) | path di `.devflow-review-packet.md` + elenco numerato Critical + Required (`[agent] file:line — descrizione + fix`) | `devflow-ship` Step 3b |
| `plan` | bozza `plan.md` (inline o path), path di `task.md`, elenco numerato `critical` + `major` di `plan-reviewer` | `devflow-plan` Step 4f |
| `task` | input grezzo (testo o path), bozza `task.md` inline, elenco numerato `required` di `task-reviewer` | `devflow-task` Step 5b |

### Workflow e verdetti

- `ship`: apre `file:line` ±20 righe; **CONFIRMED** se il codice mostra il difetto, **DISCARDED** solo con evidenza positiva (costrutto assente, già gestito, riga fuori dal diff, regola esente da `devflow/context/constitution.md`). Mai abbassare la severità; conferma o corregge il tag `Rework:`.
- `plan`/`task`: verifica che la citazione esista e provi il punto; **DISCARDED** (citazione mancante/errata, contraddetta, o opinione contro una decisione documentata), **CONFIRMED (proven)** (la fonte fissa errore e testo sostitutivo), **CONFIRMED (suspected)** (preoccupazione valida ma fix non univoco).

### Output

```text
VALIDATION: <N> confirmed · <M> discarded
- #1 CONFIRMED (rework: implement | plan | spec)   # ship
- #1 CONFIRMED (proven | suspected)                # plan / task
- #2 DISCARDED — <evidenza, file:line>
```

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

`devflow-task` Step 5b, solo se la bozza ha ≥ 3 use case o l'input viene da file/ticket, e **non** in run mode. Con `required` → `finding-validator` in modalità `task`.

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

- `devflow-plan` Step 4f: profili `standard`/`thorough` (`thorough` → `model: opus`), solo interattivo; massimo due round; critical/major → `finding-validator` mode `plan`.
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

## step-runner

### Ruolo

Esegue **uno step** della pipeline (o un gruppo fisso di step, es. `task → plan`) in un contesto proprio per conto di un orchestratore, e restituisce un risultato breve. L'orchestratore possiede la sequenza; lo step-runner possiede solo le skill nominate nel prompt.

### Vincoli

- Accesso completo ai tool per il lavoro dello step (nessun `tools`/`model` nel frontmatter: il modello arriva per chiamata dalla Decision Table di `model-selection.md`).
- Non lancia subagent e non esegue skill non nominate, anche se una skill dice di instradare alla successiva.
- Non fa domande: run mode armato (`.devflow-run.json`); ambiguità → default difendibile + voce in `## Decision flags` (`references/run-mode.md`).
- Check (format, lint, analyze, codegen, test, e2e, build) solo via `scripts/verify-stamp.sh run|check|show`; l'hook pre-bash nega i comandi di check diretti mentre la run è armata.

### Input

Prompt dell'orchestratore, nel formato di `run-mode.md` → *Step dispatch*: `Skills: <path assoluto SKILL.md> [args] [→ <path successivo> [args]] · Feature: <NNN_name | "none yet"> · Orchestrator: <devflow.run | devflow.auto | devflow.ship fix loop>`.

### Workflow

1. Legge la prima skill e ne esegue il workflow con le clausole di run mode attive.
2. Scrive ogni confine di stato (`devflow-state.sh set …`).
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
| `devflow-auto` Step 1 | `task → plan` · `implement` · (`beautify` solo con `--beautify`) · `test` |
| `devflow-run` Step 1 | `implement` · `beautify` · `test` (uno ciascuno) |
| `devflow-ship` Step 4b (run mode) | `implement --fix → test --changed` |

---

## Reference che governano il dispatch

### `references/model-selection.md`

- **Il contesto principale usa il modello della sessione.** Un `model:` su una skill core provocherebbe un cambio di modello e quindi un cache miss totale; le skill impostano solo `effort` (`validate-skills.sh --strict` rifiuta `model:` sulle skill core).
- **Un modello diverso = un subagent.** Solo alias (`opus`, `sonnet`, `haiku`, `fable`), mai ID completi.
- **Decision Table** (colonna `devflow.run`/`devflow.auto`): step-runner su `sonnet` per task, plan, implement, beautify, test; `opus` per plan e implement con profilo `thorough`; il gruppo `task → plan` resta `sonnet` (complessità ancora ignota). `devflow-ship` e `devflow-pr` restano nel contesto dell'orchestratore.
- **Revisori di ship:** `code-reviewer`/`security-auditor` `sonnet` high (per-call `opus` su `thorough`); `finding-validator` `sonnet` medium. Mai sotto `sonnet` (`pre-model-switch.sh` lo blocca).
- **Agenti di spec (solo interattivi):** `brainstormer` high, `task-reviewer` medium, `plan-reviewer` high (`opus` su `thorough`, blueprint sempre `opus`).
- **Tier di routing per slice** `[route: light | mid | strong]` → `haiku` / `sonnet` / `opus` quando la slice gira in un subagent; `light` richiede brief in 4 parti + comando di test esatto. Auto-escalation di un tier dopo l'esaurimento dei retry di Level 1 (`escalation-ladder.md`).
- **Antigravity:** il build rimuove `effort`/`maxTurns`/`experimental`, traduce i tier e imposta `mainAgent: false` sugli agenti interni; `invoke_subagent` può passare `Model: 'pro'` o `'flash_lite'`.

### `references/token-economy.md`

- **Index-first exploration:** se c'è un MCP di indice del codice (`code-review-graph` o altro), una query semantica **prima** di qualsiasi grep/Read, fidandosi del risultato senza rileggere; routing specifico per `code-review-graph` (`get_minimal_context_tool`, `query_graph_tool`, `get_impact_radius_tool`, `detect_changes_tool` + `get_review_context_tool`).
- **Derive, don't dump:** comandi raggruppati e filtrati alla fonte, risposta derivata invece dell'output grezzo, solo delta nei re-run; le regole di evidenza (riga di risultato di `verify-stamp.sh`) prevalgono.
- "Caveman-compress" nei Core Principles degli agenti = regole di `adapters/common/skills/common-caveman/SKILL.md`. `devflow-ship` passa esplicitamente le regole di output di questo file ai revisori.

---

## Note e incongruenze rilevate

1. **`code-reviewer` e `devflow.hotfix`.** La sezione *Composition* di `code-reviewer.md` dice "Invoke via: `devflow.hotfix` Step 5 (alone — all seven axes)", e l'asse Security cita `devflow.hotfix` come caso di dispatch solitario. Ma `skills/devflow-hotfix/SKILL.md` dichiara esplicitamente "no beautify, no ship review" e non lancia alcun agente.
2. **`step-runner` senza `model`.** `model-selection.md` assegna allo step-runner `sonnet`/`opus` e afferma che "skill and agent frontmatter must match it", ma `step-runner.md` non ha `model:` (né `tools:`): il modello dipende interamente dal parametro per chiamata dell'orchestratore; se omesso, eredita quello della sessione.
3. **Messaggio di `pre-agent-fanout-cap.sh`.** Il testo di blocco dice che il profilo `thorough` di ship "tops out at 5 reviewer agents", mentre l'header dello stesso hook e `devflow-ship` indicano al massimo 2 revisori (`code-reviewer` + `security-auditor`); 5 è solo il default di `DEVFLOW_MAX_FANOUT`.
4. **`model-selection.md` e step-runner per il fix loop.** La sezione "A different model means a subagent" cita lo step-runner solo per `devflow.run`/`devflow.auto`, ma anche `devflow-ship` Step 4b lo lancia in run mode (documentato in `run-mode.md` e `step-runner.md`).
5. **`mainAgent` su Antigravity.** `model-selection.md` elenca solo gli agenti interni con `mainAgent: false`; il builder imposta in modo implicito `mainAgent: true` per `code-reviewer` e `security-auditor`, cosa non documentata nella reference.
