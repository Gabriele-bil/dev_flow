# 15 — Analisi per skill: `references/`, `scripts/`, `assets/` e terza persona

Snapshot 2026-12-04, branch `next`. Fonti: `templates/devflow/skills/*/`, `templates/devflow/adapters/*/skills/*/`, `templates/devflow/{references,scripts,assets}/`, `scripts/builders/*.sh`, `validate-skills.sh`.

Questo documento parte dalle regole generali del doc 14 (§3 struttura, §4 terza persona) e scende al dettaglio: **per ognuna delle 62 skill** dice cosa mettere in `references/`, `scripts/` e `assets/`, e come riscrivere la `description` in terza persona quando serve.

> **Correzione al doc 14.** Le skill sono **62**, non 67: 23 core + 39 degli adapter (angular 10, common 4, flutter 8, nestjs 8, nextjs 9). Le `description` da riscrivere sono **48**, non 52 (9 core + tutte le 39 degli adapter).

---

## 0. Il criterio: cosa va in ognuna delle tre cartelle

Ogni skill produce qualcosa (un file, un report, del codice, un'azione su git). Il criterio che segue dà un contenuto reale a tutte e tre le cartelle senza crearle vuote:

| Cartella | Domanda da farsi | Contenuto tipico in DevFlow |
| --- | --- | --- |
| `references/` | Cosa deve **sapere** il modello, ma solo in certi casi? | Catalogo anti-pattern, protocolli lunghi (fix loop, lazy ladder), criteri (INVEST, BDD), pattern di codice dello stack |
| `scripts/` | Quale parte è **deterministica** e oggi il modello la ricopia o la rifà a mano? | Bash inline (`learn`, `worktree`, `pr`), calcoli (port offset, numero NNN, budget di token), **controlli sull'output** (struttura di `task.md`, AC coperti dai test, grep anti-pattern nel codice) |
| `assets/` | Cosa finisce **nell'output** così com'è, o riempito? | Template di file (`task-template.md`, `plan-template.md`), formato dei report e delle notifiche, scheletri di codice per gli adapter |

Regole che valgono per tutte le skill:

1. **`references/anti-patterns.md`** è già il pattern standard delle core (21/23): il corpo tiene la tabella breve, il file ha il catalogo completo. Va esteso alle 2 core che non lo hanno (`brainstorm`, `setup` che lo chiama `setup-anti-patterns.md`) e a `plan` (`plan-anti-patterns.md`): stesso nome ovunque.
2. **Gli script sono di due tipi**: *operativi* (fanno l'azione: `instincts.sh`, `worktree.sh`, `open-pr.sh`) e *di controllo* (`check-*.sh`: leggono l'output della skill e stampano le violazioni; exit 0 = ok, 1 = violazioni, 2 = errore di uso). Ogni skill che produce un file strutturato ha un `check-*.sh`: è il modo più economico di trasformare una checklist in prosa in una verifica che non dipende dal modello.
3. **Script degli adapter**: girano nel progetto consumer. Bash portabile (BSD + GNU), `rg` se presente altrimenti `grep -rE`, solo lettura, output una riga per violazione `file:riga: regola`. Se lo usano due o più skill dello stesso adapter, sta in `adapters/<stack>/scripts/`.
4. **Asset condivisi tra skill** (es. `adr-template.md` usato da `discover` e `init`) salgono a `templates/devflow/assets/`, come le reference condivise salgono a `templates/devflow/references/`. Una skill non legge mai file dentro un'altra skill (vedi §3.3: `init` oggi lo fa 10 volte).
5. **Una cartella esiste solo se ha almeno un file citato da `SKILL.md`.** Quando una skill non ha contenuto reale per una cartella, la tabella sotto lo dice con `—` e il motivo. Sono 20 casi su 186 (62 × 3): 5 nelle core, 15 negli adapter, tutti spiegati.

### Punti da decidere

| Punto | Opzioni | Raccomandazione |
| --- | --- | --- |
| E1 — Tre cartelle obbligatorie per tutte le skill? | (a) sì, con `.gitkeep` dove vuote · (b) sì, ma ognuna con contenuto reale; `—` motivato dove non c'è | **(b)**: una cartella vuota non dà niente al modello e il validator non può distinguerla da una dimenticanza |
| E2 — Script di controllo negli adapter | (a) uno per skill · (b) uno per adapter (`check-<stack>.sh --rule <skill>`) | **(a)** per le skill con regole grep-abili, **(b)** come wrapper che li chiama tutti per `devflow.ship` |
| E3 — Chi lancia i `check-*.sh` delle core | (a) la skill stessa, prima di dichiarare finito · (b) anche gli hook (`post-task-create.sh` ecc.) | **(a)** subito; **(b)** in una seconda PR, async con timeout come da `CLAUDE.md` |
| E4 — Scheletri di codice negli adapter (`assets/*.ts`, `*.dart`) | (a) file completi · (b) scheletri minimi con segnaposto `__Name__` | **(b)**: costano pochi token e non invecchiano quanto un esempio completo |

---

## 1. Struttura di riferimento

```text
skills/devflow-<nome>/
├── SKILL.md                 # < 250 righe; dice QUANDO leggere/eseguire/copiare ogni file
├── references/
│   ├── anti-patterns.md     # sempre
│   └── <protocollo>.md      # solo se il corpo supera ~20 righe su quel tema
├── scripts/
│   ├── <azione>.sh          # operativo: set -euo pipefail, --help, controlla jq/yq/gh
│   └── check-<output>.sh    # controllo: exit 0/1/2, una riga per violazione
└── assets/
    ├── <output>-template.md # file che la skill scrive
    └── report-template.md   # notifica finale all'utente
```

Verbi in `SKILL.md`, per non confondere il modello: **"Read `references/x.md`"**, **"Run `scripts/x.sh`"**, **"Copy/fill `assets/x.md`"**.

---

## 2. Skill core (23)

Legenda: **=** già presente · **→** da spostare qui · **+** da creare · `—` nessun contenuto reale (motivo accanto).

### 2.1 Pipeline principale

#### `devflow-task` (207 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `invest-criteria.md`, `story-splitting.md`, `bdd-acceptance-criteria.md`, `interactive-interview.md`, `anti-patterns.md` · → `examples.md`, `refinement-hints.md` (oggi in radice della skill) · + `verification-checklist.md` (Step 8, 23 righe) |
| scripts | + `resolve-feature-id.sh` → stampa `NNN`, slug e nome del branch (Step 6, 23 righe: legge `next_feature_number` con `devflow-state.sh`, fallback su scan di `devflow/features/`) · + `check-task.md.sh` → sezioni obbligatorie, user story Connextra, UC numerati con tag Read/Write, ogni AC con un solo `When`, ID senza buchi |
| assets | → `task-template.md`, `notify-template.md` (da `references/`) |
| description | ✅ già in terza persona |

Nota: `invest-criteria.md` e `story-splitting.md` li legge anche `init` → salgono a `templates/devflow/references/` (2 utenti).

#### `devflow-plan` (243 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `consistency-check.md` · `plan-anti-patterns.md` → rinominare `anti-patterns.md` · + `constitution-gate.md` (Step 0b, 20 righe) · + `lead-review.md` (Step 4f: plan-reviewer + finding-validator, stesso protocollo di `task` Step 5b → candidato a reference condivisa) |
| scripts | + `check-plan.sh` → ogni AC di `task.md` compare nella Traceability, ogni path della File List esiste o è marcato `new`, `**Complexity:**` presente nel frontmatter, slice dichiarati se File List > 5 file |
| assets | → `plan-template.md`, `data-model-template.md` · + `notify-template.md` (blocco di Step 6) |
| description | ✅ |

Il corpo scende sotto le 200 righe spostando "Planning discipline", "Vertical slicing", "Dependency ordering" e "Parallelization" (≈25 righe in tutto) in `references/planning-rules.md`, lasciando nel corpo una riga per regola.

#### `devflow-implement` (232 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `build-discipline.md` (lazy ladder + leaf file `[P]`, 23 righe) · + `context-loading.md` (reuse pre-check + context loading, 26 righe) |
| scripts | + `check-scope.sh` → confronta `git diff --name-only <base>` con la File List di `plan.md`; stampa file toccati fuori piano e file del piano non toccati (oggi è la regola "Trace to plan" affidata al modello) |
| assets | → `notify-template.md`, `registry-update-template.md` |
| description | ❌ → *"Implements a DevFlow plan file by file, following the adapter's architecture conventions and validating with the available MCP servers. Use when the user runs devflow.implement, asks to execute plan.md, or reaches the third pipeline step."* |

#### `devflow-beautify` (219 righe, `user-invocable: false`)

| Cartella | Contenuto |
| --- | --- |
| references | = `analysis-axes.md`, `anti-patterns.md` · → `accessibility-checklist.md` (da `templates/devflow/references/`, unico utente) · + `improvement-rules.md` (severity, certain/opinable, dead code: 46 righe di Step 4) |
| scripts | + `protected-blocks.sh` → `list` stampa i range `devflow-beautify-ignore-start/end` nei file in scope; `verify` controlla che dopo le modifiche quei range siano identici (Step 2c, oggi solo a parole) |
| assets | + `report-template.md` (Step 6: Files modified / Improvements / Findings / Commands, 28 righe inline) |
| description | ❌ → *"Polishes code after devflow.implement: readability, conventions, design tokens, layout and accessibility basics, while correctness and security stay with devflow.ship. Not a slash command. Use when the user accepts the beautify offer at devflow.implement exit, or when devflow.run or devflow.auto chain it."* |

#### `devflow-test` (178 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `goal-backward-verification.md` (Step 6b, 20 righe) |
| scripts | + `ac-coverage.sh` → estrae `AC-N` da `task.md`, cerca `AC-N` nei nomi/descrizioni dei test, stampa gli AC scoperti (Step 2b, oggi 14 righe di istruzioni) |
| assets | + `report-template.md` (Step 7, 24 righe) |
| description | ❌ → *"Writes and runs unit and integration tests through the adapter's test targets, with bounded retries. Use when the user runs devflow.test, validates a feature after beautify, or reaches the fifth pipeline step."* |

`testing-patterns.md` resta condivisa (la leggono anche gli adapter).

#### `devflow-ship` (154 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `gate-and-fix-loop.md` (Step 4 + 4b, 24 righe) · collegare qui `security-threat-model.md` (oggi orfano, doc 14 §3.3) oppure eliminarlo |
| scripts | → `review-packet.sh` (+ il suo `test-review-packet.sh`; unico utente) · `metrics.sh` resta condiviso |
| assets | + `ship-gate-report.md` (blocco markdown di 30 righe oggi inline) |
| description | ❌ → *"Runs the pre-merge gate: dispatches code-reviewer (and security-auditor from the standard profile up) in parallel, synthesizes one Ship Gate Report and routes to devflow.pr when clean. Use when the user runs devflow.ship, wants a pre-merge gate or asks \"ready to ship?\", after devflow.test and before devflow.pr."* |

#### `devflow-pr` (245 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `commit-types.md` (Step 1) · + `ui-screenshots.md` (Step 1b, solo feature UI) |
| scripts | + `open-pr.sh` con sottocomandi `commit` (pulisce `.checkpoint.json` e file effimeri, `git add -- <path attesi>`), `push`, `open` (`mktemp` + `gh pr create --body-file`, idempotente se la PR esiste già), `finalize` (Step 6, 46 righe: `mark-done`, commit dello stato, push). Sostituisce 5 blocchi bash |
| assets | + `pr-body-template.md` (Summary / Decisions / Review guide / Autonomous Decisions / Testing / Checklist, oggi 30 righe inline) · + `pr-title.txt` (formato del titolo) |
| description | ✅ |

### 2.2 Orchestratori e recovery

#### `devflow-auto` (91 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` (il contratto vero è `run-mode.md`, condiviso) |
| scripts | — orchestratore: arm/disarm e catena sono già `devflow-state.sh run`; lo Step 2 "clean tree" può diventare un sottocomando di `open-pr.sh finalize` |
| assets | + `run-report.md` (riga di avvio + report finale) |
| description | ❌ → *"Delivers a raw feature idea end to end as an opened pull request: chains task, plan, implement, test, ship and pr (beautify opt-in) in full autonomy, chooses defensible defaults, records minor discrepancies in the pull request and halts only on critical blockers. Use when the user runs devflow.auto or asks to go from idea to PR automatically without pausing for questions."* |

#### `devflow-run` (125 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` |
| scripts | — come `auto`: tutto in `devflow-state.sh run` |
| assets | + `run-report.md` (i due blocchi text a riga 55 e 92) — stesso file di `auto` → asset condiviso `templates/devflow/assets/run-report.md` |
| description | ❌ → *"Executes the middle pipeline in one unattended session: chains implement, beautify and test for an approved plan, writes a consolidated report and stops before ship. Use when the user runs devflow.run or asks to take a plan through implementation and tests without pausing at each step gate."* |
| corpo | riga 60: "(you review before PR)" → "(the developer reviews them before the PR)" |

#### `devflow-hotfix` (80 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` |
| scripts | — usa `verify-stamp.sh` (condiviso) e `open-pr.sh` di `pr` tramite la skill, non tramite path |
| assets | + `hotfix-spec-template.md`: task + plan compatti in un file. Oggi legge `devflow-task/references/task-template.md` e `devflow-plan/references/plan-template.md` di altre skill |
| description | ❌ → *"Fast-tracks critical bugfixes and targeted patches: chains a compact task and plan, a failing regression test, the minimal fix, the full test suite with verification, then a PR, skipping beautify and the ship review. Use when the user runs devflow.hotfix, reports an urgent bug, or asks for a quick patch without the full pipeline."* |

#### `devflow-backprop` (112 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `backprop-patterns.md`, `anti-patterns.md` |
| scripts | + `trace-ac.sh <test-name|file>` → cerca il test nella Traceability di `plan.md` e restituisce `AC-N` e UC collegati (Step 2) |
| assets | + `gap-log-entry.md` (formato della voce di Step 6) · + `report-template.md` (Step 7) |
| description | ✅ |

#### `devflow-resume` (128 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `cross-check-rules.md` (Step 2, 18 righe) |
| scripts | + `resume-position.sh` → in un solo JSON: checkpoint, `handoff.md` presente sì/no, `devflow-state.sh drift`, primo task non marcato in `plan.md` (sostituisce 2 blocchi `cat` e il confronto a mano) |
| assets | + `resume-position.md` (blocco "📍 Resume position") |
| description | ✅ |

### 2.3 Ideazione e bootstrap

#### `devflow-brainstorm` (105 righe)

| Cartella | Contenuto |
| --- | --- |
| references | + `anti-patterns.md` (oggi manca: le sezioni "Common Rationalizations" e "Anti-Patterns" sono solo inline) · + `framing-techniques.md` (How-Might-We, divergenza, criteri di scelta: Step 2–4) |
| scripts | — skill di sola conversazione: niente di deterministico |
| assets | → `brief-template.md` (da `references/`) |
| description | ✅ |

#### `devflow-discover` (126 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `discovery-axes.md`, `anti-patterns.md` · + `option-comparison.md` (matrice di confronto di Step 4) |
| scripts | + `next-adr-number.sh` → prossimo `ADR-NNN` in `docs/adr/` + slug. Lo usa anche `init` → `templates/devflow/scripts/` |
| assets | `adr-template.md` → `templates/devflow/assets/` (2 utenti: `discover`, `init`) |
| description | ✅ |

#### `devflow-blueprint` (165 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `dependency-dag.md` (regole di Step 3–4: blocker, parallel-safe). `init` Step 4 ripete le stesse regole → reference condivisa |
| scripts | + `check-dag.sh` → legge la tabella Blockers/Unlocks, trova cicli (`tsort`), calcola il critical path, verifica che `[parallel-safe]` non abbia blocker aperti né file in comune. Condiviso con `init` → `templates/devflow/scripts/`. `board.sh` calcola già il critical path: estrarre lì la funzione invece di riscriverla |
| assets | → `blueprint-template.md` · + `notify-template.md` (Step 8) |
| description | ✅ |

#### `devflow-init` (131 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `interview-protocol.md`, `roadmap-generation.md`, `anti-patterns.md` · = `scaffolding-matrix.md` (227 righe: serve un indice in testa, regola Anthropic > 100 righe) |
| scripts | + `scaffold.sh --stack <angular|nextjs|nestjs|flutter> [--nx] --name <x>` → i comandi `@latest` oggi nella matrice; stampa i comandi con `--dry-run` · usa `check-dag.sh` e `next-adr-number.sh` condivisi |
| assets | + `project-blueprint-template.md` (Step 4.3) · + `banner.txt` (avviso iniziale) |
| description | ✅ |

**Dipendenze da altre skill da eliminare** (10 path `@devflow/skills/<altra>/…`): `task-template.md`, `invest-criteria.md`, `story-splitting.md` (task), `placeholder-map.md`, `config-template.md`, `templates/` (setup), `discovery-axes.md`, `adr-template.md` (discover). Soluzione: i file usati da 2 skill salgono al livello plugin; per `setup`, `init` invoca la skill `devflow.setup` invece di leggerne i file.

#### `devflow-setup` (249 righe — la più lunga)

| Cartella | Contenuto |
| --- | --- |
| references | = `placeholder-map.md`, `dependency-install.md` · `setup-anti-patterns.md` → `anti-patterns.md` · + `managed-blocks.md` (formato dei blocchi + regole di scrittura di Step 7, ≈25 righe) · + `questionnaire.md` (Step 3 + 3b, 36 righe) |
| scripts | + `managed-blocks.sh replace <file> <section-id> <contenuto>` → sostituzione dei blocchi `devflow-managed:start/end` (oggi fatta a mano dal modello: è il punto più fragile della skill) · + `token-budget.sh` → conteggio parole dei 4 file contro i budget di Step 6b · + `ensure-gitignore.sh` (Step 7b) |
| assets | → `templates/AGENTS.template.md`, `REGISTRY.template.md`, `PRODUCT.template.md`, `CONSTITUTION.template.md` (la cartella `templates/` sparisce) · → `config-template.md`, `notify-template.md` |
| description | ⚠ terza persona ok, ma non cita `constitution.md` → *"Generates AGENTS.md, REGISTRY.md, docs/product.md and constitution.md from the adapter templates and a questionnaire. Use when running devflow.setup after install, or when the adapter, stack or product context changes."* |

Con questi spostamenti il corpo scende da 249 a ≈170 righe.

### 2.4 Utility

#### `devflow-status` (133 righe)

| Cartella | Contenuto |
| --- | --- |
| references | → `status-schema.md` (da livello plugin, unico utente), **senza** lo snippet emitter · = `anti-patterns.md` |
| scripts | + `status-json.sh` → lo snippet che oggi sta in `status-schema.md` e che Step 0 dice di eseguire "verbatim". È uno script travestito da reference · + la riga learnings (blocco bash di riga 109) come `status-json.sh --learnings` |
| assets | + `dashboard.txt`, `dashboard-compact.txt`, `not-configured.txt` (i tre blocchi text) |
| description | ✅ |

#### `devflow-doctor` (92 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `remediation.md` (Step 4: problema → comando di fix) |
| scripts | → `doctor.sh` (unico utente) · `measure-session-tokens.sh` resta al livello plugin (lo usa anche il build) |
| assets | + `dashboard-template.txt` (Step 3) |
| description | ❌ → *"Diagnoses the DevFlow environment before a run: checks MCP server reachability, CLI toolchains, the active adapter configuration, pipeline state integrity and, optionally, the startup context budget. Supports --json, --fix and --context. Use when the user runs devflow.doctor, asks to diagnose the environment or MCP servers, audits startup context, or troubleshoots pipeline prerequisites."* |

#### `devflow-board` (96 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` |
| scripts | → `board.sh` + `test-board.sh`; aggiornare `post-edit-accumulate.sh` e `run-hook-tests.sh` |
| assets | = `board-template.html` (3108 righe). Opzionale: separare `board.css` e `board.js` per rendere leggibili i diff |
| description | ✅ |

#### `devflow-metrics` (96 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `telemetry-schema.md`, `anti-patterns.md` · + `indicators.md` (soglie e lettura di Step 3) |
| scripts | `metrics.sh` resta condiviso (lo usa `ship`); spostare dentro lo script il controllo `jq` della sezione Guards |
| assets | — l'output lo formatta `metrics.sh` |
| description | ❌ → *"Displays the local telemetry dashboard: token savings, estimated cost per feature, command durations, context-window use and compactions, context injected by DevFlow hooks, tool, skill and subagent usage, and pass@1. Use when inspecting pipeline metrics, token or context consumption, step timing or plugin usage, or when running devflow.metrics."* |

#### `devflow-learn` (241 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · + `instinct-schema.md` (campi: `id`, `trigger`, `confidence`, `scope`, `check_cmd`, `ratchet_max`…) · + `rigor-ratchet.md` (sottocomando `check`) |
| scripts | + `instincts.sh init|log|search|list|promote|prune|boost|check` → sostituisce **10 blocchi bash** (≈120 righe di yq/jq). Test: `test-instincts.sh` accanto a `test-learning-hooks.sh` |
| assets | + `instincts.yaml` (store iniziale, oggi `printf` di riga 70) · + `registry-pattern.md` (blocco "### Pattern: <TRIGGER>" per `REGISTRY.md`) |
| description | ❌ → *"Manages local and team instincts (.devflow-instincts.yaml, .devflow-instincts.shared.yaml): logs, searches, lists, checks, prunes, boosts and promotes them, with optional Rigor check_cmd and ratchet_max, to the team store and REGISTRY.md. Use when the user asks to log a finding, search learnings, run rigor checks, manage instincts or promote team patterns."* |

Il corpo passa da 241 a ≈110 righe: è la skill che guadagna di più.

#### `devflow-worktree` (143 righe)

| Cartella | Contenuto |
| --- | --- |
| references | = `anti-patterns.md` · la tabella delle porte base (Step 5) va in ogni `ADAPTER.md` come campo `dev_port`, non in una reference della skill |
| scripts | + `worktree.sh create|list|remove` → port offset (loop jq), `git worktree add/remove`, aggiornamento di `.devflow-worktrees.json`, overlap detection sulle File List |
| assets | + `worktree-entry.json` (forma della voce di registro, blocco json di riga 104) · + `notify-template.md` |
| description | ✅ |

### 2.5 Riepilogo core

| | references | scripts | assets |
| --- | --- | --- | --- |
| File nuovi | 22 (di cui 2 condivisi) | 18 (di cui 2 condivisi) | 23 (di cui 1 condiviso) |
| File spostati | 4 (+ 2 rinominati) | 3 (`board.sh`, `doctor.sh`, `review-packet.sh`) | 15 (+ `adr-template.md` al livello plugin) |
| `—` motivati | 0 | 4 (`auto`, `run`, `hotfix`, `brainstorm`) | 1 (`metrics`) |

---

## 3. Skill degli adapter (39)

Le skill degli adapter sono corte (33–78 righe) e quasi tutte hanno già `references/<tema>-patterns.md`. Quello che manca è uniforme: **controlli grep-abili** (`scripts/`) e **scheletri di codice** (`assets/`).

### 3.1 Angular

| Skill | references | scripts | assets |
| --- | --- | --- | --- |
| `angular-animations` | + `animation-patterns.md` (GSAP, migrazione da `@angular/animations`) | + `check-legacy-animations.sh` (`@angular/animations`, `BrowserAnimationsModule`, `trigger(`) | + `enter-leave.css` |
| `angular-architecture` | = `architecture-patterns.md` | + `check-boundaries.sh` (import tra feature, `@ngrx/store` vietato) | + `feature-tree.txt` |
| `angular-aria` | = `aria-patterns.md` | + `check-aria.sh` (`@angular/aria` installato; widget senza stile per `[aria-selected]`/`[aria-expanded]`) | + `listbox.html` |
| `angular-component` | = `component-patterns.md` | + `check-components.sh` (`@Input()`/`@Output()` decorator, assenza di `OnPush`, `standalone: false`) | + `component.ts` (scheletro signal + OnPush) |
| `angular-forms` | = `form-patterns.md` | — regole non grep-abili in modo affidabile (schema e stato) | + `signal-form.ts` |
| `angular-http` | = `http-patterns.md` | + `check-http.sh` (`.subscribe(` nei componenti, `HttpClient` iniettato nei componenti) | + `http-resource.ts`, `interceptor.ts` |
| `angular-routing` | = `routing-patterns.md` | + `check-routes.sh` (guard a classe `CanActivate`, route non lazy) | + `routes.ts`, `guard.ts` (i due blocchi oggi inline) |
| `angular-state` | = `state-patterns.md` | → usa `check-boundaries.sh` (regola `@ngrx/store`) → script a livello adapter | + `signal-store.ts` |
| `angular-testing` | = `testing-patterns.md` | + `run-tests.sh` (`pnpm run test -- --watch=false`, oggi inline) + `check-tests.sh` (Karma/Jasmine, `fakeAsync` dove serve `await`) | + `component.spec.ts` |
| `angular-theme` | = `theme-conventions.md` | + `check-hardcoded-styles.sh` (colori hex/rgb nei `.css`/template fuori dai token) | + `tokens.css` (layer + `@theme`) |

`adapters/angular/scripts/`: `check-boundaries.sh` (architecture + state), `check-angular.sh` (wrapper per `ship`).

### 3.2 Common

| Skill | references | scripts | assets |
| --- | --- | --- | --- |
| `common-caveman` | + `examples.md` (tabella prima/dopo, oggi nel corpo) | — riscrive la risposta: niente da eseguire | — non produce file |
| `common-clean-code` | + `red-flags.md` (catalogo esteso con esempi per stack) | + `check-size.sh` (file > N righe, funzioni > N righe, parametri > 4: soglie da argomento) | — principi, non file |
| `common-state-patterns` | + `stack-mapping.md` (tabella Riverpod / Signal Store / Zustand, oggi l'albero di decisione inline) | — sceglie, non verifica: i controlli stanno nelle skill di stato di ogni stack | — |
| `common-web-interface-guidelines` | = `guidelines-detail.md` | + `scan-ui.sh` (`<img>` senza `alt`, `outline: none`, `onClick` su `div`, `user-scalable=no`) | + `audit-report.md` (sezione "Output Format") |

`common-caveman` e `common-state-patterns` sono gli unici casi in cui due cartelle restano senza contenuto: sono skill di comportamento/scelta, non producono codice.

### 3.3 Flutter

| Skill | references | scripts | assets |
| --- | --- | --- | --- |
| `flutter-architecture` | = `feature-tree.md` | + `scaffold-feature.sh <name>` (crea l'albero di `feature-tree.md`) · + `check-layers.sh` (`domain/` che importa `data/` o `package:flutter`) | + `feature/` (scheletri `*.dart` dei layer) |
| `flutter-form` | + `form-patterns.md` (submit flow, edit form, wizard multi-step; ora 37 righe di Rules) | — | + `form_field.dart` (blocco di riga 33) |
| `flutter-layout` | + `layout-recipes.md` (overflow, constraint non limitati, scroll annidati, breakpoint) | + `check-layout.sh` (`ListView` dentro `Column` senza `Expanded`/`shrinkWrap`) | — layout troppo vari per uno scheletro utile |
| `flutter-models` | = `models-patterns.md` (122 righe: aggiungere indice) | → `codegen.sh` (`dart run build_runner build --delete-conflicting-outputs`) a livello adapter | + `entity.dart`, `dto.dart` (Freezed + `mock()`) |
| `flutter-riverpod` | = `riverpod-patterns.md` | → `codegen.sh` · + `check-riverpod.sh` (`ref.read` dentro `build`, `StateProvider` legacy) | + `notifier.dart` |
| `flutter-supabase` | = `supabase-patterns.md` | + `check-supabase.sh` (`Supabase.instance.client` fuori dai provider/datasource) | + `datasource.dart` |
| `flutter-supabase-migrations` | + `sql-conventions.md` (SQL Conventions + Destructive Changes, 18 righe) | + `migration.sh new|check|push` → `supabase migration new`, controllo che ogni `create table` abbia `enable row level security`, `db push --dry-run` prima di `push` | + `migration.sql` (con RLS) |
| `flutter-theme` | = `theme-conventions.md` | + `check-hardcoded-styles.sh` (`Color(0x`, `TextStyle(` fuori da `theme/`) | + `app_theme.dart` |

`adapters/flutter/scripts/`: `codegen.sh` (architecture, models, riverpod), `check-flutter.sh`.

### 3.4 NestJS

| Skill | references | scripts | assets |
| --- | --- | --- | --- |
| `nestjs-api-design` | = `api-design-patterns.md` | + `check-api.sh` (controller senza decorator Swagger, entity restituite senza DTO) | + `controller.ts`, `dto.ts` |
| `nestjs-architecture` | = `architecture-patterns.md` | + `check-cycles.sh` (`madge --circular` se presente, altrimenti `forwardRef(` come segnale) | + `module.ts`, `service.ts` |
| `nestjs-database` | = `database-patterns.md` | + `migration.sh generate|run` (TypeORM o Prisma in base al progetto) | + `entity.ts` / `schema.prisma` snippet |
| `nestjs-error-handling` | = `error-handling-patterns.md` | + `check-errors.sh` (`catch {}` vuoti, `console.log` invece del logger) | + `exception-filter.ts` |
| `nestjs-microservices` | = `microservices-patterns.md` | — | + `processor.ts`, `health.controller.ts` |
| `nestjs-performance` | = `performance-patterns.md` | + `check-bootstrap.sh` (`enableShutdownHooks` assente in `main.ts`) | — regole di configurazione, non file nuovi |
| `nestjs-security` | = `security-patterns.md` | + `check-security.sh` (`helmet`, `ValidationPipe` globale con `whitelist`, throttler in `main.ts`/`app.module.ts`) | + `guard.ts`, `main.security.ts` |
| `nestjs-testing` | = `testing-patterns.md` | — runner già nei comandi dell'adapter | + `service.spec.ts`, `app.e2e-spec.ts` |

Corpo: `nestjs-error-handling` riga 23 "Async outside the request is on you" → "is the caller's responsibility".

### 3.5 Next.js

| Skill | references | scripts | assets |
| --- | --- | --- | --- |
| `nextjs-architecture` | = `architecture-patterns.md` | + `check-boundaries.sh` (`'use client'` in `page.tsx`/`layout.tsx`, import server-only nei client) | + `route-segment/` (`page.tsx`, `layout.tsx`, `loading.tsx`) |
| `nextjs-components` | = `components-patterns.md` | → `check-boundaries.sh` (livello adapter) | + `client-component.tsx` |
| `nextjs-forms` | = `forms-patterns.md` | — | + `form.tsx` + `actions.ts` (RHF + Zod + Server Action) |
| `nextjs-metadata` | = `metadata-patterns.md` | + `check-metadata.sh` (route senza `metadata`/`generateMetadata`, assenza di `robots.ts`/`sitemap.ts`) | + `robots.ts`, `sitemap.ts`, `opengraph-image.tsx` |
| `nextjs-performance` | = `performance-patterns.md` | + `check-performance.sh` (`<img` invece di `next/image`, `<script` invece di `next/script`, font da CDN) · `analyze.sh` (`pnpm exec next analyze`) | — |
| `nextjs-server` | = `server-patterns.md` (118 righe: aggiungere indice) | — | + `server-action.ts`, `route-handler.ts` |
| `nextjs-state` | = `state-patterns.md` | + `check-stores.sh` (selettori senza `useShallow` che restituiscono oggetti) | + `store.ts` |
| `nextjs-testing` | = `testing-patterns.md` | — | + `component.test.tsx`, `action.test.ts` |
| `nextjs-ui` | = `ui-patterns.md` | → `check-hardcoded-styles.sh` (colori fuori da `@theme`) | + `globals.css` (token Tailwind v4), `button.tsx` (CVA) |

`adapters/nextjs/scripts/`: `check-boundaries.sh` (architecture + components), `check-nextjs.sh`.

`check-hardcoded-styles.sh` esiste in tre adapter con pattern diversi: un solo script in `adapters/common/scripts/` con i pattern per stack passati da argomento.

### 3.6 Description in terza persona — tutte le 39 degli adapter

Formato: `<Verbo-s> <cosa fa>. Use when <trigger>.` Restano i termini chiave per il routing (nomi di API, pattern di file).

| Skill | Description proposta |
| --- | --- |
| `angular-animations` | Implements Angular v22+ DOM animations with native CSS and animate.enter/animate.leave. Use when adding enter/leave or state-transition animations, migrating legacy @angular/animations, or integrating an animation library such as GSAP. |
| `angular-architecture` | Defines Angular app architecture: folders, boundaries, dependency flow and root wiring, standalone and signals-first, with NgRx Signal Store instead of @ngrx/store. Use when the user asks for structural changes or an architectural review. |
| `angular-aria` | Builds accessible Angular v22+ widgets (Accordion, Listbox, Combobox, Menu, Tabs, Tree, Grid) with the @angular/aria headless directives. Use when creating keyboard-navigable ARIA components or when ngListbox, ngCombobox, ngMenu, ngTabs, ngTree or ngGrid are imported. |
| `angular-component` | Writes Angular v22+ standalone components with signal inputs/outputs, OnPush, host bindings, content projection and lifecycle hooks. Use when creating a component, refactoring inputs to signals, or working on host bindings. |
| `angular-forms` | Builds Angular v22 Signal Forms with two-way binding, schema validation, field state and dynamic forms. Use when creating a form, adding validation, or building multi-step or conditional fields; not for template-driven forms or Formly. |
| `angular-http` | Loads data in Angular v22+ with resource(), httpResource() and HttpClient, including interceptors and loading/error states. Use when fetching data, integrating an API, or migrating Observables to signals. |
| `angular-routing` | Configures Angular v22+ routing: routes, guards, resolvers, navigation, lazy loading, prefetch and SSR/hydration rendering. Use when creating route files, writing guards or resolvers, or designing navigation flows. |
| `angular-state` | Builds NgRx Signal Stores with withState, withComputed, withMethods, rxMethod and withEntities. Use when creating a feature store, moving component state into a store, or handling async or entity state. |
| `angular-testing` | Writes Angular v22+ unit and integration tests with Vitest for components (signals, OnPush), services, HTTP and routing. Use when creating tests, mocking dependencies or raising coverage; not for E2E (Playwright) or non-Angular code. |
| `angular-theme` | Structures Angular theming with Tailwind and CSS layers: global styles, design tokens and dark mode. Use when the user asks for global styles, design tokens, dark mode or style architecture changes. |
| `common-caveman` | Rewrites the current response in caveman-speak, dropping articles, filler and hedging while keeping full technical accuracy (~75% fewer output tokens). Use when the user says caveman mode, talk like caveman, less tokens or be brief; applies to a single response only. |
| `common-clean-code` | Enforces Clean Code, SOLID and design principles across all technologies. Use when writing code, refactoring, designing architecture or reviewing code quality. |
| `common-state-patterns` | Compares state management across adapters (Riverpod for Flutter, Signal Store for Angular, Zustand for Next.js) and picks the right scope. Use when choosing a state solution, designing state architecture or diagnosing state-related bugs. |
| `common-web-interface-guidelines` | Audits UI files against the Vercel Web Interface Guidelines. Use when asked to review UI, check accessibility, audit design or UX, or check against best practices. |
| `flutter-architecture` | Designs Flutter features on the DevFlow Riverpod stack: layer ownership, cross-layer dependencies and the feature file tree. Use when designing a new feature, reviewing dependencies between layers, deciding which layer owns some logic, or scaffolding a feature. |
| `flutter-form` | Implements Flutter forms with flutter_form_builder and form_builder_validators, including validation, submit flow, edit forms and multi-step wizards. Use when creating or refactoring a form. |
| `flutter-layout` | Builds and fixes Flutter widget layouts: overflows, unbounded constraints, nested scrollables, alignment and responsive or adaptive breakpoints. Use when a layout overflows, misaligns or must adapt to screen size. |
| `flutter-models` | Designs Flutter domain entities, DTOs, enums, failures and repository contracts with Freezed and json_serializable, keeping JSON mapping at the boundary. Use when creating or refactoring models or repository interfaces. |
| `flutter-riverpod` | Implements Flutter state management with Riverpod: async state, invalidation and refresh, rebuild optimization, families and provider testing. Use when writing, refactoring or debugging providers. |
| `flutter-supabase-migrations` | Creates, reviews and applies Supabase database migrations, covering remote schema changes, migration drift, RLS updates and safe production rollout. Use when the database schema changes. |
| `flutter-supabase` | Applies Supabase rules in Flutter: provider-based client access, datasource boundaries, Postgrest queries, storage paths, realtime streams, RPC/functions and repository error mapping. Use when writing Flutter data, auth, storage or realtime code backed by Supabase. |
| `flutter-theme` | Implements theme-first Flutter styling with semantic Material 3 tokens (colors, typography, radii, spacing, component themes, light/dark mode), allowing scoped overrides only when unavoidable. Use when implementing or refactoring visual styling. |
| `nestjs-api-design` | Shapes NestJS APIs: response serialization, interceptors, pipes, versioning, Express v5 routes and OpenAPI docs. Use when creating or refactoring *.controller.ts, *.dto.ts, *.schema.ts, *.interceptor.ts, *.pipe.ts or @nestjs/swagger decorators. |
| `nestjs-architecture` | Structures NestJS modules: dependency injection, injection tokens, provider scopes, circular dependencies, service boundaries and config. Use when creating or refactoring *.module.ts, *.service.ts or any file wiring constructor DI. |
| `nestjs-database` | Implements data access with the project ORM (TypeORM 1 or Prisma 7): schema and entities, repositories, transactions, migrations and N+1 avoidance. Use when creating or refactoring *.entity.ts, prisma/schema.prisma, migration files or query code. |
| `nestjs-error-handling` | Handles NestJS errors: HTTP exceptions, exception filters, async errors in event and cron handlers, and structured logging. Use when creating or refactoring *.filter.ts, catch blocks, event handlers, scheduled tasks or any code that throws or logs errors. |
| `nestjs-microservices` | Implements NestJS MessagePattern/EventPattern communication, BullMQ background jobs (@nestjs/bullmq, bullmq 6) and Terminus health checks. Use when creating or refactoring *.processor.ts, message or event handlers, queue producers or health controllers. |
| `nestjs-performance` | Tunes NestJS 12 performance: async lifecycle hooks, lazy module loading, caching strategy and graceful shutdown. Use when touching main.ts bootstrap, lifecycle hooks, cache-manager code or LazyModuleLoader. |
| `nestjs-security` | Secures NestJS APIs: security headers, CSRF, guards, JWT auth, rate limiting, input validation (DTO classes or Standard Schema) and output sanitization. Use when creating or refactoring main.ts, *.guard.ts, auth strategies or any route accepting user input. |
| `nestjs-testing` | Writes NestJS TestingModule unit tests and Supertest e2e tests, mocking repositories and external services, on Vitest (ESM) or Jest 30 (CommonJS). Use when creating or refactoring *.spec.ts, *.e2e-spec.ts or test fixtures and mocks. |
| `nextjs-architecture` | Organizes the Next.js App Router: folders, route segments, layout nesting, the server/client boundary and proxy.ts. Use when creating routes or layouts, or reorganizing feature folders. |
| `nextjs-components` | Writes Next.js 'use client' components with React 19 hooks, interactivity and context providers, and fixes hydration errors. Use when touching files with the 'use client' directive. |
| `nextjs-forms` | Builds Next.js forms with React Hook Form, Zod 4, shadcn/ui Field and Server Actions. Use when touching useForm, zodResolver or z.object patterns. |
| `nextjs-metadata` | Configures Next.js metadata and SEO: the Metadata API, OG images, file-based metadata (robots, sitemap, icons) and viewport. Use when touching generateMetadata, metadata exports, opengraph-image, robots.ts or sitemap.ts. |
| `nextjs-performance` | Optimizes Next.js loading with next/image (preload, sizes, remotePatterns), next/font, next/script, bundling and bundle analysis. Use when touching img tags, next/image, font imports, script tags or next.config.ts. |
| `nextjs-server` | Implements Next.js Server Components, Server Actions, Route Handlers, data fetching and Cache Components ('use cache', cacheLife, cacheTag). Use when touching 'use server' files, app/api/**, **/actions.ts or 'use cache'. |
| `nextjs-state` | Builds Zustand 5 stores in Next.js: naming, selectors with useShallow, persist, and testing with real stores. Use when touching store.ts, *Store.ts or use*Store.ts files. |
| `nextjs-testing` | Tests Next.js apps with Jest and React Testing Library (Client Components, sync Server Components, Server Actions, Route Handlers, Zustand stores) and Playwright (async Server Components and flows). Use when touching *.test.tsx, *.test.ts, __tests__/** or e2e/**. |
| `nextjs-ui` | Styles Next.js UI with shadcn/ui primitives, Tailwind CSS v4 tokens (@theme inline), CVA variants, dark mode via next-themes and responsive layout. Use when touching components/ui/**, app/globals.css or UI styling. |

Corpo: `angular-aria` riga 38 "Headless = you style it" → "Headless = the consumer styles it". Le occorrenze in `common-caveman` (righe 29, 61–63) sono esempi citati: restano.

---

## 4. Cosa resta al livello plugin

| Livello | File | Motivo |
| --- | --- | --- |
| `templates/devflow/references/` | `adapter-resolution`, `state-machine`, `run-mode`, `escalation-ladder`, `model-selection`, `complexity-scoring`, `token-economy`, `design-skill`, `mcp-catalog`, `orientation`, `testing-patterns`, `verification-levels`, `security-checklist` | 2+ utenti (doc 14 §3.3) |
| | **nuove condivise**: `invest-criteria.md`, `story-splitting.md` (task + init), `dependency-dag.md` (blueprint + init), `lead-review.md` (task + plan) | Oggi sono in una skill e un'altra le legge per path |
| `templates/devflow/scripts/` | `devflow-state.sh`, `verify-stamp.sh`, `metrics.sh`, `measure-session-tokens.sh`, `agy-statusline.sh` | 2+ utenti, hook, build |
| | **nuovi condivisi**: `check-dag.sh`, `next-adr-number.sh` | blueprint + init, discover + init |
| `templates/devflow/assets/` | `logo.svg` · **nuovi**: `adr-template.md`, `run-report.md` | discover + init, auto + run |
| `adapters/<stack>/scripts/` | `check-<stack>.sh` (wrapper), `codegen.sh` (flutter), `check-boundaries.sh` (angular, nextjs) | 2+ skill dello stesso adapter |
| `adapters/common/scripts/` | `check-hardcoded-styles.sh` | 3 adapter |

---

## 5. Validator e build

In aggiunta a doc 14 §3.6:

- `validate-skills.sh --strict`:
  - errore se un file in `references/`, `scripts/` o `assets/` non è citato da `SKILL.md` (orfano) o se una cartella è vuota;
  - errore se `SKILL.md` cita `@devflow/skills/<altra-skill>/…` (dipendenza tra skill, §2.3);
  - errore se un file `*-template.*` sta in `references/` invece che in `assets/`;
  - errore se uno script in `scripts/` non è eseguibile, non ha `set -euo pipefail` o non risponde a `--help`;
  - controllo terza persona sulla `description` (doc 14 §4.4).
- `run-hook-tests.sh`: un suite per ogni nuovo script operativo (`instincts.sh`, `worktree.sh`, `open-pr.sh`, `managed-blocks.sh`, `status-json.sh`), con fixture in `templates/devflow/hooks/tests/` o in `scripts/test-*.sh` come oggi.
- `scripts/build-plugin.sh`: `RUNTIME_SH` deve includere `skills/*/scripts/*.sh` e `adapters/*/{scripts,skills/*/scripts}/*.sh`; verificare che il bit di esecuzione sopravviva in `dist/devflow/` e `dist/devflow-antigravity/`.
- `scripts/create-adapter.sh`: la skill `<stack>-architecture` generata nasce già con `references/`, `scripts/check-boundaries.sh` e `assets/feature-tree.txt` vuoti da compilare.

---

## 6. Piano di lavoro

Ogni PR è indipendente e non rompe i consumer. Dopo ognuna: `validate-skills.sh --strict`, `run-evals.sh` (se cambiano le description), `run-hook-tests.sh` (se cambiano script o hook), `validate-doc-links.sh`, `build-plugin.sh`.

| PR | Contenuto | Skill | Peso |
| --- | --- | --- | --- |
| 1 | Description in terza persona + 3 righe di corpo (`run`, `aria`, `error-handling`) + controllo nel validator | 48 | S |
| 2 | Template → `assets/`, rinomina degli `anti-patterns.md`, `examples.md`/`refinement-hints.md` in `references/`, reference/asset condivisi al livello plugin, fine delle dipendenze tra skill (`init`, `hotfix`) | 12 core | M |
| 3 | Script esistenti nelle skill (`board.sh`, `doctor.sh`, `review-packet.sh`) + `status-json.sh` estratto da `status-schema.md` | 4 core | S |
| 4 | Script operativi nuovi: `instincts.sh`, `worktree.sh`, `open-pr.sh`, `managed-blocks.sh` + test | 4 core | L |
| 5 | Script di controllo core: `check-task.md.sh`, `check-plan.sh`, `check-scope.sh`, `ac-coverage.sh`, `protected-blocks.sh`, `check-dag.sh`, `trace-ac.sh`, `resume-position.sh`, `token-budget.sh`, … + reference estratte dai corpi lunghi | 14 core | L |
| 6 | Adapter: reference mancanti (7), asset/scheletri, script di controllo per stack + wrapper `check-<stack>.sh` agganciato a `devflow.ship` | 39 | L, una PR per adapter |

Ordine consigliato: 1 → 2 → 3 → 4 → 5 → 6. La PR 1 va da sola perché cambia il routing e gli eval devono misurare solo quello. Se si fa anche la rinomina al gerundio (doc 14, parte A), va fatta **dopo** la PR 2, così i file si spostano una volta sola.

### Rischi

1. **Script di controllo troppo severi** nei progetti consumer: falsi positivi bloccano la pipeline. Mitigazione: negli adapter sono solo warning finché ogni regola non ha un test con fixture positiva e negativa.
2. **Portabilità** (macOS BSD vs Linux GNU, `rg` assente, `yq` v3 vs v4): ogni script dichiara e controlla le dipendenze all'inizio, come fa già `devflow-learn` nella sezione Guards.
3. **Il modello smette di leggere** ciò che è stato spostato: ogni spostamento lascia in `SKILL.md` una riga che dice *quando* leggere il file. L'eval di routing non lo copre: serve un giro manuale di `devflow.run` su un progetto di prova dopo le PR 2 e 5.
4. **Antigravity**: verificare che `build-antigravity.sh` copi `scripts/` e `assets/` di skill e adapter e che i path `@devflow/…` vengano riscritti anche lì.
