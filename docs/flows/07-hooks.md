# 07 — Hook lifecycle

Questo documento descrive gli hook di DevFlow in `templates/devflow/hooks/`: la configurazione `hooks.json`, i 24 script `*.sh`, le librerie `hooks/lib/payload.sh` e `hooks/lib/emit.sh`, come vengono adattati per Antigravity CLI e come sono coperti dai test.

> Sorgente: `templates/devflow/hooks/` (copiato invariato in `dist/devflow/hooks/`; `hooks/tests/` viene rimosso dal build Claude Code, vedi `scripts/builders/build-claude.sh`). Il `hooks.json` per Antigravity è generato da `scripts/builders/build-antigravity.sh` in `dist/devflow-antigravity/hooks.json`.

## Principi comuni

- **Fail-open**: ogni script fa `df_read_input || exit 0`. Se manca `jq` o lo stdin non è un oggetto JSON, l'hook esce 0 senza bloccare. Unica eccezione: `session-start.sh`, che senza `jq` stampa comunque una riga di avviso in plain text.
- **Nessun hook usa exit code 2.** I blocchi passano tutti da JSON su stdout con exit 0: `df_deny` (PreToolUse) oppure `{"decision":"block"}` (`pre-model-switch.sh`).
- **Workspace**: viene risolto da `hooks/lib/payload.sh`: `DEVFLOW_WORKSPACE` › `cwd` del payload (Claude Code) / `workspacePaths[0]` (Antigravity) › `$PWD`, poi `git rev-parse --show-toplevel`. Lo script poi fa `cd` lì. `CLAUDE_PROJECT_DIR` volutamente **non** è usato.
- **Concorrenza**: ogni read-modify-write su file condivisi passa da `df_lock` (lock tramite `mkdir`, rottura dopo ~3 s) + `mktemp` + `mv` (`df_json_update`, `df_append`, `df_rotate`).
- **Artefatti runtime**: gli hook li aggiungono a `.gitignore` con `df_gitignore`, solo se `.gitignore` esiste e la voce manca.
- **Telemetria**: va tutta in `.devflow-metrics/` (`DEVFLOW_METRICS_DIR=<path>` la sposta, `=off` la disabilita).

## `hooks.json` — eventi, matcher, timeout, async

Tutti i comandi hanno la forma `bash "${CLAUDE_PLUGIN_ROOT}/hooks/<script>.sh" [arg]`. In tutto sono 30 handler su 11 eventi.

| Evento | Matcher | Script (argomento) | timeout (s) | async |
| --- | --- | --- | --- | --- |
| SessionStart | — | `session-start.sh` | 15 | no |
| SessionStart | — | `session-start-learnings.sh` | 15 | no |
| SessionStart | — | `metrics-collect.sh session-start` | 10 | **sì** |
| PreToolUse | `Write\|Edit\|MultiEdit` | `pre-config-protect.sh` | 15 | no |
| PreToolUse | `Write\|Edit\|MultiEdit` | `pre-scope-guard.sh` | 5 | no |
| PreToolUse | `Bash` | `pre-bash-destructive-guard.sh` | 15 | no |
| PreToolUse | `Bash` | `pre-bash-stamp-guard.sh` | 5 | no |
| PreToolUse | `WebFetch` | `pre-fetch-cache.sh` | 10 | no |
| PreToolUse | `Agent\|Task` | `pre-agent-fanout-cap.sh` | 5 | no |
| PreToolUse | `*` | `observe.sh pre` | 5 | **sì** |
| PostToolUse | `*` | `observe.sh post` | 5 | **sì** |
| PostToolUse | `Bash` | `post-bash-output-filter.sh` | 10 | no |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-edit-accumulate.sh` | 5 | **sì** |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-edit-instinct-context.sh` | 5 | no |
| PostToolUse | `Write` | `post-task-create.sh` | 5 | **sì** |
| PostToolUse | `WebFetch` | `post-fetch-cache.sh` | 10 | no |
| PostToolUseFailure | `*` | `observe.sh post` | 5 | **sì** |
| PreModelSwitch | — | `pre-model-switch.sh` | 5 | no |
| PostModelSwitch | — | `post-model-switch.sh` | 5 | **sì** |
| PreCompact | — | `pre-compact.sh` | 15 | no |
| PreCompact | — | `metrics-collect.sh pre-compact` | 10 | **sì** |
| Stop | — | `stop-format-typecheck.sh` | 90 | no |
| Stop | — | `stop-handoff-state.sh` | 5 | no |
| Stop | — | `stop-notify.sh` | 10 | **sì** |
| Stop | — | `stop-debug-check.sh` | 15 | no |
| Stop | — | `stop-learn-distill.sh` | 15 | no |
| Stop | — | `observe.sh stop` | 5 | no |
| Stop | — | `stop-metrics.sh` | 10 | **sì** |
| UserPromptSubmit | — | `metrics-collect.sh prompt` | 10 | **sì** |
| SubagentStop | — | `metrics-collect.sh subagent-stop` | 10 | **sì** |
| SessionEnd | — | `metrics-collect.sh session-end` | 10 | **sì** |

> **Aggiornamento v3.1.0:** `session-start.sh` valida la coerenza di `handoff.md` tramite `DF_SOURCE` (routing diretto su restart coerenti) e segnala eventuali voci `candidate` in `devflow/playbook.md`; `pre-scope-guard.sh` protegge i test in `.test-owned` scritti da `test-author` durante `implementing` (deny in run mode, soft warn in interattivo); `pre-bash-destructive-guard.sh` blocca `gh pr merge` diretto senza `--auto`; `post-edit-instinct-context.sh` inietta regole pertinenti da `devflow/playbook.md`; `stop-handoff-state.sh` aggiorna la sezione `## State` di `handoff.md` come fallback a fine turno.
>
> **Aggiornamento v3.2.0 (Fase 5 — ADR 0038):** `pre-scope-guard.sh` agganciato anche su `PreToolUse` `Read`/`read_file` per bloccare (best-effort) letture di `.test-barrier.paths` quando `DF_AGENT_TYPE == "test-author"`; `hooks/lib/payload.sh` supporta profiling opt-in (`DEVFLOW_HOOK_PROFILE=1` → `.devflow-metrics/hooks.jsonl`) ed estrae `DF_MCP_TOOL` registrato da `observe.sh`; `pre-fetch-cache.sh` emette telemetria sanitizzata in `.devflow-metrics/fetch-cache.jsonl` (senza URL o payload).

`pre-invocation.sh` non compare in `hooks.json`: lo aggiunge solo il builder Antigravity (evento `PreInvocation`, vedi sotto).

## Ciclo di vita di una sessione

