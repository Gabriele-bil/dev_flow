---
covers:
  - templates/devflow/skills/devflow-status/**
  - templates/devflow/skills/devflow-doctor/**
  - templates/devflow/skills/devflow-metrics/**
  - templates/devflow/skills/devflow-board/**
  - templates/devflow/skills/devflow-learn/**
  - templates/devflow/skills/devflow-worktree/**
  - templates/devflow/skills/devflow-docs/**
  - "!templates/devflow/skills/*/scripts/test-*"
---
# 05 — Skill di utilità

Questo documento descrive le skill di supporto alla pipeline DevFlow: nessuna di loro fa avanzare lo stato di una feature, ma servono a **osservarlo** (`status`, `board`, `metrics`), a **diagnosticare l'ambiente** (`doctor`), a **mantenere documentazione e memoria di progetto** (`docs`, `learn`) e a **parallelizzare il lavoro** (`worktree`).

Sorgenti: `templates/devflow/skills/devflow-{status,doctor,metrics,board,docs,learn,worktree}/SKILL.md`, gli script in `templates/devflow/scripts/` e gli hook in `templates/devflow/hooks/`.

| Skill | Comando | Scrive file? | Script principale | Invocabile dal modello |
| --- | --- | --- | --- | --- |
| `devflow-status` | `devflow.status [--json]` | no (`disallowed-tools: Write, Edit, NotebookEdit`) | `devflow-state.sh resolve` + `skills/devflow-status/scripts/status-json.sh` | sì |
| `devflow-doctor` | `devflow.doctor [--json] [--fix] [--context]` | solo con `--fix` | `skills/devflow-doctor/scripts/doctor.sh` | no (`disable-model-invocation: true`) |
| `devflow-metrics` | `devflow.metrics [--json] [--feature] [--since] [--retro] [--compare] [--export]` | no (`disallowed-tools: Write, Edit, NotebookEdit`); `--export --out` scrive un file locale tramite lo script | `scripts/metrics.sh` | sì |
| `devflow-board` | `devflow.board [--open] [--sync] [--port] [--json]` | sì (`devflow/board/`) | `skills/devflow-board/scripts/board.sh` | no (`disable-model-invocation: true`) |
| `devflow-docs` | `devflow.docs [audit\|sync]` | `audit`: solo `devflow/docs-audit.md`; `sync`: doc `sync`/`managed` su branch `doc/NNN_docs-sync` | `scripts/docs-drift.sh` + `scripts/docs-packet.sh` | sì (`effort: medium`) |
| `devflow-learn` | `devflow.learn [log\|search\|list\|check\|prune\|boost\|promote\|playbook\|rule\|review-noise]` | sì (instincts, `devflow/playbook.md`, `devflow/context/registry.md`) | `skills/devflow-learn/scripts/instincts.sh` + `scripts/playbook.sh` | sì |
| `devflow-worktree` | `devflow.worktree [create\|remove\|list] [feature]` | sì (`.devflow-worktrees.json`) | `skills/devflow-worktree/scripts/worktree.sh` | no (`disable-model-invocation: true`, `effort: low`) |

---

## devflow.status

### Scopo

Dashboard **read-only** dello stato della pipeline: feature attiva, stato del `plan.md`, avanzamento della File List, prossimo step e adapter. Risponde a "dove sono nella pipeline?" senza eseguire step né modificare codice. Con `--json` produce un oggetto macchina per CI/script con exit code stabili.

### Quando usarla / quando NO

- **Sì:** l'utente chiede a che punto è, cosa lanciare dopo, o vuole vedere lo stato corrente.
- **No:**
  - `devflow.setup` non ancora eseguito (manca `devflow/config.md`) → informa e si ferma.
  - L'utente vuole avanzare allo step successivo → reindirizzare direttamente al comando giusto.
  - Si vuole riprendere un lavoro interrotto → `devflow.resume` (status è solo uno snapshot).

### Input contract e argomenti

| Argomento | Effetto |
| --- | --- |
| *(vuoto)* | Dashboard testuale (Step 1–3) |
| `--json` | Salta Step 1–3, esegue `skills/devflow-status/scripts/status-json.sh` (schema in `skills/devflow-status/references/status-schema.md`); output = solo l'oggetto JSON, più l'exit code |

**Exit code in modalità `--json`** (da `skills/devflow-status/references/status-schema.md`):

| Exit | `health` | Condizione |
| --- | --- | --- |
| 0 | `healthy` | `plan.md` esiste, status legale, marker coerenti |
| 1 | `no-pipeline` | manca `devflow/config.md`, oppure la feature risolta non ha `plan.md` (o nessuna feature risolta); lo script richiede `jq` |
| 2 | `inconsistent` | status fuori dalle tabelle di `state-machine.md` (→ `next_step: unknown`), oppure status `implemented`/`beautified`/`tested`/`shipped`/`pr-opened` con voci `[pending]` residue |

`state_drift: true` (status in `.devflow-state.json` ≠ status in `plan.md`) è **solo informativo** e non produce exit 2: `plan.md` vince sempre.

Campi dell'oggetto JSON (`schema_version: 1`): `generated_at`, `adapter`, `app` (solo monorepo), `feature`, `plan_path`, `plan_status`, `next_step`, `complexity` (`quick|standard|thorough`, default `standard`), `progress {done, pending, total}`, `pending_files[]`, `checkpoint_present` (esistenza di `.checkpoint.json` nella cartella feature), `state_drift`, `quarantined_tests` (numero di voci in `devflow/test-quarantine.md`, `0` se assente: spec E2E ancora rosse dopo 3 tentativi di fix + flake di baseline, ADR 0033/0039), `health`.

Mappatura status → `next_step` codificata nell'emitter: `ready|implementing → devflow.implement`, `implemented|beautified → devflow.test`, `tested → devflow.ship`, `shipped → devflow.pr`, `pr-opened → devflow.task`, `blocked → devflow.resume`, altro → `unknown`.

### Flusso

```mermaid
flowchart TD
    S0["Step 0 — Mode: $ARGUMENTS contiene --json?"]
    S0 -->|sì| J1["bash status-json.sh"]
    J1 --> J2["Output solo JSON + exit code<br/>0 healthy / 1 no-pipeline / 2 inconsistent"]
    S0 -->|no| S1a{"devflow/config.md esiste?"}
    S1a -->|no| CC["Case C: DevFlow not configured.<br/>Run: /devflow.setup"]
    S1a -->|sì| S1L{"check-layout:<br/>Layout version 3?"}
    S1L -->|no| OB["Obsolete DevFlow layout<br/>→ /devflow.setup, stop"]
    S1L -->|sì| S1b["Step 1 — devflow-state.sh resolve<br/>(exit 1 → chiedi feature)"]
    S1b --> S1c["Leggi plan.md: Status, App, done/pending<br/>(fallback task.md se manca plan.md)"]
    S1c --> S1d["Drift check su .devflow-state.json<br/>(plan.md vince)"]
    S1d --> S2["Step 2 — Scansione devflow/features/<br/>id_name, status, app"]
    S2 --> S3{"Step 3 — feature attiva risolta?"}
    S3 -->|sì| CA["Case A: dashboard completa<br/>+ righe opzionali Metrics / Learnings"]
    S3 -->|no| CB["Case B: nessuna feature aperta<br/>suggerisci devflow.task / devflow.resume"]
```

Righe opzionali del Case A:

