# 12 — Analisi: migliorare il recupero delle metriche

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: [`flows/05-utility.md`](flows/05-utility.md) (sezione `devflow.metrics`), [`flows/07-hooks.md`](flows/07-hooks.md), e il codice: `scripts/metrics.sh` (805 righe), `hooks/stop-metrics.sh`, `hooks/metrics-collect.sh`, `hooks/observe.sh`, `hooks/lib/{emit,payload}.sh`, `scripts/devflow-state.sh`, `scripts/measure-session-tokens.sh`, `skills/devflow-metrics/references/telemetry-schema.md`.

Obiettivo: poter rispondere con numeri affidabili a cinque domande, per feature, per step e per versione del plugin.

## 0. Decisioni prese (2026-12-04)

Registrate in `dev_flow/docs/adr/0027-telemetry-schema-v2.md` (`Accepted`, da implementare).

| Punto | Decisione |
| --- | --- |
| Perimetro | Roadmap **P0 + P1** (sezione 7). Il P2 (`hooks.jsonl`, fetch-cache, latenza/errori MCP, banco di prova headless, `--export` verso la board) richiede un ADR successivo o un emendamento |
| Uscita dei dati | Solo `metrics.sh --export ndjson\|csv` su file locale, su richiesta dell'utente. Nessun invio automatico; OpenTelemetry nativo non adottato |
| Righe v1 esistenti | Lettura retro-compatibile (righe senza `schema` = v1), nessuna migrazione dei file |
| `pass_at_1_rate` | Rinominato in `tool_success_rate`, escludendo grep senza match e test fail-first attesi; `pass_at_1_rate` resta nel JSON come alias deprecato per una minor version |
| Attribuzione alla feature | Prima il branch git `feat/NNN_*` (vale per singolo worktree), poi `.devflow-state.json`; campo `feature_source` nella riga |
| `measure-session-tokens.sh` | Assorbito in `--compare` (colonne explore/semantic) e poi rimosso |

Nota: la sezione 4.4 (OpenTelemetry) resta solo informativa, perché la decisione è di non far uscire dati in automatico. L'`--export` è incluso nel perimetro P1 dell'ADR, anche se nella tabella della sezione 7 era indicato come P2.

| Dimensione | Domanda |
| --- | --- |
| **Velocità** | Quanto tempo passa da task a PR? Dove si ferma la pipeline? |
| **Consumo di token** | Quanto costa una feature, uno step, un subagent? Quanto è overhead del plugin? |
| **Tempo di esecuzione** | Quanto durano turni, tool, test/lint, subagent, hook? |
| **Qualità** | Il codice prodotto passa verifica e review al primo colpo? Quanti bug sfuggono? |
| **Interrogazioni** | Quante richieste fa l'agente (al modello, ai tool, agli MCP, al web) e quante volte deve chiedere all'umano? |

---

## 1. Cosa esiste già

La base è solida: telemetria locale, append-only, rotazione, privacy, copertura su due host. Mappa dei segnali per dimensione:

| Dimensione | Segnali disponibili | File | Calcolato da `metrics.sh`? |
| --- | --- | --- | --- |
| Velocità | `status_change` con `ts`, `from`, `to` a **ogni** `devflow-state.sh set`; `start` da `post-task-create.sh`; `complete` a `pr-opened`/`done` | `features.jsonl` | Solo funnel (started/completed/completion rate). **Lead time e tempo per stato non calcolati** |
| Token | `input/output/cache_creation/cache_read/thinking`, `api_calls`, `context_tokens`, `peak_context_tokens`, `estimated_cost_usd` per turno; stesso per subagent; contesto iniettato dagli hook | `turns`, `subagents`, `context` | Sì: costo per feature/step/modello, cache ratio, contesto, iniettato |
| Tempo | `duration_ms` per turno, per tool (pre→post), per subagent | `turns`, `tools`, `subagents`, `timings` | Sì: avg/p50/p90 per comando. `timings.jsonl` dichiarato ma non letto (C10) |
| Qualità | `is_error` per tool, `retry_loop`, letture duplicate, check fuori stamp, `.devflow-test-summary.json` (ultimo run); con `--retro`: grep su `verification.md`, `plan.md`, `.checkpoint.json` | `.devflow-observe.jsonl`, `.devflow-learnings.jsonl` | Parziale: `pass_at_1_rate` = successo delle **tool call**, non qualità del codice |
| Interrogazioni | prompt utente (lunghezza, slash command), `api_calls`, `tool_calls {name: n}`, `mcp_server`, `web_searches`, `skills`, run di subagent | `prompts`, `turns`, `tools`, `subagents` | Sì: mix tool, MCP per server, subagent per tipo |

