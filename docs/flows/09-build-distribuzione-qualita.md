# 09 — Build, distribuzione e qualità

Questo documento copre come il sorgente `templates/devflow/` diventa i due plugin installabili in `dist/`, come si installano, come si rilasciano le versioni, e tutti gli script di qualità in `templates/devflow/scripts/` (con il risultato **attuale** delle validazioni).

---

## 1. Pipeline di build

### 1.1 `scripts/build-plugin.sh` (entry point)

1. Carica `scripts/builders/common.sh` e richiede `jq`.
2. Legge `templates/devflow/manifest.json` con campi **obbligatori** `name`, `description`, `version` (semver validato con regex), `author`, `license` (`jq -e`: chiave mancante → fail) e opzionali `repository`, `homepage`, `keywords`, `antigravity_support`. Li esporta come variabili d'ambiente.
3. Esegue `scripts/builders/build-claude.sh` → `dist/devflow/`.
4. Copia gli **script runtime** in `dist/devflow/scripts/`: `board.sh`, `metrics.sh`, `doctor.sh`, `devflow-state.sh`, `verify-stamp.sh`, `review-packet.sh`, `agy-statusline.sh` (il resto di `scripts/` è dev-only).
5. Controllo: ogni `${CLAUDE_PLUGIN_ROOT}/scripts/*.sh` o `@devflow/scripts/*.sh` citato da skill, agenti e reference in `dist/` deve esistere in `dist/devflow/scripts/`, altrimenti fail ("add them to RUNTIME_SH").
6. Se `antigravity_support == true` → `scripts/builders/build-antigravity.sh`.
7. Integrità del catalogo: conta SKILL.md, agenti, reference; fallisce se le skill sono meno di `SKILLS_MIN=45` (oggi: 62 skill, 7 agenti, 16 reference).

### 1.2 `scripts/builders/common.sh`

Solo helper importati via `source`: colori e funzioni `ok`, `warn`, `fail` (exit 1), `step`.

### 1.3 `scripts/builders/build-claude.sh` → `dist/devflow/`