```mermaid
sequenceDiagram
    autonumber
    actor U as Utente
    participant CC as Claude Code
    participant H as Hook DevFlow
    participant FS as File di stato

    CC->>H: SessionStart
    H->>FS: session-start.sh legge .devflow-state.json e devflow/config.md
    H-->>CC: additionalContext con orientamento o puntatore next_step
    H->>FS: session-start-learnings.sh legge instincts yaml
    H-->>CC: additionalContext con max 6 instinct
    H--)FS: metrics-collect session-start scrive sessions.jsonl (async)

    U->>CC: prompt
    CC--)H: UserPromptSubmit metrics-collect prompt (async)
    H--)FS: prompt_started_ms e active_command in observe-state, prompts.jsonl

    loop per ogni tool call
        CC->>H: PreToolUse (guard per matcher + observe pre async)
        alt guard nega
            H-->>CC: permissionDecision deny con motivo
        else consentito o soft warn
            H-->>CC: nessun output oppure additionalContext
            CC->>CC: esegue il tool
            CC->>H: PostToolUse oppure PostToolUseFailure
            H--)FS: observe post scrive observe.jsonl, tools.jsonl, contatori
            H-->>CC: updatedToolOutput (Bash filtrato) o additionalContext (instinct)
        end
    end

    opt subagent terminato
        CC--)H: SubagentStop metrics-collect subagent-stop (async)
    end

    opt compattazione del contesto
        CC->>H: PreCompact
        H->>FS: pre-compact.sh snapshot di plan.md in .devflow-state.json
        H-->>U: systemMessage stato salvato
        H--)FS: metrics-collect pre-compact scrive sessions.jsonl (async)
    end

    CC->>H: Stop
    H->>FS: stop-format-typecheck consuma .devflow-changed-files.tmp
    H->>FS: stop-learn-distill aggiorna .devflow-instincts.yaml
    H-->>U: systemMessage per issue lint/typecheck, debug print, suggerimento compact
    H--)FS: stop-metrics scrive turns.jsonl e timings.jsonl (async)
    H--)U: stop-notify notifica macOS (async)

    U->>CC: chiusura sessione
    CC--)H: SessionEnd metrics-collect session-end (async)
```

Nota: Claude Code esegue in parallelo gli hook che corrispondono allo stesso evento/matcher. Quindi `observe.sh pre` parte anche quando una guard nega la chiamata. Per lo stesso motivo `pre-agent-fanout-cap.sh` blocca il suo contatore con un lock.

---

## Librerie condivise

### `hooks/lib/payload.sh`

`df_read_input` legge lo stdin una volta sola (`DF_RAW`) e normalizza i due formati di host:

| Variabile | Claude Code | Antigravity |
| --- | --- | --- |
| `DF_HOST` | default `claude` | `antigravity` se il payload ha `conversationId`/`workspacePaths` (o `DEVFLOW_HOST`) |
| `DF_EVENT` | `hook_event_name` | `DEVFLOW_EVENT` (impostato dal `hooks.json` generato) |
| `DF_TOOL_RAW` | `tool_name` | `toolCall.name` / `toolName` |
| `DF_TOOL` | `shell` (Bash), `write`, `edit` (Edit/MultiEdit/NotebookEdit), `read`, `fetch` (WebFetch), `subagent` (Agent/Task), `other` | idem: `run_command`, `write_file`/`write_to_file`, `edit_file`/`replace_file_content`/`multi_replace_file_content`, `view_file`/`read_file`, `read_url_content`, `invoke_subagent` |
| `DF_FILE` | `tool_input.file_path` / `notebook_path` / `path` | `args.Path` / `TargetFile` / `AbsolutePath` / `FilePath` |
| `DF_CMD` / `DF_URL` | `tool_input.command` / `.url` | `args.CommandLine` / `Command` / `Url` |
| `DF_IS_ERROR`, `DF_ERROR_RAW`, `DF_EXIT_CODE` | `tool_response.is_error`, `PostToolUseFailure` → `true` | `error` non vuoto → `true` |
| `DF_SESSION`, `DF_TRANSCRIPT` | `session_id`, `transcript_path` | `conversationId`, `transcriptPath` |
| `DF_CALL_ID` | `tool_use_id` | `conversationId-stepIdx` |
| `DF_AGENT_TYPE`, `DF_SKILL`, `DF_SUBAGENT_TYPE`, `DF_MCP_SERVER`, `DF_RESPONSE_CHARS` | campi telemetria (`mcp__<server>__…` → server) | `call_mcp_tool` → `ServerName`, `mcp_<server>_…` |

Helper: `df_rel_path`, `df_is_edit`, `df_lock`/`df_unlock`, `df_json_update`, `df_append`, `df_rotate` (default 1 MiB → `<file>.1`), `df_gitignore`, `df_generated_pathspecs`, `df_metrics_dir` (crea `.devflow-metrics/` e migra una volta sola i vecchi log `.devflow-metrics.jsonl`, `.devflow-timings.jsonl`, `.devflow-filter-stats.jsonl`, `.devflow-model-switch.jsonl`), `df_metric <name> <json>` (append con rotazione a 2 MiB), `df_now_ms`, `df_plugin_version` (da `agent.yaml`), `df_estimate_cost` (tabella USD/MTok per Fable/Opus/Sonnet/Haiku/Gemini; override con `DEVFLOW_PRICING_JSON`).

### `hooks/lib/emit.sh`