Strumento orfano: `scripts/measure-session-tokens.sh` (A/B sui transcript di Claude Code, colonne `explore`/`semantic`) non è chiamato da nessuno e cita un documento (`docs/tokless-gap-analysis.md`) rimosso nel commit `93551bc`.

---

## 2. Lacune per dimensione

### 2.1 Velocità

| # | Lacuna | Evidenza | Impatto |
| --- | --- | --- | --- |
| V1 | Lead time feature e tempo per stato non calcolati, pur avendo i dati | `features.jsonl` ha `ts` per ogni transizione (`devflow-state.sh` ~riga 240) | Non si vede dove la pipeline si ferma (es. `tested → shipped` lungo = review lenta) |
| V2 | Nessuna separazione tra **tempo agente** e **tempo umano** | `turns.duration_ms` misura il turno; l'attesa tra un turno e il prompt successivo non è registrata | Lead time di 2 giorni può essere 40 minuti di agente: senza split la metrica non è azionabile |
| V3 | Nessun identificativo di run per `devflow.run`/`devflow.auto` | `.devflow-run.json` non propaga un `run_id` nelle righe | Impossibile misurare durata e costo di un run autonomo end-to-end |
| V4 | Attribuzione `command`/`feature` euristica | `stop-metrics.sh`: slash command → Skill → artefatto scritto → fallback `next_step`; `feature` letto da `.devflow-state.json` al momento | Con più sessioni, worktree paralleli o cambio feature a metà turno le righe finiscono sulla feature sbagliata |

### 2.2 Consumo di token

| # | Lacuna | Evidenza | Impatto |
| --- | --- | --- | --- |
| T1 | Nessun totale per feature che sommi turni **e** subagent in un'unica cifra con quota per step | `metrics.sh` §3 li mostra separati ("+ subagents $…") | Il costo dei fan-out di ship/run è sottostimato a colpo d'occhio |
| T2 | Nessuna normalizzazione | — | Confrontare feature di taglia diversa è inutile: servono token/AC, token/LOC, token/file pianificato |
| T3 | Tabella prezzi hardcoded senza versione | `hooks/lib/payload.sh` `df_estimate_cost`; C11 (lo schema dice che Gemini non ha prezzi, il codice li ha) | Costi storici ricalcolati con prezzi nuovi o vecchi senza saperlo |
| T4 | Overhead del plugin misurato solo per l'iniezione degli hook | `context.jsonl` | Manca la quota di token spesa a leggere SKILL.md/reference (costo fisso per step), utile per decidere cosa spostare in reference on-demand |
| T5 | Confronto tra versioni del plugin non supportato | `plugin_version` è nelle righe di `turns`, ma `metrics.sh` non ha `--compare` | Non si può dimostrare che una modifica a una skill riduce i token (lo scopo originario di `measure-session-tokens.sh`) |

### 2.3 Tempo di esecuzione

| # | Lacuna | Evidenza | Impatto |
| --- | --- | --- | --- |
| E1 | Durata di test/lint/build non registrata come tale | `verify-stamp.sh` non scrive metriche; nei `tools.jsonl` sono `Bash` generici | Non si sa quanto del tempo di `devflow.test` è suite vs ragionamento; il watchdog `--stall` non lascia traccia |
| E2 | Latenza degli hook stessi non misurata | nessuna riga per hook | Su Antigravity tutti gli hook sono sincroni (F10): serve il numero per decidere l'ADR 0025 |
| E3 | Rotazione di `.devflow-observe.jsonl` a 512 KiB senza `.1` letto in Quality | `observe.sh`; §7 di `metrics.sh` legge solo il file corrente | Le metriche di qualità coprono una finestra variabile e non dichiarata |

### 2.4 Qualità

