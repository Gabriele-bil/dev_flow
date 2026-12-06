# 10 — Stato attuale del plugin (aggiornato v3.2.0, 2026-12-06)

Questa sintesi nasce dallo snapshot iniziale (2026-12-04) aggiornato con i risultati di Fase 3 (`3.0.0`), Fase 4 (`3.1.0`, ADR 0031–0037) e Fase 5 (`3.2.0`, ADR 0038 + ADR retroattive `0005`–`0009`/`0011`–`0019` + `devflow.docs` + `playbook` enforce/recurrence + barriera L2/L3 `test-author` + automerge default `docs`/`tests`/piccole `ui` + scheduling DAG a disponibilità `16 fase 5` + telemetria P2). Alcuni problemi storici F1–F15 / C1–C20 elencati più sotto risultano ora superati (in particolare `devflow.auto` F1/F2 ora orchestano implement + reviewer + doc-keeper + test-author, `stop-handoff-state.sh` copre `handoff.md`, `learn check` è implementato anche con playbook `Detect:`/ratchet, e gli hook di stack/layout usano consumer v3).

## Salute generale

| Controllo | Esito | Dettaglio |
| --- | --- | --- |
| `validate-skills.sh --strict` | ✅ PASS | 63 skill (24 core + 39 adapter), 0 warning |
| `validate-adapters.sh` (anche `--strict`) | ✅ PASS | 4 adapter + `common` |
| `run-evals.sh` | ✅ PASS | routing top-k 34/34, catalogo in sync |
| `run-hook-tests.sh` | ✅ PASS | 24/24 script passano il controllo di sintassi, 660 test, 0 failure (349 in `hooks/tests/`, 311 in `scripts/test-*`) |
| `validate-doc-links.sh` | ✅ PASS | anche con i nuovi doc in `docs/flows/` |
| `dist/` vs `templates/` | ✅ in sync | rebuild in una copia scratch + `diff -rq`: nessuna differenza; `agy plugin validate --strict` passa |

In sintesi i gate meccanici sono tutti verdi. Le incongruenze trovate stanno nel **contenuto**: testo delle skill che diverge da reference o script, dichiarazioni I/O incomplete, casi limite.

## Mappa di maturità per area

```mermaid
flowchart LR
    subgraph Solido["Solido"]
      SM["State machine +<br/>devflow-state.sh"]
      HK["Hook + test suite<br/>660 test"]
      BLD["Build Claude/agy<br/>dist in sync"]
      CORE["Pipeline core<br/>task → pr"]
    end
    subgraph Attenzione["Da rivedere"]
      AUTO["devflow.auto<br/>commit/push + reviewer saltati"]
      RES["devflow.resume<br/>disallowed-tools vs inline"]
      AGY["Antigravity<br/>hook sincroni, eventi ridotti"]
      AD["Adapter vs hook<br/>NestJS/Next non coperti"]
    end
    subgraph Drift["Drift di documentazione"]
      REF["Reference con skill rimosse<br/>clarify / analyze"]
      IO["Tabelle I/O incomplete"]
      TPL["Template blueprint/setup"]
    end
```

## Problemi funzionali (comportamento errato o rischioso)

| # | Area | Problema | Dove |
| --- | --- | --- | --- |
| F1 | `devflow.auto` | Step 2 fa commit/push direttamente, ma `run-mode.md` lo consente solo tramite `devflow-pr`, che poi rifà lo stesso commit di status | [04](04-orchestratori-e-recovery.md) |
| F2 | `devflow.auto` | `task-reviewer` e `plan-reviewer` vengono di fatto saltati: lo step-runner non può lanciare subagent. La skill non lo dichiara | [04](04-orchestratori-e-recovery.md), [06](06-agenti.md) |
| F3 | `devflow.resume` | Il frontmatter ha `disallowed-tools: Write, Edit`, ma Step 4 esegue inline la skill successiva (es. implement), che ha bisogno di quei tool | [04](04-orchestratori-e-recovery.md) |
| F4 | `devflow.resume` | Step 2b cerca lo stuck-report in `handoff.md`, ma l'escalation ladder lo stampa solo a schermo | [04](04-orchestratori-e-recovery.md) |
| F5 | hook `pre-compact.sh` | Promette un reminder post-compaction tramite un matcher SessionStart `compact` che non esiste in `hooks.json` | [07](07-hooks.md) |
| F6 | hook `stop-format-typecheck.sh` | Usa `pnpm run lint` + `tsc` anche per NestJS, che prescrive `npm`. Qualsiasi progetto `.ts` non Next viene classificato come angular | [08](08-adapter.md), [07](07-hooks.md) |
| F7 | hook `stop-debug-check.sh`, `pre-config-protect.sh` | Gestiscono esplicitamente solo flutter e angular | [08](08-adapter.md) |
| F8 | `board.sh --port` | `http.server` parte dalla root del workspace e serve tutto il progetto su localhost, non solo `devflow/board/` | [05](05-utility.md) |
| F9 | install Antigravity `--scope workspace` | Installa in `.agents/plugins/devflow`, ma il build riscrive i path su `$HOME/.gemini/config/plugins/devflow` | [09](09-build-distribuzione-qualita.md) |
| F10 | Antigravity | Il builder scarta `async`, quindi tutti gli hook diventano sincroni, compreso `observe.sh` a ogni tool call. Il fetch-cache non può mai andare a segno | [07](07-hooks.md) |
| F11 | `post-task-create.sh` | Scatta solo su `Write`: un `task.md` creato con Edit/MultiEdit non aggiorna il contatore delle feature | [07](07-hooks.md) |
| F12 | `pre-scope-guard.sh` vs `pre-compact.sh` | Senza feature nello stato, il primo sceglie il plan col numero più alto e il secondo quello modificato più di recente | [07](07-hooks.md) |
| F13 | `stop-learn-distill.sh` | Modifica `.gitignore` e lancia `yq -i` senza lock; scrive `scope: project` mentre la skill usa `local`/`team` | [07](07-hooks.md), [05](05-utility.md) |
| F14 | `run arm` senza `jq` | Esce con exit 1, caso non gestito né da `run` né da `auto` | [04](04-orchestratori-e-recovery.md) |
| F15 | `devflow-worktree` | Legge la "base dev port" da `ADAPTER.md`, ma nessun adapter la dichiara | [08](08-adapter.md), [05](05-utility.md) |