| Funzione | Claude Code | Antigravity |
| --- | --- | --- |
| `df_deny <reason>` | `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":…}}` | `{"decision":"deny","reason":…}` |
| `df_context <text>` | `hookSpecificOutput.additionalContext` su SessionStart/UserPromptSubmit/PreToolUse/PostToolUse/PostToolUseFailure, altrimenti `systemMessage` | `injectSteps[].systemMessage` su SessionStart/PreInvocation/PostInvocation. Sugli altri eventi il testo va in coda in `.devflow-observe-state.json` (`pending_agy_context`, ultimi 5, dedup) e viene consegnato da `pre-invocation.sh`. Se la coda fallisce, va su stderr |
| `df_notify <text>` | `{"systemMessage":…}` (solo all'utente) | `injectSteps` con `metadata.user_markdown`, oppure coda `pending_agy_notices` + stderr |
| `df_context_metric` | ogni `df_context` registra una riga `{hook, event, chars, est_tokens}` in `.devflow-metrics/context.jsonl` | idem |

---

## Schede degli hook

Legenda: **R** = legge, **W** = scrive/crea, **D** = cancella. "Può bloccare" vuol dire che emette un deny o un block.

### SessionStart

#### `session-start.sh`
- **Evento**: SessionStart (sync, 15 s). Su Antigravity: SessionStart.
- **R**: payload (solo per risolvere il workspace); `devflow/config.md` (`DEVFLOW_CONFIG_FILE`); `.devflow-state.json` (`DEVFLOW_STATE_FILE`: `next_step`, `feature`/`active_feature`); `references/orientation.md` (`DEVFLOW_META_SKILL`).
- **W**: nessun file (solo la metrica `context.jsonl` via `df_context`).
- **Può bloccare**: no.
- **Output nel contesto**:
  - progetto non attivo (niente `devflow/`, niente state, `config.md` assente o con `[TODO`) → una riga "dev-flow available but not set up…";
  - `next_step` è uno step noto (`devflow.discover|setup|task|blueprint|plan|implement|test|ship|pr|resume|backprop|run`) → puntatore compatto con il comando slash adatto all'host (`/devflow:<step>` su Claude Code, `/devflow-<step>` su Antigravity);
  - altrimenti → l'intero `orientation.md` come decision tree.
  - In entrambi i casi attivi, se `config.md` ha ancora `[TODO` viene aggiunto un avviso "⚠️ devflow not configured".

#### `session-start-learnings.sh`
- **Evento**: SessionStart (sync, 15 s).
- **R**: `.devflow-instincts.shared.yaml` (`DEVFLOW_INSTINCTS_SHARED`, scope default `team`), `.devflow-instincts.yaml` (`DEVFLOW_INSTINCTS_FILE`, scope default `local`), `.devflow-learnings.jsonl` (`DEVFLOW_LEARNINGS_LOG`).
- **W**: migrazione una tantum: se nessuno dei due YAML esiste e il JSONL è pieno, genera `.devflow-instincts.yaml` e rinomina il log in `.devflow-learnings.jsonl.migrated`. Metrica `instincts.jsonl` con gli id iniettati.
- **Può bloccare**: no.
- **Output**: `df_context` con al massimo 6 instinct con confidence ≥ 0.4 (merge shared+local, dedup per `id`, ordinati per confidence decrescente). Senza `yq`: `df_notify` "yq not installed", ma solo se esiste qualche file di instinct.

#### `metrics-collect.sh session-start` (async)
- **R**: `.devflow-state.json`, `devflow/config.md` (Adapter), `agent.yaml` (versione), payload `.source`/`.model`/`.modelName`.
- **W**: riga `session_start` in `.devflow-metrics/sessions.jsonl`.
- **D**: file in `.devflow-metrics/.pending/` più vecchi di 24 h.

### UserPromptSubmit

#### `metrics-collect.sh prompt` (async; su Antigravity gira su `PreInvocation`)
- **R**: payload `.prompt` / `.lastUserInput`, `.invocationNum` (agy).
- **W**: in `.devflow-observe-state.json` scrive `prompt_started_ms` e `active_command` (se il prompt inizia con `/…devflow…`), più `last_agy_prompt_sig` su agy, che serve a deduplicare le PreInvocation ripetute dello stesso turno. Scrive anche `.devflow-metrics/prompts.jsonl` (lunghezza e comando slash, mai il testo del prompt).

### PreToolUse

#### `pre-config-protect.sh` — **guard bloccante**
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`).
- **R**: `DF_FILE` (basename).
- **Blocca** se il basename è uno di: `analysis_options.yaml`, `eslint.config.{js,mjs,cjs}`, `.eslintrc*`, `tsconfig*.json`, `.editorconfig`, `biome.json`, `prettier.config.js`, `.prettierrc`, `.prettierrc.json`. `pubspec.yaml` è escluso di proposito.
- **W**: nessuno.

```mermaid
flowchart TD
    A["PreToolUse Write/Edit/MultiEdit"] --> B{"jq presente e payload JSON?"}
    B -- no --> OK["exit 0 consenti"]
    B -- sì --> C{"DF_FILE vuoto?"}
    C -- sì --> OK
    C -- no --> D{"basename protetto?<br/>analysis_options.yaml, eslint.config.*,<br/>.eslintrc*, tsconfig*.json, .editorconfig,<br/>biome.json, prettier.config.js, .prettierrc*"}
    D -- no --> OK
    D -- sì --> DENY["df_deny 'Config file protected'<br/>exit 0"]
```

#### `pre-scope-guard.sh` — soft warning (non blocca)
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`).
- **R**: `DF_FILE`, `.devflow-state.json` (`feature_path`), `<feature_path>/plan.md`. In fallback usa l'ultimo `devflow/features/*/plan.md` in ordine alfabetico (`find … | sort | tail -1`).
- **Output**: `df_context` "⚠️ Scope Guard (soft warn)" quando il plan ha `**Status:** implementing` e il file non è citato (né per path relativo né per basename). Su agy il messaggio finisce nella coda `pending_agy_context`.

```mermaid
flowchart TD
    A["PreToolUse Write/Edit"] --> B{"DF_FILE presente?"}
    B -- no --> OK["exit 0 silenzioso"]
    B -- sì --> C{"path escluso?<br/>devflow/*, .devflow*, docs/*, test/*, tests/*,<br/>e2e/*, *.test.*, *.spec.*, plan.md, task.md, ..."}
    C -- sì --> OK
    C -- no --> D{"plan.md trovato?<br/>feature_path da state, poi find"}
    D -- no --> OK
    D -- sì --> E{"Status: implementing?"}
    E -- no --> OK
    E -- sì --> F{"path o basename citato in plan.md?"}
    F -- sì --> OK
    F -- no --> W["df_context Scope Guard soft warn<br/>exit 0, nessun blocco"]
```

#### `pre-bash-destructive-guard.sh` — **guard bloccante**
- **Matcher**: `Bash` (agy: `run_command`).
- **R**: `DF_CMD`; `git branch --show-current` (oppure `DEVFLOW_CURRENT_BRANCH`).
- **Normalizzazione**: toglie le virgolette e le opzioni globali di git (`-C`, `-c`, `--no-pager`, `--git-dir`, `--work-tree`), poi spezza il comando in segmenti su `; && || | &`. Esiste anche una variante con le stringhe quotate sostituite da `Q`, usata per non leggere come flag il testo dei messaggi di commit.
- **Blocca** se trova:
  1. `rm` con recursive + force su `/`, `~`, `$HOME`, `.`, `..`, `*`, `.git`;
  2. `git reset … --hard`;
  3. `git clean -f`/`--force`;
  4. `git checkout .`, `git restore .`, `git restore --staged .`, `git checkout -f`;
  5. force-push (`--force`, `--force-with-lease`, `-f` anche combinato, `+refspec`) verso `main`/`master`, o un push "nudo" mentre si è su main/master;
  6. bypass di hook o firma su commit: `--no-verify`, `-n`, `--no-gpg-sign`, `-c commit.gpgsign=false`, `-c core.hooksPath=` con commit/push/merge/rebase.

```mermaid
flowchart TD
    A["PreToolUse Bash"] --> B{"DF_CMD vuoto o jq assente?"}
    B -- sì --> OK["exit 0 consenti"]
    B -- no --> N["normalizza: togli quote e opzioni globali git,<br/>split sui separatori di comando"]
    N --> R{"un segmento è rm -r -f su<br/>/ ~ $HOME . .. * .git?"}
    R -- sì --> D1["deny rm -rf distruttivo"]
    R -- no --> H{"git reset --hard?"}
    H -- sì --> D2["deny reset --hard"]
    H -- no --> CL{"git clean -f/--force?"}
    CL -- sì --> D3["deny git clean"]
    CL -- no --> CO{"git checkout/restore . oppure checkout -f?"}
    CO -- sì --> D4["deny discard modifiche"]
    CO -- no --> P{"git push con force o +refspec?"}
    P -- sì --> PB{"target main/master, oppure push nudo<br/>con branch corrente main/master?"}
    PB -- sì --> D5["deny force-push protetto"]
    PB -- no --> CM
    P -- no --> CM{"commit con --no-verify, -n, --no-gpg-sign,<br/>gpgsign=false o core.hooksPath override?"}
    CM -- sì --> D6["deny bypass hook/firma"]
    CM -- no --> OK
```