| Passo | Dettaglio |
| --- | --- |
| Reset | `rm -rf dist/devflow` (build idempotente) |
| Copia directory | `skills`, `adapters`, `hooks`, `agents`, `references`, `templates` (quest'ultima oggi non esiste in `templates/devflow/`: il builder stampa "Directory non trovata (skip): templates/") |
| Copia file | `config.md`, `ETHOS.md`, `AGENTS.md`, `agent.yaml`, `README.md`, `LICENSE` (dalla root). **Esclusi**: `CONTRIBUTING.md`, `scripts/`, `manifest.json`, `evals/`, `assets/` |
| Pulizia | rimuove `hooks/tests/`, file `.devflow-*` (tranne `.devflow-instincts.shared.yaml`), `.DS_Store`, `*.tmp` |
| Path `@devflow/` | **solo** in `skills/*/SKILL.md` e `agents/*.md`: `@devflow/(references\|adapters\|skills\|agents\|scripts)/` → `${CLAUDE_PLUGIN_ROOT}/…`; subito dopo il frontmatter inserisce la nota `> **Plugin root:** ${CLAUDE_PLUGIN_ROOT} …` perché i file letti con Read (reference, adapter) restano letterali. `@devflow/config.md` non viene toccato (è un file del consumer). Fail se rimane un `@devflow/<dir>/` |
| Nomi slash | `name: devflow-<passo>` → `name: <passo>` (comando `/devflow:<passo>`); nei testi (estensioni md, sh, yaml, html, json) `/devflow.<passo>` → `/devflow:<passo>` solo per i passi che hanno una skill. Fail su residui |
| Tool domande | `AskUserQuestion / ask_question` → solo `AskUserQuestion`, tranne nelle righe etichettate `**Antigravity**` |
| Manifest | genera `dist/devflow/.claude-plugin/plugin.json` (`name`, `version`, `description`, `author.name`, `license`, + `repository`/`homepage`/`keywords` se presenti) |
| Marketplace | aggiorna `.claude-plugin/marketplace.json` alla root del repo: `source = ./dist/devflow`, `version`, `description` della voce `devflow` |

`hooks/hooks.json` viene copiato così com'è (formato Claude Code, comandi con `${CLAUDE_PLUGIN_ROOT}`).

### 1.4 `scripts/builders/build-antigravity.sh` → `dist/devflow-antigravity/`

Parte da `dist/devflow/` già costruito (fail se manca `skills/`).

| Passo | Dettaglio |
| --- | --- |
| Copia | `skills`, `adapters`, `hooks`, `agents`, `references`, `templates`, `scripts`, `config.md`, `ETHOS.md`, `agent.yaml`, `README.md`, `LICENSE` + `assets/` da `templates/devflow`. **`AGENTS.md` escluso** (agy carica regole solo da `rules/`); `hooks/hooks.json` rimosso |
| Manifest | `dist/devflow-antigravity/.antigravity-plugin/plugin.json` con `$schema` Antigravity, `displayName: DevFlow`, `suggestedPrompts`, `logo` (`assets/logo.svg`), keywords senza `claude-code` e con `antigravity` |
| Hook | traduce `hooks/hooks.json` nel `dist/devflow-antigravity/hooks.json` di root, formato `{"devflow": {"<Evento>": [...]}}`: mantiene solo `SessionStart`, `PreToolUse`, `PostToolUse`, `Stop` (esclusi PreCompact, Pre/PostModelSwitch, PostToolUseFailure); matcher tradotti (`Bash`→`run_command`, `Write`→`write_file`, `Edit/MultiEdit`→`edit_file`, `WebFetch`→`read_url_content`, `Agent/Task`→`invoke_subagent`); ogni comando prefissato da `DEVFLOW_HOST=antigravity DEVFLOW_EVENT=<evento>` e con path relativo alla root del plugin; aggiunge `PreInvocation` (`pre-invocation.sh`, `metrics-collect.sh prompt`) |
| Frontmatter skill | rimuove le chiavi solo-Claude `model effort allowed-tools disallowed-tools context agent background user-invocable` (skill core e di adapter); `disable-model-invocation` resta, con verifica che il conteggio coincida tra i due build |
| Frontmatter agenti | `tools` tradotti (Read/Grep/Glob→`read_file`, Bash→`run_command`, Write→`write_file`, Edit→`edit_file`, WebFetch/WebSearch→`search_web`, Agent/Task→`invoke_subagent`; tool ignoto → fail); `model` haiku→`flash_lite`, opus→`pro`, altro→`inherit`; aggiunge `subagent: true`, `mainAgent` (true per `code-reviewer`, `security-auditor`), e `commandExecutionPolicy: off` + `inheritMcp: false` se l'agente non ha Bash. Guardie: un agente con `disallowedTools: Write` non deve avere tool di scrittura; nessun nome tool legacy |
| Path | in `skills`, `references`, `agents`, `adapters` (esclusi i `templates/` per il consumer): `@devflow/<dir>/` e `${CLAUDE_PLUGIN_ROOT}` → `$HOME/.gemini/config/plugins/devflow`; rimossa la nota "Plugin root" |
| Nomi slash | `name:` = nome cartella (`devflow-<passo>`), `/devflow:<passo>` → `/devflow-<passo>` |
| Tool domande | `AskUserQuestion` → `ask_question` (tranne righe `**Claude Code**`) |
| Rules | `dist/devflow-antigravity/rules/devflow-orientation.md` = frontmatter `trigger: model_decision` + contenuto di `references/orientation.md` |
| Validazione | se `agy` è nel PATH: `agy plugin validate --strict` |

### 1.5 Diagramma

```mermaid
flowchart TD
    M["templates/devflow/manifest.json<br/>(name, version, author, license...)"] --> BP["scripts/build-plugin.sh"]
    BP --> BC["builders/build-claude.sh"]
    T["templates/devflow/<br/>skills, adapters, hooks, agents,<br/>references, templates, config.md,<br/>ETHOS.md, AGENTS.md, agent.yaml, README.md"] --> BC
    BC --> C1["Copia + rimozione hooks/tests e file runtime"]
    C1 --> C2["@devflow/DIR/ → CLAUDE_PLUGIN_ROOT<br/>(solo SKILL.md e agents) + nota Plugin root"]
    C2 --> C3["name: devflow-X → X<br/>/devflow.X → /devflow:X"]
    C3 --> C4["ask_question → AskUserQuestion"]
    C4 --> C5[".claude-plugin/plugin.json<br/>+ marketplace.json della root"]
    C5 --> D1[("dist/devflow/")]
    BP --> RS["Copia script runtime<br/>in dist/devflow/scripts"]
    RS --> D1
    RS --> CHK{"Script citati<br/>tutti presenti?"}
    CHK -- "no" --> F1["FAIL"]
    CHK -- "sì" --> AG{"antigravity_support?"}
    AG -- "true" --> BA["builders/build-antigravity.sh"]
    D1 --> BA
    BA --> A1["Copia senza AGENTS.md,<br/>+ assets/, - hooks/hooks.json"]
    A1 --> A2[".antigravity-plugin/plugin.json"]
    A2 --> A3["hooks.json di root<br/>(eventi filtrati, matcher tradotti, PreInvocation)"]
    A3 --> A4["Frontmatter: chiavi solo-Claude rimosse,<br/>tools/model agenti tradotti"]
    A4 --> A5["Path → HOME/.gemini/config/plugins/devflow"]
    A5 --> A6["/devflow:X → /devflow-X<br/>AskUserQuestion → ask_question"]
    A6 --> A7["rules/devflow-orientation.md"]
    A7 --> A8["agy plugin validate --strict<br/>(se agy installato)"]
    A8 --> D2[("dist/devflow-antigravity/")]
    AG -- "false" --> CAT
    D2 --> CAT["Catalog check: skill >= 45"]
```

### 1.6 Layout dell'output

| Elemento | `dist/devflow/` (Claude Code) | `dist/devflow-antigravity/` (agy) |
| --- | --- | --- |
| Manifest | `dist/devflow/.claude-plugin/plugin.json` | `dist/devflow-antigravity/.antigravity-plugin/plugin.json` |
| Hook | `hooks/hooks.json` (formato Claude) + script | `hooks.json` in root (formato agy) + script in `hooks/` |
| Orientamento | `AGENTS.md` | `dist/devflow-antigravity/rules/devflow-orientation.md` (niente `AGENTS.md`) |
| Comandi slash | `/devflow:<passo>` | `/devflow-<passo>` |
| Path del plugin | `${CLAUDE_PLUGIN_ROOT}` in SKILL.md/agenti; `@devflow/` letterale altrove + nota "Plugin root" | `$HOME/.gemini/config/plugins/devflow/...` assoluto ovunque (tranne template consumer) |
| `agent.yaml` | copiato | copiato |
| `scripts/` | 7 script runtime | stessi 7 |
| `assets/` | assente | presente (logo) |

### 1.7 `agent.yaml` e `manifest.json`

- `templates/devflow/manifest.json` — fonte di verità per nome/versione/descrizione/autore del build; non viene spedito in `dist/`.
- `templates/devflow/agent.yaml` (917 righe) — indice macchina di tutto il plugin: `pipeline.steps` (id, `command: /devflow.<step>`, skill, descrizione), `orchestrator`, `utility`, `agents`, `skills.core`, `skills.adapters` (per adapter: `path` di ADAPTER.md, `step_files`, skill con descrizione), `references`, `hooks` (evento, matcher, script, descrizione). Spedito in entrambi i `dist/`. Letto da: `run-evals.sh` (catalog drift) e da `hooks/lib/payload.sh` (`df_plugin_version` legge il `version:` top-level per la telemetria).

### 1.8 Verifica di sincronia `dist/` ↔ `templates/`

Eseguito in questa analisi (senza toccare il `dist/` del repo): copia del repo in una cartella scratch (esclusi `.git`, `docs/flows`, file `.devflow-*`), `bash scripts/build-plugin.sh` lì, poi `diff -rq` dei due `dist/`.

- Build scratch: exit 0, `agy plugin validate --strict` → "Validation passed", catalogo 62 skill / 7 agenti / 16 reference.
- `diff -rq dist/ <scratch>/dist/` → **nessuna differenza**; `.claude-plugin/marketplace.json` identico. **`dist/` è in sync con `templates/`.**
- Diff diretto `templates/devflow/<dir>` vs `dist/devflow/<dir>` (solo trasformazioni attese): skills 34 file diversi (SKILL.md riscritti + reference/asset che contengono `/devflow.<passo>`), adapters 4 (`AGENTS.template.md` dei 4 adapter: `/devflow.task` → `/devflow:task` e simili), agents 7, references 1 (`orientation.md`), hooks 3 (2 script con `/devflow.` + `hooks/tests` assente in dist). (`templates/` non esiste né nel sorgente né in dist.)

Lo stesso controllo gira in CI (`.github/workflows/build-verify.yml`, job `verify`): rebuild + `git status --porcelain -- dist/ .claude-plugin/` deve essere vuoto, poi `claude plugin validate dist/devflow` e `claude plugin validate .`.

---

## 2. Installazione: `scripts/install-plugin.sh`

```text
bash scripts/install-plugin.sh [antigravity|agy|gemini|claude|claudecode|all] [opzioni]
  -t/--target   -m/--mode link|copy (default link)   -s/--scope global|workspace
  -w/--workspace-dir   -b/--build   -v/--validate   -u/--uninstall   -n/--dry-run
```

- `ensure_build`: con `--build` o se `dist/devflow` manca → `scripts/build-plugin.sh`.
- `validate_plugin` (solo con `--validate`): `validate-skills.sh --strict` + `agy plugin validate` se disponibile.
- **Antigravity**: target globale `~/.gemini/config/plugins/devflow` (scope `workspace`: `<workspace>/.agents/plugins/devflow`). Rimuove il vecchio path legacy `~/.gemini/antigravity-cli/plugins/devflow`. Modalità `copy` globale con `agy` → `agy plugin install`; altrimenti symlink (`ln -sfn`) o `cp -R` di `dist/devflow-antigravity`, seguito da `agy plugin validate --strict`. Stampa lo snippet per la statusLine `agy-statusline.sh`.
- **Claude Code**: se esiste `~/.claude/plugins`, symlink o copia di `dist/devflow` in `~/.claude/plugins/devflow`; stampa le istruzioni marketplace (`/plugin marketplace add Gabriele-bil/dev_flow`, `/plugin install devflow@devflow`) o `claude --plugin-dir`.
- `all`: installa sugli host rilevati (`~/.gemini`/`agy`, `~/.claude`/`claude`); nessuno rilevato → Antigravity globale.
- `--uninstall`: rimuove le directory (e `agy plugin uninstall devflow` per scope globale).

---

## 3. Release e versioni

- **`release-please-config.json`**: pacchetto `.` di tipo `simple`, nome `devflow`, tag `devflow-v<x.y.z>`, changelog in `CHANGELOG.md`, plugin `sentence-case`. `extra-files` aggiornati a ogni release: `templates/devflow/manifest.json` (`$.version`), `templates/devflow/agent.yaml`, `dist/devflow/agent.yaml`, `dist/devflow-antigravity/agent.yaml`, `dist/devflow/.claude-plugin/plugin.json`, `dist/devflow-antigravity/.antigravity-plugin/plugin.json`, `.claude-plugin/marketplace.json` (`$.plugins[?(@.name == 'devflow')].version`).
- **`.release-please-manifest.json`**: `{".": "2.2.0"}`.
- **Workflow** `.github/workflows/release-please.yml`: su push in `main` calcola il bump dai Conventional Commits (`feat` → minor, `fix` → patch, `!`/`BREAKING CHANGE` → major) e apre/aggiorna la release PR; al merge crea tag + GitHub Release. Nessun rebuild post-release: gli `extra-files` aggiornano direttamente i manifest in `dist/`, e Build Verify controlla la sync sulla release PR.
- **`CHANGELOG.md`**: generato da release-please; ultima voce `2.2.0` (2026-11-10). Versione oggi coerente ovunque: `manifest.json`, i tre `agent.yaml`, i due `plugin.json` e `marketplace.json` = **2.2.0**.
- **`skills-lock.json`** (root): lockfile `version: 1` con una sola skill esterna, `clarity` (`source: addyosmani/clarity`, `sourceType: github`, `computedHash`), installata in `.agents/skills/clarity/`. Non fa parte del plugin né del build: nessuno script del repo lo genera o lo legge.

---

## 4. Script di qualità e supporto (`templates/devflow/scripts/`)

### 4.1 Validatori e test runner

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `validate-skills.sh [--strict] [--base REF]` | per ogni `SKILL.md` (core + adapter + common): frontmatter YAML valido con `name` kebab-case e `description`; sezioni obbligatorie (`## Purpose`, `## I/O Reference`, workflow, `## When NOT to Use` che per le skill di adapter deve nominare la decision matrix); `--strict`: riga `- **Ethos**` in Core Principles, niente `model:` nelle skill core, limite 100 righe per le skill di adapter, body sotto 24.000 byte (cap Antigravity), riferimenti `@devflow/` e `devflow.<verb>` esistenti, warning di stile (italiano, frasi stock, tabelle malformate, possibili segreti). `--base`: regressioni rispetto a un ref git (body ridotto a meno di 1/3, `$ARGUMENTS` perso, sezioni o riferimenti persi), anche per gli agenti modificati | CI (`build-verify.yml`), `install-plugin.sh --validate`, sviluppatore (CLAUDE.md, CONTRIBUTING), citato in `references/model-selection.md` |
| `validate-adapters.sh [--strict]` | contratto di `ADAPTER.schema.md`: file/cartelle, sezioni richieste, dead reference in `ADAPTER.md`, skill raggiungibili dalla decision matrix, riga `Verified against`, API vietate da `deprecated-apis.txt`, raggiungibilità delle skill `common`; `--strict`: `{{mcp-baseline}}`, soglia numerica, blocchi bash vuoti (warning). Dettagli in [08-adapter.md](08-adapter.md) | CI, `scripts/create-adapter.sh`, sviluppatore |
| `validate-doc-links.sh` | in `README.md`, `CONTRIBUTING.md`, `README.md`/`CONTRIBUTING.md`/`ETHOS.md`/`AGENTS.md` del plugin e tutti i `docs/**/*.md` (esclusi i due gap-analysis): link markdown, path in inline-code con estensione sh, md, json, yml, yaml (risolti contro: dir del doc, root repo, root plugin, `dist/devflow`; esclusi `devflow/...` del consumer) e menzioni `devflow.<verb>` che devono corrispondere a una skill | CI, sviluppatore |
| `run-evals.sh` | eval Tier 2 deterministiche, nessun token: (1) collisione tra descrizioni delle skill core (similarità ≥75% errore, ≥50% warning); (2) routing dei trigger da `evals/cases/*.json`; (3) catalog drift `agent.yaml` ↔ filesystem (skill, skill di adapter, agenti, reference; path esistenti; `command: /devflow.<step>` con skill corrispondente). Compatibile bash 3.2 | CI, sviluppatore (dopo modifiche a description/trigger) |
| `run-hook-tests.sh` | `bash -n` su tutti i `hooks/*.sh`, poi tutte le suite `hooks/tests/test-*.sh` (21), poi `test-learning-hooks.sh`, `test-metrics.sh`, `test-board.sh`, `test-devflow-state.sh`, `test-verify-stamp.sh`, `test-review-packet.sh` | CI, sviluppatore (dopo modifiche agli hook) |
| `test-board.sh` | `board.sh`: generazione HTML, idempotenza `--sync`, critical path del DAG, telemetria timing | `run-hook-tests.sh` |
| `test-devflow-state.sh` | `devflow-state.sh`: risoluzione feature, transizioni legali, marker File List, checkpoint, run marker | `run-hook-tests.sh` |
| `test-learning-hooks.sh` | hook del sistema di "instinct" learning | `run-hook-tests.sh` |
| `test-metrics.sh` | unit test di `metrics.sh` | `run-hook-tests.sh` |
| `test-review-packet.sh` | `review-packet.sh`: diff vs base con file non committati/nuovi, esclusione `devflow/`, estratti spec, cap del diff | `run-hook-tests.sh` |
| `test-verify-stamp.sh` | `verify-stamp.sh`: freschezza per tree, output di failure, parsing conteggio test, check/show | `run-hook-tests.sh` |
| `check-adapter-versions.sh` | confronto `Verified against` con npm/pub.dev (vedi [08-adapter.md](08-adapter.md)) | CI settimanale `adapter-freshness.yml` |

#### Formato di `evals/cases/<skill>.json`

```json
{
  "skill_name": "devflow-task",
  "trigger": {
    "positive": [ { "prompt": "I have an idea for a new feature, ...", "top_k": 3 } ],
    "negative": [ { "prompt": "What should I run next in the pipeline?", "owner": "devflow-status" } ]
  }
}
```

`positive[]`: la skill deve comparire nei primi `top_k` (default 3) per sovrapposizione lessicale (bag-of-words, stopword rimosse) con le descrizioni. `negative[]`: la skill `owner` deve stare sopra la skill in test. Le skill con `disable-model-invocation: true` sono saltate (raggiungibili solo con comando esplicito). Ci sono 23 file, uno per skill core; documentazione in `evals/README.md` (Tier 1 strutturale, Tier 2 trigger, Tier 3 comportamentale non implementato).

### 4.2 Script runtime (spediti in `dist/*/scripts/`)

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `devflow-state.sh` | stato della pipeline, identico sui due host | skill `task`, `plan`, `implement`, `beautify`, `test`, `ship`, `pr`, `run`, `auto`, `hotfix`, `resume`, `status`, `init`, `worktree`; agente `step-runner`; reference `state-machine`, `run-mode`, `orientation`, `status-schema` |
| `verify-stamp.sh` | esegue ogni verifica una volta per stato del codice: stamp keyed sull'hash del working tree (tracked + untracked, esclusi `devflow/` e `.devflow-*`). Sottocomandi `run <name> [--cwd] [--log] [--force] [--timeout] [--stall] -- cmd`, `check [name]`, `show [--relevant]`, `prune`, `tree`. Nomi: `format`, `lint`, `analyze`, `codegen`, `test`, `e2e`, `build`, con `:<scope>` e `@<app>`. Timeout di default 900 s per `e2e*`, 1800 s altrimenti | skill `implement`, `beautify`, `test`, `ship`, `pr`, `metrics`; agente `step-runner`; hook `stop-format-typecheck.sh` (check) e `pre-bash-stamp-guard.sh` (blocca verifiche lanciate senza wrapper) |
| `review-packet.sh` | un unico file `.devflow-review-packet.md` con file cambiati, diff (committato + non committato + nuovi, vs base), acceptance criteria, estratti del piano, stamp di verifica, regole di progetto; `--since TREE` per packet incrementali; diff oltre `--max-diff-kb` (default 80) tagliato; codice generato e lockfile solo elencati | `devflow-ship` (ogni fan-out di review, incluso Step 4b) |
| `agy-statusline.sh` | statusLine di Antigravity: legge il JSON su stdin, poi `.devflow-state.json`/`.devflow-run.json`, e stampa `devflow[:orchestratore]: <feature> (done/total) → /devflow-<next>` o `(ready)`/`(idle)` | configurazione utente in `~/.gemini/antigravity-cli/settings.json` (snippet stampato da `install-plugin.sh`) |
| `board.sh` | board di progetto read-only (HTML + `board-data.js/json`), `--sync`, `--json`, `--open` | skill `devflow-board`; hook `post-task-create.sh`, `post-edit-accumulate.sh`, `stop-metrics.sh` (`--sync --quiet`) |
| `metrics.sh` | dashboard di telemetria da `.devflow-metrics/` | skill `devflow-metrics` |
| `doctor.sh` | diagnostica ambiente, MCP, pipeline (`--json`, `--fix`, `--context`) | skill `devflow-doctor` |

#### Sottocomandi di `devflow-state.sh`

| Sottocomando | Effetto |
| --- | --- |
| `resolve [F]` | feature attiva `NNN_name` (exit 1 → chiedere all'utente) |
| `status [F]` | una riga: stati, prossimo step, avanzamento |
| `drift [F]` | file pianificati modificati in git dopo lo sha `**Verified at:**` |
| `check-shipped [F]` | il working tree coincide con `**Shipped tree:**` (exit 2 se cambiato) |
| `lint plan [F] [--adapter A]` | lint deterministico della struttura di `plan.md` (exit 2 su finding), incluso il test target per slice preso da `adapters/<adapter>/steps/test.md` |
| `report [F]` | righe di report per run/auto calcolate, non ricordate |
| `set plan\|task <status> [F] [--force]` | scrive `**Status:**` e aggiorna `.devflow-state.json`; rifiuta transizioni illegali |
| `mark-done <path>... [--feature F]` | voci File List `[pending]` → `[done]` |
| `checkpoint [F] [--step] [--slice] [--decision] [--constraint] [--error]` | append in `.checkpoint.json` |
| `sync [F]` | ricostruisce `.devflow-state.json` da `plan.md`/`task.md` |
| `base` | branch base (`origin/HEAD`, poi main/master/develop/next) |
| `branch <type>/<NNN>_<name>` | crea/switcha il branch della feature da `origin/<base>` |
| `run arm\|feature\|bump\|status\|disarm` | marker degli orchestratori `devflow.run`/`devflow.auto` (exit 3: cap del grader raggiunto) |
| `feedback [F] <note...>` | registra feedback utente sulla feature |

Exit code: 0 ok · 1 non trovato · 2 rifiutato · 3 cap raggiunto. `jq` opzionale.

### 4.3 Script solo sviluppatore

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `measure-session-tokens.sh` | aggrega token (input/output, cache read/write) e mix di tool call (explore = Read+Grep+Glob, bash, `mcp__*`) dai transcript JSONL di Claude Code; `--project <dir>` per tutti i transcript di un progetto. Serve come evidenza A/B per modifiche alle istruzioni | nessuno script, skill o hook: solo uso manuale (citato da `docs/tokless-gap-analysis.md`) |

### 4.4 Matrice CI

`.github/workflows/build-verify.yml` (PR e push su `main`):

- job `verify`: build + controllo sync di `dist/` + `claude plugin validate`;
- job `quality-gates` (con `CI=true`): `shellcheck -S warning` su tutti gli script, poi `validate-skills.sh --strict`, `validate-adapters.sh --strict`, `validate-doc-links.sh`, `run-evals.sh`, `run-hook-tests.sh`.

`adapter-freshness.yml`: `check-adapter-versions.sh` ogni lunedì. `release-please.yml`: release.

---

## 5. Risultato attuale delle validazioni

Eseguite il 2026-12-04 sul branch `next` (working tree pulito a parte `docs/flows/`).

| Comando | Esito | Righe chiave |
| --- | --- | --- |
| `bash templates/devflow/scripts/validate-skills.sh --strict` | **PASS** (exit 0) | `Results: 62 ok, 0 error(s), 0 warning(s)` (23 core + 35 di stack + 4 common) |
| `bash templates/devflow/scripts/validate-adapters.sh` | **PASS** (exit 0) | `✓ adapters/angular` · `flutter` · `nestjs` · `nextjs` · `✓ adapters/common (shared library: 4 skills)` · `Results: 4 ok, 0 error(s), 0 warning(s)` |
| `bash templates/devflow/scripts/validate-adapters.sh --strict` | **PASS** (exit 0) | stesso output, 0 warning |
| `bash templates/devflow/scripts/run-evals.sh` | **PASS** (exit 0) | `Loaded 23 core skill descriptions.`, nessuna collisione, 16 righe `SKIP` (skill con `disable-model-invocation: true`, o owner con quel flag), `Trigger top-k pass rate: 30/30 (100%)`, `OK: agent.yaml in sync with filesystem`, `Results: 0 error(s), 0 warning(s)` |
| `bash templates/devflow/scripts/validate-doc-links.sh` | **FAIL** (exit 1) al primo run | `checked 264 reference(s) across 8 file(s), 1 file(s) with dead references`: unico file in errore `docs/flows/01-panoramica.md`, con link verso `02-…`–`10-….md` non ancora scritti al momento del run. Tutti gli altri doc (`README.md`, plugin README/CONTRIBUTING/ETHOS/AGENTS, `docs/architecture.md`, `docs/comparison.md`) passano. Secondo run, dopo la scrittura di questo file e di [08-adapter.md](08-adapter.md): `checked 506 reference(s) across 16 file(s), 7 file(s) with dead references`. 08 e 09 passano; falliscono `01`–`07` di `docs/flows/` (scritti in parallelo, link o path non ancora risolti) |
| `run-hook-tests.sh`, `check-adapter-versions.sh` | non eseguiti | fuori dal perimetro di questa analisi (il secondo richiede rete) |
| Rebuild in copia scratch + `diff -rq dist/` | **IN SYNC** | nessuna differenza; `agy plugin validate --strict` → "Validation passed" |

> Nota: `validate-doc-links.sh` scansiona anche `docs/flows/`. Una volta presenti tutti i file `01`–`10`, l'esito dipende solo dai riferimenti scritti in questi documenti.

---

## Note e incongruenze rilevate

1. **Workspace scope Antigravity vs path assoluti.** `build-antigravity.sh` riscrive ogni path del plugin in `$HOME/.gemini/config/plugins/devflow/...`, ma `install-plugin.sh --scope workspace` installa in `<workspace>/.agents/plugins/devflow`. In quel caso skill e reference puntano a un percorso dove il plugin non c'è (a meno di un'installazione globale anche lì).
2. **Commento vs codice in `build-antigravity.sh`.** L'header dice `${CLAUDE_PLUGIN_ROOT}` → `~/.gemini/config/plugins/<name>`, ma il testo generato contiene `$HOME/...` letterale (variabile `AGY_STAGING="\$HOME/..."`): nei file markdown resta la stringa `$HOME`, che il modello deve espandere.
3. **Riscrittura parziale nel build Claude.** `@devflow/<dir>/` diventa `${CLAUDE_PLUGIN_ROOT}` solo in `skills/*/SKILL.md` e `agents/*.md`. Reference, file in `skills/*/references/`, adapter e step file restano con `@devflow/` e si appoggiano alla nota "Plugin root" (scelta documentata nel commento del builder, ma da tenere presente).
4. **`agy-statusline.sh` spedito anche in `dist/devflow/`.** È uno script solo-Antigravity, ma `build-plugin.sh` lo copia nel build Claude Code (da lì passa poi in quello agy).
5. **`--validate` di `install-plugin.sh`** esegue solo `validate-skills.sh --strict` (+ `agy plugin validate`), non i gate che invece girano in CI (`validate-adapters`, `run-evals`, `validate-doc-links`, hook test).
6. **`measure-session-tokens.sh`** non è chiamato da nulla nel repo (né skill, né hook, né CI): è uno strumento manuale, citato solo da `docs/tokless-gap-analysis.md`.
7. **`skills-lock.json`** riguarda solo la skill esterna `clarity` in `.agents/skills/`: nessuno script lo usa e non ha legami con il build del plugin, nonostante stia nella root accanto ai file di release.
8. **Header di `validate-skills.sh` e `validate-doc-links.sh`**: indicano come uso `bash scripts/validate-*.sh`, ma il percorso reale dalla root del repo è `templates/devflow/scripts/...` (lo stesso vale per i path citati in `evals/README.md`).
9. **Directory `templates/` fantasma.** Entrambi i builder prevedono di copiare una cartella `templates/` alla root del plugin che non esiste (i template stanno in `adapters/*/templates/` e `skills/devflow-setup/templates/`): il build Claude emette un warning di skip a ogni esecuzione.
10. **Baseline del catalogo.** `SKILLS_MIN=45` in `build-plugin.sh` è molto sotto il valore attuale (62), quindi rileva solo regressioni gravi.
11. **`validate-doc-links.sh` fallisce durante la stesura dei doc** finché non esistono tutti i file `docs/flows/` collegati da `01-panoramica.md`: lo script non esclude documentazione in bozza.