| # | Lacuna | Evidenza | Impatto |
| --- | --- | --- | --- |
| Q1 | `pass_at_1_rate` misura tool call riuscite, non qualità | `metrics.sh` §7 | Nome fuorviante: un `grep` senza match conta come fallimento, un test rosso atteso (fail-first) pure |
| Q2 | Esiti della review di ship non registrati | sintesi di `devflow.ship` Step 3 scrive solo in chat/`plan.md` | Mancano Critical/Required per feature, rework target, quota di finding scartati da `finding-validator` |
| Q3 | Esiti di `task-reviewer` / `plan-reviewer` / consistency check non registrati | — | Non si sa se i gate a monte riducono i problemi a valle |
| Q4 | Verdetti di verifica letti solo con grep in `--retro` | regex `\| PASS \|$` su `verification.md` | Fragile a modifiche di formato; nessuno storico (il file viene riscritto) |
| Q5 | Bug sfuggiti non tracciati | `devflow.backprop` non emette evento | Manca il defect escape rate, la metrica di qualità più importante |
| Q6 | `.devflow-test-summary.json` contiene solo l'ultimo run | — | Nessun trend di pass rate o flakiness |
| Q7 | `--feature`/`--since` non filtrano la sezione Quality | C10 | Retro e dashboard per feature mischiano dati di altre feature |

### 2.5 Interrogazioni

| # | Lacuna | Evidenza | Impatto |
| --- | --- | --- | --- |
| I1 | Domande all'umano non distinte | `AskUserQuestion` / `ask_question` finiscono in `kind: other` | La metrica chiave dell'autonomia ("quante volte ha dovuto chiedere") non esiste |
| I2 | Cache WebFetch senza hit/miss | `pre-fetch-cache.sh`/`post-fetch-cache.sh` non scrivono metriche | Non si sa se la cache serve (e su agy non può mai andare a segno, F10) |
| I3 | MCP: conteggio per server ma non latenza/errori per server, né per tool MCP | `tools.jsonl` ha `mcp_server`, `duration_ms`, `is_error` ma `metrics.sh` aggrega solo `calls` | Un MCP lento o rotto non emerge; `devflow.doctor` controlla solo la configurazione (C12) |
| I4 | Rapporto esplorazione/azione non calcolato | dati presenti (`tool_calls` per nome) | Proxy diretto dell'efficacia dell'esplorazione index-first, oggi solo in `measure-session-tokens.sh` |
| I5 | Prompt di correzione non distinti dai comandi | `prompts.jsonl` registra solo slash command e lunghezza | Un prompt libero durante `implement` è spesso una correzione: contarli per step indica dove l'agente sbaglia |

### 2.6 Trasversali

- **Nessuna versione di schema** nelle righe: le note "righe scritte da 2.2.0 o precedenti" in `telemetry-schema.md` sono già il sintomo.
- **Copertura Antigravity ridotta**: niente prompt, compattazioni, session end, subagent (eventi non disponibili).
- **Solo locale**: nessuna aggregazione tra progetti o membri del team; nessun export.
- **Metriche emesse da istruzioni LLM** (es. `devflow-state.sh feedback` chiamato da `devflow.pr`) sono meno affidabili di quelle emesse da script: se l'agente salta lo step, il dato manca senza errore.

---

## 3. Modello di KPI proposto

Principio: ogni KPI ha **una formula, una fonte deterministica e una granularità**. Le fonti marcate *nuovo* sono descritte nella sezione 4.