#### `pre-bash-stamp-guard.sh` — **guard bloccante (solo run mode)**
- **Matcher**: `Bash` (agy: `run_command`).
- **R**: `DEVFLOW_STAMP_GUARD` (`off` lo disattiva), `DF_CMD`, presenza di `.devflow-run.json` nel workspace (lo crea `scripts/devflow-state.sh` per `devflow.run`/`devflow.auto`).
- **Blocca** i comandi di check lanciati "raw": script `pnpm|npm|yarn|bun [run] test|t|lint|typecheck|tsc|analyze|build|format|e2e|<x>:<scope>`, `exec`/`dlx`/`npx`/`bunx` di `tsc|eslint|prettier|biome|jest|vitest|cypress|playwright test`, `ng|nx|turbo test|lint|build|e2e|run|run-many|affected`, `flutter test|analyze|build`, `dart analyze|format|test`. Il motivo del deny dice di usare `bash scripts/verify-stamp.sh run <name> -- <cmd>`.

```mermaid
flowchart TD
    A["PreToolUse Bash"] --> G{"DEVFLOW_STAMP_GUARD=off?"}
    G -- sì --> OK["exit 0 consenti"]
    G -- no --> C{"DF_CMD vuoto?"}
    C -- sì --> OK
    C -- no --> RUN{".devflow-run.json esiste?"}
    RUN -- no --> OK
    RUN -- sì --> VS{"il comando contiene verify-stamp.sh?"}
    VS -- sì --> OK
    VS -- no --> S["blank stringhe quotate, split segmenti"]
    S --> L{"un segmento è un check?<br/>pm run test/lint/build..., npx tsc/eslint/jest...,<br/>ng/nx/turbo, flutter/dart; esclusi --help/--version"}
    L -- no --> OK
    L -- sì --> DENY["df_deny: usa verify-stamp.sh run ..."]
```

#### `pre-fetch-cache.sh` — deny come "cache hit"
- **Matcher**: `WebFetch` (agy: `read_url_content`).
- **R**: `DF_URL`; `.devflow-fetch-cache/<sha256(url)[0:32]>.json` (`DEVFLOW_FETCH_CACHE_DIR`). Fa una richiesta di rete con `curl -sI` condizionale (`If-None-Match`/`If-Modified-Since`, `--max-time 5`).
- **Blocca** (in senso tecnico) solo quando l'origine risponde `304` e la cache ha un body. In quel caso il deny porta il contenuto in cache dentro `permissionDecisionReason`, così il modello lo legge al posto del fetch.
- **Dipendenze**: `jq`, `curl`, `shasum`/`sha256sum`. Se ne manca una, il fetch procede normalmente.

```mermaid
flowchart TD
    A["PreToolUse WebFetch"] --> B{"jq, curl, shasum disponibili<br/>e DF_TOOL=fetch con URL?"}
    B -- no --> OK["exit 0 fetch live"]
    B -- sì --> C{"cache file per sha256 dell'URL esiste?"}
    C -- no --> OK
    C -- sì --> V{"etag o last_modified presenti?"}
    V -- no --> OK
    V -- sì --> H["curl -sI condizionale, timeout 5s"]
    H --> S{"HTTP 304?"}
    S -- no --> OK
    S -- sì --> E{"content non vuoto?"}
    E -- no --> OK
    E -- sì --> DENY["df_deny con contenuto in cache<br/>BEGIN/END CACHED CONTENT"]
```

#### `pre-agent-fanout-cap.sh` — **guard bloccante**
- **Matcher**: `Agent|Task` (agy: `invoke_subagent`).
- **R/W**: `.devflow-fanout-state.json` (`DEVFLOW_FANOUT_STATE_FILE`) con `{count, last_ts}`, aggiornato sotto lock. Env: `DEVFLOW_FANOUT_WINDOW_MS` (default 10000), `DEVFLOW_MAX_FANOUT` (default 5).
- **Blocca** quando `count > MAX_FANOUT` dentro la finestra scorrevole. Il contatore si azzera se dall'ultima chiamata è passato più tempo della finestra.

```mermaid
flowchart TD
    A["PreToolUse Agent/Task"] --> B{"payload vuoto o jq assente?"}
    B -- sì --> OK["exit 0 consenti"]
    B -- no --> T["now_ms con python3, fallback date"]
    T --> U{"now - last_ts > WINDOW_MS?"}
    U -- sì --> Z["count = 0"]
    U -- no --> I
    Z --> I["count += 1, last_ts = now<br/>scrittura con lock"]
    I --> M{"count > MAX_FANOUT, default 5?"}
    M -- no --> OK
    M -- sì --> DENY["df_deny 'agent fan-out cap exceeded'"]
```

#### `observe.sh pre` (async)
- **R**: `.devflow-state.json` (`next_step`, `feature`), `.devflow-observe-state.json` (`active_command`).
- **W**:
  - riga `pre` in `.devflow-observe.jsonl` (`DEVFLOW_OBSERVE_LOG`, ruotato a 512 KiB, `DEVFLOW_OBSERVE_MAX_BYTES`) con tool, kind, file (solo edit/write), read (solo read), cmd (shell, max 300 caratteri);
  - timestamp di inizio in `.devflow-metrics/.pending/<call_id>`;
  - in `.devflow-observe-state.json`: `turn_started_at`, `turn_started_epoch` e `active_command`. `active_command` è dedotto da: edit di `skills/devflow-<x>/SKILL.md`, scrittura di `task.md`/`plan.md`/`verification.md` di una feature, `DF_SKILL` che contiene `devflow`, oppure `next_step`.

### PostToolUse / PostToolUseFailure

#### `observe.sh post` (async; registrato sia su PostToolUse sia su PostToolUseFailure)
- **R**: `.devflow-metrics/.pending/<call_id>` (poi **D**), `.devflow-observe-state.json`, la coda di `.devflow-observe.jsonl` (ultime 20 righe), `.devflow-learnings.jsonl`.
- **W**:
  - riga `post` in `.devflow-observe.jsonl`;
  - riga in `.devflow-metrics/tools.jsonl` con duration, output_chars, error_category/msg, skill, subagent, mcp_server;
  - in `.devflow-observe-state.json`: `tool_call_count`, `last_session_id`, `last_observed_step`, `compact_notified`, azzerati quando cambia sessione;
  - quando lo stesso tool fallisce 3 volte di fila, una riga `retry_loop` in `.devflow-learnings.jsonl` (una per tool e sessione).

#### `post-bash-output-filter.sh` — riscrive l'output (solo Claude Code)
- **Matcher**: `Bash`. Su agy è registrato su `run_command` ma esce subito perché `DF_HOST != claude`.
- **R**: `DF_CMD`, `tool_response` (stringa, oppure `stdout`/`stderr`/`output`). Env: `DEVFLOW_FILTER_THRESHOLD` (2000), `_HEAD` (15), `_TAIL` (10), `_SIGNALS` (40), `DEVFLOW_FILTER_EXTRA`, `DEVFLOW_FILTER_STATS`, `DEVFLOW_TEST_SUMMARY`.
- **W**:
  - `.devflow-test-summary.json`, sovrascritto ad ogni run con la sintesi pytest/vitest/jest/flutter test/go test/cargo test/karma; lo scrive anche sotto soglia;
  - una riga in `.devflow-metrics/filter-stats.jsonl` per ogni comando filtrato.
