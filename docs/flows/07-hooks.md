---
covers:
  - templates/devflow/hooks/**
  - templates/devflow/references/state-machine.md
  - templates/devflow/references/handoff-file.md
  - "!templates/devflow/hooks/tests/**"
---
# 07 — Hook lifecycle

Questo documento descrive gli hook di DevFlow in `templates/devflow/hooks/`: la configurazione `hooks.json`, gli script `*.sh`, le librerie `hooks/lib/payload.sh`, `hooks/lib/emit.sh` e `hooks/lib/async-run.sh`, come vengono adattati per Antigravity CLI e come sono coperti dai test.

> Sorgente: `templates/devflow/hooks/` (copiato invariato in `dist/devflow/hooks/`; `hooks/tests/` viene rimosso dal build Claude Code, vedi `scripts/builders/build-claude.sh`). Il `hooks.json` per Antigravity è generato da `scripts/builders/build-antigravity.sh` in `dist/devflow-antigravity/hooks.json`.

## Principi comuni

- **Solo nei progetti DevFlow** (ADR 0043): `df_read_input` restituisce 3 se `$DF_WORKSPACE/devflow/config.md` non esiste, e ogni hook esce con il suo `df_read_input || exit 0`. In un repository senza DevFlow gli hook non scrivono file, non toccano `.gitignore`, non riscrivono output, non bloccano comandi e non notificano. Unica eccezione: `session-start.sh`, che imposta `DF_ALLOW_UNCONFIGURED=1` e stampa solo la riga di suggerimento per `/devflow.setup`. `DEVFLOW_HOOK_SCOPE=global` ripristina gli hook ovunque, per scelta esplicita.
- **Fail-open**: ogni script fa `df_read_input || exit 0`. Se manca `jq` o lo stdin non è un oggetto JSON, l'hook esce 0 senza bloccare. Unica eccezione: `session-start.sh`, che senza `jq` stampa comunque una riga di avviso in plain text.
- **Nessun hook usa exit code 2.** I blocchi passano tutti da JSON su stdout con exit 0: `df_deny` (PreToolUse) oppure `{"decision":"block"}` (`pre-model-switch.sh`).
- **Workspace**: viene risolto da `hooks/lib/payload.sh`: `DEVFLOW_WORKSPACE` › `cwd` del payload (Claude Code) / `workspacePaths[0]` (Antigravity) › `$PWD`, poi `git rev-parse --show-toplevel`. Lo script poi fa `cd` lì. `CLAUDE_PROJECT_DIR` volutamente **non** è usato.
- **Concorrenza**: ogni read-modify-write su file condivisi passa da `df_lock` (lock tramite `mkdir`, rottura dopo ~3 s) + `mktemp` + `mv` (`df_json_update`, `df_append`, `df_rotate`).
- **Artefatti runtime**: gli hook li aggiungono a `.gitignore` con `df_gitignore`, solo dentro un progetto DevFlow, se `.gitignore` esiste e la voce manca.
- **Telemetria**: va tutta in `.devflow-metrics/` (`DEVFLOW_METRICS_DIR=<path>` la sposta, `=off` la disabilita). Fuori da un progetto DevFlow `df_metrics_dir` non crea la cartella.

## `hooks.json` — eventi, matcher, timeout, async

Tutti i comandi hanno la forma `bash "${CLAUDE_PLUGIN_ROOT}/hooks/<script>.sh" [arg]`. La tabella è generata da `hooks.json` (stesso ordine) con `bash templates/devflow/scripts/docs-inventory.sh`: non modificarla a mano.

<!-- generated:hooks-table -->
| Event | Matcher | Command | Async | Timeout (s) |
| --- | --- | --- | :---: | ---: |
| SessionStart | `startup\|resume\|clear` | `session-start.sh` | no | 15 |
| SessionStart | `compact` | `session-start.sh --compact` | no | 15 |
| SessionStart | — | `session-start-learnings.sh` | no | 15 |
| SessionStart | — | `metrics-collect.sh session-start` | yes | 10 |
| PreToolUse | `Write\|Edit\|MultiEdit` | `pre-config-protect.sh` | no | 15 |
| PreToolUse | `Write\|Edit\|MultiEdit` | `pre-scope-guard.sh` | no | 5 |
| PreToolUse | `Read` | `pre-scope-guard.sh` | no | 5 |
| PreToolUse | `Bash` | `pre-bash-destructive-guard.sh` | no | 15 |
| PreToolUse | `Bash` | `pre-bash-stamp-guard.sh` | no | 5 |
| PreToolUse | `WebFetch` | `pre-fetch-cache.sh` | no | 10 |
| PreToolUse | `Agent\|Task` | `pre-agent-fanout-cap.sh` | no | 5 |
| PreToolUse | `*` | `observe.sh pre` | yes | 5 |
| PostToolUse | `*` | `observe.sh post` | yes | 5 |
| PostToolUse | `Bash` | `post-bash-output-filter.sh` | no | 10 |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-edit-accumulate.sh` | yes | 10 |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-edit-instinct-context.sh` | no | 5 |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-task-create.sh` | yes | 5 |
| PostToolUse | `Write\|Edit\|MultiEdit` | `post-check-artifacts.sh` | yes | 10 |
| PostToolUse | `WebFetch` | `post-fetch-cache.sh` | yes | 10 |
| PostToolUse | `*` | `post-turn-budget.sh` | no | 5 |
| PostToolUseFailure | `*` | `observe.sh post` | yes | 5 |
| PreModelSwitch | — | `pre-model-switch.sh` | no | 5 |
| PostModelSwitch | — | `post-model-switch.sh` | yes | 5 |
| PreCompact | — | `pre-compact.sh` | no | 15 |
| PreCompact | — | `metrics-collect.sh pre-compact` | yes | 10 |
| Stop | — | `stop-format-typecheck.sh` | no | 90 |
| Stop | — | `stop-notify.sh` | yes | 10 |
| Stop | — | `stop-debug-check.sh` | no | 15 |
| Stop | — | `stop-learn-distill.sh` | yes | 15 |
| Stop | — | `observe.sh stop` | no | 5 |
| Stop | — | `stop-metrics.sh` | yes | 10 |
| Stop | — | `stop-handoff-state.sh` | no | 5 |
| UserPromptSubmit | — | `metrics-collect.sh prompt` | yes | 10 |
| SubagentStop | — | `metrics-collect.sh subagent-stop` | yes | 10 |
| SessionEnd | — | `metrics-collect.sh session-end` | yes | 10 |
<!-- /generated:hooks-table -->

Oltre agli script referenziati da `hooks.json` c'è `pre-invocation.sh` (solo Antigravity), più tre librerie in `hooks/lib/`: `payload.sh`, `emit.sh` e `async-run.sh`. I conteggi aggiornati sono nel blocco generato di [01-panoramica.md](01-panoramica.md#inventario-componenti).

> **Aggiornamento v3.1.0:** `session-start.sh` valida la coerenza di `handoff.md` tramite `DF_SOURCE` (routing diretto su restart coerenti) e segnala eventuali voci `candidate` in `devflow/playbook.md`; `pre-scope-guard.sh` protegge i test in `.test-owned` scritti da `test-author` durante `implementing` (deny in run mode, soft warn in interattivo); `pre-bash-destructive-guard.sh` blocca `gh pr merge` diretto senza `--auto`; `post-edit-instinct-context.sh` inietta regole pertinenti da `devflow/playbook.md`; `stop-handoff-state.sh` aggiorna la sezione `## State` di `handoff.md` come fallback a fine turno.
>
> **Aggiornamento v3.2.0 (Fase 5 — ADR 0038):** `pre-scope-guard.sh` agganciato anche su `PreToolUse` `Read` (`read_file` su agy) per negare (best-effort) a `test-author` la lettura dei file di implementazione elencati in `<feature>/.test-barrier.paths`, solo quando il payload indica `DF_AGENT_TYPE == "test-author"`; `hooks/lib/payload.sh` supporta profiling opt-in (`DEVFLOW_HOOK_PROFILE=1` → `.devflow-metrics/hooks.jsonl`) ed estrae `DF_MCP_TOOL` registrato da `observe.sh`; `pre-fetch-cache.sh` emette telemetria sanitizzata in `.devflow-metrics/fetch-cache.jsonl` (senza URL o payload).
>
> **Comandi da `config.md` (ADR 0024):** `pre-config-protect.sh`, `stop-format-typecheck.sh` e `stop-debug-check.sh` non hanno più comandi o pattern di stack hardcoded: leggono la tabella `## Commands` di `devflow/config.md` (chiavi `protected-configs`, `format`, `lint`, `analyze`, `debug-pattern`; per app in monorepo) tramite `df_config_cmd` di `payload.sh`. Chiave mancante = controllo saltato.

`pre-invocation.sh` non compare in `hooks.json`: lo aggiunge solo il builder Antigravity (evento `PreInvocation`, vedi sotto).

## Ciclo di vita di una sessione

```mermaid
sequenceDiagram
    autonumber
    actor U as Utente
    participant CC as Claude Code
    participant H as Hook DevFlow
    participant FS as File di stato

    CC->>H: SessionStart (startup/resume/clear oppure compact)
    H->>FS: session-start.sh legge .devflow-state.json, devflow/config.md, handoff.md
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
            H--)FS: post-check-artifacts esegue check-task/plan/scope (async)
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
    H--)FS: stop-learn-distill aggiorna .devflow-instincts.yaml (async)
    H-->>U: systemMessage per issue lint/typecheck, debug print, suggerimento compact
    H->>FS: stop-handoff-state aggiorna la sezione State di handoff.md
    H--)FS: stop-metrics scrive turns.jsonl e timings.jsonl (async)
    H--)U: stop-notify notifica macOS (async)

    U->>CC: chiusura sessione
    CC--)H: SessionEnd metrics-collect session-end (async)
```

Nota: Claude Code esegue in parallelo gli hook che corrispondono allo stesso evento/matcher. Quindi `observe.sh pre` parte anche quando una guard nega la chiamata. Per lo stesso motivo `pre-agent-fanout-cap.sh` blocca il suo contatore con un lock.

---

## Librerie condivise

### `hooks/lib/payload.sh`

`df_read_input` legge lo stdin una volta sola (`DF_RAW`) e normalizza i due formati di host. Dopo il parsing applica il gate di progetto (ADR 0043): restituisce 1 senza `jq` e 3 quando `$DF_WORKSPACE/devflow/config.md` manca, a meno che `DEVFLOW_HOOK_SCOPE=global` o `DF_ALLOW_UNCONFIGURED=1` (impostato dall'hook prima della chiamata). Lo stdin è sempre consumato e le variabili `DF_*` sono valorizzate in entrambi i casi.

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

`df_apply_plugin_options` (eseguita al `source` di `payload.sh`): le opzioni del plugin su Claude Code (`userConfig` → `CLAUDE_PLUGIN_OPTION_<KEY>`) diventano gli interruttori che gli hook già leggono — `notify` → `DEVFLOW_NOTIFY`, `fetch_cache` → `DEVFLOW_FETCH_CACHE`, `stamp_guard` → `DEVFLOW_STAMP_GUARD`, `telemetry=false` → `DEVFLOW_METRICS_DIR=off`, `hook_scope` → `DEVFLOW_HOOK_SCOPE`; una variabile `DEVFLOW_*` già impostata vince sempre.

`hooks/lib/rules.sh` (fonte dei due guard): `df_user_rules <event> <subject>` valuta le regole di `devflow/rules/*.md` (frontmatter `event`, `pattern` ERE, `action`, `enabled`) e restituisce 0 se una ha bloccato; `df_rules_flush` emette gli avvisi raccolti.

Helper: `DF_JQ_NEUTRALIZE` (definizione jq `neutralize`, che fa l'escape di `<system-reminder` e `</system-reminder` senza distinguere maiuscole) e `df_has_control_tag`, usati da `post-bash-output-filter.sh` e dalla fetch-cache; `df_in_devflow_project` (vero se `devflow/config.md` esiste nel workspace o se `DEVFLOW_HOOK_SCOPE=global`), `df_may_write` (seconda linea di difesa: dopo `df_read_input`, che imposta `DF_HOOK_INPUT=1`, vale `df_in_devflow_project`, anche con `DF_ALLOW_UNCONFIGURED=1`; gli script delle skill che fanno source di `payload.sh` senza `df_read_input` non hanno gate), `df_rel_path`, `df_is_edit`, `df_lock`/`df_unlock`, `df_json_update`, `df_append`, `df_rotate` (default 1 MiB → `<file>.1`), `df_gitignore` (no-op negli hook fuori da un progetto DevFlow, via `df_may_write`), `df_generated_pathspecs`, `df_metrics_dir` (restituisce 1 negli hook fuori da un progetto DevFlow, via `df_may_write`; altrimenti crea `.devflow-metrics/` e migra una volta sola i vecchi log `.devflow-metrics.jsonl`, `.devflow-timings.jsonl`, `.devflow-filter-stats.jsonl`, `.devflow-model-switch.jsonl`), `df_metric <name> <json>` (append con rotazione a 2 MiB), `df_now_ms`, `df_plugin_version` (da `agent.yaml`), `df_estimate_cost` (tabella USD/MTok per Fable/Opus/Sonnet/Haiku/Gemini; override con `DEVFLOW_PRICING_JSON`).

### `hooks/lib/emit.sh`

| Funzione | Claude Code | Antigravity |
| --- | --- | --- |
| `df_deny <reason>` | `{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":…}}` | `{"decision":"deny","reason":…}` |
| `df_context <text>` | `hookSpecificOutput.additionalContext` su SessionStart/UserPromptSubmit/PreToolUse/PostToolUse/PostToolUseFailure, altrimenti `systemMessage` | `injectSteps[].systemMessage` su SessionStart/PreInvocation/PostInvocation. Sugli altri eventi il testo va in coda in `.devflow-observe-state.json` (`pending_agy_context`, ultimi 5, dedup) e viene consegnato da `pre-invocation.sh`. Se la coda fallisce, va su stderr |
| `df_block <reason>` | `{"decision":"block","reason":…}` (es. PreModelSwitch) | — (nessun evento equivalente) |
| `df_notify <text>` | `{"systemMessage":…}` (solo all'utente) | `injectSteps` con `metadata.user_markdown`, oppure coda `pending_agy_notices` + stderr |
| `df_context_metric` | ogni `df_context` registra una riga `{hook, event, chars, est_tokens}` in `.devflow-metrics/context.jsonl` | idem |

### `hooks/lib/async-run.sh` (solo Antigravity, ADR 0025)

Emula gli hook `async: true` di Claude Code su Antigravity, che non ha un flag async. Uso: `bash hooks/lib/async-run.sh <timeout_secs> <command_string>`. Salva lo stdin in un file temporaneo (`mktemp`), lancia il comando staccato in background con `timeout`/`gtimeout -k 2 <timeout>` (in mancanza, un watchdog con `sleep` + `kill`), chiude stdout/stderr e torna subito con exit 0. Il builder Antigravity incapsula così ogni handler `async: true` (timeout dell'handler esterno: 5 s); le guard sincrone restano dirette. Lo stdout dell'hook incapsulato viene scartato, ma il contesto non va perso: su PreToolUse/PostToolUse/Stop `df_context`/`df_notify` scrivono nella coda `pending_agy_*` di `.devflow-observe-state.json` (un file, non lo stdout), che `pre-invocation.sh` consegna alla PreInvocation successiva. Solo un hook async su SessionStart non potrebbe rispondere (oggi lì c'è solo `metrics-collect.sh session-start`, che non emette nulla).

Helper aggiuntivi di `payload.sh` usati dagli hook guidati da config: `df_config_apps` (righe `App|Path` della tabella `## Apps`), `df_config_app_for_path`, `df_config_cmd <key> [app]` (valore della tabella `## Commands`, con override per app). Tutti rispettano `DEVFLOW_CONFIG_FILE`.

---

## Schede degli hook

Legenda: **R** = legge, **W** = scrive/crea, **D** = cancella. "Può bloccare" vuol dire che emette un deny o un block.

### SessionStart

#### `session-start.sh`
- **Evento**: SessionStart (sync, 15 s), due voci: matcher `startup|resume|clear` e matcher `compact` con argomento `--compact`. Anche `source == "compact"` nel payload (`DF_SOURCE`) attiva la modalità compact. Su Antigravity: SessionStart (la voce `compact` viene scartata dal builder).
- **R**: payload (workspace e `source`); `devflow/config.md` (`DEVFLOW_CONFIG_FILE`); `.devflow-state.json` (`DEVFLOW_STATE_FILE`: `next_step`, `feature`/`active_feature`, `saved_at`, `plan_status`, `progress`, `pending_files`); `devflow/features/<feature>/handoff.md` e `plan.md`; `.devflow-run.json`; `devflow/playbook.md`; `references/orientation.md` (`DEVFLOW_META_SKILL`).
- **W**: nessun file (solo la metrica `context.jsonl` via `df_context`, e solo dentro un progetto DevFlow).
- **Gate**: è l'unico hook con `DF_ALLOW_UNCONFIGURED=1` (ADR 0043), per poter suggerire il setup in un repository senza `devflow/config.md`; su quel percorso non scrive nulla, nemmeno telemetria.
- **Può bloccare**: no.
- **Output nel contesto**:
  - progetto non attivo (niente `devflow/`, niente state, `config.md` assente o con `[TODO`, nessun file legacy 2.x come `constitution.md`, `REGISTRY.md`, `docs/product.md`, `docs/adr/`, .devflow/config.md) → una riga "dev-flow available but not set up…";
  - `next_step` è uno step noto (`devflow.discover|setup|task|blueprint|plan|implement|test|ship|pr|resume|backprop|run`) → puntatore compatto con il comando slash adatto all'host (`/devflow:<step>` su Claude Code, `/devflow-<step>` su Antigravity). Al puntatore si aggiungono:
    - in modalità compact, una nota `[post-compaction restored: status=…, progress=…, next files: …]` presa dallo snapshot di `pre-compact.sh`, e `[run in progress …]` se esiste `.devflow-run.json`;
    - se `handoff.md` non è ancora consumato (`**Consumed:** —`), un controllo di coerenza (ADR 0031): marker `.devflow-run.json` stantio (fuori da compact), plan `blocked`, target dell'handoff diverso da `next_step`, oppure state salvato dopo l'handoff → messaggio "incoherent" che rimanda a `/devflow:resume`; altrimenti `[handoff ready …]` con la `## Next action`;
    - il numero di regole `candidate` in `devflow/playbook.md`, se ce ne sono;
  - altrimenti → l'intero `orientation.md` come decision tree.
  - In entrambi i casi attivi viene aggiunto un avviso se `config.md` ha ancora `[TODO` ("⚠️ devflow not configured"), se `**Layout version:**` manca o è < 3, oppure se ci sono file legacy 2.x senza `config.md` ("Obsolete DevFlow layout").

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
- **R**: `DF_FILE` (basename e path relativo); `devflow/config.md` `## Commands` → chiave `protected-configs` (glob separati da virgola, per app in monorepo tramite `df_config_app_for_path`).
- **Blocca** se il basename è un config comune sempre protetto (`.editorconfig`, `biome.json`, `prettier.config.js`, `.prettierrc`, `.prettierrc.json`) oppure corrisponde a un glob di `protected-configs`. I valori di default vengono da `adapters/<adapter>/steps/setup.md` dell'adapter (`## Setup: config commands`): `analysis_options.yaml` per Flutter, `eslint.config.*, .eslintrc*, tsconfig*.json` per Angular, NestJS e Next.js. Chiave mancante → solo i config comuni.
- **W**: nessuno.

```mermaid
flowchart TD
    A["PreToolUse Write/Edit/MultiEdit"] --> B{"jq presente e payload JSON?"}
    B -- no --> OK["exit 0 consenti"]
    B -- sì --> C{"DF_FILE vuoto?"}
    C -- sì --> OK
    C -- no --> D{"config comune?<br/>.editorconfig, biome.json,<br/>prettier.config.js, .prettierrc*"}
    D -- sì --> DENY
    D -- no --> P{"basename corrisponde a un glob di<br/>protected-configs in config.md Commands?"}
    P -- no --> OK
    P -- sì --> DENY
    DENY["df_deny 'Config file protected'<br/>exit 0"]
```

#### `pre-scope-guard.sh` — soft warning, con due casi di deny
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`) e `Read` (agy: `read_file`).
- **R**: `DF_FILE`, `DF_TOOL`, `DF_AGENT_TYPE`, `.devflow-state.json` (`feature_path`, poi `feature`), `<feature>/plan.md`. Se lo state non basta usa `scripts/devflow-state.sh resolve` (feature aperta con NNN più basso) e infine il primo `devflow/features/*/plan.md` in ordine alfabetico (`find … | sort | head -n 1`). Legge anche `<feature>/.test-owned`, `<feature>/.checkpoint.json` (`test_author_files`) e `<feature>/.test-barrier.paths`.
- **Read** (ADR 0034, best-effort): agisce solo se `DF_AGENT_TYPE == "test-author"`. Se il path è elencato in `.test-barrier.paths` → **deny** ("test-author cannot read protected implementation file"). Altrimenti esce in silenzio.
- **Write/Edit**, solo con plan in `**Status:** implementing`:
  - file scritto da `test-author` (in `.test-owned` o `test_author_files`): **deny** se esiste `.devflow-run.json` (run mode), altrimenti `df_context` "⚠️ Test Ownership Guard";
  - altri file non citati nel plan (né per path relativo né per basename) → `df_context` "⚠️ Scope Guard (soft warn)".
- **Esclusi**: `devflow/*`, `.devflow*`, i doc di root/app (`AGENTS.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md`, `DESIGN.md`, `PRODUCT.md`, `ARCHITECTURE.md`), i basename `.checkpoint.json`, `handoff.md`, `plan.md`, `task.md`, `verification.md`, `data-model.md`. I test non di `test-author` (`test/`, `tests/`, `e2e/`, `integration_test/`, `.maestro/`, `*.test.*`, `*.spec.*`, `*_test.*`) sono esenti dallo scope check. `docs/*` **non** è escluso.
- Su agy i messaggi `df_context` finiscono nella coda `pending_agy_context`.

```mermaid
flowchart TD
    A["PreToolUse Write/Edit/Read"] --> B{"DF_FILE presente?"}
    B -- no --> OK["exit 0 silenzioso"]
    B -- sì --> RD{"tool = read?"}
    RD -- sì --> TA{"test-author e path<br/>in .test-barrier.paths?"}
    TA -- no --> OK
    TA -- sì --> DR["df_deny lettura protetta"]
    RD -- no --> C{"path escluso?<br/>devflow/*, .devflow*, AGENTS.md, README.md,<br/>plan.md, task.md, handoff.md, ..."}
    C -- sì --> OK
    C -- no --> D{"plan.md trovato?<br/>state, poi devflow-state.sh resolve, poi find"}
    D -- no --> OK
    D -- sì --> E{"Status: implementing?"}
    E -- no --> OK
    E -- sì --> TO{"file di test-author?<br/>.test-owned o checkpoint"}
    TO -- sì --> RM{".devflow-run.json esiste?"}
    RM -- sì --> DW["df_deny test di test-author"]
    RM -- no --> WT["df_context Test Ownership Guard"]
    TO -- no --> TS{"altro file di test?"}
    TS -- sì --> OK
    TS -- no --> F{"path o basename citato in plan.md?"}
    F -- sì --> OK
    F -- no --> W["df_context Scope Guard soft warn<br/>exit 0, nessun blocco"]
```

#### `pre-bash-destructive-guard.sh` — **guard bloccante**
- **Regole di progetto (P2-11):** prima delle regole built-in valuta `devflow/rules/*.md` (`hooks/lib/rules.sh`, `event: bash`): una regola `block` nega con il nome del file e il suo messaggio, una `warn` aggiunge contesto; gli avvisi sono raccolti e stampati una volta sola (dentro il deny se poi scatta una regola built-in), così stdout resta un solo JSON. `pre-config-protect.sh` fa lo stesso con `event: edit` sul path relativo al workspace. Le regole si scrivono a mano o con `devflow.learn rule`.
- **Impatto misurato:** prima di negare, il messaggio riporta cosa il comando avrebbe distrutto, con sonde in sola lettura limitate a 2 s ciascuna (`timeout`, `gtimeout` o `perl alarm`): per `reset --hard` e checkout/restore il numero di file modificati e lo `git diff HEAD --shortstat`; per `git clean -f` l'output di `git clean -n` con gli stessi flag (fino a 5 path); per il force push i commit di `origin/<branch>` che HEAD non contiene. Il messaggio chiude con "Do not retry it, or a variant of it, unless the user asks you to."
- **Fast path:** ogni regola richiede la parola `rm`, `git` o `gh`; un comando che non ne contiene nessuna esce subito dopo `df_read_input`, senza la normalizzazione (≈ 21 ms invece di ≈ 54 ms per chiamata, misurati su macOS).
- **Matcher**: `Bash` (agy: `run_command`).
- **R**: `DF_CMD`; `git branch --show-current` (oppure `DEVFLOW_CURRENT_BRANCH`).
- **Normalizzazione**: toglie le virgolette e le opzioni globali di git (`-C`, `-c`, `--no-pager`, `--git-dir`, `--work-tree`), poi spezza il comando in segmenti su `; && || | &`. Esiste anche una variante con le stringhe quotate sostituite da `Q`, usata per non leggere come flag il testo dei messaggi di commit.
- **Blocca** se trova:
  1. `rm` con recursive + force su `/`, `~`, `$HOME`, `.`, `..`, `*`, `.git`;
  2. `git reset … --hard`;
  3. `git clean -f`/`--force`;
  4. `git checkout .`, `git restore .`, `git restore --staged .`, `git checkout -f`;
  5. force-push (`--force`, `--force-with-lease`, `-f` anche combinato, `+refspec`) verso `main`/`master`, o un push "nudo" mentre si è su main/master;
  6. bypass di hook o firma su commit: `--no-verify`, `-n`, `--no-gpg-sign`, `-c commit.gpgsign=false`, `-c core.hooksPath=` con commit/push/merge/rebase;
  7. `gh pr merge` senza `--auto` (ADR 0037; consentiti `-h`/`--help`): il merge diretto salterebbe branch protection e check richiesti.
  8. `glab mr merge` senza `--auto-merge` / `--when-pipeline-succeeds`: la stessa regola su GitLab.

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
    CM -- no --> GH{"gh pr merge senza --auto?"}
    GH -- sì --> D7["deny merge diretto"]
    GH -- no --> OK
```

#### `pre-bash-stamp-guard.sh` — **guard bloccante (solo run mode)**
- **Allowlist Bash (P3-8, opzionale):** con `.devflow-run.json` presente e `bash-allowlist` in `## Commands` (o `DEVFLOW_BASH_ALLOWLIST`), ogni segmento del comando deve iniziare con un programma della lista (glob ammessi); sostituzioni di comando, backtick, `eval`, `source`, `bash -c` vengono negati (fail-safe); i wrapper `verify-stamp.sh` restano ammessi e non servono a far passare altri segmenti. Valutata prima del controllo stamp e indipendente da `DEVFLOW_STAMP_GUARD=off`.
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
- **Matcher**: `WebFetch`. Su agy non è registrato, come `post-fetch-cache.sh` (vedi Differenze per host).
- **R**: `DF_URL`; la cache `<sha256(url)[0:32]>.json` in `DEVFLOW_FETCH_CACHE_DIR`, altrimenti in `$CLAUDE_PLUGIN_DATA/fetch-cache/` quando Claude Code fornisce la cartella dati del plugin (cache per utente, condivisa tra progetti, nessuna voce in `.gitignore`), altrimenti in `.devflow-fetch-cache/` nel workspace. Fa una richiesta di rete con `curl -sI` condizionale (`If-None-Match`/`If-Modified-Since`, `--max-time 5`), dichiarata nella description del plugin e nel README. `DEVFLOW_FETCH_CACHE=off` disattiva la cache e ogni richiesta.
- **Blocca** (in senso tecnico) solo quando l'origine risponde `304` e la cache ha un body. In quel caso il deny porta il contenuto in cache dentro `permissionDecisionReason`, così il modello lo legge al posto del fetch. Il body e il prompt originale passano da `neutralize`, quindi un `<system-reminder>` nella pagina arriva al modello come testo (`<\system-reminder>`).
- **Dipendenze**: `jq`, `curl`, `shasum`/`sha256sum`. Se ne manca una, il fetch procede normalmente.
- **Perché è sincrono**: deve poter negare il fetch, quindi è un'eccezione voluta alla regola sull'I/O async; la HEAD condizionale è limitata a 5 s.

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
- **R/W**: `.devflow-fanout-state.json` (`DEVFLOW_FANOUT_STATE_FILE`) con `{count, last_ts}`, aggiornato sotto lock; il tempo in millisecondi viene da `df_now_ms` di `payload.sh`. Env: `DEVFLOW_FANOUT_WINDOW_MS` (default 10000), `DEVFLOW_MAX_FANOUT` (default 5).
- **Blocca** quando `count > MAX_FANOUT` dentro la finestra scorrevole. Il contatore si azzera se dall'ultima chiamata è passato più tempo della finestra.

```mermaid
flowchart TD
    A["PreToolUse Agent/Task"] --> B{"payload vuoto o jq assente?"}
    B -- sì --> OK["exit 0 consenti"]
    B -- no --> T["now_ms con df_now_ms"]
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
- **Matcher**: `Bash`. Su agy non è registrato (lo script esce comunque subito con `DF_HOST != claude`).
- **R**: `DF_CMD`, `tool_response` (stringa, oppure `stdout`/`stderr`/`output`). Env: `DEVFLOW_FILTER_THRESHOLD` (2000), `_HEAD` (15), `_TAIL` (10), `_SIGNALS` (40), `DEVFLOW_FILTER_EXTRA`, `DEVFLOW_FILTER_STATS`, `DEVFLOW_TEST_SUMMARY`.
- **W**:
  - `.devflow-test-summary.json`, sovrascritto ad ogni run con la sintesi pytest/vitest/jest/flutter test/go test/cargo test/karma (`ng test`, `karma start`, o qualunque comando il cui output abbia la riga `Executed N of M`; preferisce la riga `TOTAL: N FAILED, M SUCCESS` di Jasmine) e Nx (`nx affected|run-many|run`, contati per progetto dal footer `NX`); lo scrive anche sotto soglia;
  - una riga in `.devflow-metrics/filter-stats.jsonl` per ogni comando filtrato.
- **Output**: per i comandi delle classi note con output oltre la soglia → `hookSpecificOutput.updatedToolOutput {stdout, stderr:"", interrupted, isImage:false}`. Il nuovo output contiene head, le righe di errore/warning, tail e un marker `[devflow-filter] kept N of M lines`, con un cap di 9000 caratteri.
- **Tag di controllo**: se l'output di **qualsiasi** comando contiene `<system-reminder>` (per esempio un file o una pagina scritti per sembrare un messaggio dell'harness), l'output viene sempre riscritto con il tag neutralizzato (`<\system-reminder>`, `<\/system-reminder>`), filtrato o no; stdout e stderr restano separati. Senza tag e fuori dalle classi note l'output resta intatto.
- **Può bloccare**: no.

#### `post-edit-accumulate.sh` (async)
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`).
- **W**: aggiunge `DF_FILE` a `.devflow-changed-files.tmp` (`DEVFLOW_CHANGED_FILES_TMP`), sotto lock e con dedup per riga intera.
- **Effetto collaterale**: se esiste `devflow/board/index.html` e il path tocca `devflow/features/`, `devflow/plans/`, `devflow/adr/`, `.devflow-state.json` o `.devflow-metrics/`, lancia `skills/devflow-board/scripts/board.sh --sync --quiet`.
- **Effetto collaterale 2**: se esiste `devflow/` e il file è un `.md` sotto `devflow/` (oppure `ARCHITECTURE.md`/`DESIGN.md`/`PRODUCT.md` con le cartelle `devflow/architecture`/`devflow/design`), rigenera i `README.md` indice con `scripts/docs-index.sh --root <workspace> <dir>`.

#### `post-edit-instinct-context.sh`
- **Matcher**: `Write|Edit|MultiEdit` (sync, 5 s).
- **R**: `.devflow-instincts.yaml` (store locale, `DEVFLOW_INSTINCTS_FILE`) unito a `.devflow-instincts.shared.yaml` (store del team, `DEVFLOW_INSTINCTS_SHARED`): dedup per `id`, e sullo stesso `id` vince la voce del team, come in `session-start-learnings.sh` (la regola versionata è autorevole, ADR 0017; le voci senza `id` passano tutte); soglia `DEVFLOW_INSTINCT_MIN_CONFIDENCE`=0.4; `devflow/playbook.md` (`DEVFLOW_PLAYBOOK_FILE`, via `scripts/playbook.sh query --paths <file> --step implement --max 2`), `.devflow-observe-state.json` (`instincts_sent`).
- **W**: `instincts_sent {session, lines}` in observe-state; metrica `instincts.jsonl`.
- **Output**: `df_context` "🧠 Instincts relevant to <file>" con al massimo 3 instinct. Seleziona per dominio dedotto dall'estensione (`.dart`→flutter, `.ts/.tsx`→typescript, `.py`, `.sh`, `*devflow*`) oppure per trigger `when editing <file>`/basename. A questi si aggiungono fino a 2 regole del playbook. Ogni voce viene inviata una volta per sessione, e gli stub di churn su `devflow/features/` sono esclusi. Gli instinct richiedono `yq` (basta uno dei due store); le regole del playbook no.

#### `post-task-create.sh` (async)
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`). Agisce solo su `devflow/features/NNN_<slug>/task.md`.
- **R**: `.devflow-observe-state.json` (`turn_started_at/epoch`), `.devflow-metrics/timings.jsonl`, `**Branch:**` dal task.md.
- **W**:
  - `.devflow-state.json`: `next_feature_number` (non scende mai); `feature` e `feature_path` se mancano; migrazione `active_feature`→`feature`;
  - riga `command:"task"` in `timings.jsonl` (una sola per feature);
  - riga `start` in `.devflow-metrics/features.jsonl`;
  - sync della board se presente.

#### `post-turn-budget.sh` (sync, 5 s — solo Claude Code)
- **Matcher**: `*`. Su agy non è registrato (il build toglie `maxTurns`).
- **Scopo** (P2-8): dentro un subagent DevFlow, un solo avviso all'80% (`DEVFLOW_TURN_BUDGET_PCT`) del suo `maxTurns`, così chiude e scrive il blocco di risultato invece di essere interrotto ("Missing RESULT").
- **R**: `agent_type` / `agent_id` del payload (senza `agent_type` è il thread principale ed esce subito; best-effort se l'host non li manda), `maxTurns` dal frontmatter di `agents/<nome>.md` (agenti non DevFlow ignorati).
- **W**: `.devflow-turn-budget.json` (`DEVFLOW_TURN_BUDGET_FILE`): conteggio delle chiamate per agente (una chiamata ≈ un turno), ultimi 50 agenti, flag `warned`.
- **Output**: `additionalContext` una sola volta per agente.
- **Può bloccare**: no.

#### `post-check-artifacts.sh` (async)
- **Matcher**: `Write|Edit|MultiEdit` (agy: `edit_file|write_file`, incapsulato in `async-run.sh`).
- **Esegue** i validator deterministici delle skill, in base al file:
  - `devflow/features/NNN_<slug>/task.md` → `skills/devflow-task/scripts/check-task.md.sh`;
  - `devflow/features/NNN_<slug>/plan.md` → `skills/devflow-plan/scripts/check-plan.sh`;
  - altri file il cui path relativo al workspace non inizia con `devflow/`, `docs/` o `.devflow` (stessa convenzione di `pre-scope-guard.sh`: `src/docsearch.ts` o un workspace `devflow-app/` vengono controllati), solo se la feature risolta da `scripts/devflow-state.sh resolve` ha il plan in `**Status:** implementing` → `skills/devflow-implement/scripts/check-scope.sh <plan.md>`.
- **W**: una riga `{schema:2, ts, check, file, exit_code}` in `.devflow-metrics/checks.jsonl`.
- **Output**: se il check fallisce, `df_context` "<check> flagged: …" con le prime 5 righe. Su Antigravity il messaggio passa dalla coda `pending_agy_context` di `emit.sh` e arriva al modello alla PreInvocation successiva, anche se `async-run.sh` scarta lo stdout.
- **Può bloccare**: no.

#### `post-fetch-cache.sh` (async)
- **Matcher**: `WebFetch` (async, 10 s).
- **R**: `tool_input.prompt`, `tool_response` (`.result`/`.output`/`.text`/`.content`/`.body`). Fa una richiesta di rete con `curl -sI -L` per leggere `ETag`/`Last-Modified` dell'ultimo hop (dichiarata come sopra; `DEVFLOW_FETCH_CACHE=off` la disattiva).
- **W**: `.devflow-fetch-cache/<hash>.json` `{url, prompt, etag, last_modified, content, fetched_at}`, scritto via tmp + mv, con `content` già neutralizzato. Essendo async non riscrive l'output live di WebFetch: la neutralizzazione copre solo il contenuto servito dalla cache.
- **D**: la voce in cache quando l'origine non fornisce validatori.

### PreModelSwitch / PostModelSwitch (solo Claude Code)

#### `pre-model-switch.sh` — **guard bloccante**
- **R**: payload `to_model`/`target_model`/`new_model` (i nomi dei campi sono letti in modo difensivo; lo script stesso dice che non sono ancora stabili); `.devflow-observe-state.json` (`active_command`, altrimenti `last_command`); `.devflow-state.json` (`plan_status`).
- **Blocca** con `{"decision":"block","reason":…}` tramite `df_block` di `emit.sh` (solo Claude Code). Non esiste ancora un payload `PreModelSwitch` catturato: `test-pre-model-switch.sh` usa payload sintetici.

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
- **W**: merge atomico in `.devflow-state.json` di `saved_at`, `plan_path`, `feature`, `feature_path`, `plan_status`, `progress{done,pending,total}`, `done_files`, `pending_files`, `next_step` e `next_feature_number` (non scende mai); `del(.active_feature)`. `next_step` è mappato dallo status del plan: `ready|implementing→implement`, `implemented|beautified→test`, `tested→ship`, `shipped→pr`, `pr-opened→task` (pipeline completa: "—" in `references/state-machine.md`, prossima feature come in `references/orientation.md`), `blocked→resume`, status ignoto → resta quello già presente. `test-pre-compact.sh` (T3b) confronta la mappa riga per riga con la tabella "plan.md statuses" di `references/state-machine.md`. Non copia `**AC fingerprint:**` (ADR 0045): l'impronta degli acceptance criteria vive solo in `plan.md` e la legge `devflow-state.sh` alle transizioni `tested`/`shipped`.
- **Output**: `df_notify` (solo utente) "DevFlow state saved before compaction…" con al massimo 10 file pendenti.

#### `metrics-collect.sh pre-compact` (async)
- **R**: `tool_call_count` da observe-state; ultimo `usage` del transcript (`context_tokens`).
- **W**: riga `compact` in `sessions.jsonl`.

### Stop

#### `stop-format-typecheck.sh` (asyncRewake su Claude Code, 90 s)
- **asyncRewake (ADR 0047):** su Claude Code gira in background dopo la fine del turno (`asyncRewake: true`, `rewakeMessage`, `rewakeSummary`); un run pulito non dice nulla, con problemi `df_rewake` scrive il report su stderr ed esce con 2, così Claude viene risvegliato e corregge (o spiega perché no). Al modello arriva solo quel corpo (`stderr`, o `stdout` se vuoto): `rewakeMessage` e `rewakeSummary` sono testi per l'utente (il secondo è la riga della notifica) e non sono nella reference pubblica degli hook — DevFlow li usa come il plugin ufficiale `security-guidance`. Per questo `df_rewake` aggiunge al report l'istruzione di riprendere la richiesta originale dell'utente; su stdout `decision: block` + `reason` per il fallback sincrono di `claude -p`. Su Antigravity resta sincrono e il report arriva all'utente con `df_notify`.
- **R/D**: legge `.devflow-changed-files.tmp` sotto lock (scartando `devflow/*`, `.devflow-*` e i file non più esistenti) e poi lo **cancella**.
- **Esce in silenzio** se esiste `.devflow-run.json` o se `scripts/verify-stamp.sh check` passa.
- **R**: `devflow/config.md` (`DEVFLOW_CONFIG_FILE`), tabella `## Commands`, chiavi `format`, `lint`, `analyze` (ADR 0024). In monorepo (`## Apps`) i file vengono raggruppati per prefisso di `Path` e ogni gruppo usa i comandi della propria app, eseguiti nella cartella dell'app. Chiave mancante o placeholder → quel check viene saltato; nessun comando è hardcoded e l'adapter non viene più auto-rilevato. Legge anche `.husky/pre-commit`, `lefthook.yml` e `.lefthook.yml` per saltare i check che coprono già (`DEVFLOW_FORCE_TYPECHECK` forza l'esecuzione).
- **Esegue**, in ordine, `format`, `lint`, `analyze`: il token `{files}` viene sostituito con i file cambiati del gruppo, `{files:<glob>,…}` solo con quelli che corrispondono ai glob (nessun file → comando saltato). Se il primo token non è nel PATH, il comando viene saltato.
  - Usa `timeout`/`gtimeout 60` se disponibile e, oltre 2500 caratteri, mantiene head 20 + tail 15 righe (`DEVFLOW_TYPECHECK_MAX_CHARS`, `_HEAD`, `_TAIL`).
- **Output**: solo quando c'è almeno un `⚠` — Claude Code: `df_rewake` (report su stderr, exit 2, `decision`/`reason` su stdout); Antigravity: `df_notify`.
- **Perché asyncRewake**: prima era l'eccezione sincrona alla regola "I/O pesante → `async: true`" (ADR 0013), perché il report doveva arrivare a fine turno; con `asyncRewake` (ADR 0047) il turno non aspetta più e il report arriva al modello, che può correggere.

#### `stop-notify.sh` (async)
- **Gate**: esce con `df_read_input || exit 0` come gli altri hook, quindi non notifica fuori da un progetto DevFlow (ADR 0043).
- **R**: `.devflow-state.json` (`feature`, `next_step`; senza `jq` usa grep/sed).
- **Effetto**: notifica desktop macOS con `osascript`, in background; il testo passa come argv. Su un sistema non-Darwin, o con `DEVFLOW_NOTIFY=off` (CI, test, run headless), non fa nulla.

#### `stop-debug-check.sh` (sync, 15 s)
- **R**: `git diff --name-only HEAD` + `--cached`; `devflow/config.md` (`DEVFLOW_CONFIG_FILE`) `## Commands` → chiave `debug-pattern` (ADR 0024), per app in monorepo. Formato: voci separate da `;`, ognuna `<regex>` oppure `<regex>:<glob>,<glob>` (default degli adapter da `adapters/<adapter>/steps/setup.md`: `print\(:*.dart` per Flutter, `console\.log\(:*.ts` per Angular/NestJS, `console\.log\(:*.ts,*.tsx` per Next.js). Chiave mancante → nessun controllo.
- **Output**: `df_notify` "⚠️ DEBUG OUTPUT DETECTED" con file e righe che corrispondono ai pattern. Per ogni pattern controlla al massimo 10 file ed esclude `devflow/*`.

#### `stop-learn-distill.sh` (async, 15 s)
- **R**: le ultime 200 righe di `.devflow-observe.jsonl`.
- **Churn**: un file con ≥ 4 eventi `pre` di write/edit, esclusi `devflow/features/`.
- **Revert**: un `git revert`, `reset --hard` o `checkout/restore .` nella stessa finestra.
- **W**: `.devflow-instincts.yaml` via `yq -i`, sotto `df_lock`:
  - instinct esistente → confidence +0.05 (cap 0.95), oppure −0.2 (floor 0.05) con `contested: true` se c'è stato un revert;
  - instinct nuovo → stub `churn-<slug>` con confidence 0.5, solo se non c'è stato revert.
  - Aggiunge anche `.devflow-instincts.yaml` e `.devflow-learnings.jsonl.migrated` a `.gitignore` con `df_gitignore`.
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

#### `stop-handoff-state.sh` (sync, 5 s)
- **Scopo** (ADR 0031, D10; contratto del file in `references/handoff-file.md`): fallback che tiene aggiornata la sezione `## State` di `devflow/features/<feature>/handoff.md` quando la sessione finisce dopo un cambio di stato senza un handoff narrativo più recente.
- **R**: `.devflow-state.json` (`DEVFLOW_STATE_FILE`: `feature`/`active_feature`, `saved_at`, `next_step`); `devflow/config.md` (`DEVFLOW_CONFIG_FILE`) `## Sessions` → `handoff`; `plan.md`/`task.md` della feature; header `**Written:**`, `**Refreshed:**`, `**Consumed:**` di `handoff.md`.
- **Esce senza fare nulla** se: `handoff: off` in `## Sessions`; manca `feature` o `saved_at`; la feature è terminale (plan `pr-opened` o task `done`); l'handoff esistente è più recente o con lo stesso timestamp di `saved_at`; manca `scripts/devflow-state.sh`.
- **W** (tramite `scripts/devflow-state.sh`):
  - handoff non consumato (`**Consumed:** —`) → `handoff refresh <feature>`: rigenera solo il blocco `## State`, la narrativa resta intatta;
  - nessun handoff, o handoff già consumato → `handoff write <feature> --step <next_step> --next <next_step> --reason auto-fallback` con un body minimo (`## Done this session`, `## Next action`, `## Read first`). Senza `next_step` usa `devflow.resume`.
- **Output**: nessuno. **Può bloccare**: no.

### SubagentStop / SessionEnd

#### `metrics-collect.sh subagent-stop` (async)
- **R**: `agent_transcript_path`, `agent_type`, `agent_id`, `active_command`.
- **W**: `.devflow-metrics/subagents.jsonl` con usage aggregato e `estimated_cost_usd`.

#### `metrics-collect.sh session-end` (async)
- **W**: riga `session_end` (con `reason`) in `sessions.jsonl`.

### PreInvocation (solo Antigravity)

#### `pre-invocation.sh`
- Esce subito se `DF_HOST != antigravity` o fuori da un progetto DevFlow (gate di `df_read_input`, ADR 0043).
- **R/W**: legge e svuota `pending_agy_context` / `pending_agy_notices` da `.devflow-observe-state.json`.
- **Output**: `{"injectSteps":[…]}`. I messaggi di contesto diventano `systemMessage`, le notifiche diventano `metadata.user_markdown`.

---

## File di stato toccati dagli hook

| File | Letto da | Scritto/creato da | Cancellato da |
| --- | --- | --- | --- |
| `.devflow-state.json` | session-start, pre-scope-guard, pre-model-switch, post-model-switch, observe (pre/post), metrics-collect, stop-metrics, stop-notify, stop-handoff-state, pre-compact | pre-compact (snapshot), post-task-create (`next_feature_number`, `feature`, `feature_path`). Fuori dagli hook: `scripts/devflow-state.sh` e le skill | — |
| `.devflow-observe-state.json` | pre-model-switch, post-edit-instinct-context, post-task-create, stop-metrics, metrics-collect, observe, pre-invocation | observe (`turn_started_*`, `active_command`, `tool_call_count`, `last_session_id`, `last_observed_step`, `compact_notified`), metrics-collect prompt (`prompt_started_ms`, `active_command`, `last_agy_prompt_sig`), post-edit-instinct-context (`instincts_sent`), stop-metrics (`metrics_offsets`, `last_command`), `emit.sh` su agy (`pending_agy_*`) | stop-metrics (chiavi di turno), pre-invocation (`pending_agy_*`) |
| `.devflow-observe.jsonl` (+`.1`) | observe post (retry loop), stop-learn-distill | observe pre/post (ruotato a 512 KiB) | — |
| `.devflow-learnings.jsonl` | observe post (dedup), session-start-learnings (migrazione) | observe post (`retry_loop`) | session-start-learnings (rinominato in `.migrated`) |
| `.devflow-instincts.yaml` | session-start-learnings, post-edit-instinct-context, stop-learn-distill | stop-learn-distill (upsert/decay), session-start-learnings (migrazione) | — |
| `.devflow-instincts.shared.yaml` | session-start-learnings, post-edit-instinct-context | — (versionato dal team) | — |
| `.devflow-changed-files.tmp` | stop-format-typecheck | post-edit-accumulate | stop-format-typecheck |
| `.devflow-fanout-state.json` | pre-agent-fanout-cap | pre-agent-fanout-cap | — |
| `.devflow-fetch-cache/<hash>.json` | pre-fetch-cache | post-fetch-cache | post-fetch-cache (origine senza validatori) |
| `.devflow-test-summary.json` | — (lo leggono le skill, es. `devflow.test`) | post-bash-output-filter | — |
| `.devflow-run.json` | pre-bash-stamp-guard, stop-format-typecheck, session-start, pre-scope-guard (deny dei test di test-author) | — (`scripts/devflow-state.sh`) | — |
| `devflow/config.md` | session-start, pre-config-protect (`protected-configs`), stop-debug-check (`debug-pattern`), stop-format-typecheck (`format`/`lint`/`analyze`), stop-handoff-state (`## Sessions`), metrics-collect | — | — |
| `devflow/playbook.md` | session-start (regole `candidate`), post-edit-instinct-context (via `scripts/playbook.sh`) | — | — |
| `devflow/features/*/plan.md` | pre-scope-guard, pre-compact, post-check-artifacts (`check-plan`, `check-scope`), stop-handoff-state, session-start | — | — |
| `devflow/features/*/task.md` | post-task-create (`**Branch:**`), post-check-artifacts (`check-task`), stop-handoff-state | — | — |
| `devflow/features/*/handoff.md` | session-start (coerenza, ADR 0031), stop-handoff-state | stop-handoff-state (via `devflow-state.sh handoff refresh\|write`) | — |
| `devflow/features/*/.test-owned`, `.checkpoint.json` (`test_author_files`) | pre-scope-guard | — (skill `devflow-implement`/`test-author`) | — |
| `devflow/features/*/.test-barrier.paths` | pre-scope-guard (Read di test-author) | — (skill) | — |
| `devflow/**/README.md` (indici) | — | post-edit-accumulate (via `scripts/docs-index.sh`) | — |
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
| `.devflow-metrics/checks.jsonl` | — | post-check-artifacts | — |
| `.devflow-metrics/fetch-cache.jsonl` | — | pre-fetch-cache (senza URL né payload) | — |
| `.devflow-metrics/hooks.jsonl` | — | `payload.sh df_profile_hook_exit` (solo con `DEVFLOW_HOOK_PROFILE=1`) | — |
| Transcript dell'host | stop-metrics, metrics-collect (pre-compact, subagent-stop) | — | — |
| `.gitignore` | `df_gitignore` (verifica le voci) | `df_gitignore` (molti hook) | — |
| `*.lock` (directory), `.devflow-tmp.*` | `payload.sh` | `payload.sh` (temporanei) | `payload.sh` |

---

## Differenze per host: Antigravity CLI

`scripts/builders/build-antigravity.sh` parte da `dist/devflow/`, copia `hooks/` (compreso `lib/`), elimina `hooks/hooks.json` e genera `dist/devflow-antigravity/hooks.json` con `jq`.

1. **Formato**: `{"devflow": {"<Evento>": [...]}}`. Gli eventi tool usano `[{matcher, hooks:[{command, timeout}]}]`, con un handler per voce. Gli eventi di ciclo di vita usano `[{command, timeout}]`.
2. **Eventi mantenuti**: solo `SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`. Vengono scartati `PostToolUseFailure`, `PreModelSwitch`, `PostModelSwitch`, `PreCompact`, `UserPromptSubmit`, `SubagentStop`, `SessionEnd`, e la voce SessionStart con matcher `compact` (su agy non esiste la compattazione). Su agy quindi non si registrano `subagents.jsonl`, `session_end` né lo snapshot `pre-compact`. L'intestazione del builder elenca tutte queste esclusioni.
3. **Evento aggiunto**: `PreInvocation` → `pre-invocation.sh` (5 s) + `metrics-collect.sh prompt` (10 s), che prende il posto di UserPromptSubmit.
4. **Matcher tradotti**: `Bash→run_command`, `Write→write_file`, `Edit|MultiEdit→edit_file` (quindi `Write|Edit|MultiEdit` → `edit_file|write_file`), `Read→read_file`, `WebFetch→read_url_content`, `Agent|Task→invoke_subagent`, `*`→`.*`.
5. **Comando**: `DEVFLOW_HOST=antigravity DEVFLOW_EVENT=<Evento> bash "hooks/<script>.sh"`. `${CLAUDE_PLUGIN_ROOT}/` viene tolto, perché agy esegue l'hook dalla radice del plugin. Il workspace arriva da `workspacePaths[0]`.
6. **`async` emulato** (ADR 0025): ogni handler `async: true` diventa `bash "hooks/lib/async-run.sh" <timeout> '<comando>'` con timeout esterno 5 s; il comando originale gira staccato con il suo timeout. Gli handler sincroni copiano `command` e, se presente, `timeout`.
7. **Canali di output** (`emit.sh`): `{"decision":"deny"}` per i blocchi; `injectSteps` solo su SessionStart/PreInvocation/PostInvocation. Per PreToolUse/PostToolUse/Stop il contesto viene accodato in `.devflow-observe-state.json` e consegnato alla PreInvocation successiva.
8. **Hook esclusi perché inerti su agy** (filtro `agy_inert` del builder):
   - `post-bash-output-filter.sh`, che esce subito con `DF_HOST != claude` (su agy quindi non si scrive `.devflow-test-summary.json`);
   - `pre-fetch-cache.sh` e `post-fetch-cache.sh`: secondo il README delle fixture il PostToolUse di agy "adds `error` … and no tool output", quindi la cache non si popolerebbe mai.
   Non sono registrati nemmeno `pre-model-switch.sh`/`post-model-switch.sh` e `pre-compact.sh` (eventi assenti). `pre-invocation.sh` è l'unico script aggiunto solo da qui (lo dice anche la sua intestazione).
9. **Telemetria**: `stop-metrics.sh` legge le entry `PLANNER_RESPONSE`, ricava il modello da `modelName` del payload Stop e conta le chiamate `call_mcp_tool` come `mcp_<server>_<tool>`. `metrics-collect.sh prompt` deduplica le PreInvocation multiple dello stesso turno con `invocationNum` + `last_agy_prompt_sig`.

`hooks/tests/test-host-payloads.sh` verifica:
- T1/T2: il parsing delle fixture reali `fixtures/claude/*.json` e `fixtures/antigravity/*.json`. Le fixture agy sono state catturate da `agy` 1.2.14/1.4.9; `run_command` è dedotto dallo schema, non catturato;
- T3: il deny nel formato di ciascun host;
- T3b: `injectSteps` su SessionStart e il flush e lo svuotamento della coda in PreInvocation;
- T4: uno smoke test "ogni hook × ogni fixture" (exit 0, JSON o nulla, nessun echo dell'input, nessuna scrittura nella cwd dell'hook) su tutti i 25 script di `hooks.json` più `pre-invocation.sh`, con `metrics-collect.sh` in tutte e cinque le modalità e `DEVFLOW_NOTIFY=off`;
- T5: il dedup di `post-edit-accumulate`.

`hooks/tests/test-project-gate.sh` verifica ADR 0043: esegue ogni comando registrato in `hooks/hooks.json` e nel `hooks.json` Antigravity generato in un repository git senza `devflow/config.md` e con un `.gitignore`, e controlla che nessun file venga creato, che `.gitignore` resti invariato, che nessuna chiamata venga bloccata e che lo stdout sia vuoto tranne la riga di setup di `session-start.sh`. Con `DEVFLOW_HOOK_SCOPE=global` controlla che gli hook tornino attivi. Le altre suite creano un `devflow/config.md` minimo con l'helper di `hooks/tests/fixtures/`, così testano il percorso con gate attivo.

`hooks/tests/test-antigravity-build.sh` verifica ADR 0025 e ADR 0026: `async-run.sh` torna subito e consegna lo stdin al comando in background; il build Antigravity in una cartella temporanea incapsula in `async-run.sh` gli hook async, non registra gli hook inerti, non incapsula le guard sincrone, preserva il bit eseguibile degli script e usa path del plugin risolti a runtime.

---

## Copertura dei test

| Hook | Suite dedicata | Altre suite |
| --- | --- | --- |
| `session-start.sh` | `hooks/tests/test-session-start.sh` | test-host-payloads (T3b, T4), test-metrics-collect |
| `session-start-learnings.sh` | — | `scripts/test-learning-hooks.sh`, test-host-payloads (T4) |
| `metrics-collect.sh` | `hooks/tests/test-metrics-collect.sh` | test-host-payloads (T4) |
| `post-check-artifacts.sh` | `test-post-check-artifacts.sh` | test-host-payloads (T4) |
| `stop-handoff-state.sh` | `test-stop-handoff-state.sh` | test-host-payloads (T4) |
| `hooks/lib/async-run.sh` | `test-antigravity-build.sh` | — |
| `pre-config-protect.sh` | `test-pre-config-protect.sh` | test-host-payloads (T3, T4) |
| `pre-scope-guard.sh` | `test-pre-scope-guard.sh` | test-host-payloads (T3b, T4) |
| `pre-bash-destructive-guard.sh` | `test-pre-bash-destructive-guard.sh` | test-host-payloads (T3, T4) |
| `pre-bash-stamp-guard.sh` | `test-pre-bash-stamp-guard.sh` | test-host-payloads (T4) |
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
| `stop-notify.sh` | `test-stop-notify.sh` (shim di `uname`/`osascript`) | test-host-payloads (T4) |
| `hooks/lib/payload.sh`, `hooks/lib/emit.sh` | — | test-host-payloads (T1–T3b), test-project-gate (gate ADR 0043) e indirettamente tutte le altre |

Tutti gli hook hanno almeno un test comportamentale. Senza una suite dedicata, coperti solo da altre suite: `session-start-learnings.sh`, `post-edit-accumulate.sh`, `pre-invocation.sh`.

### Come eseguire i test

```bash
bash templates/devflow/scripts/run-hook-tests.sh
```

Lo script esegue, nell'ordine:

1. `bash -n` su tutti gli `hooks/*.sh`;
2. tutte le suite `hooks/tests/test-*.sh` (oggi 26: antigravity-build, compact-counter, fetch-cache, host-payloads, metrics-collect, output-filter, post-check-artifacts, post-edit-instinct-context, post-model-switch, post-task-create, pre-agent-fanout-cap, pre-bash-destructive-guard, pre-bash-stamp-guard, pre-compact, pre-config-protect, pre-model-switch, pre-scope-guard, project-gate, retry-loop, revert-decay, session-start, stop-debug-check, stop-format-typecheck, stop-handoff-state, stop-metrics, stop-notify);
3. le suite in `templates/devflow/scripts/`: `test-learning-hooks.sh`, `test-metrics.sh`, `test-devflow-state.sh`, `test-verify-stamp.sh`, `test-shared-scripts.sh`, `test-docs-index.sh`, `test-consumer-paths.sh`, `test-mermaid.sh`, `test-pr-risk.sh`, `test-playbook.sh`, `test-docs-packet.sh`, `test-docs-drift.sh`, `test-test-brief.sh`, `test-run-mode.sh`, `test-doc-tooling.sh`, `test-validate-skills.sh`, `test-validate-adrs.sh`, `test-live-trigger-evals.sh`, `test-follow-ups.sh`, `test-mock-ledger.sh`;
4. tutte le `skills/*/scripts/test-*.sh`, `adapters/*/scripts/test-*.sh` e `adapters/*/skills/*/scripts/test-*.sh`.

Esce con 0 e "✅ All hook tests passed" solo se tutto passa. Il numero di asserzioni cambia a ogni modifica: per il dato corrente va eseguito lo script, non letto da questo documento. Lo stesso comando gira in CI (`build-verify.yml`, job `quality-gates`).