| Dimensione | KPI | Formula | Fonte | Granularità |
| --- | --- | --- | --- | --- |
| Velocità | Lead time | `ts(complete) − ts(start)` | `features.jsonl` | feature |
| Velocità | Tempo per stato | differenza tra `status_change` consecutivi | `features.jsonl` | feature × stato |
| Velocità | Tempo agente | Σ `turns.duration_ms` + Σ `subagents.duration_ms` non sovrapposti | `turns`, `subagents` | feature, step |
| Velocità | Tempo di attesa umana | lead time − tempo agente | derivato | feature |
| Velocità | Durata run autonomo | `ts(disarm) − ts(arm)` per `run_id` | `runs.jsonl` *nuovo* | run |
| Token | Token totali / costo feature | Σ turni + Σ subagent, ripartito per step | `turns`, `subagents` | feature × step × modello |
| Token | Cache hit ratio | `cache_read / (input + cache_read + cache_creation)` | `turns` | step |
| Token | Overhead plugin | (token iniettati + token di lettura SKILL/reference) / token input | `context`, `tools` (read su `@devflow/`) | sessione, step |
| Token | Efficienza normalizzata | token / AC verificati; token / LOC netti | `turns` + `verifications` *nuovo* + `features` | feature |
| Esecuzione | Durata step p50/p90 | percentili di `turns.duration_ms` per step | `turns` | step, versione |
| Esecuzione | Tempo check | Σ durate di test/lint/build stampate | `checks.jsonl` *nuovo* | feature, tipo check |
| Esecuzione | Overhead hook | p50/p90 per hook | `hooks.jsonl` *nuovo, opt-in* | hook × host |
| Qualità | First-pass yield | % feature che arrivano a `tested` senza transizioni all'indietro | `features.jsonl` | progetto |
| Qualità | Verifica al primo colpo | % AC PASS alla prima esecuzione di test 6b | `verifications.jsonl` *nuovo* | feature |
| Qualità | Findings di ship | Critical, Required, scartati dal validator, iterazioni di bump | `reviews.jsonl` *nuovo* + `ship_bump` | feature |
| Qualità | Defect escape rate | backprop / feature `pr-opened` | `features.jsonl` evento `backprop` *nuovo* | progetto, periodo |
| Qualità | Test pass trend | pass/total per run di test | `checks.jsonl` *nuovo* | feature |
| Qualità | Tool success rate (ex pass@1) | come oggi, escludendo `grep` senza match e test fail-first attesi | `tools` | step |
| Interrogazioni | Chiamate al modello | Σ `api_calls` | `turns`, `subagents` | step |
| Interrogazioni | Interventi umani | prompt non-slash + `AskUserQuestion` | `prompts`, `tools` (`kind: ask`) | feature × step |
| Interrogazioni | Rapporto esplorazione | (Read + Grep + Glob + MCP di indice) / (Edit + Write) | `tools` | step |
| Interrogazioni | MCP per server | chiamate, errori %, p90 latenza | `tools` | server |
| Interrogazioni | Web | `web_searches`, WebFetch, hit rate cache | `turns`, `tools`, `fetch-cache` *nuovo* | sessione |

---

## 4. Modifiche proposte alla raccolta

### 4.1 Envelope comune (tutte le righe)

Aggiungere in `df_metric` (`hooks/lib/emit.sh`) e nelle righe di `devflow-state.sh`, una volta sola:

| Campo | Valore | Risolve |
| --- | --- | --- |
| `schema` | intero, parte da `2` | versioning, migrazioni in `metrics.sh` |
| `run_id` | da `.devflow-run.json` se armato | V3 |
| `plugin_version`, `host` | già presenti in alcune righe → ovunque | T5 |
| `feature_source` | `state` \| `artifact` \| `branch` | V4: dichiarare quanto è affidabile l'attribuzione; preferire il branch git (`feat/NNN_*`) quando disponibile, perché è per-worktree |
| `pricing_version` | data/hash della tabella usata | T3 |

### 4.2 Nuovi eventi, tutti emessi da script deterministici

Regola di design: **nessuna metrica nuova deve dipendere dal fatto che l'LLM si ricordi di chiamare qualcosa**. Si agganciano a script che le skill già eseguono obbligatoriamente.