- **Output**: per i comandi delle classi note con output oltre la soglia → `hookSpecificOutput.updatedToolOutput {stdout, stderr:"", interrupted, isImage:false}`. Il nuovo output contiene head, le righe di errore/warning, tail e un marker `[devflow-filter] kept N of M lines`, con un cap di 9000 caratteri.
- **Può bloccare**: no.

#### `post-edit-accumulate.sh` (async)
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`).
- **W**: aggiunge `DF_FILE` a `.devflow-changed-files.tmp` (`DEVFLOW_CHANGED_FILES_TMP`), sotto lock e con dedup per riga intera.
- **Effetto collaterale**: se esiste `devflow/board/index.html` e il path tocca `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `.devflow-state.json` o `.devflow-metrics/`, lancia `scripts/board.sh --sync --quiet`.

#### `post-edit-instinct-context.sh`
- **Matcher**: `Write|Edit|MultiEdit` (sync, 5 s).
- **R**: `.devflow-instincts.yaml` (`DEVFLOW_INSTINCTS_FILE`, `DEVFLOW_INSTINCT_MIN_CONFIDENCE`=0.4), `.devflow-observe-state.json` (`instincts_sent`).
- **W**: `instincts_sent {session, lines}` in observe-state; metrica `instincts.jsonl`.
- **Output**: `df_context` "🧠 Instincts relevant to <file>" con al massimo 3 instinct. Seleziona per dominio dedotto dall'estensione (`.dart`→flutter, `.ts/.tsx`→typescript, `.py`, `.sh`, `*devflow*`) oppure per trigger `when editing <file>`/basename. Ogni instinct viene inviato una volta per sessione, e gli stub di churn su `devflow/features/` sono esclusi. Richiede `yq`.

#### `post-task-create.sh` (async)
- **Matcher**: `Write` (agy: `write_file`). Agisce solo su `devflow/features/NNN_<slug>/task.md`.
- **R**: `.devflow-observe-state.json` (`turn_started_at/epoch`), `.devflow-metrics/timings.jsonl`, `**Branch:**` dal task.md.
- **W**:
  - `.devflow-state.json`: `next_feature_number` (non scende mai); `feature` e `feature_path` se mancano; migrazione `active_feature`→`feature`;
  - riga `command:"task"` in `timings.jsonl` (una sola per feature);
  - riga `start` in `.devflow-metrics/features.jsonl`;
  - sync della board se presente.

#### `post-fetch-cache.sh`
- **Matcher**: `WebFetch` (sync, 10 s).
- **R**: `tool_input.prompt`, `tool_response` (`.result`/`.output`/`.text`/`.content`/`.body`). Fa una richiesta di rete con `curl -sI -L` per leggere `ETag`/`Last-Modified` dell'ultimo hop.
- **W**: `.devflow-fetch-cache/<hash>.json` `{url, prompt, etag, last_modified, content, fetched_at}`, scritto via tmp + mv.
- **D**: la voce in cache quando l'origine non fornisce validatori.

### PreModelSwitch / PostModelSwitch (solo Claude Code)

#### `pre-model-switch.sh` — **guard bloccante**
- **R**: payload `to_model`/`target_model`/`new_model` (i nomi dei campi sono letti in modo difensivo; lo script stesso dice che non sono ancora stabili); `.devflow-observe-state.json` (`active_command`, altrimenti `last_command`); `.devflow-state.json` (`plan_status`).
- **Blocca** con `{"decision":"block","reason":…}`, emesso direttamente senza passare da `emit.sh`.

```mermaid
flowchart TD
    A["PreModelSwitch"] --> B{"payload vuoto o to_model assente?"}
    B -- sì --> OK["exit 0 consenti"]
    B -- no --> C["ACTIVE = active_command, altrimenti last_command"]
    C --> D{"ACTIVE == ship?"}
    D -- no --> OK
    D -- sì --> E{"plan_status shipped o pr-opened?"}
    E -- sì --> OK
    E -- no --> F{"to_model contiene haiku/Haiku?"}
    F -- no --> OK
    F -- sì --> BLK["decision block:<br/>review agents need Sonnet/Opus"]
```

#### `post-model-switch.sh` (async)
- **R**: `to_model`/`from_model` (con alias), `.devflow-state.json` (`next_step`, `feature`).
- **W**: riga in `.devflow-metrics/model-switch.jsonl`, oppure nel file indicato da `DEVFLOW_MODEL_SWITCH_LOG` (`off` disabilita).

### PreCompact

#### `pre-compact.sh`
- **R**: `.devflow-state.json` (`feature_path`, `feature`), il `plan.md` attivo (in fallback il più recente per mtime), le directory `devflow/features/NNN_*`.
- **W**: merge atomico in `.devflow-state.json` di `saved_at`, `plan_path`, `feature`, `feature_path`, `plan_status`, `progress{done,pending,total}`, `done_files`, `pending_files`, `next_step` e `next_feature_number` (non scende mai); `del(.active_feature)`. `next_step` è mappato dallo status del plan: `ready|implementing→implement`, `implemented|beautified→test`, `tested→ship`, `shipped→pr`, `pr-opened→task`, `blocked→resume`, status ignoto → resta quello già presente.
- **Output**: `df_notify` (solo utente) "DevFlow state saved before compaction…" con al massimo 10 file pendenti.

#### `metrics-collect.sh pre-compact` (async)
- **R**: `tool_call_count` da observe-state; ultimo `usage` del transcript (`context_tokens`).
- **W**: riga `compact` in `sessions.jsonl`.

### Stop

#### `stop-format-typecheck.sh` (sync, 90 s)
- **R/D**: legge `.devflow-changed-files.tmp` sotto lock e poi lo **cancella**.
- **Esce in silenzio** se esiste `.devflow-run.json` o se `scripts/verify-stamp.sh check` passa.
- **R**: `devflow/config.md`: `**Adapter:**`, oppure la tabella `## Apps` in monorepo, con raggruppamento per prefisso di path. Se l'adapter non è indicato, lo rileva da `.dart`, `next.config.*`/`"next"` in `package.json`, `.ts`. Legge anche `.husky/pre-commit` e `lefthook.yml` per saltare i check che coprono già (`DEVFLOW_FORCE_TYPECHECK` forza l'esecuzione).
- **Esegue**:
  - flutter: `dart format <file>` + `dart analyze`;
  - nextjs: `pnpm lint` + `pnpm exec tsc --noEmit`;
  - angular|nestjs: `pnpm run lint` + `pnpm exec tsc --noEmit`.
  - Usa `timeout`/`gtimeout 60` se disponibile e tronca l'output a 2500 caratteri (`DEVFLOW_TYPECHECK_*`).