- `Metrics:` solo se esiste la cartella `.devflow-metrics/` (status **non** ricalcola nulla: rimanda a `devflow.metrics`).
- `Learnings:` solo se esiste `.devflow-learnings.jsonl` o `.devflow-instincts.yaml`; la riga è prodotta da `bash skills/devflow-status/scripts/status-json.sh --learnings` (conteggio learnings auto-rilevati e istinti contested).

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `devflow/config.md`, `devflow/features/*/plan.md` (e `task.md` come fallback), `.devflow-state.json` (solo drift), `devflow/features/<f>/.checkpoint.json` (solo esistenza, `--json`), `devflow/test-quarantine.md` (conteggio, `--json`) |
| Letti (opzionali) | `.devflow-metrics/` (solo esistenza), `.devflow-learnings.jsonl`, `.devflow-instincts.yaml` |
| Reference | `references/state-machine.md`, `references/adapter-resolution.md`, `skills/devflow-status/references/status-schema.md` (`--json`), `references/orientation.md` (correlata) |
| Scritti | nessuno |
| Cancellati | nessuno |

### Script invocati

- `scripts/devflow-state.sh check-layout` — verifica `**Layout version:** 3` (mancante o `< 3` → `Obsolete DevFlow layout → run /devflow.setup to upgrade`, nessun fallback legacy).
- `scripts/devflow-state.sh resolve [F]` — risolve la feature attiva (`NNN_name`) secondo `state-machine.md` → *Active feature resolution*; exit 1 = niente risolto (chiedere all'utente).
- `skills/devflow-status/scripts/status-json.sh [feature]`: richiede `jq`; legge `config.md` (adapter; per monorepo la tabella `## Apps` e il campo `**App:**` del plan), estrae `**Status:**`, `**Complexity:**`, conta le intestazioni `###` con `[done]`/`[pending]`, conta `devflow/test-quarantine.md`, calcola drift e salute. Con `--learnings` emette la riga `Learnings:`.

### Agenti e reference

Nessun agente. Reference: `state-machine.md`, `adapter-resolution.md`, `status-schema.md`, `orientation.md`; catalogo anti-pattern in `skills/devflow-status/references/anti-patterns.md`.

---

## devflow.doctor

### Scopo

Diagnostica pre-flight dell'ambiente: server MCP presenti nella configurazione del client (mai avviati né interrogati), toolchain CLI, configurazione adapter, integrità dello stato della pipeline, controlli specifici di Antigravity CLI e — con `--context` — audit del **budget di token all'avvio**. Ogni warning/errore porta un rimedio copia-incollabile. Principi: *zero-hard-dependency* (l'assenza di un MCP degrada al fallback CLI), *actionable-remediation*, *idempotent-and-safe* (nessuna mutazione senza `--fix`).

### Quando usarla / quando NO

- **Sì:** `devflow.doctor`, diagnosi dell'ambiente, verifica MCP, audit del contesto di avvio, prerequisiti mancanti.
- **No:** riprendere una feature interrotta → `devflow.resume`; diagnosticare un test o uno step fallito → `devflow.resume` (stato bloccato/incoerente) o `devflow.backprop`.

### Argomenti

| Flag | Effetto |
| --- | --- |
| *(vuoto)* | Diagnostica read-only, dashboard leggibile |
| `--json` | La skill esegue `doctor.sh --json` (inoltrando anche `--fix` e/o `--context` se passati), emette solo il JSON grezzo con il suo exit code e si ferma |
| `--fix` | Riparazioni sicure: reset di `.devflow-state.json` corrotto a `{}`; creazione di `.gitignore` se manca e append di `.devflow-state.json` e `.devflow-metrics/`; append di `## Commands` (o dei blocchi per-app) a `devflow/config.md` se mancante; rigenerazione di `devflow/adr/README.md` e degli indici `devflow/**/README.md` (`docs-index.sh`) |
| `--context` | Audit token di avvio per sorgente con proposte di taglio reversibili |

Exit code di `doctor.sh`: `0` healthy · `1` degraded (solo warning) · `2` unhealthy (almeno un errore critico).

### Flusso

```mermaid
flowchart TD
    A["Step 1 — Parse $ARGUMENTS"] --> B{"--json?"}
    B -->|sì| BJ["bash doctor.sh --json [--context]<br/>emetti JSON grezzo + exit code"] --> STOP(["Fine"])
    B -->|no| C["Step 2 — bash doctor.sh [--fix] [--context]"]
    C --> C1["Sez. 1: rileva client<br/>Antigravity / Claude Code"]
    C1 --> C2["Sez. 2: rileva adapter<br/>config.md o auto-detect"]
    C2 --> C3["Sez. 3: MCP configurati<br/>baseline / stack-core / conditional"]
    C3 --> C4["Sez. 4: toolchain CLI<br/>+ tool opzionali + impeccable"]
    C4 --> C5["Sez. 5: git, state, gitignore, layout v3,<br/>root allowlist, indici, E2E target,<br/>plugin Antigravity, instincts"]
    C5 --> C6{"--context?"}
    C6 -->|sì| C7["Sez. 6: Startup Context Audit"]
    C6 -->|no| D
    C7 --> D["Step 3 — Dashboard<br/>OK / DEGRADED / CRITICAL"]
    D --> E{"warning o errori?"}
    E -->|sì| F["Step 4 — Piano di rimedio (remediation.md):<br/>comandi install, blocchi MCP composti<br/>da mcp-catalog.md, devflow.setup --mcp"]
    E -->|no| G(["Healthy: procedi con lo step corrente"])
```

### Cosa fa davvero `skills/devflow-doctor/scripts/doctor.sh`

1. **Client.** `Antigravity` se è impostato `ANTIGRAVITY_CONVERSATION_ID` o `ANTIGRAVITY_APP_DIR`, o esistono `~/.gemini/antigravity-cli`, `~/.gemini/antigravity-ide` o `<workspace>/.agents`. `CLAUDECODE` impostata vince e forza `Claude Code`; in alternativa basta `.mcp.json` o `~/.claude.json` se il client è ancora `Unknown`. Config MCP raccolte: `~/.gemini/config/mcp_config.json`, `~/.gemini/antigravity/mcp_config.json`, `<ws>/.agents/mcp_config.json`, `<ws>/.mcp.json`, `~/.claude.json` (inclusa la chiave `.projects[<ws>].mcpServers`).
2. **Adapter.** Legge `**Adapter:**` da `devflow/config.md` (poi `<progetto>/.devflow/config.md`, poi `config.md` del plugin); se assente o `[TODO`, inferisce da `pubspec.yaml` → flutter, `angular.json`/`@angular/` → angular, `next.config.*`/`"next"` → nextjs, `nest-cli.json`/`@nestjs/` → nestjs, `"three"` in `package.json` → threejs.
3. **MCP.** Verifica solo la **presenza nella configurazione** (non la raggiungibilità). Baseline: `context7`, `sequential-thinking`, `code-review-graph`. Stack-core: `dart` (flutter); `angular-cli` + `playwright`; `next-devtools` + `playwright`; `openapi` (nestjs); `playwright` (threejs). Assenti → `DEGRADED` + warning. Condizionali (`supabase`, `postgres` se `pg|postgres|typeorm` in `package.json`, `shadcn` se nextjs + `components.json`, `sentry`) → `OPTIONAL` senza warning.
4. **CLI.** Richiesti: `git`, `jq` (assenti → critico). Info (mai warning): `typescript-lsp` per gli adapter Angular, NestJS, Next.js e three.js, cercato in `~/.claude/plugins/installed_plugins.json`. Opzionali: `gh` (o `glab` quando il remote `origin` è su GitLab), `yq` (instincts), `timeout`/`gtimeout` (Stop hook lint/typecheck), `curl` e `shasum`/`sha256sum` (cache WebFetch). Per adapter: `flutter`+`dart` richiesti; `node` richiesto + `pnpm`/`ng` opzionali (angular); `node` + `pnpm` (nextjs, threejs); `node`+`npm` richiesti, `nest` opzionale (nestjs). `code-review-graph`: CLI presente e grafo costruito in `.code-review-graph/graph.db`. Per adapter UI (angular/nextjs/flutter/threejs) cerca la skill `impeccable` in varie directory o in `~/.claude/plugins/installed_plugins.json`.
5. **Pipeline & repo.** Git (working tree pulito/sporco = OK/WARN, fuori da un repo = FAIL critico); `.devflow-state.json` (JSON valido → OK con `feature`/`next_step`; corrotto → FAIL critico, con `--fix` sovrascritto con `{}`); `.gitignore` contiene `.devflow-state.json` e `.devflow-metrics/`; `## Commands` in `devflow/config.md` (`--fix` lo aggiunge); **Layout version** (`**Layout version:** 3`, altrimenti FAIL; file v2 senza layout → FAIL); **allowlist dei Markdown in root** (D1: WARN su `CLAUDE.md`, `GEMINI.md` o altri `*.md` extra); indice ADR (`devflow/adr/README.md`) e indici ricorsivi `docs-index.sh --check` (`--fix` li rigenera); **E2E smoke target** (ADR 0033: config + binario Playwright per angular/nextjs/threejs, `maestro` o `integration_test/` per flutter, `jest-e2e.json` / `*.e2e-spec.ts` in `test/` per nestjs; assente → INFO, L4b N/A); conteggio istinti (`- id:`) in `.devflow-instincts.yaml`.
6. **Controlli Antigravity.**
   - Plugin installato in `~/.gemini/config/plugins/devflow`, `~/.gemini/antigravity-cli/plugins/devflow` o `<ws>/.agents/plugins/devflow`: senza `hooks.json` alla radice → WARN ("guards and telemetry inactive"), rimedio `agy plugin install <path>/dist/devflow-antigravity`.
   - `~/.gemini/config/config.json` con `.plugins["devflow"].enabled == false` → WARN, rimedio `agy plugin enable devflow`.
   - `~/.gemini/antigravity-cli/settings.json`: JSON invalido → FAIL critico; `modelProvider=gemini` senza `GEMINI_API_KEY` → FAIL; chiave impostata senza `modelProvider=gemini` → WARN; `artifactReviewPolicy=always-proceed` → INFO; `disableSlashCommands=true` → WARN (blocca `/devflow-*` in `-p`); nessuna `statusLine.command` → INFO che segnala `scripts/agy-statusline.sh`.
7. **Startup Context Audit (`--context`).** Stima token = `(byte + 3) / 4`.
   - Documenti governanti: `AGENTS.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/README.md`. Soglie: `AGENTS.md` > 24.000 byte (cap per singolo file di regole Antigravity) o > 2000 token; `devflow/context/registry.md` > 3000 token. Inoltre `ARCHITECTURE.md` drift (`Verified at` + `validate-mermaid.sh`), `DESIGN.md`/`PRODUCT.md` + `ui-guidelines.md` su app UI.
   - Descrizioni delle skill core (su Claude Code solo la riga `description:`; su Antigravity tutto il frontmatter + path).
   - Skill di adapter + `common` (su Antigravity conteggiate 0: non scansionate all'avvio).
   - Solo Antigravity: frontmatter degli agenti (`agents/*.md` + `.agents/agents/*.md`) e regole (`rules/*.md` + `.agents/rules/*.md`; file interi se `trigger: always_on` o assente).
   - Istinti locali + condivisi: > 25 voci → WARN con rimedio `/devflow.learn prune`.
   - Schemi MCP: Claude Code ≈ 400 token per server; Antigravity = 150 token per tool marcato `eager: true`. Su Antigravity calcola anche il **Customization Cap** (skill + agenti + regole + MCP eager) contro 20.000 token.
8. **Verdetto e output.** JSON: `{status, exit_code, client, adapter{name,status}, mcp_servers[], cli_tools[], pipeline_health[], remediations[]}` + `context_audit[]`/`context_total_est_tokens` con `--context`. Output testuale: sezioni numerate, stato complessivo, "Recommended Actions" e suggerimento `devflow.setup --mcp`.

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | config MCP (`mcp_config.json` vari, `.mcp.json`, `~/.claude.json`), `devflow/config.md`, `package.json`, `pubspec.yaml`, `components.json`, `playwright.config.*`, `jest-e2e.json`, `devflow/adr/*.md`, `*.md` in root, `.devflow-state.json`, `.gitignore`, `.devflow-instincts.yaml`, `~/.gemini/config/config.json`, `~/.gemini/antigravity-cli/settings.json`, `~/.claude/plugins/installed_plugins.json`, `PATH` |
| Letti (`--context`) | `AGENTS.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/README.md`, `skills/*/SKILL.md`, `adapters/*/skills/*/SKILL.md`, `agents/*.md`, `rules/*.md`, `.agents/{agents,rules}/*.md`, `.devflow-instincts*.yaml` |
| Scritti (solo `--fix`) | `.devflow-state.json` (→ `{}`), `.gitignore` (creato se manca + append), `devflow/config.md` (`## Commands`), `devflow/adr/README.md`, indici `devflow/**/README.md` |
| Cancellati | nessuno |

### Agenti e reference

Nessun agente. Reference citate: `references/design-skill.md` (fallback `DESIGN.md`), `references/mcp-catalog.md` (nei messaggi di rimedio), `skills/devflow-doctor/references/anti-patterns.md`. Complementare a `devflow.metrics` (che misura il contesto iniettato a runtime dagli hook).

---

## devflow.metrics

### Scopo

Aggrega la cartella di telemetria locale `.devflow-metrics/` (gitignored, scritta dagli hook solo nei progetti DevFlow — ADR 0043 —, mai inviata fuori dalla macchina) in una dashboard: risparmio token del filtro bash, costo stimato per feature/step/modello, durate per comando (avg/p50/p90), uso della finestra di contesto e compattazioni, contesto iniettato dagli hook, uso di tool/skill/MCP/subagent (latenza ed error rate per MCP), funnel e velocity delle feature (lead time, tempo per status, attesa agente vs umano), feedback, sessioni, calibrazione del rischio PR (`risk.jsonl`), efficacia del playbook (`playbook.jsonl`, tasso di ricomparsa post-iniezione), overhead degli hook (`hooks.jsonl`, opt-in) e qualità (`tool_success_rate` — ex `pass@1`, escluse ricerche senza match e fail-first attesi — retry loop, letture duplicate, check fuori da `verify-stamp.sh`).

### Quando usarla / quando NO

- **Sì:** ispezionare metriche, consumo di token/contesto, tempi degli step, uso del plugin.
- **No:** diagnostica ambiente/MCP → `devflow.doctor`; stato della pipeline → `devflow.status`; gestione istinti → `devflow.learn`.

### Input contract e argomenti

Guardia: `jq` installato, altrimenti `ERROR: jq not installed` ed exit 1.

| Flag | Effetto |
| --- | --- |
| `--json` | Payload strutturato (CI, confronto tra versioni del plugin) |
| `--feature <name>` | Filtra le righe con `feature == name` |
| `--since <YYYY-MM-DD>` | Solo righe con `ts >= data` |
| `--retro <feature>` | Punteggio deterministico 0–100 di "salute" della feature su 6 dimensioni pesate, top 5 detector hit e **Candidate instincts** (alimenta lo step *Lessons* di `devflow.pr` / `devflow.ship`); combinabile con `--json` |
| `--compare <v1> <v2>` | Confronto tra versioni del plugin: token, costo, contesto, mix di tool explore/semantic, `tool_success_rate`, lead time, esiti |
| `--export ndjson\|csv [--out <path>]` | Export locale normalizzato (righe v1 + v2) su stdout o in un file |

Exit code di `metrics.sh`: `0` successo (anche stato vuoto) · `1` argomento invalido o errore fatale.

### Flusso

```mermaid
flowchart TD
    G["Guard: command -v jq"] -->|assente| X(["ERROR: brew install jq"])
    G --> S1["Step 1 — Parse argomenti<br/>--json / --feature / --since / --retro<br/>--compare / --export"]
    S1 --> S2["Step 2 — bash metrics.sh $ARGUMENTS"]
    S2 --> R{"--retro?"}
    R -->|sì| RT["Retro: 6 dimensioni<br/>control 25, tools 20, latency 20,<br/>tokens 15, recovery 10, delivery 10<br/>+ detector hits + candidate instincts"]
    R -->|no| AG["Sezioni 1–8d: filter, cost, commands,<br/>context, tools, usage, quality, features,<br/>risk, playbook, hook overhead"]
    AG --> P["Payload unificato<br/>JSON o dashboard testuale"]
    RT --> S3
    P --> S3["Step 3 — Interpreta indicatori chiave<br/>(soglie in references/indicators.md)"]
```

### Cosa fa davvero `scripts/metrics.sh`

- Directory: `DEVFLOW_METRICS_DIR` (default `.devflow-metrics`); se manca il file nella cartella legge i log legacy pre-2.1 in root (`.devflow-metrics.jsonl`, `.devflow-filter-stats.jsonl`). Legge anche i file ruotati `<file>.1`.
- `read_log` scarta righe non-JSON, applica `--since` e (per `turns`, `tools`, `prompts`, `subagents`, `features`, `feedback`) il filtro `--feature`. Le righe passano per file temporanei (`--slurpfile`) per non superare `ARG_MAX`.
- **Retro:** individua la cartella feature (`devflow/features/<f>` o `<f>_*`), legge `plan.md` (`**Status:**`, `**Plan reworks:**`), `verification.md` (`**Result:**`, righe `PASS`/`PARTIAL`/`FAIL`), `.checkpoint.json` (`errors_tried`), `.devflow-run.json` (`ship_grader_iteration_count`); combina `turns`, `tools`, `features`, `sessions`, `.devflow-observe.jsonl`, `.devflow-learnings.jsonl`. Dimensioni: *control* (blocked, transizioni all'indietro, ship bump, plan rework, step ripetuti), *tools* (retry loop, letture duplicate, % errori), *latency* (rapporto p90/mediana delle durate per step), *tokens* (compattazioni, contesto medio, % cache hit), *recovery* (errori identici ripetuti, check non stampati), *delivery* (verifica + PR).
- Legge anche gli stream v2 `checks`, `verifications`, `reviews`, `runs`, `risk`, `playbook`, `hooks`, `fetch-cache` (tutti filtrati per `--feature`).
- **Precisione dei reviewer:** da `reviews.jsonl` (`by_reviewer`, `discarded_categories`) calcola `quality.outcomes.reviews.by_reviewer[]` (finding bloccanti confermati / segnalati per agente, il più basso per primo), `discarded_categories[]` e `do_not_flag_candidates[]` (categorie scartate ≥ 3 volte); il dashboard mostra "Reviewer precision" e "Most discarded"; `proven`/`suspected` (ADR 0044) sommano i finding di correttezza dimostrati o no da un test ("Proven by a test").
- **Quality:** `.devflow-observe.jsonl` → `total`, `failed`, `tool_success_rate` (alias legacy `pass_at_1_rate`) `= (total - failed) / total` esclusi no-match e fail-first attesi (`devflow-state.sh red on|off`), `duplicate_reads`, `unstamped_checks` (regex su `pnpm|npm|yarn|bun test|lint|...`, `npx tsc|eslint|...`, `flutter test|analyze`, `dart analyze` senza `verify-stamp`), `calls_by_step`; `.devflow-learnings.jsonl` → `retry_loops_detected`; `.devflow-test-summary.json` → `test_suite_pass_pct`.
- **Features:** `features.jsonl` → started/completed, completion rate, file pianificati vs toccati, LOC; `feedback.jsonl` → ultime 5 note.
- Stato vuoto: elenca quale hook genera quale file.

### Schema di telemetria (`skills/devflow-metrics/references/telemetry-schema.md`)

| File in `.devflow-metrics/` | Scrittore (evento) | Una riga per |
| --- | --- | --- |
| `turns.jsonl` | `stop-metrics.sh` (Stop) | turno del modello con usage token |
| `timings.jsonl` | `stop-metrics.sh`, `post-task-create.sh` | turno di un comando devflow (timeline del board) |
| `tools.jsonl` | `observe.sh post` (PostToolUse / PostToolUseFailure) | chiamata di tool |
| `context.jsonl` | `hooks/lib/emit.sh` `df_context` (qualsiasi hook) | iniezione di contesto da parte di un hook |
| `sessions.jsonl` | `metrics-collect.sh` (SessionStart, PreCompact, SessionEnd) | avvio, compattazione, fine sessione |
| `prompts.jsonl` | `metrics-collect.sh prompt` (UserPromptSubmit) | prompt utente |
| `subagents.jsonl` | `metrics-collect.sh subagent-stop` (SubagentStop) | subagent terminato |
| `filter-stats.jsonl` | `post-bash-output-filter.sh` | output shell filtrato |
| `model-switch.jsonl` | `post-model-switch.sh` | cambio di modello |
| `features.jsonl` | `post-task-create.sh`, `devflow-state.sh` | ciclo di vita feature (`start`, `complete`, `status_change`, `ship_bump`, `backprop`, `gate`) |
| `checks.jsonl` | `verify-stamp.sh` | esecuzione di un check stampato (`test`, `lint`, `analyze`, `build`, `e2e`, `format`, `codegen`) |
| `verifications.jsonl` | `devflow-state.sh set plan tested` | run di verifica AC (conteggi di `verification.md` + tentativo) |
| `reviews.jsonl` | `devflow-state.sh review-log` (`devflow.ship`) | sintesi della review di ship, con finding bloccanti segnalati/confermati per reviewer e categoria di ogni scarto del validator |
| `runs.jsonl` | `devflow-state.sh run arm\|bump\|disarm` | ciclo di vita del run autonomo (`run_id`, modo, esito, durata) |
| `feedback.jsonl` | `devflow-state.sh feedback` (devflow.pr) | nota di feedback |
| `risk.jsonl` | `pr-risk.sh` (`devflow.pr` Step 5b) | snapshot del risk score all'apertura della PR |
| `handoffs.jsonl` | `devflow-state.sh handoff write\|consume` | ciclo di vita dell'handoff di sessione |
| `slices.jsonl` | `devflow-state.sh slice-log` | wave parallele e dispatch di `slice-implementer` |
| `playbook.jsonl` | `playbook.sh query\|add\|seen\|recurrence` | iniezioni, aggiunte candidate, dedup, ricomparse post-iniezione |
| `docs.jsonl` | `docs-packet.sh log`, `docs-drift.sh --log` | aggiornamenti `doc-keeper` e audit di drift |
| `tests.jsonl` | `test-brief.sh log` | run di `test-author`, verdetti di arbitrato, statistiche E2E |
| `hooks.jsonl` | hook con `DEVFLOW_HOOK_PROFILE=1` (opt-in) | latenza per hook |
| `fetch-cache.jsonl` | `pre-fetch-cache.sh` | hit/miss della cache WebFetch (nessun URL salvato) |
| `instincts.jsonl` | `session-start-learnings.sh`, `post-edit-instinct-context.sh` | ID di istinti iniettati (usato da `learn prune --stale`) |
| `.pending/` | `observe.sh pre` | marker di chiamata in corso |

Gli stream v2 (`checks`, `verifications`, `reviews`, `runs`, `risk`, `handoffs`, `slices`, `playbook`, `docs`, `tests`) sono scritti dagli script di pipeline, non dagli hook del diagramma sotto.

Fuori dalla cartella: `.devflow-observe.jsonl` (`observe.sh`, eventi `pre`/`post`/`stop`), `.devflow-learnings.jsonl` (`observe.sh`, righe `retry_loop`), `.devflow-test-summary.json`.

Campi comuni: `ts`, `session`, `host` (`claude`/`antigravity`), `feature`, `command`, `step`, `next_step`; le righe v2 aggiungono `schema: 2`, `plugin_version`, `run_id` (run armato), `feature_source` e `pricing_version` sulle righe di costo. Variabili: `DEVFLOW_METRICS_DIR=off` disattiva tutto; `DEVFLOW_METRICS_LOG`, `DEVFLOW_TIMINGS_LOG`, `DEVFLOW_FILTER_STATS`, `DEVFLOW_MODEL_SWITCH_LOG` redirigono un singolo file; `DEVFLOW_PRICING_JSON` sovrascrive la tabella prezzi. Rotazione a 2 MiB. Privacy: nessun testo di prompt, contenuto di file o output di tool, solo dimensioni/nomi/conteggi (i primi 60 caratteri dei comandi filtrati in `filter-stats`).

### Hook che alimentano le metriche

```mermaid
flowchart LR
    SS["SessionStart"] --> MC["metrics-collect.sh"]
    SS --> SSL["session-start-learnings.sh"]
    UPS["UserPromptSubmit"] --> MC
    PRE["PreToolUse"] --> OBS["observe.sh pre"]
    POST["PostToolUse / Failure"] --> OBS2["observe.sh post"]
    POST --> PBF["post-bash-output-filter.sh"]
    POST --> PTC["post-task-create.sh"]
    POST --> PEI["post-edit-instinct-context.sh"]
    PC["PreCompact"] --> MC
    ST["Stop"] --> SM["stop-metrics.sh"]
    SAS["SubagentStop"] --> MC
    SE["SessionEnd"] --> MC
    PMS["PostModelSwitch"] --> PMSH["post-model-switch.sh"]
    MC --> F1["sessions / prompts / subagents .jsonl"]
    OBS --> F2[".devflow-observe.jsonl"]
    OBS2 --> F3["tools.jsonl + .devflow-observe.jsonl<br/>+ .devflow-learnings.jsonl"]
    PBF --> F4["filter-stats.jsonl"]
    PTC --> F5["features.jsonl + timings.jsonl"]
    SM --> F6["turns.jsonl + timings.jsonl"]
    SSL --> F7["instincts.jsonl + context.jsonl"]
    PEI --> F7
    PMSH --> F8["model-switch.jsonl"]
    F1 --> M["metrics.sh"]
    F2 --> M
    F3 --> M
    F4 --> M
    F5 --> M
    F6 --> M
    F7 --> M
```

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `.devflow-metrics/{turns,tools,context,sessions,prompts,subagents,filter-stats,features,feedback,checks,verifications,reviews,runs,risk,playbook,hooks,fetch-cache}.jsonl` (+ `.1`), `.devflow-observe.jsonl`, `.devflow-learnings.jsonl`, `.devflow-test-summary.json`; con `--retro` anche `plan.md`, `verification.md`, `.checkpoint.json`, `.devflow-run.json` |
| Scritti | nessuno (solo directory temporanea `mktemp -d`, rimossa con `trap`); `--export … --out <path>` scrive il file di export |
| Cancellati | nessuno |

### Agenti e reference

Nessun agente. Reference: `skills/devflow-metrics/references/telemetry-schema.md`, `skills/devflow-metrics/references/indicators.md` (soglie dello Step 3), `skills/devflow-metrics/references/anti-patterns.md`. `metrics.sh --retro` è invocato anche da `devflow-ship` (step Lessons).

---

## devflow.board

Il board mostra anche i follow-up aperti di `devflow/follow-ups.md` (ADR 0049): li stampa sotto il riepilogo e `board.sh` li salva come `follow_ups` in `board-data.json`; la vista HTML non li disegna ancora.

### Scopo

Genera e sincronizza una board HTML **statica, deterministica e read-only** in `devflow/board/index.html`: colonne Kanban, grafo delle dipendenze (`Blockers`/`Unlocks`) con critical path, documenti Markdown formattati, tempi per comando e una striscia **velocity** (feature avviate/completate, pass rate dei check, run autonomi). La UI è sempre la copia byte-per-byte del template; cambia solo il manifest dati.

### Quando usarla / quando NO

- **Sì:** `devflow.board`, aprire la kanban visuale, ispezionare lead time dei task.
- **No:** stato in terminale o gate CI → `devflow.status`; risparmi token/pass@1 → `devflow.metrics`; modificare stato/spec → mai dalla board, usare `devflow.task`/`plan`/`implement`.

### Input contract e argomenti

Verifiche prima di procedere (fallimento → stop, nessun artefatto parziale): `jq` installato; esistono `skills/devflow-board/assets/board-template.html` e `skills/devflow-board/scripts/board.sh`; con `--port <N>` la porta è numerica e libera.

| Flag | Effetto |
| --- | --- |
| *(vuoto)* | Genera board (copia template + manifest) |
| `--sync` | Aggiorna solo `board-data.js`/`board-data.json` senza ricreare `index.html` (lo crea se manca) |
| `--open` | Apre `index.html` nel browser (o l'URL `http://localhost:<port>/devflow/board/index.html` con `--port`) |
| `--port <port>` | Avvia `python3 -m http.server <port> --bind 127.0.0.1` dalla root del workspace (abilita `fetch()` di `.md` via `../../<path>` e di `board-data.json`); porta occupata (`lsof`) o `python3` assente → exit 1 |
| `--json` | Stampa il payload JSON su stdout |
| `--quiet` / `-q` | Sopprime l'output ed esce 0 sugli errori non fatali — usato dagli hook di auto-sync con `--sync` |

### Flusso

```mermaid
flowchart TD
    IC["Input contract: jq, template, board.sh, porta libera"] -->|fallisce| STOP(["Stop: nessun artefatto parziale"])
    IC --> S1["Step 1 — Parse --sync / --open / --port / --json"]
    S1 --> S2["Step 2 — bash board.sh $ARGUMENTS"]
    S2 --> Q{"--sync --quiet e index.html assente?"}
    Q -->|sì| Z(["exit 0 silenzioso"])
    Q -->|no| P["Parsing: features/*/task.md, plan.md, verification.md,<br/>project-blueprint.md, devflow/adr/*.md, .devflow-state.json,<br/>turns, timings, features, runs, checks .jsonl"]
    P --> K["Kanban a 5 colonne + DAG<br/>Blockers/Unlocks + critical path"]
    K --> T["Tempi per comando, lead time,<br/>status_timeline + velocity"]
    T --> H{"--sync e index.html esiste?"}
    H -->|no| CP["cp board-template.html → index.html"]
    H -->|sì| W
    CP --> W["Scrittura atomica board-data.json<br/>e board-data.js (tmp + mv)"]
    W --> GI["Append a .gitignore (se esiste):<br/>.devflow-metrics/ e devflow/board/"]
    GI --> SRV{"--port?"}
    SRV -->|sì| HTTP["python3 -m http.server dalla root del workspace<br/>URL /devflow/board/index.html"]
    SRV -->|no| OP{"--open?"}
    OP -->|sì| BR["open / xdg-open index.html"]
    OP -->|no| S3
    HTTP --> S3["Step 3 — Riepilogo: percorso, KPI completamento,<br/>tempo totale, stato auto-sync"]
    BR --> S3
```

### Cosa fa davvero `skills/devflow-board/scripts/board.sh`

- **Colonne Kanban** (da `task.md`/`plan.md` Status): `pr_opened_done` se task `done` o plan `pr-opened`; `implemented_verified` se plan `implemented|beautified|tested|shipped`; `in_progress` se `implementing|blocked`; `planned_ready` se `ready`; altrimenti `draft_clarified`.
- **Avanzamento:** conta `### ... [done]/[pending]` nel plan; se assenti usa le checkbox `- [x]`/`- [ ]`.
- **DAG:** calcola livello topologico e critical path (catena di dipendenze più lunga, con peso come tie-breaker) e marca `on_critical_path` per ogni task.
- **Timeline e velocity:** per ogni task `status_timeline` (eventi `status_change` di `features.jsonl`); a livello progetto `velocity` = `features_started`/`features_completed`, `checks_total`/`checks_passed`/`checks_pass_rate_pct` (`checks.jsonl`), `autonomous_runs_armed`/`completed`/`total_duration_sec` (`runs.jsonl`), tempo di sviluppo e lead time totali; la UI li mostra nella striscia `velocity-summary`.
- **Server:** con `--port` lo script fa `cd` nella root del workspace e serve `http://localhost:<port>/devflow/board/index.html` (il template legge i Markdown con `../../<relPath>`); con `--open` apre quell'URL.
- **Output:** `board-data.js` assegna `window.__DEVFLOW_BOARD_DATA__` e chiama `window.__DEVFLOW_ON_DATA_LOADED__` se definita.
- Template cercato nel plugin, poi in `templates/devflow/...` o `dist/devflow/...` del workspace (fallback per lo sviluppo del plugin stesso).

### Auto-sync tramite hook

Tutti eseguono `board.sh --sync --quiet` solo se `devflow/board/index.html` esiste:

| Hook | Evento | Condizione aggiuntiva |
| --- | --- | --- |
| `post-edit-accumulate.sh` | PostToolUse `Write\|Edit\|MultiEdit` (async, timeout 5s) | path modificato sotto `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `.devflow-state.json` o `.devflow-metrics/` |
| `post-task-create.sh` | PostToolUse `Write` (async, timeout 5s) | creazione di un task |
| `stop-metrics.sh` | Stop (async, timeout 10s) | dopo aver scritto `turns`/`timings` |

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `skills/devflow-board/assets/board-template.html`, `devflow/features/*/{task,plan,verification}.md`, `devflow/plans/project-blueprint.md`, `devflow/adr/*.md`, `.devflow-state.json`, `.devflow-metrics/{turns,timings,features,runs,checks}.jsonl` |
| Scritti | `devflow/board/index.html` (prima volta o senza `--sync`), `devflow/board/board-data.js`, `devflow/board/board-data.json`, `.gitignore` (append, solo se esiste) |
| Cancellati | nessuno (i `.tmp` vengono rinominati) |

### Agenti e reference

Nessun agente. Reference: `skills/devflow-board/references/anti-patterns.md`.

---

## devflow.docs

### Scopo

Rileva in modo deterministico il **drift della documentazione del progetto consumer** (`scripts/docs-drift.sh`) e lo verifica semanticamente con `doc-keeper` (`devflow/docs-audit.md`); in modalità `sync` applica gli aggiornamenti approvati su un branch dedicato `doc/NNN_docs-sync` che passa poi per `devflow.test` → `devflow.ship` → `devflow.pr` (ADR 0035). Principi: *read-only-audit* (`audit` scrive solo `devflow/docs-audit.md` e `.devflow-metrics/docs.jsonl`) e *map-bounded-sync* (`sync` modifica solo i path `sync`/`managed` di `## Docs` in `devflow/config.md`, più `product-status` via script; i target `propose` e le idee di ADR restano proposte).

### Quando usarla / quando NO

- **Sì:** `devflow.docs`, audit della documentazione per drift, sincronizzazione di doc obsoleti.
- **No:** sync dei doc dentro una feature attiva → ci pensa `devflow.implement` Step 7c (`doc-keeper`) prima di `devflow.test`; creare o sostituire un'ADR → `devflow.discover`; prerequisiti dell'ambiente o config del plugin → `devflow.doctor`.

### Input contract e argomenti

- `devflow/config.md` con `**Layout version:** 3` (obsoleto → stop, `/devflow.setup`).
- Root di progetto con `README.md`, `devflow/docs/` o `devflow/context/product.md`.

| Argomento | Effetto |
| --- | --- |
| *(vuoto)* / `audit` | Audit read-only (Step 2–4) → `devflow/docs-audit.md` |
| `sync` | Applica le azioni approvate (Step 5–6) su `doc/NNN_docs-sync` |

Exit code di `docs-drift.sh`: `0` pulito · `1` drift rilevato (l'audit non si interrompe) · `64` argomenti invalidi. Opzioni: `--root DIR`, `--stale-days N`, `--stale-commits N`, `--json`, `--log`.

### Flusso

```mermaid
flowchart TD
    S1{"Step 1 — modo"}
    S1 -->|audit| S2["Step 2 — docs-drift.sh --json --log<br/>broken_refs, broken_cmds, env_drift,<br/>stale_docs, product_drift + freshness_score"]
    S2 --> S3{"stale_docs > 0 o issue<br/>e host con subagent?"}
    S3 -->|sì| DK["Step 3 — doc-keeper (sonnet) audit read-only<br/>solo doc segnalati → PROPOSED: path:line"]
    S3 -->|no| S4
    DK --> S4["Step 4 — devflow/docs-audit.md<br/>(frontmatter, freshness, finding, azioni)"]
    S4 --> E1(["Next: /devflow.docs sync"])
    S1 -->|sync| S5["Step 5 — audit assente/vecchio → Step 2–4;<br/>nessuna azione → stop pulito"]
    S5 --> S5C["Conferma scope con l'utente<br/>(salvo run marker attivo)"]
    S5C --> S5B["NNN + branch doc/NNN_docs-sync<br/>task.md draft + plan.md ready (quick)<br/>+ devflow-state.sh sync"]
    S5B --> S6["Step 6 — set plan implementing<br/>docs-packet.sh → doc-keeper sync<br/>(propose → docs-proposals.md)"]
    S6 --> S6P["product-status, docs-index.sh, format stamp<br/>mark-done + set plan implemented"]
    S6P --> E2(["devflow.test → devflow.ship → devflow.pr<br/>(PR docs-only a basso rischio)"])
```

### Assi del drift deterministico (`docs-drift.sh`)

1. Link Markdown e path inline morti (`broken_refs`).
2. Comandi `package.json` (`npm`/`pnpm`/`yarn`/`bun`) o `Makefile` inesistenti (`broken_cmds`).
3. Variabili d'ambiente non allineate tra `.env.example`, codice e doc (`env_drift`).
4. Glob `Covers` di `## Docs` in ritardo rispetto ai commit di codice (`stale_docs`).
5. Status di feature in `devflow/context/product.md` non coerenti o righe orfane (`product_drift`).

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `devflow/config.md` (`## Docs`), doc consumer (`README.md`, `CONTRIBUTING.md`, `ARCHITECTURE.md`, `devflow/docs/**`, `devflow/context/product.md`), `.env.example`, `package.json`, `Makefile`, `devflow/docs-audit.md` (`sync`), `.devflow-state.json` (`next_feature_number`) |
| Scritti (`audit`) | `devflow/docs-audit.md`, `.devflow-metrics/docs.jsonl` (`docs.audit`) |
| Scritti (`sync`) | `devflow/features/NNN_docs-sync/{task,plan}.md` (Status `ready → implementing → implemented` via `devflow-state.sh`, poi test/ship/pr), `docs-proposals.md`, doc `sync`/`managed` approvati, `devflow/context/product.md` (via `product-status`), indici `devflow/**/README.md`, `.devflow-docs-packet.md` |
| Cancellati | nessuno |

### Script, agenti e reference

- **Script:** `scripts/docs-drift.sh` (audit), `scripts/docs-packet.sh` (packet per `doc-keeper`), `scripts/docs-index.sh`, `devflow-state.sh base | branch | sync | set plan | mark-done | product-status`, `verify-stamp.sh run format`.
- **Agente:** `doc-keeper` (`sonnet`) — modalità `audit` read-only sui soli doc segnalati, modalità `sync` per le modifiche dentro la doc map; mai `devflow/adr/` o `ARCHITECTURE.md` (quest'ultimo è `propose`, di `devflow.ship`). Host senza subagent: ispezione inline dei soli doc segnalati secondo `references/token-economy.md`.
- **Next step:** `audit` → `/devflow.docs sync`; `sync` → `devflow.test` → `devflow.ship` → `devflow.pr`.

---

## devflow.learn

### Scopo

Gestisce la memoria persistente del progetto sotto forma di **istinti** (regole trigger → azione con una confidenza):

- **Locali** — `.devflow-instincts.yaml` (gitignored): apprendimenti della macchina e segnali di churn rilevati automaticamente.
- **Condivisi** — `.devflow-instincts.shared.yaml` (committato): gotcha architetturali del team.
- **Registry** — `devflow/context/registry.md` sezione `## Conventions & Patterns`: pattern leggibili.
- **AI Playbook** — `devflow/playbook.md` (committato): anti-pattern di progetto `AP-NNN` con fix verificati, iniettati deterministicamente in `plan`, `implement`, `ship` e nel contesto post-edit tramite `scripts/playbook.sh` (ADR 0036).
- Su Antigravity il `/learn` nativo scrive `.agents/rules/` o `.agents/skills/`; `devflow.learn` gestisce solo i file sopra e i ratchet `check_cmd`.

### Quando usarla / quando NO

- **Sì:** registrare una scoperta, cercare apprendimenti, eseguire i check di rigore, gestire o promuovere istinti, rivedere le regole del playbook.
- **No:** esecuzione degli step di pipeline (`devflow.task`, `devflow.plan`, …); setup iniziale (`devflow.setup`).

### Input contract e argomenti

Guardie: `skills/devflow-learn/scripts/instincts.sh` verifica `yq` e `jq` a ogni chiamata ed esce 2 con istruzioni di installazione. Argomento vuoto → `list`.

| Sotto-comando | Effetto |
| --- | --- |
| `log` | Registra un istinto locale (confidenza default `0.75`; `0.5` per quelli catturati a fine feature). Campi opzionali Rigor: `cause_key`, `check_cmd`, `ratchet_max` |
| `search <query>` | Regex case-insensitive su `trigger + action + domain` in entrambi gli store |
| `list` | Unione team + locale, deduplicata per `id`, ordinata per confidenza; `⚠` = contested; suggerisce `promote` per locali con confidenza ≥ 0.85 |
| `check` | `instincts.sh check`: esegue i `check_cmd` dello store condiviso — i `check_cmd` su istinti locali restano inerti finché non vengono promossi (`count > ratchet_max` → FAIL, `count < max` → PASS e propone di stringere il ratchet, `skills/devflow-learn/references/rigor-ratchet.md`); se esiste `devflow/playbook.md` anche `playbook.sh check` (regole `Detect:` sulle voci `active`/`enforced`) e `playbook.sh lint`; `--promote-enforced` promuove a `enforced` le `active` che passano |
| `prune` | Rimuove locali con confidenza < 0.3 (team protetti) |
| `prune --stale` | Propone (senza cancellare) locali iniettati ≥ 20 volte in `.devflow-metrics/instincts.jsonl` e mai citati come `[instinct:<id>]` nei `plan.md`; in parallelo `playbook.sh prune --stale` (regole interrogate ≥ 20 volte senza citazioni `[playbook:AP-NNN]` o con `Scope` che non corrisponde a nessun file) → offre `retired` |
| `boost <id>` | +0.1 di confidenza (cap 0.95), prima nel locale poi nel condiviso |
| `promote <id>` | Sposta un istinto locale nello store condiviso; flag `--force` (salta soglia 0.85), `--registry`/`--no-registry` (append a `devflow/context/registry.md`; con `plan.md` in `tested`/`shipped` il *verified-tree guard* scrive invece in `plan.md` `## Registry promotions`, applicato da `devflow.pr` Step 6), `--playbook` (converte in regola `active` di `devflow/playbook.md` con `Scope` e `Fix` concreti), `--rule` (scrive `.agents/rules/<id>.md` con `trigger: glob` e `globs` come stringa separata da virgole) |
| `playbook add\|list\|review\|enforce\|retire` | Gestisce `devflow/playbook.md` (creato da `assets/PLAYBOOK.template.md` se manca): `add` (voce `active`, `source manual`, poi `lint`), `list` (`playbook.sh stats`), `review` (conferma ogni `candidate`: promuovi, modifica o ritira), `enforce <AP-NNN> --detect "<cmd>" [--ratchet N]` (→ `enforced`), `retire <AP-NNN> [--reason]` |
| `rule <id\|testo>` | Trasforma un apprendimento in una regola deterministica: bozza di `devflow/rules/<slug>.md` (`event: bash` sul comando o `edit` sul path, `pattern` ERE, `action: warn\|block`), pattern provato su due esempi che devono combaciare e uno che non deve, scritta solo dopo conferma; la leggono i guard di Bash ed Edit a ogni chiamata |
| `review-noise` | Legge `metrics.sh --json` → `quality.outcomes.reviews`: per ogni categoria in `do_not_flag_candidates` (scartata da `finding-validator` ≥ 3 volte) propone una regola "cosa non segnalare e quando invece resta un finding", e con conferma dell'utente la aggiunge a `## Review: do NOT flag` in `devflow/context/constitution.md` (i reviewer la leggono dal merge-base, quindi vale dal branch successivo); riporta anche la precisione per reviewer |

### Flusso

```mermaid
flowchart TD
    G["Guards: yq + jq"] -->|mancano| X(["Stop"])
    G --> SC{"Sotto-comando"}
    SC -->|log| L0["Step 0 — Grep regole esistenti<br/>constitution, REGISTRY, instincts"]
    L0 --> L0b{"regola già esiste?"}
    L0b -->|sì| L0c["Lezione = discoverability gap:<br/>rafforza/sposta la regola o aggiungi check_cmd"]
    L0b -->|no| L1["Step 1 — Raccogli trigger, action,<br/>domain, confidence, Rigor opzionali"]
    L1 --> L2["Step 2 — ID da trigger<br/>Jaccard >= 0.6 → merge"]
    L2 --> L3["Step 3 — Crea store se manca, yq append"]
    SC -->|search| SE["yq test(query; i) su shared + local"]
    SC -->|list| LI["Merge team + local, sort per confidence"]
    SC -->|check| CK["check_cmd shared vs ratchet_max<br/>+ playbook.sh check / lint"]
    SC -->|prune| PR["Rimuovi local con confidence < 0.3<br/>(--stale: solo proposta)"]
    SC -->|boost| BO["confidence + 0.1, cap 0.95"]
    SC -->|playbook| PB["playbook.sh add / stats / status /<br/>enforce su devflow/playbook.md"]
    SC -->|promote| P1["Step 1 — Esiste in local?"]
    P1 --> P2["Step 2 — confidence >= 0.85?<br/>altrimenti avvisa e conferma"]
    P2 --> P3["Step 3 — Crea shared se manca"]
    P3 --> P4["Step 4 — Sposta: scope=team, promoted_at"]
    P4 --> P5["Step 5 — Opz. registry.md (o plan.md<br/>## Registry promotions se tested/shipped),<br/>--playbook, --rule"]
```

### Hook correlati (dettagli in `07-hooks.md`)

- `session-start-learnings.sh` (SessionStart) — unisce istinti condivisi e locali e li inietta nel contesto (`df_context`); migra una tantum da `.devflow-learnings.jsonl`; registra gli ID in `.devflow-metrics/instincts.jsonl`.
- `stop-learn-distill.sh` (Stop) — file modificati ≥ 4 volte nella sessione → upsert di uno stub di istinto (confidenza 0.5, +0.05 per conferma, cap 0.95); se nella stessa finestra c'è un revert/reset → `contested: true` e confidenza −0.2 (minimo 0.05).
- `post-edit-instinct-context.sh` (PostToolUse) — al tocco di un file ripropone gli istinti del dominio corrispondente, letti da `.devflow-instincts.yaml` (locale) unito a `.devflow-instincts.shared.yaml` (team) con dedup per `id` (sullo stesso `id` vince la voce del team, come in `session-start-learnings.sh`), più le regole pertinenti di `devflow/playbook.md`; una volta per sessione (`instincts_sent` in `.devflow-observe-state.json`).

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/playbook.md`, `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `.devflow-metrics/{instincts,playbook}.jsonl` e `devflow/features/*/plan.md` (`prune --stale`), `skills/devflow-learn/references/instinct-schema.md`, `skills/devflow-learn/references/rigor-ratchet.md` |
| Scritti | `.devflow-instincts.yaml`, `.devflow-instincts.shared.yaml`, `devflow/playbook.md`, `devflow/context/registry.md` (o `plan.md` `## Registry promotions` sotto verified-tree guard), `.agents/rules/<id>.md` (`--rule`) |
| Cancellati | voci di istinto (prune, promote rimuove dal locale); nessun file |

### Script, agenti e reference

Script: `skills/devflow-learn/scripts/instincts.sh` (`init`, `log`, `search`, `list`, `promote`, `prune`, `boost`, `check`; dedup Jaccard ≥ 0.6) e `scripts/playbook.sh` (`add`, `match`, `status`, `enforce`, `check`, `prune`, `stats`, `lint`, `query`). Nessun agente. Reference: `skills/devflow-learn/references/{instinct-schema,rigor-ratchet,anti-patterns}.md`. Gli istinti sono citati anche da `metrics.sh --retro` (*Candidate instincts*) e dal budget di `doctor.sh --context` (> 25).

---

## devflow.worktree

### Scopo

Crea, elenca o rimuove **git worktree** isolati per sviluppare feature in parallelo. Ogni worktree ha checkout e branch propri e un **offset di porta** per il dev server, così sessioni parallele non collidono.

### Quando usarla / quando NO

- **Sì:** lavorare a una feature in un worktree separato, due feature in parallelo.
- **No:** una sola feature in corso (basta un branch); modifiche non committate da portare nel worktree (i worktree fanno checkout di ref: commit o stash prima); adapter senza dev server (il worktree funziona, ma si salta l'offset).

### Input contract e argomenti

`[create|remove|list] [feature-name]`, default `create` sulla feature attiva (risolta con `devflow-state.sh resolve`).

- Dentro un repo git con almeno un commit (`git rev-parse --git-dir`).
- `create`: nome feature dato o risolvibile; nessuna modifica non committata (`git status --porcelain` vuoto) o accettazione esplicita di partire dal solo `HEAD`.
- `remove`: il worktree è elencato in `.devflow-worktrees.json`.

Frontmatter: `allowed-tools` pre-approva `git worktree|branch|status|rev-parse`, `bash …/devflow-worktree/scripts/worktree.sh …` e `devflow-state.sh resolve|config-cmd`; `effort: low`.

### Flusso

```mermaid
flowchart TD
    S1["Step 1 — Parse [create|remove|list] [feature]<br/>default create, feature via devflow-state.sh resolve"] --> SW{"sottocomando"}
    SW -->|list| S2["Step 2 — worktree.sh list<br/>tabella path, branch, feature, offset, created"] --> E1(["Stop"])
    SW -->|remove| S3b["Step 3 — conferma utente<br/>worktree.sh remove feature --force<br/>(git worktree remove + voce JSON)"] --> E3(["Fine"])
    SW -->|create| S4["Step 4 — worktree.sh create feature"]
    S4 --> S4a{"feature già presente<br/>o branch già in un worktree?"}
    S4a -->|sì| E4(["Rifiuta: instrada al worktree esistente"])
    S4a -->|no| S4w["WARN se la File List di plan.md<br/>si sovrappone a worktree attivi"]
    S4w --> S5["Offset = primo multiplo di 10 libero<br/>porta = dev-port (config) o base adapter + offset"]
    S5 --> S6["git worktree add ../repo-worktrees/feature<br/>+ voce in .devflow-worktrees.json"]
    S6 --> S7["Notify (notify-template.md):<br/>path, branch, porta"]
```

### Rilevamento overlap e porte

- **Overlap:** rifiuto se esiste già una voce per la feature in `.devflow-worktrees.json`, o se il branch `[type]/[NNN]_[feature-name]` è già checked out altrove (`git worktree list`); inoltre WARN (`file overlap with worktree <x>`) se i path della File List di `plan.md` coincidono con quelli di una feature già in un worktree.
- **Offset:** ciclo `jq` che parte da 0 e aumenta di 10 finché un offset non è libero.
- **Porta base:** `dev-port` di `devflow/config.md` `## Commands` (via `devflow-state.sh config-cmd dev-port [app]`), altrimenti tabella dell'adapter: nextjs 3000, angular 4200, nestjs 3000, flutter (web) 8080, threejs 5173; nessun dev server → nessun offset.
- **Path:** cartella sorella `<repo-name>-worktrees/<feature-name>` (nessuna modifica a `.gitignore`).

### File letti / scritti / cancellati

| Tipo | File |
| --- | --- |
| Letti | `.devflow-worktrees.json`, `devflow/config.md` (`dev-port` via `config-cmd`), `devflow/features/*/plan.md` (overlap File List), `skills/devflow-worktree/assets/worktree-entry.json`, `skills/devflow-worktree/assets/notify-template.md` |
| Scritti | `.devflow-worktrees.json` (creato con `{"worktrees":[]}` se manca), nuova directory di worktree `../<repo>-worktrees/<feature>` |
| Cancellati | directory del worktree (`git worktree remove --force`) e relativa voce JSON |

### Script, agenti e reference

`skills/devflow-worktree/scripts/worktree.sh` (`create`, `list`, `remove`); `scripts/devflow-state.sh resolve | config-cmd`; comandi git `worktree add/remove/list`, `branch`. Nessun agente. Prossimo step: `devflow.implement` in una sessione separata dentro il worktree. Reference: `skills/devflow-worktree/references/anti-patterns.md`.