| File | Emesso da | Quando | Campi principali | Risolve |
| --- | --- | --- | --- | --- |
| `checks.jsonl` | `scripts/verify-stamp.sh` | ogni check stampato | `check` (test/lint/analyze/build/e2e), `exit_code`, `duration_ms`, `stalled`, `passed`/`failed`/`skipped` se parsabili, `tree` | E1, Q6 |
| `verifications.jsonl` | `devflow-state.sh set plan tested` (legge `verification.md` già validato dal gate) | transizione a `tested` | `ac_total`, `pass`, `partial`, `fail`, `levels_run`, `attempt` | Q4, T2 |
| `reviews.jsonl` | nuovo `devflow-state.sh review-log` richiamato dove ship già chiama `run bump`/`set shipped` | sintesi di ship | `reviewers[]`, `critical`, `required`, `optional`, `discarded_by_validator`, `rework_target`, `iteration` | Q2 |
| `features.jsonl` evento `backprop` | `devflow-state.sh` (backprop usa già `--fix`) | avvio di backprop | `feature`, `ac_id` | Q5 |
| `features.jsonl` evento `gate` | `devflow-state.sh` su richiesta di task/plan review | esito dei reviewer a monte | `gate` (task-review/plan-review/consistency), `verdict`, `findings` | Q3 |
| `runs.jsonl` | `devflow-state.sh run arm`/`disarm`/`bump` | ciclo di vita del run | `run_id`, `mode` (run/auto), `result` (complete/human/stopped), `steps[]` | V3 |
| `fetch-cache.jsonl` | `pre-fetch-cache.sh` | ogni WebFetch | `hit`, `age_sec` | I2 |
| `hooks.jsonl` (opt-in, `DEVFLOW_HOOK_PROFILE=1`) | wrapper in `emit.sh` / prologo comune | ogni esecuzione di hook | `hook`, `event`, `duration_ms`, `sync` | E2 |
| `risk.jsonl` | `scripts/pr-risk.sh` (`devflow-pr` Step 5b, [18](18-analisi-pr-risk-scoring.md)) | apertura della PR | `pr`, `feature`, `score`, `class`, `adjusted_by_agent`, `types`, `core`, `automerge`, `files` | Q5 (calibrazione dello score di rischio) |

Su `tools.jsonl`: nuovo `kind: ask` per `AskUserQuestion`/`ask_question` (I1) e `kind: explore` distinto da `read` per Grep/Glob (I4), in `hooks/lib/payload.sh`.
Su `prompts.jsonl`: campo `during_command` (lo step attivo quando arriva un prompt libero) (I5).
Su `.devflow-observe.jsonl`: rotazione a `.1` letta anche dalla sezione Quality, oppure spostare i contatori di qualità su `tools.jsonl` che ha già la rotazione standard (E3).

### 4.3 Modifiche a `scripts/metrics.sh`

| Modifica | Dettaglio |
| --- | --- |
| Nuova sezione **Velocity** | lead time, tempo per stato (mediana per stato su tutte le feature), split agente/umano, run autonomi |
| Sezione **Quality** rifatta | outcome (verifiche, review, escape rate, test trend) separati da **Tool stability** (ex pass@1, rinominato) |
| Nuova sezione **Queries** | api_calls, interventi umani per step, rapporto esplorazione, MCP con errori e p90, web e cache |
| `--feature` applicato a tutte le sezioni | chiude C10/Q7; allineare la tabella I/O della SKILL (`timings`/`model-switch` vs `features`/`feedback`) |
| `--compare <v1> <v2>` | stessi KPI raggruppati per `plugin_version`, con delta %; assorbe `measure-session-tokens.sh` (che si può rimuovere o ridurre a import dei transcript) |
| `--export ndjson\|csv` | righe normalizzate (envelope v2) per analisi esterne o aggregazione di team, sempre opt-in e locale |
| `--retro` | usa `verifications`/`reviews`/`checks` invece di grep sui markdown; aggiunge lead time e interventi umani alle 6 dimensioni |
| Lettura retro-compatibile | righe senza `schema` trattate come v1; nessuna migrazione dei file esistenti |
| Nuova sezione **Risk** ([18](18-analisi-pr-risk-scoring.md) §5) | distribuzione delle classi, "falsi bassi" (PR `low` con revert / hotfix entro 14 giorni / backprop sui loro file), quante volte l'agente alza la classe. Esiti calcolati a lettura da git + `features.jsonl` + `risk.jsonl`; `--with-gh` (opt-in) aggiunge tempo di merge, giri di review e label cambiate a mano |

Ogni modifica a `metrics.sh` e agli hook richiede `run-hook-tests.sh` (esistono suite su `scripts/test-*`); per i nuovi eventi aggiungere fixture in `hooks/tests/` e aggiornare `telemetry-schema.md` + `validate-doc-links.sh`.

### 4.4 Fonte complementare: telemetria nativa dell'host

Claude Code offre un export OpenTelemetry nativo (metriche di token, costo, sessioni, decisioni sui tool), attivabile da variabili d'ambiente. Non sostituisce la telemetria DevFlow (non conosce feature, step, stato della pipeline), ma può servire come **verità di riferimento sui token e sui costi** per validare `df_estimate_cost`. Da verificare sulla versione di Claude Code in uso prima di dipenderne; in ogni caso resta coerente con l'ADR 0014 solo se l'export punta a un collector locale o scelto dal team.