- **Output**: `df_notify` solo quando c'è almeno un `⚠`.

#### `stop-notify.sh` (async)
- **R**: `.devflow-state.json` (`feature`, `next_step`; senza `jq` usa grep/sed).
- **Effetto**: notifica desktop macOS con `osascript`, in background; il testo passa come argv. Su un sistema non-Darwin non fa nulla.

#### `stop-debug-check.sh` (sync, 15 s)
- **R**: `git diff --name-only HEAD` + `--cached`; `devflow/config.md` (Adapter, path relativo al workspace).
- **Output**: `df_notify` "⚠️ DEBUG OUTPUT DETECTED" se trova `print(` nei `.dart` o `console.log(` nei `.ts`. Controlla al massimo 10 file per tipo ed esclude `devflow/*`.

#### `stop-learn-distill.sh` (sync, 15 s)
- **R**: le ultime 200 righe di `.devflow-observe.jsonl`.
- **Churn**: un file con ≥ 4 eventi `pre` di write/edit, esclusi `devflow/features/`.
- **Revert**: un `git revert`, `reset --hard` o `checkout/restore .` nella stessa finestra.
- **W**: `.devflow-instincts.yaml` via `yq -i`:
  - instinct esistente → confidence +0.05 (cap 0.95), oppure −0.2 (floor 0.05) con `contested: true` se c'è stato un revert;
  - instinct nuovo → stub `churn-<slug>` con confidence 0.5, solo se non c'è stato revert.
  - Aggiunge anche `.devflow-instincts.yaml` e `.devflow-learnings.jsonl.migrated` a `.gitignore`, scrivendo direttamente senza `df_gitignore`.
- **Output**: nessuno.

#### `observe.sh stop` (sync, 5 s)
- **R/W**: `tool_call_count`, `compact_notified` in observe-state.
- **Output**: una sola volta per sessione, quando `tool_call_count ≥ DEVFLOW_COMPACT_THRESHOLD` (default 50), `df_notify` "⚡ … consider /compact".

#### `stop-metrics.sh` (async)
- **R**:
  - transcript, solo i byte aggiunti dall'ultimo Stop, con offset per transcript salvato in `metrics_offsets` (ultimi 20) e tail massimo `DEVFLOW_METRICS_TAIL_BYTES` = 2 MB. Riconosce le entry `assistant.message.usage` di Claude Code e `PLANNER_RESPONSE` di Antigravity;
  - `.devflow-state.json`;
  - `.devflow-observe-state.json` (`active_command`, `turn_started_*`, `prompt_started_ms`).
- **W**:
  - `.devflow-metrics/turns.jsonl` (token, costo stimato, contesto, tool_calls, skills, slash_commands, compactions);
  - `.devflow-metrics/timings.jsonl`;
  - in observe-state: `metrics_offsets`, `last_command`; cancella `turn_started_*`, `active_command`, `prompt_started_ms`, `last_agy_prompt_sig`;
  - sync della board.

### SubagentStop / SessionEnd

#### `metrics-collect.sh subagent-stop` (async)
- **R**: `agent_transcript_path`, `agent_type`, `agent_id`, `active_command`.
- **W**: `.devflow-metrics/subagents.jsonl` con usage aggregato e `estimated_cost_usd`.

#### `metrics-collect.sh session-end` (async)
- **W**: riga `session_end` (con `reason`) in `sessions.jsonl`.

### PreInvocation (solo Antigravity)

#### `pre-invocation.sh`
- Esce subito se `DF_HOST != antigravity`.
- **R/W**: legge e svuota `pending_agy_context` / `pending_agy_notices` da `.devflow-observe-state.json`.
- **Output**: `{"injectSteps":[…]}`. I messaggi di contesto diventano `systemMessage`, le notifiche diventano `metadata.user_markdown`.

---

## File di stato toccati dagli hook

| File | Letto da | Scritto/creato da | Cancellato da |
| --- | --- | --- | --- |
| `.devflow-state.json` | session-start, pre-scope-guard, pre-model-switch, post-model-switch, observe (pre/post), metrics-collect, stop-metrics, stop-notify, pre-compact | pre-compact (snapshot), post-task-create (`next_feature_number`, `feature`, `feature_path`). Fuori dagli hook: `scripts/devflow-state.sh` e le skill | — |
| `.devflow-observe-state.json` | pre-model-switch, post-edit-instinct-context, post-task-create, stop-metrics, metrics-collect, observe, pre-invocation | observe (`turn_started_*`, `active_command`, `tool_call_count`, `last_session_id`, `last_observed_step`, `compact_notified`), metrics-collect prompt (`prompt_started_ms`, `active_command`, `last_agy_prompt_sig`), post-edit-instinct-context (`instincts_sent`), stop-metrics (`metrics_offsets`, `last_command`), `emit.sh` su agy (`pending_agy_*`) | stop-metrics (chiavi di turno), pre-invocation (`pending_agy_*`) |
| `.devflow-observe.jsonl` (+`.1`) | observe post (retry loop), stop-learn-distill | observe pre/post (ruotato a 512 KiB) | — |
| `.devflow-learnings.jsonl` | observe post (dedup), session-start-learnings (migrazione) | observe post (`retry_loop`) | session-start-learnings (rinominato in `.migrated`) |
| `.devflow-instincts.yaml` | session-start-learnings, post-edit-instinct-context, stop-learn-distill | stop-learn-distill (upsert/decay), session-start-learnings (migrazione) | — |
| `.devflow-instincts.shared.yaml` | session-start-learnings | — (versionato dal team) | — |
| `.devflow-changed-files.tmp` | stop-format-typecheck | post-edit-accumulate | stop-format-typecheck |
| `.devflow-fanout-state.json` | pre-agent-fanout-cap | pre-agent-fanout-cap | — |
| `.devflow-fetch-cache/<hash>.json` | pre-fetch-cache | post-fetch-cache | post-fetch-cache (origine senza validatori) |
| `.devflow-test-summary.json` | — (lo leggono le skill, es. `devflow.test`) | post-bash-output-filter | — |
| `.devflow-run.json` | pre-bash-stamp-guard, stop-format-typecheck | — (`scripts/devflow-state.sh`) | — |
| `devflow/config.md` | session-start, stop-debug-check, stop-format-typecheck, metrics-collect | — | — |
| `devflow/features/*/plan.md` | pre-scope-guard, pre-compact | — | — |
| `devflow/features/*/task.md` | post-task-create (`**Branch:**`) | — | — |
| `.devflow-metrics/sessions.jsonl` | — | metrics-collect (session-start, pre-compact, session-end) | — |
| `.devflow-metrics/prompts.jsonl` | — | metrics-collect prompt | — |
| `.devflow-metrics/subagents.jsonl` | — | metrics-collect subagent-stop | — |
| `.devflow-metrics/tools.jsonl` | — | observe post | — |
| `.devflow-metrics/.pending/<call_id>` | observe post | observe pre | observe post; metrics-collect session-start (più vecchi di 24 h) |
| `.devflow-metrics/context.jsonl` | — | `emit.sh df_context_metric` (ogni `df_context`) | — |
| `.devflow-metrics/instincts.jsonl` | — | session-start-learnings, post-edit-instinct-context | — |
| `.devflow-metrics/filter-stats.jsonl` | — | post-bash-output-filter | — |
| `.devflow-metrics/model-switch.jsonl` | — | post-model-switch | — |
| `.devflow-metrics/timings.jsonl` | post-task-create (dedup) | post-task-create, stop-metrics | — |
| `.devflow-metrics/turns.jsonl` | — | stop-metrics | — |
| `.devflow-metrics/features.jsonl` | — | post-task-create | — |
| Transcript dell'host | stop-metrics, metrics-collect (pre-compact, subagent-stop) | — | — |
| `.gitignore` | `df_gitignore` (verifica le voci) | `df_gitignore` (molti hook), stop-learn-distill (scrittura diretta) | — |
| `*.lock` (directory), `.devflow-tmp.*` | `payload.sh` | `payload.sh` (temporanei) | `payload.sh` |