## Incongruenze tra skill, reference e script

| # | Incongruenza | Dove |
| --- | --- | --- |
| C1 | `run-mode.md` e `devflow-board` citano ancora le skill rimosse `clarify` / `analyze` | [03](03-pipeline-core.md), [05](05-utility.md) |
| C2 | `state-machine.md` dice che `clarified` non viene mai scritto, ma `devflow-state.sh` accetta `draft>clarified` | [03](03-pipeline-core.md) |
| C3 | `plan --revise` da `implementing` non è una transizione legale e non è documentata | [03](03-pipeline-core.md) |
| C4 | `devflow-beautify` cita un `accessibility-auditor` (profilo thorough) che non esiste | [03](03-pipeline-core.md) |
| C5 | `devflow-test` permette di passare direttamente a `devflow.pr`, ma `pr` si ferma se manca `**Shipped tree:**` | [03](03-pipeline-core.md) |
| C6 | `code-reviewer.md` dice di essere lanciato da `devflow.hotfix` Step 5, ma hotfix non lancia agenti | [06](06-agenti.md) |
| C7 | `step-runner.md` non ha `model:` nel frontmatter, contro `model-selection.md` | [06](06-agenti.md) |
| C8 | Il messaggio di `pre-agent-fanout-cap.sh` parla di "fino a 5 reviewer" per ship (il default del cap); ship ne usa al massimo 2 | [06](06-agenti.md), [07](07-hooks.md) |
| C9 | Soglia di ripetizione in backprop: 2+ nella SKILL, 3+ nella reference | [04](04-orchestratori-e-recovery.md) |
| C10 | La tabella I/O di `metrics` diverge da `metrics.sh` (`timings`/`model-switch` dichiarati ma non letti, `features`/`feedback` letti ma non dichiarati). `--feature`/`--since` non filtrano la sezione Quality | [05](05-utility.md) |
| C11 | `telemetry-schema.md` dice che Antigravity non ha una tabella prezzi, ma `hooks/lib/payload.sh` contiene i prezzi Gemini | [05](05-utility.md) |
| C12 | `devflow.doctor` promette la "reachability" degli MCP ma controlla solo la configurazione; `--json` ignora `--fix` | [05](05-utility.md) |
| C13 | `devflow.learn check` non ha né snippet né script dietro | [05](05-utility.md) |
| C14 | Il template blueprint non ha i campi Lane/Out-of-scope/Route richiesti da Step 5 e contiene un code fence annidato rotto | [02](02-setup-e-ideazione.md) |
| C15 | `devflow.setup` non dichiara `constitution.md` negli output; gli anti-pattern vietano il `[TODO: fill]` che il questionario usa; nomi dei campi incoerenti | [02](02-setup-e-ideazione.md) |
| C16 | `config.md` imposta `Adapter root` a `devflow/adapters/<x>/`, un path che nel progetto consumer non esiste | [08](08-adapter.md) |
| C17 | `create-adapter.sh` non aggiorna `agent.yaml` (dopo `run-evals` fallisce), non crea `PRODUCT.template.md` e usa `disable-model-invocation` | [08](08-adapter.md) |
| C18 | Builder: avvisa a ogni build per una cartella `templates/` mancante, `SKILLS_MIN=45` contro 62 skill reali, e `agy-statusline.sh` finisce anche nel build Claude | [09](09-build-distribuzione-qualita.md) |
| C19 | Le tabelle I/O di plan e implement omettono i comandi `devflow-state.sh lint`/`set`/`base` che usano | [03](03-pipeline-core.md) |
| C20 | Hook sincroni senza output (`post-fetch-cache.sh`, `stop-learn-distill.sh`) potrebbero essere `async`, come chiede la regola di CLAUDE.md | [07](07-hooks.md) |

## Copertura test

- Tutti i 24 hook hanno almeno un test, tranne `stop-notify.sh`.
- Lo smoke test T4 (ogni hook × ogni fixture) esclude `pre-bash-stamp-guard.sh`, `stop-notify.sh` e `metrics-collect.sh`.
- `pre-model-switch.sh` non ha una fixture reale: i nomi dei campi del payload non sono confermati, come ammette lo script stesso.
- Nessun test verifica che la mappa status → next_step in `pre-compact.sh` resti allineata a `state-machine.md`.
- `measure-session-tokens.sh` non viene chiamato da nessuno.

## Prossimi passi suggeriti

1. Correggere F1–F4 (`auto` e `resume`): sono i flussi autonomi e di recovery, dove un errore costa di più.
2. Allineare gli hook di stack (F6, F7) alla tabella comandi di ogni `ADAPTER.md`, oppure farli leggere da `config.md`.
3. Una passata di pulizia sul drift documentale (C1–C3, C9–C15) e la decisione su `clarified`.
4. Antigravity: valutare l'emulazione di `async` (F10) e correggere lo scope workspace (F9).