---

## 5. Misurare il plugin, non solo i progetti

Le metriche raccolte nei progetti consumer sono rumorose (task diversi, persone diverse). Per valutare velocità, token e qualità **tra versioni del plugin** serve un banco di prova ripetibile:

1. **Progetto fixture** per adapter (es. un mini NestJS e un mini Angular) versionato nel repo, con 3–5 task standard di complessità quick/standard/thorough.
2. **Esecuzione headless** (`claude -p` con `devflow.auto` sul task) in una copia usa e getta, `DEVFLOW_METRICS_DIR` puntato a una cartella per run.
3. **Report** con `metrics.sh --compare` tra la versione su `main` e quella del branch: token per AC, lead time agente, first-pass yield, interventi richiesti, finding di ship.
4. Ripetere ogni task N volte (almeno 3) e riportare mediana e dispersione: la varianza tra run dello stesso task è alta e una singola esecuzione non prova nulla.

È il naturale Tier-3 dopo gli eval di routing di `run-evals.sh` (Tier-2): costa token reali, quindi va lanciato a mano o su release, non a ogni PR.

---

## 6. Rischi e vincoli

| Rischio | Mitigazione |
| --- | --- |
| Overhead degli hook (soprattutto Antigravity, tutto sincrono) | Nuovi eventi solo in script già eseguiti (`devflow-state.sh`, `verify-stamp.sh`); `hooks.jsonl` opt-in; misurare prima con E2 |
| Privacy | Mantenere la regola attuale: nessun testo di prompt, contenuto o output. `checks.jsonl` registra conteggi, non output dei test; `error_msg` resta troncato e sanitizzato |
| Crescita dei file | Stessa rotazione a 2 MiB; i nuovi file sono a bassa frequenza (una riga per check/transizione) |
| Metriche usate come obiettivo | Riportarle a coppie (token **e** first-pass yield; velocità **e** escape rate) per evitare di ottimizzarne una a scapito dell'altra |
| Attribuzione errata con worktree/sessioni parallele | `feature_source` + preferenza per il branch git; dichiarare nel report la quota di righe con attribuzione `state` |

---

## 7. Roadmap

| Priorità | Intervento | Sforzo | Dipendenze |
| --- | --- | --- | --- |
| **P0** | Sezione Velocity da `features.jsonl` esistente (lead time, tempo per stato) | basso — solo `metrics.sh` | nessuna |
| **P0** | `--feature` su tutte le sezioni + allineamento tabella I/O (C10) | basso | nessuna |
| **P0** | `kind: ask` e `kind: explore` in `payload.sh`; sezione Queries | basso | nessuna |
| **P0** | Rinominare `pass@1` in tool success rate ed escludere i falsi negativi | basso | nessuna |
| **P1** | Envelope v2 (`schema`, `run_id`, `feature_source`, `pricing_version`) | medio | ADR 0027 |
| **P1** | `checks.jsonl` da `verify-stamp.sh`, `verifications.jsonl` da `devflow-state.sh` | medio | envelope v2 |
| **P1** | `reviews.jsonl` + evento `backprop` (defect escape rate) | medio | modifica a ship/backprop (+ `validate-skills`, `run-evals` se cambiano le description) |
| **P1** | `--compare` per versione; assorbire `measure-session-tokens.sh` | medio | envelope v2 |
| **P2** | `hooks.jsonl` opt-in e misura overhead su Antigravity | medio | input per ADR 0025 |
| **P2** | `fetch-cache.jsonl`, MCP latenza/errori per server | basso | nessuna |
| **P2** | Banco di prova headless (sezione 5) | alto | P1 completato |
| **P2** | `--export` e board con timeline velocità | medio | envelope v2 |
| **P2** | `risk.jsonl` + sezione Risk (calibrazione dello score PR) | basso | `pr-risk.sh` ([18](18-analisi-pr-risk-scoring.md)); evento `backprop` (P1). Fuori dal perimetro P0+P1 dell'ADR 0027: va nell'ADR 0031 o in un emendamento della 0027 |

Il P0 si fa senza toccare hook né skill: solo `scripts/metrics.sh` e `hooks/lib/payload.sh`, con i test esistenti. Dà subito lead time, interventi umani ed esplorazione, cioè tre delle cinque domande iniziali.