---

## Differenze per host: Antigravity CLI

`scripts/builders/build-antigravity.sh` parte da `dist/devflow/`, copia `hooks/` (compreso `lib/`), elimina `hooks/hooks.json` e genera `dist/devflow-antigravity/hooks.json` con `jq`.

1. **Formato**: `{"devflow": {"<Evento>": [...]}}`. Gli eventi tool usano `[{matcher, hooks:[{command, timeout}]}]`, con un handler per voce. Gli eventi di ciclo di vita usano `[{command, timeout}]`.
2. **Eventi mantenuti**: solo `SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`. Vengono scartati `PostToolUseFailure`, `PreModelSwitch`, `PostModelSwitch`, `PreCompact`, `UserPromptSubmit`, `SubagentStop`, `SessionEnd`.
3. **Evento aggiunto**: `PreInvocation` → `pre-invocation.sh` (5 s) + `metrics-collect.sh prompt` (10 s), che prende il posto di UserPromptSubmit.
4. **Matcher tradotti**: `Bash→run_command`, `Write→write_file`, `Edit|MultiEdit→edit_file`, `WebFetch→read_url_content`, `Agent|Task→invoke_subagent`, `*`→`.*`.
5. **Comando**: `DEVFLOW_HOST=antigravity DEVFLOW_EVENT=<Evento> bash "hooks/<script>.sh"`. `${CLAUDE_PLUGIN_ROOT}/` viene tolto, perché agy esegue l'hook dalla radice del plugin. Il workspace arriva da `workspacePaths[0]`.
6. **`async` viene scartato**: `agy_handler` copia solo `command` e `timeout`, quindi su Antigravity tutti gli hook girano in modo sincrono.
7. **Canali di output** (`emit.sh`): `{"decision":"deny"}` per i blocchi; `injectSteps` solo su SessionStart/PreInvocation/PostInvocation. Per PreToolUse/PostToolUse/Stop il contesto viene accodato in `.devflow-observe-state.json` e consegnato alla PreInvocation successiva.
8. **Hook di fatto inerti su agy**:
   - `post-bash-output-filter.sh` esce subito (`DF_HOST != claude`), quindi su agy non si scrive nemmeno `.devflow-test-summary.json`;
   - `post-fetch-cache.sh` non trova contenuto, perché secondo il README delle fixture il PostToolUse di agy "adds `error` … and no tool output", e quindi `pre-fetch-cache.sh` non trova mai una voce in cache;
   - `pre-model-switch.sh`/`post-model-switch.sh` e `pre-compact.sh` non sono registrati.
9. **Telemetria**: `stop-metrics.sh` legge le entry `PLANNER_RESPONSE`, ricava il modello da `modelName` del payload Stop e conta le chiamate `call_mcp_tool` come `mcp_<server>_<tool>`. `metrics-collect.sh prompt` deduplica le PreInvocation multiple dello stesso turno con `invocationNum` + `last_agy_prompt_sig`.

`hooks/tests/test-host-payloads.sh` verifica:
- T1/T2: il parsing delle fixture reali `fixtures/claude/*.json` e `fixtures/antigravity/*.json`. Le fixture agy sono state catturate da `agy` 1.2.14/1.4.9; `run_command` è dedotto dallo schema, non catturato;
- T3: il deny nel formato di ciascun host;
- T3b: `injectSteps` su SessionStart e il flush e lo svuotamento della coda in PreInvocation;
- T4: uno smoke test "ogni hook × ogni fixture" (exit 0, JSON o nulla, nessun echo dell'input, nessuna scrittura nella cwd dell'hook);
- T5: il dedup di `post-edit-accumulate`.

---

## Copertura dei test

| Hook | Suite dedicata | Altre suite |
| --- | --- | --- |
| `session-start.sh` | `hooks/tests/test-session-start.sh` | test-host-payloads (T3b, T4), test-metrics-collect |
| `session-start-learnings.sh` | — | `scripts/test-learning-hooks.sh`, test-host-payloads (T4) |
| `metrics-collect.sh` | `hooks/tests/test-metrics-collect.sh` | — (non è nello smoke T4) |
| `pre-config-protect.sh` | `test-pre-config-protect.sh` | test-host-payloads (T3, T4) |
| `pre-scope-guard.sh` | `test-pre-scope-guard.sh` | test-host-payloads (T3b, T4) |
| `pre-bash-destructive-guard.sh` | `test-pre-bash-destructive-guard.sh` | test-host-payloads (T3, T4) |
| `pre-bash-stamp-guard.sh` | `test-pre-bash-stamp-guard.sh` | — (non è nello smoke T4) |
| `pre-fetch-cache.sh` / `post-fetch-cache.sh` | `test-fetch-cache.sh` | test-host-payloads (T4) |
| `pre-agent-fanout-cap.sh` | `test-pre-agent-fanout-cap.sh` | test-host-payloads (T4) |
| `observe.sh` | `test-compact-counter.sh`, `test-retry-loop.sh` | test-revert-decay, test-metrics-collect, test-pre-model-switch, test-host-payloads |
| `post-bash-output-filter.sh` | `test-output-filter.sh` | test-host-payloads (T4) |
| `post-edit-accumulate.sh` | — | test-host-payloads (T4, T5), `skills/devflow-board/scripts/test-board.sh` |
| `post-edit-instinct-context.sh` | `test-post-edit-instinct-context.sh` | test-host-payloads (T4) |
| `post-task-create.sh` | `test-post-task-create.sh` | `skills/devflow-board/scripts/test-board.sh`, test-host-payloads (T4) |
| `pre-model-switch.sh` | `test-pre-model-switch.sh` | test-host-payloads (T4) |
| `post-model-switch.sh` | `test-post-model-switch.sh` | test-host-payloads (T4) |
| `pre-compact.sh` | `test-pre-compact.sh` | test-host-payloads (T4) |
| `stop-format-typecheck.sh` | `test-stop-format-typecheck.sh` | test-host-payloads (T4) |
| `stop-debug-check.sh` | `test-stop-debug-check.sh` | test-host-payloads (T4) |
| `stop-learn-distill.sh` | `test-revert-decay.sh` | `scripts/test-learning-hooks.sh`, test-host-payloads (T4) |
| `stop-metrics.sh` | `test-stop-metrics.sh` | test-host-payloads (T4) |
| `pre-invocation.sh` | — | test-host-payloads (T3b, T4) |
| `stop-notify.sh` | **nessuna** | **nessuna** (solo il `bash -n` di sintassi) |
| `hooks/lib/payload.sh`, `hooks/lib/emit.sh` | — | test-host-payloads (T1–T3b) e indirettamente tutte le altre |

**Hook senza alcun test comportamentale**: `stop-notify.sh`. Hook senza una suite dedicata, coperti solo da altre suite: `session-start-learnings.sh`, `post-edit-accumulate.sh`, `pre-invocation.sh`.

### Risultato di `bash templates/devflow/scripts/run-hook-tests.sh` (eseguito il 2026-12-04, branch `next`)

- Syntax check `bash -n`: **24/24 ok**.
- Suite in `hooks/tests/` (21 file):

  | Suite | Passati |
  | --- | --- |
  | compact-counter | 12 |
  | fetch-cache | 6 |
  | host-payloads | 24 |
  | metrics-collect | 22 |
  | output-filter | 51 |
  | post-edit-instinct-context | 12 |
  | post-model-switch | 5 |
  | post-task-create | 7 |
  | pre-agent-fanout-cap | 4 |
  | pre-bash-destructive-guard | 48 |
  | pre-bash-stamp-guard | 28 |
  | pre-compact | 21 |
  | pre-config-protect | 18 |
  | pre-model-switch | 7 |
  | pre-scope-guard | 8 |
  | retry-loop | 7 |
  | revert-decay | 7 |
  | session-start | 17 |
  | stop-debug-check | 3 |
  | stop-format-typecheck | 16 |
  | stop-metrics | 26 |
  | **Totale** | **349** |

- Suite aggiuntive in `scripts/`: learning-hooks 41, metrics 61, board 26, devflow-state 98, verify-stamp 53, review-packet 32, per un totale di **311**.
- **Totale: 660 PASS, 0 FAIL, exit 0** ("✅ All hook tests passed").

---

## Note e incongruenze rilevate

1. **`pre-compact.sh` cita una cosa che non esiste.** Il commento d'intestazione dice "the post-compaction reminder is emitted by session-start.sh (SessionStart matcher "compact")". Però in `hooks.json` le voci SessionStart non hanno matcher, e `session-start.sh` non legge `.source` e non ha nessuna logica specifica per `compact`. Dopo una compattazione `session-start.sh` rigira il flusso normale (puntatore o orientamento), ma senza un promemoria dedicato.
2. **Regola CLAUDE.md "async: true + timeout per I/O"**. Il `timeout` c'è su tutti i 30 handler. Alcuni hook sync fanno però I/O pesante o di rete senza produrre output per il modello:
   - `post-fetch-cache.sh`: HEAD di rete fino a 5 s + scrittura in cache, nessun output → potrebbe essere `async`;
   - `stop-learn-distill.sh`: `yq -i` ripetuti, nessun output → potrebbe essere `async`;
   - `stop-format-typecheck.sh`: lint/tsc/dart analyze sincroni con timeout 90 s. Deve restare sync per emettere il `systemMessage`, ma è il caso più vicino a un "synchronous heavy hook";
   - `pre-fetch-cache.sh`: rete sincrona, ma inevitabile perché deve poter negare la chiamata.
3. **Su Antigravity `async` viene perso.** `build-antigravity.sh` (`agy_handler`) copia solo `command` e `timeout`. Così `observe.sh pre/post` (ogni tool call), `stop-metrics.sh`, `stop-notify.sh` e `post-edit-accumulate.sh` diventano sincroni.
4. **Il commento del builder è incompleto.** L'intestazione di `build-antigravity.sh` elenca come esclusi solo "PreCompact, Pre/PostModelSwitch, PostToolUseFailure". In realtà il filtro `IN("SessionStart","PreToolUse","PostToolUse","Stop")` scarta anche `UserPromptSubmit`, `SubagentStop` e `SessionEnd`. Su agy quindi non si registrano `subagents.jsonl`, `session_end` né lo snapshot `pre-compact`.
5. **Hook registrati ma inerti su agy.** `post-bash-output-filter.sh` viene registrato su `run_command` ma esce subito per `DF_HOST != claude`: si paga un processo per ogni comando senza benefici, e `.devflow-test-summary.json` non viene mai scritto. Anche la coppia `pre/post-fetch-cache` non può funzionare, perché il PostToolUse agy non contiene l'output del tool.
6. **Script non referenziato in `hooks.json`.** `pre-invocation.sh` è referenziato solo dal builder Antigravity; su Claude Code esce subito. Non ci sono voci di `hooks.json` senza script.
7. **Messaggio incoerente in `pre-agent-fanout-cap.sh`.** L'header dice "devflow-ship dispatches at most 2 reviewers". Il testo del deny invece dice "devflow.ship's thorough profile tops out at $MAX_FANOUT reviewer agents", con default 5. Inoltre usa `python3` per i millisecondi invece di `df_now_ms` di `payload.sh`.
8. **`pre-model-switch.sh` ignora `emit.sh`.** Emette `{"decision":"block"}` a mano, e lo schema del payload (`to_model`/`target_model`/`new_model`) è dichiarato "not yet stabilized upstream". Non esiste una fixture reale `claude/*model-switch*.json`: i test usano payload sintetici.
9. **`stop-learn-distill.sh` è un caso a parte su `.gitignore` e lock.** Scrive su `.gitignore` direttamente con `printf >>` invece di `df_gitignore`, e modifica `.devflow-instincts.yaml` con `yq -i` senza `df_lock`. Gli altri file condivisi passano tutti da lock.
10. **`stop-debug-check.sh` ignora `DEVFLOW_CONFIG_FILE`.** Usa il path relativo `devflow/config.md`, mentre `session-start.sh` e `stop-format-typecheck.sh` rispettano l'override.
11. **Lo smoke test T4 di `test-host-payloads.sh` non è completo.** Non include `pre-bash-stamp-guard.sh`, `stop-notify.sh` e `metrics-collect.sh`. `stop-notify.sh` non ha alcun test comportamentale.
12. **`post-task-create.sh` ha matcher solo `Write`** (agy: `write_file`). Un `task.md` creato o riscritto via `Edit`/`MultiEdit` non aggiorna `next_feature_number` né `features.jsonl`. Resta però la compensazione di `pre-compact.sh`, che ricalcola `next_feature_number` dalle directory.
13. **Duplicazione da tenere allineata.** La mappa `plan_status → next_step` in `pre-compact.sh` duplica `references/state-machine.md` (lo dice il commento "keep this case in sync"). Nessun test verifica l'allineamento tra le due.
14. **Fallback del plan diversi.** `pre-scope-guard.sh` sceglie il plan in fallback in ordine alfabetico (`sort | tail -1`, quindi il numero di feature più alto), mentre `pre-compact.sh` sceglie il più recente per mtime (`ls -t`). Senza `feature_path` in state, i due hook possono quindi guardare piani diversi.
