---
covers:
  - scripts/**
  - templates/devflow/scripts/**
  - .github/workflows/**
  - templates/devflow/manifest.json
  - release-please-config.json
  - templates/devflow/evals/**
  - "!templates/devflow/scripts/test-*"
  - "!templates/devflow/evals/cases/**"
---
# 09 — Build, distribuzione e qualità

Questo documento copre come il sorgente `templates/devflow/` diventa i due plugin installabili in `dist/`, come si installano, come si rilasciano le versioni, e tutti gli script di qualità in `templates/devflow/scripts/` (con il risultato **attuale** delle validazioni).

---

## 1. Pipeline di build

### 1.1 `scripts/build-plugin.sh` (entry point)

1. Carica `scripts/builders/common.sh` e richiede `jq`.
2. Legge `templates/devflow/manifest.json` con campi **obbligatori** `name`, `description`, `version` (semver validato con regex), `author`, `license` (`jq -e`: chiave mancante → fail) e opzionali `repository`, `homepage`, `keywords`, `antigravity_support` `marketplace` (`displayName`, `category`, `tags`: metadati della sola voce di marketplace) e `userConfig` (opzioni del plugin per Claude Code, copiate in `plugin.json`; il build Antigravity non le riporta). Li esporta come variabili d'ambiente.
3. Esegue `scripts/builders/build-claude.sh` → `dist/devflow/`.
4. Copia gli **script runtime** elencati in `RUNTIME_SH` in `dist/devflow/scripts/`: `metrics.sh`, `devflow-state.sh`, `verify-stamp.sh`, `next-adr-number.sh`, `check-dag.sh`, `docs-index.sh`, `validate-mermaid.sh`, `pr-risk.sh`, `playbook.sh`, `docs-packet.sh`, `docs-drift.sh`, `test-brief.sh`, `vcs.sh`, `follow-ups.sh`, `mock-ledger.sh` (il resto di `scripts/` è dev-only). Gli script legati a una sola skill vivono in `skills/<skill>/scripts/` (es. `skills/devflow-board/scripts/board.sh`, `skills/devflow-doctor/scripts/doctor.sh`, `skills/devflow-ship/scripts/review-packet.sh`) e arrivano in `dist/` con la cartella `skills/`; poi riceve `chmod +x` ogni `.sh` di skill e adapter.
5. Controllo: ogni script citato come `${CLAUDE_PLUGIN_ROOT}/…` o `@devflow/…` in skill, agenti, reference e adapter di `dist/` (`scripts/*.sh`, `skills/<skill>/scripts/*.sh`, `adapters/<a>/scripts/*.sh`, `adapters/<a>/skills/<s>/scripts/*.sh`) deve esistere in `dist/devflow/`, altrimenti fail ("add them to RUNTIME_SH").
6. Se `antigravity_support == true` → `scripts/builders/build-antigravity.sh`.
7. Integrità del catalogo: conta SKILL.md, agenti, reference; fallisce se le skill sono meno di `SKILLS_MIN=63` (oggi: 63 skill = 24 core + 35 di stack + 4 common, 11 agenti, 20 reference `.md`).

### 1.2 `scripts/builders/common.sh`

Solo helper importati via `source`: colori e funzioni `ok`, `warn`, `fail` (exit 1), `step`.

### 1.3 `scripts/builders/build-claude.sh` → `dist/devflow/`

| Passo | Dettaglio |
| --- | --- |
| Reset | `rm -rf dist/devflow` (build idempotente) |
| Copia directory | `skills`, `adapters`, `hooks`, `agents`, `references`, `assets` |
| Copia file | `config.md`, `ETHOS.md`, `AGENTS.md`, `agent.yaml`, `README.md`, `LICENSE` (dalla root). **Esclusi**: `CONTRIBUTING.md`, `scripts/` (salvo gli script runtime copiati da `build-plugin.sh`), `manifest.json`, `evals/` |
| Pulizia | rimuove `hooks/tests/`, ogni `test-*.sh` sotto `skills/` e `adapters/`, file `.devflow-*` (tranne `.devflow-instincts.shared.yaml`), `.DS_Store`, `*.tmp` |
| Path `@devflow/` | **solo** in `skills/*/SKILL.md` e `agents/*.md`: `@devflow/(references\|adapters\|skills\|agents\|scripts\|assets)/` → `${CLAUDE_PLUGIN_ROOT}/…`; subito dopo il frontmatter inserisce la nota `> **Plugin root:** ${CLAUDE_PLUGIN_ROOT} …` perché i file letti con Read (reference, adapter) restano letterali. `@devflow/config.md` non viene toccato (è un file del consumer). Fail se rimane un `@devflow/<dir>/` |
| Nomi slash | `name: devflow-<passo>` → `name: <passo>` (comando `/devflow:<passo>`); nei testi (estensioni md, sh, yaml, html, json) `/devflow.<passo>` → `/devflow:<passo>` solo per i passi che hanno una skill. Fail su residui |
| Tool domande | `AskUserQuestion / ask_question` → solo `AskUserQuestion`, tranne nelle righe etichettate `**Antigravity**` |
| Manifest | genera `dist/devflow/.claude-plugin/plugin.json` (`name`, `version`, `description`, `author.name`, `license`, + `repository`/`homepage`/`keywords` se presenti) |
| Marketplace | aggiorna `.claude-plugin/marketplace.json` alla root del repo: `$schema` (schema dei marketplace di Claude Code) in testa; nella voce `devflow` `source = ./dist/devflow`, `version`, `description`, `author`, `homepage` e, da `manifest.json` → `marketplace`, `displayName`, `category`, `tags`. Il `name` della voce è lo slug di installazione e non cambia mai: per rinominare si usa la mappa `renames` (vecchio → nuovo) a livello di marketplace |

`hooks/hooks.json` viene copiato così com'è (formato Claude Code, comandi con `${CLAUDE_PLUGIN_ROOT}`).

La riscrittura di `@devflow/<dir>/` è volutamente limitata a `skills/*/SKILL.md` e `agents/*.md`, gli unici file in cui Claude Code sostituisce `${CLAUDE_PLUGIN_ROOT}`. Reference, file in `skills/*/references/`, adapter e step file vengono letti con Read e restano con `@devflow/`: li risolve il modello grazie alla nota "Plugin root" iniettata in testa a skill e agenti (scelta spiegata nel commento di `build-claude.sh`).

### 1.4 `scripts/builders/build-antigravity.sh` → `dist/devflow-antigravity/`

Parte da `dist/devflow/` già costruito (fail se manca `skills/`).

| Passo | Dettaglio |
| --- | --- |
| Copia | contenuto di `dist/devflow/` (incluso `scripts/`) più `scripts/agy-statusline.sh` e `assets/` da `templates/devflow`. **`AGENTS.md` escluso** (agy carica regole solo da `rules/`); `hooks/hooks.json` rimosso |
| Manifest | `dist/devflow-antigravity/.antigravity-plugin/plugin.json` con `$schema` Antigravity, `displayName: DevFlow`, `suggestedPrompts`, `logo` (`assets/logo.svg`), keywords senza `claude-code` e con `antigravity` |
| Hook | traduce `hooks/hooks.json` nel `dist/devflow-antigravity/hooks.json` di root, formato `{"devflow": {"<Evento>": [...]}}`: mantiene solo `SessionStart` (senza la voce `compact`), `PreToolUse`, `PostToolUse`, `Stop` (esclusi PreCompact, Pre/PostModelSwitch, PostToolUseFailure, UserPromptSubmit, SubagentStop, SessionEnd); matcher tradotti (`Bash`→`run_command`, `Write`→`write_file`, `Edit/MultiEdit`→`edit_file`, `Read`→`read_file`, `WebFetch`→`read_url_content`, `Agent/Task`→`invoke_subagent`); ogni comando prefissato da `DEVFLOW_HOST=antigravity DEVFLOW_EVENT=<evento>` e con path relativo alla root del plugin; gli handler `async: true` incapsulati in `hooks/lib/async-run.sh` (ADR 0025); non registrati gli hook inerti su agy (`post-bash-output-filter.sh`, `pre-fetch-cache.sh`, `post-fetch-cache.sh`, `post-turn-budget.sh`); aggiunge `PreInvocation` (`pre-invocation.sh`, `metrics-collect.sh prompt`). Dettagli in [07-hooks.md](07-hooks.md) |
| Frontmatter skill | rimuove le chiavi solo-Claude `model effort allowed-tools disallowed-tools context agent background user-invocable` (skill core e di adapter); `disable-model-invocation` resta, con verifica che il conteggio coincida tra i due build |
| Frontmatter agenti | `tools` tradotti (Read/Grep/Glob→`read_file`, Bash→`run_command`, Write→`write_file`, Edit→`edit_file`, WebFetch/WebSearch→`search_web`, Agent/Task→`invoke_subagent`; tool ignoto → fail); `model` haiku→`flash_lite`, opus→`pro`, altro→`inherit`; rimuove i campi solo Claude Code (`disallowedTools`, `effort`, `maxTurns`, `experimental`, `color`); aggiunge `subagent: true`, `mainAgent` (true per `code-reviewer`, `security-auditor`), e `commandExecutionPolicy: off` + `inheritMcp: false` se l'agente non ha Bash. Guardie: un agente con `disallowedTools: Write` non deve avere tool di scrittura; nessun nome tool legacy |
| Path | nei `.md` del plugin (esclusi i `templates/` e gli `assets/*.template.md` per il consumer): `@devflow/<references\|adapters\|skills\|agents\|scripts\|assets>/` e `${CLAUDE_PLUGIN_ROOT}` → token `${DEVFLOW_PLUGIN_ROOT}` (ADR 0026), risolto a runtime: `session-start.sh` inietta su agy la radice assoluta reale del plugin, quindi funziona sia con scope globale sia workspace |
| Nomi slash | `name:` = nome cartella (`devflow-<passo>`), `/devflow:<passo>` → `/devflow-<passo>` |
| Tool domande | `AskUserQuestion` → `ask_question` (tranne righe `**Claude Code**`) |
| Rules | `dist/devflow-antigravity/rules/devflow-orientation.md` = frontmatter `trigger: model_decision` + contenuto di `references/orientation.md` |
| Validazione | se `agy` è nel PATH: `agy plugin validate --strict` |

### 1.5 Diagramma

```mermaid
flowchart TD
    M["templates/devflow/manifest.json<br/>(name, version, author, license...)"] --> BP["scripts/build-plugin.sh"]
    BP --> BC["builders/build-claude.sh"]
    T["templates/devflow/<br/>skills, adapters, hooks, agents,<br/>references, assets, config.md,<br/>ETHOS.md, AGENTS.md, agent.yaml, README.md"] --> BC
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
    BA --> A1["Copia senza AGENTS.md,<br/>+ agy-statusline.sh, assets/, - hooks/hooks.json"]
    A1 --> A2[".antigravity-plugin/plugin.json"]
    A2 --> A3["hooks.json di root<br/>(eventi filtrati, matcher tradotti,<br/>async-run.sh, PreInvocation)"]
    A3 --> A4["Frontmatter: chiavi solo-Claude rimosse,<br/>tools/model agenti tradotti"]
    A4 --> A5["Path → token DEVFLOW_PLUGIN_ROOT<br/>risolto a runtime"]
    A5 --> A6["/devflow:X → /devflow-X<br/>AskUserQuestion → ask_question"]
    A6 --> A7["rules/devflow-orientation.md"]
    A7 --> A8["agy plugin validate --strict<br/>(se agy installato)"]
    A8 --> D2[("dist/devflow-antigravity/")]
    AG -- "false" --> CAT
    D2 --> CAT["Catalog check: skill >= 63"]
```

### 1.6 Layout dell'output

| Elemento | `dist/devflow/` (Claude Code) | `dist/devflow-antigravity/` (agy) |
| --- | --- | --- |
| Manifest | `dist/devflow/.claude-plugin/plugin.json` | `dist/devflow-antigravity/.antigravity-plugin/plugin.json` |
| Hook | `hooks/hooks.json` (formato Claude) + script | `hooks.json` in root (formato agy) + script in `hooks/` |
| Orientamento | `AGENTS.md` | `dist/devflow-antigravity/rules/devflow-orientation.md` (niente `AGENTS.md`) |
| Comandi slash | `/devflow:<passo>` | `/devflow-<passo>` |
| Path del plugin | `${CLAUDE_PLUGIN_ROOT}` in SKILL.md/agenti; `@devflow/` letterale altrove + nota "Plugin root" | token `${DEVFLOW_PLUGIN_ROOT}` ovunque (tranne template consumer), risolto da `session-start.sh` |
| `agent.yaml` | copiato | copiato |
| `scripts/` | 12 script runtime | stessi 12 + `agy-statusline.sh` |
| `assets/` | presente | presente (con logo) |

### 1.7 `agent.yaml` e `manifest.json`

- `templates/devflow/manifest.json` — fonte di verità per nome/versione/descrizione/autore del build; non viene spedito in `dist/`.
- `templates/devflow/agent.yaml` (~990 righe) — indice macchina di tutto il plugin: `pipeline.steps` (id, `command: /devflow.<step>`, skill, descrizione), `orchestrator`, `utility`, `agents`, `skills.core`, `skills.adapters` (per adapter: `path` di ADAPTER.md, `step_files`, skill con descrizione), `references`, `hooks` (evento, matcher, script, descrizione). Spedito in entrambi i `dist/`. Letto da: `run-evals.sh` (catalog drift) e da `hooks/lib/payload.sh` (`df_plugin_version` legge il `version:` top-level per la telemetria).

### 1.8 Verifica di sincronia `dist/` ↔ `templates/`

`dist/` è output di build committato, quindi deve coincidere con quello che `scripts/build-plugin.sh` produce dal sorgente. Per verificarlo in locale senza toccare il `dist/` del repo:

1. copiare il repo in una cartella scratch (esclusi `.git` e i file `.devflow-*`);
2. eseguire lì `bash scripts/build-plugin.sh` (con `agy` nel PATH gira anche `agy plugin validate --strict`);
3. confrontare con `diff -rq dist/ <scratch>/dist/` e `.claude-plugin/marketplace.json`.

Nessuna differenza = `dist/` in sync. Tra `templates/devflow/<dir>` e `dist/devflow/<dir>` restano solo le trasformazioni attese del build Claude (SKILL.md e agenti riscritti, `/devflow.<passo>` → `/devflow:<passo>` nei file di testo, test rimossi).

Lo stesso controllo gira in CI (`.github/workflows/build-verify.yml`, job `verify`): rebuild + `git status --porcelain -- dist/ .claude-plugin/` deve essere vuoto, poi `claude plugin validate dist/devflow` e `claude plugin validate .`.

---

## 2. Installazione: `scripts/install-plugin.sh`

```text
bash scripts/install-plugin.sh [antigravity|agy|gemini|claude|claudecode|all] [opzioni]
  -t/--target   -m/--mode link|copy (default link)   -s/--scope global|workspace
  -w/--workspace-dir   -b/--build   -v/--validate   -u/--uninstall   -n/--dry-run
```

- `ensure_build`: con `--build` o se `dist/devflow` manca → `scripts/build-plugin.sh`.
- `validate_plugin` (solo con `--validate`): gli stessi gate del job `quality-gates` della CI, in ordine `validate-skills.sh --strict`, `validate-adapters.sh --strict`, `validate-doc-links.sh`, `validate-doc-coverage.sh`, `docs-inventory.sh --check`, `validate-adrs.sh`, `validate-consumer-paths.sh`, `run-evals.sh`, `run-hook-tests.sh` (il primo che fallisce interrompe l'installazione), più `shellcheck -S warning` se installato e `agy plugin validate` se disponibile. Restano fuori solo il controllo di sync di `dist/`, `check-doc-impact.sh` (serve la base della PR) e il test del benchmark.
- **Antigravity**: target globale `~/.gemini/config/plugins/devflow` (scope `workspace`: `<workspace>/.agents/plugins/devflow`). Rimuove il vecchio path legacy `~/.gemini/antigravity-cli/plugins/devflow`. Modalità `copy` globale con `agy` → `agy plugin install`; altrimenti symlink (`ln -sfn`) o `cp -R` di `dist/devflow-antigravity`, seguito da `agy plugin validate --strict`. Stampa lo snippet per la statusLine `agy-statusline.sh`.
- **Claude Code**: se esiste `~/.claude/plugins`, symlink o copia di `dist/devflow` in `~/.claude/plugins/devflow`; stampa le istruzioni marketplace (`/plugin marketplace add Gabriele-bil/dev_flow`, `/plugin install devflow@devflow`) o `claude --plugin-dir`.
- `all`: installa sugli host rilevati (`~/.gemini`/`agy`, `~/.claude`/`claude`); nessuno rilevato → Antigravity globale.
- `--uninstall`: rimuove le directory (e `agy plugin uninstall devflow` per scope globale).

---

## 3. Release e versioni

- **`release-please-config.json`**: pacchetto `.` di tipo `simple`, nome `devflow`, tag `devflow-v<x.y.z>`, changelog in `CHANGELOG.md`, plugin `sentence-case`. `extra-files` aggiornati a ogni release: `templates/devflow/manifest.json` (`$.version`), `templates/devflow/agent.yaml`, `dist/devflow/agent.yaml`, `dist/devflow-antigravity/agent.yaml`, `dist/devflow/.claude-plugin/plugin.json`, `dist/devflow-antigravity/.antigravity-plugin/plugin.json`, `.claude-plugin/marketplace.json` (`$.plugins[?(@.name == 'devflow')].version`).
- **`.release-please-manifest.json`**: l'ultima versione **rilasciata** secondo release-please, non quella corrente: il valore viene aggiornato da release-please stessa quando la release PR viene mergiata su `main`, insieme al tag `devflow-v<x.y.z>`. Che resti indietro rispetto a `manifest.json` finché quella PR non è mergiata è il comportamento atteso; non va modificato a mano.
- **Workflow** `.github/workflows/release-please.yml`: su push in `main` calcola il bump dai Conventional Commits (`feat` → minor, `fix` → patch, `!`/`BREAKING CHANGE` → major) e apre/aggiorna la release PR; al merge crea tag + GitHub Release. Nessun rebuild post-release: gli `extra-files` aggiornano direttamente i manifest in `dist/`, e Build Verify controlla la sync sulla release PR.
- **`CHANGELOG.md`**: generato da release-please; ultima voce `3.2.0` (2026-12-06). Versione corrente: **3.2.0** in `templates/devflow/manifest.json`, nei tre `agent.yaml`, nei due `plugin.json` e in `.claude-plugin/marketplace.json`.
- **`skills-lock.json`** (root): lockfile `version: 1` con una sola skill esterna, `clarity` (`source: addyosmani/clarity`, `sourceType: github`, `computedHash`), installata in `.agents/skills/clarity/`. È uno strumento di chi sviluppa il repo, non un file di release: non fa parte del plugin né del build, e nessuno script del repo lo genera o lo legge.

---

## 4. Script di qualità e supporto (`templates/devflow/scripts/`)

### 4.1 Validatori e test runner

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `validate-skills.sh [--strict] [--base REF]` | per ogni `SKILL.md` (core + adapter + common): frontmatter YAML valido con `name` kebab-case e `description`; contratto dei connettori (una skill che nomina `~~tracker`/`~~vcs`/`~~chat`/`~~monitoring` deve avere le righe `**Standalone:**` e `**If ~~<categoria> connected:**`, ADR 0048); limiti della spec Agent Skills (`name` ≤ 64 caratteri e uguale alla cartella, `description` ≤ 1024 caratteri senza `<` e `>`, chiavi solo dalla spec più quelle Claude Code usate da DevFlow, così un refuso è un errore; testati da `test-validate-skills.sh`); sezioni obbligatorie (`## Purpose`, `## I/O Reference`, workflow, `## When NOT to Use` che per le skill di adapter deve nominare la decision matrix); `--strict`: riga `- **Ethos**` in Core Principles, niente `model:` nelle skill core, limite 100 righe per le skill di adapter, body sotto 24.000 byte (cap Antigravity); per le skill core warning oltre 14.000 byte ed errore oltre 20.000 (il body entra intero nel contesto principale a ogni invocazione, quindi i rami specifici vanno in `references/`), riferimenti `@devflow/` e `devflow.<verb>` esistenti, warning di stile (italiano, frasi stock, tabelle malformate, possibili segreti). `--base`: regressioni rispetto a un ref git (body ridotto a meno di 1/3, `$ARGUMENTS` perso, sezioni o riferimenti persi), anche per gli agenti modificati | CI (`build-verify.yml`), `install-plugin.sh --validate`, sviluppatore (CLAUDE.md, CONTRIBUTING), citato in `references/model-selection.md` |
| `validate-adapters.sh [--strict]` | contratto di `ADAPTER.schema.md`: file/cartelle (compresi `ARCHITECTURE.template.md` e, per gli adapter UI, `UI-GUIDELINES.template.md`), sezioni richieste (compresa `## Setup: config commands` con le 7 chiavi), dead reference in `ADAPTER.md`, skill raggiungibili dalla decision matrix, riga `Verified against`, API vietate da `deprecated-apis.txt`, raggiungibilità delle skill `common`; `--strict`: `{{mcp-baseline}}`, soglia numerica, blocchi bash vuoti (warning). Dettagli in [08-adapter.md](08-adapter.md) | CI, `scripts/create-adapter.sh`, sviluppatore |
| `validate-doc-links.sh` | in `README.md`, `CONTRIBUTING.md`, `README.md`/`CONTRIBUTING.md`/`ETHOS.md`/`AGENTS.md` del plugin e tutti i `docs/**/*.md` (esclusi i due gap-analysis): link markdown, path in inline-code con estensione sh, md, json, yml, yaml (risolti contro: dir del doc, root repo, root plugin, `dist/devflow`; esclusi `devflow/...` del consumer) e menzioni `devflow.<verb>` che devono corrispondere a una skill | CI, sviluppatore |
| `validate-doc-coverage.sh` | controllo inverso (sorgente → doc): ogni skill core in `README.md`, nel README del plugin e in un flusso; ogni agente in `README.md` e `06-agenti.md`; ogni hook di `hooks.json` (+ `pre-invocation.sh`) in `architecture.md`, README del plugin e `07-hooks.md`; ogni reference nei due README; ogni script condiviso (non `test-*`) in `README.md` e in questo file; ogni skill di adapter e script di repo in `README.md`. Rifiuta anche i conteggi di PASS o «Results: N passed» scritti nei documenti. Esclusioni volute nell'array `IGNORE` | CI, sviluppatore, `install-plugin.sh --validate` |
| `check-doc-impact.sh` | legge il frontmatter `covers:` dei `docs/**/*.md` (glob, `!glob` esclude) e segnala i documenti che coprono file cambiati ma non sono stati toccati. Senza `--base` confronta working tree e index con `HEAD`; `--strict` esce 1. Opt-out: `Docs-Impact: none` in un messaggio di commit del range | CI (solo PR, `--strict`), sviluppatore |
| `docs-inventory.sh` | rigenera i blocchi `<!-- generated:<nome> -->` … `<!-- /generated:<nome> -->` in `docs/**`, `README.md` e README del plugin: `inventory-counts` (in `01-panoramica.md`) e `hooks-table` (in `07-hooks.md`, da `hooks.json`). `--check` esce 1 se un blocco è vecchio | CI (`--check`), sviluppatore, `install-plugin.sh --validate` |
| `run-evals.sh` | eval Tier 2 deterministiche, nessun token: (1) collisione tra descrizioni delle skill core (similarità ≥75% errore, ≥50% warning); (2) routing dei trigger da `evals/cases/*.json`, con pass rate `train` e held-out (`"split": "holdout"`) riportati a parte e un warning se un prompt positivo contiene più del 60% delle parole della description; (3) catalog drift `agent.yaml` ↔ filesystem (skill, skill di adapter, agenti, reference; path esistenti; `command: /devflow.<step>` con skill corrispondente). Compatibile bash 3.2 | CI, sviluppatore (dopo modifiche a description/trigger) |
| `run-live-trigger-evals.sh [--plugin-dir DIR] [--runs 3] [--threshold 0.5] [--skill NAME] [--split train\|holdout\|all] [--budget-usd 0.10] [--json]` | eval Tier 2b sul modello reale: stessi casi di `evals/cases/*.json`, solo skill senza `disable-model-invocation`; ogni prompt N volte con `claude -p --plugin-dir dist/devflow --output-format stream-json`, trigger = prima azione del modello è un `Skill` che nomina la skill (stream interrotto lì, un turno per run); positivi ≥ soglia, negativi sotto; held-out riportati a parte; testata offline da `test-live-trigger-evals.sh` | sviluppatore dopo un cambio di description (non in CI: spende token) |
| `run-hook-tests.sh` | `bash -n` su tutti i `hooks/*.sh`, poi tutte le suite `hooks/tests/test-*.sh`, le suite di `scripts/` (`test-learning-hooks.sh`, `test-metrics.sh`, `test-devflow-state.sh`, `test-verify-stamp.sh`, `test-shared-scripts.sh`, `test-docs-index.sh`, `test-consumer-paths.sh`, `test-mermaid.sh`, `test-pr-risk.sh`, `test-playbook.sh`, `test-docs-packet.sh`, `test-docs-drift.sh`, `test-test-brief.sh`, `test-run-mode.sh`, `test-doc-tooling.sh`, `test-validate-skills.sh`, `test-validate-adrs.sh`, `test-live-trigger-evals.sh`, `test-follow-ups.sh`, `test-mock-ledger.sh`) e tutte le `skills/*/scripts/test-*.sh` (inclusa `test-v3-fixtures.sh`), `adapters/*/scripts/test-*.sh`, `adapters/*/skills/*/scripts/test-*.sh`. Dettagli in [07-hooks.md](07-hooks.md) | CI, sviluppatore |
| `validate-consumer-paths.sh [--root DIR]` | fallisce se in `templates/devflow/` (o `--root`) compaiono path consumer legacy v2 (`docs/product.md`, `constitution.md`, `REGISTRY.md`, `docs/adr`, docs/design.md, `CLAUDE.md`, `GEMINI.md`, .devflow/config.md) fuori dall'allowlist (ADR 0029; `references/risk-policy.default.json` è in allowlist perché `agent_instruction_paths` nomina i file di istruzione del progetto consumer) | CI (`build-verify.yml`), sviluppatore; testato a fixture da `test-consumer-paths.sh` |
| `inventory-consumer-paths.sh [--root DIR] [--tsv]` | inventario per occorrenza degli stessi path legacy: strumento di analisi, non fallisce | sviluppatore; `test-consumer-paths.sh` |
| `validate-mermaid.sh [--strict] [--require] [--no-mmdc] [--max-nodes N] <file.md...>` | validazione strutturale in bash dei blocchi Mermaid (sempre) + rendering `mmdc` se installato; exit 1 su errore, 64 su uso errato. È anche script runtime | skill `devflow-setup`, `init`, `discover`, `ship`; `doctor.sh` |
| `validate-adrs.sh` | ADR del plugin in `docs/adr/NNNN-*.md`: header, enum di stato, regola pending/Implementation, link supersede bidirezionali, path `Enforced-by`, sezioni solo del template e nel suo ordine (`## Alternatives tried`, opzionale, non può essere vuota), sincronia con `docs/adr/README.md`; `DEVFLOW_ADR_DIR` valida un'altra cartella (usato da `test-validate-adrs.sh`) | CI (`build-verify.yml`), sviluppatore, checklist del PR template |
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

`positive[]`: la skill deve comparire nei primi `top_k` (default 3) per sovrapposizione lessicale (bag-of-words, stopword rimosse) con le descrizioni. `negative[]`: la skill `owner` deve stare sopra la skill in test. Le skill con `disable-model-invocation: true` sono saltate (raggiungibili solo con comando esplicito). Ci sono 24 file, uno per skill core; documentazione in `evals/README.md` (Tier 1 strutturale, Tier 2 trigger, Tier 3 comportamentale non implementato).

### 4.2 Script runtime (spediti in `dist/*/scripts/`)

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `devflow-state.sh` | stato della pipeline, identico sui due host | skill `task`, `plan`, `implement`, `beautify`, `test`, `ship`, `pr`, `run`, `auto`, `hotfix`, `resume`, `status`, `init`, `worktree`; agente `step-runner`; reference `state-machine`, `run-mode`, `orientation`, `status-schema`; hook `stop-handoff-state.sh`, `pre-scope-guard.sh`, `pre-compact.sh`, `post-check-artifacts.sh` |
| `verify-stamp.sh` | esegue ogni verifica una volta per stato del codice: stamp keyed sull'hash del working tree (tracked + untracked, esclusi `devflow/` e `.devflow-*`). Sottocomandi `run <name> [--cwd] [--log] [--force] [--timeout] [--stall] -- cmd`, `check [name]`, `show [--relevant]`, `prune`, `tree`. Nomi: `format`, `lint`, `analyze`, `codegen`, `test`, `e2e`, `build`, con `:<scope>` e `@<app>`. Timeout di default 900 s per `e2e*`, 1800 s altrimenti | skill `implement`, `beautify`, `test`, `ship`, `pr`, `metrics`; agente `step-runner`; hook `stop-format-typecheck.sh` (check) e `pre-bash-stamp-guard.sh` (blocca verifiche lanciate senza wrapper) |
| `follow-ups.sh <add\|list\|promote\|close\|lint>` | registro `devflow/follow-ups.md` del lavoro rinviato ([ADR 0049](../adr/0049-follow-ups-registry.md)): `add` (`--from plan\|ship\|pr\|test\|manual`, What/Why/`--deferred impossible\|missing-dependency\|out-of-scope`; un titolo già aperto non si duplica), `list [--status] [--json]`, `promote FU-NNN --feature`, `close FU-NNN --reason`, `lint`; testato da `test-follow-ups.sh` | `devflow-plan`, `devflow-ship`, `devflow-pr`, `devflow-task`, `devflow-board` |
| `mock-ledger.sh <check\|residual>` | spec del mockup ↔ marker `MOCK(P-NN.AN)` nel codice ([ADR 0053](../adr/0053-ui-mockup-with-behaviour-spec.md)): `check <spec.md> [code-root…]` (root da `code_root:` nel frontmatter) fallisce su azione `fake` senza marker o senza blocco `### P-NN.AN`, marker senza riga, azione `real` con marker; `residual <code-root…> [--ids …]` elenca i marker rimasti, exit 1 se ce ne sono; ignora `*.md`, `node_modules`, `dist`, `build`; testato da `test-mock-ledger.sh` | `devflow-mockup`, `devflow-task` |
| `vcs.sh <host\|number\|labels\|automerge\|comment\|review-comment>` | primitive `~~vcs` condivise da `devflow-pr` (tramite `open-pr.sh`, che le inoltra) e `devflow-ship` (`--comment`): host GitHub/GitLab da `DEVFLOW_VCS`, `## Connectors` o remote `origin`; numero della PR/MR del branch; label; auto-merge nativo (`gh pr merge --auto` / `glab mr merge --auto-merge`); commento; commento inline sulla riga a HEAD (GitHub) o nota con permalink (GitLab) | `devflow-pr`, `devflow-ship` |
| `metrics.sh` | dashboard di telemetria da `.devflow-metrics/` (anche `--compare` tra versioni, usato da `benchmark-headless.sh`); per le review di ship anche precisione per reviewer, categorie scartate e finding proven/suspected (ADR 0044) | skill `devflow-metrics`, `devflow-board`, `devflow-ship` |
| `next-adr-number.sh [adr-dir] [title-slug]` | prossimo numero ADR `NNNN` (e path opzionale) | skill `devflow-init`, `devflow-discover` |
| `check-dag.sh` | valida il Dependency DAG di blueprint/roadmap: cicli, blocker, lane parallel-safe; stampa la profondità del critical path | skill `devflow-init`, `devflow-blueprint`; reference `dependency-dag.md` |
| `docs-index.sh [--check] [--root DIR] [TARGET_DIR]` | genera/verifica gli indici `README.md` ricorsivi sotto `devflow/` | skill `init`, `discover`, `docs`, `brainstorm`, `implement`, `setup`, `blueprint`; `doctor.sh`; hook `post-edit-accumulate.sh` |
| `validate-mermaid.sh` | vedi §4.1 | skill `setup`, `init`, `discover`, `ship`; `doctor.sh` |
| `pr-risk.sh` | scoring deterministico del rischio PR (0-100), classificazione, veto, telemetria `.devflow-metrics/risk.jsonl` (ADR 0037) | skill `devflow-pr` (Step 5b) |
| `playbook.sh` | operazioni deterministiche sul playbook anti-pattern `devflow/playbook.md` (ADR 0036), es. `query --paths … --step …` | skill `plan`, `implement`, `backprop`, `ship`, `learn`; `review-packet.sh`; hook `post-edit-instinct-context.sh` |
| `docs-packet.sh [FEATURE] [--delta] [--mode full\|quick] [--out] [--json]` | packet di contesto per l'agente `doc-keeper` + telemetria `docs.update` (ADR 0035) | skill `devflow-docs`, `devflow-implement` |
| `docs-drift.sh` | drift della documentazione consumer: link/path morti, comandi npm/pnpm/yarn/bun/make mancanti, env var, glob `Covers` stantii, `product.md` (ADR 0035) | skill `devflow-docs` |
| `test-brief.sh` | brief di test solo-specifica, ownership dei file di `test-author`, audit delle letture della barriera, telemetria di test (ADR 0034) | skill `devflow-test`, `devflow-hotfix` |

Script spediti solo nel build Antigravity:

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `agy-statusline.sh` | statusLine di Antigravity: legge il JSON su stdin, poi `.devflow-state.json`/`.devflow-run.json`, e stampa `devflow[:orchestratore]: <feature> (done/total) → /devflow-<next>` o `(ready)`/`(idle)` | configurazione utente in `~/.gemini/antigravity-cli/settings.json` (snippet stampato da `install-plugin.sh`) |

Script di skill (spediti dentro `skills/<skill>/scripts/`, non in `scripts/`), tra gli altri:

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `skills/devflow-board/scripts/board.sh` | board di progetto read-only (HTML + `board-data.js/json`), `--sync`, `--json`, `--open` | skill `devflow-board`; hook `post-task-create.sh`, `post-edit-accumulate.sh`, `stop-metrics.sh` (`--sync --quiet`) |
| `skills/devflow-doctor/scripts/doctor.sh` | diagnostica ambiente, MCP, pipeline (`--json`, `--fix`, `--context`) | skill `devflow-doctor` |
| `skills/devflow-ship/scripts/review-packet.sh` | un unico file `.devflow-review-packet.md` con file cambiati, diff (committato + non committato + nuovi, vs base), acceptance criteria, estratti del piano, stamp di verifica, regole di progetto lette dal merge-base (`git show`) con le modifiche del branch elencate a parte; `--since TREE` per packet incrementali; `--precheck` stampa solo la decisione dello Step 0b di ship (`stop` / `skip` / `light` / `review`) senza scrivere nulla; diff oltre `--max-diff-kb` (default 80) tagliato | `devflow-ship` (ogni fan-out di review) |

#### Sottocomandi di `devflow-state.sh`

| Sottocomando | Effetto |
| --- | --- |
| `check-layout` | verifica `**Layout version:** ≥ 3` in `devflow/config.md` (exit 2 se obsoleto) |
| `resolve [F]` | feature attiva `NNN_name` (exit 1 → chiedere all'utente) |
| `status [F]` | una riga: stati, prossimo step, avanzamento |
| `drift [F]` | file pianificati modificati in git dopo lo sha `**Verified at:**` |
| `check-shipped [F]` | il working tree coincide con `**Shipped tree:**` (exit 2 se cambiato) |
| `ac-check [F]` | gli acceptance criteria di `task.md` coincidono con `**AC fingerprint:**` registrato in `plan.md` a `plan ready` (exit 2 se cambiati; [ADR 0045](../adr/0045-acceptance-criteria-fingerprint-locked-at-plan-ready.md)); `set plan ready` lo registra, `set plan tested`/`shipped` rifiutano un cambio senza `--force`, `backprop` lo riscrive |
| `lint plan\|task [F] [--adapter A]` | lint deterministico della struttura di `plan.md`/`task.md` più controllo dei link ADR (exit 2 su finding); per il plan, test target per slice preso da `adapters/<adapter>/steps/test.md` |
| `waves [F] [--json]` | wave topologiche delle slice dalle dipendenze `(deps: …)` del piano |
| `report [F]` | righe di report per run/auto calcolate, non ricordate |
| `set plan\|task <status> [F] [--force]` | scrive `**Status:**` e aggiorna `.devflow-state.json`; rifiuta transizioni illegali |
| `mark-done <path>... [--feature F]` | voci File List `[pending]` → `[done]` |
| `checkpoint [F] [--step] [--slice] [--decision] [--constraint] [--error]` | append in `.checkpoint.json` |
| `sync [F]` | ricostruisce `.devflow-state.json` da `plan.md`/`task.md` |
| `base` | branch base (`origin/HEAD`, poi main/master/develop/next) |
| `branch <type>/<NNN>_<name>` | crea/switcha il branch della feature da `origin/<base>` |
| `run arm\|feature\|bump\|status\|disarm` | marker degli orchestratori `devflow.run`/`devflow.auto` (exit 3: cap del grader raggiunto) |
| `handoff write\|show\|refresh\|consume\|lint [F]` | `handoff.md` della feature (ADR 0031): scrittura con `--step/--next/--reason/--body`, lettura per sezione, rigenerazione del solo blocco `## State`, consumo (`--via resume\|step\|session-start`), lint |
| `red on [--test PATH]\|off\|status` | marca una run di test fail-first (RED): i fallimenti mentre `.devflow-red` è fresco (< 20 min) contano come `expected_fail_first` |
| `session-cfg <key> [default]` | legge una chiave di `## Sessions` in `devflow/config.md` |
| `parallel-cfg <key> [default]` | legge una chiave di `## Parallelism` in `devflow/config.md` |
| `config-cmd <key> [app]` | legge una chiave di `## Commands` in `devflow/config.md` (exit 1 se manca) |
| `review-log [F] --reviewers … --critical N --required N --optional N … [--by-reviewer "agente=segnalati/confermati,…"] [--discarded-categories "asse,…"] [--proven N] [--suspected N]` | telemetria di un round di review, con precisione per reviewer, categorie degli scarti e finding di correttezza dimostrati o no da un test (ADR 0044) |
| `slice-log [F] --event wave\|slice\|wave_fix …` | telemetria di wave e slice dell'implementazione parallela |
| `backprop [F] [--ac AC] [--gap CLASS]` | telemetria di un backprop |
| `gate [F] --gate task-review\|plan-review\|consistency --verdict …` | registra l'esito di un gate |
| `product-status [F] <planned\|in-progress\|implemented\|deprecated> [--notes]` | aggiorna la tabella managed di stato feature in `devflow/context/product.md` |
| `feedback [F] <note...>` | registra feedback utente sulla feature |

Exit code: 0 ok · 1 non trovato · 2 rifiutato · 3 cap raggiunto. `jq` opzionale.

### 4.3 Script solo sviluppatore (root del repo, `scripts/`)

| Script | Scopo | Chi lo chiama |
| --- | --- | --- |
| `scripts/create-adapter.sh <name>` | scaffolding di un nuovo adapter (vedi [08-adapter.md](08-adapter.md)) | sviluppatore |
| `scripts/benchmark-headless.sh` | harness riproducibile di benchmark della pipeline. `--dry-run` genera telemetria sintetica offline (0 token); `--runs N` iterazioni per task/versione; `--compare <v1> <v2>` (default `3.1.0 3.2.0`) confronta le versioni con `templates/devflow/scripts/metrics.sh --compare`; `--tasks <path>` (default `scripts/benchmarks/tasks.json`); `--out <dir>` per `.devflow-metrics/` e `comparison.json`; `--runner <cmd>` o `DEVFLOW_BENCHMARK_RUNNER` per run live con un agente headless (es. `claude -p`); `--json`. **A/B con gate di regressione:** `--compare-ref <ref> --runner '<cmd con {plugin_dir}>'` compila `dist/devflow` al ref in un git worktree temporaneo e lancia ogni task `--runs N` volte sulla build base e sulla `dist/devflow` corrente, ciascun run in un progetto fixture nuovo con `devflow/config.md` (gli hook agiscono solo lì, ADR 0043) e metriche separate per task; riporta token, costo e turni per run (media ± deviazione standard), turni per step e pass rate, e scrive `ab-comparison.json`; esce con 3 se i token medi salgono oltre `--max-regression` (default 15%) senza un pass rate più alto. `--update-baselines` sostituisce `baseline_tokens`/`baseline_cost_usd` di `tasks.json` con le medie misurate per task (`baseline_source: measured`). `--compare-dirs <base> <head>` applica statistiche e gate a due cartelle `.devflow-metrics` esistenti, offline | sviluppatore; ogni PR che cambia prompt di skill o agent riporta il confronto |
| `scripts/test-benchmark-headless.sh` | smoke test offline del benchmark (`--help`, `--dry-run`, `--compare`, gate di `--compare-dirs`, `--compare-ref` end-to-end con un runner stub), nessun token | CI (`build-verify.yml`), sviluppatore |
| `scripts/policy-scan.sh [--plugin-dir DIR] [--out FILE] [--model M] [--bare]` · `--verdict-file FILE` | self-scan del plugin compilato con la policy della directory Anthropic (`scripts/policy/prompt.md` e `schema.json`, copiati da `anthropics/claude-plugins-official`, Apache-2.0, attribuzione in `scripts/policy/README.md`): `claude -p` in sola lettura (Read/Grep/Glob) con `--json-schema`, verdetto in `.policy-scan.json`; exit 0 passa, 1 violazione di policy (`has_broad_scope_hooks`, `has_undisclosed_telemetry`, `description_matches_behavior`), 2 scan non eseguito. `--verdict-file` valuta un verdetto salvato senza chiamare il modello | CI (job `policy-scan`, non bloccante), sviluppatore prima di una submission |
| `scripts/eval-tier3.sh [--cases F] [--only ID] [--runs N] [--base-ref REF] [--compare-blind] [--out DIR] [--json]` | eval comportamentali Tier 3 (solo sviluppo, non distribuite): casi in `scripts/benchmarks/tier3-cases.json` su fixture in `scripts/benchmarks/fixtures/` — `review` (patch con bug seminato da trovare e patch pulita come controllo negativo, dispatch di `code-reviewer`) e `skill` (comando `/devflow:<step>`, artefatto confrontato con un golden in `scripts/benchmarks/golden/`); controlli deterministici (bug citato per file + parola chiave, finding Critical/Required contati), poi `scripts/benchmarks/grader.md` scrive `{text, passed, evidence}` per aspettativa e segnala quelle non discriminanti; `--base-ref` compila la build base in un worktree, `--compare-blind` aggiunge un A/B cieco (`scripts/benchmarks/comparator.md`); report `tier3-report.json` con pass rate media ± sd, bug trovati, falsi positivi bloccanti, token, costo e secondi per lato | sviluppatore; evidenza obbligatoria per le riscritture ampie di skill che producono artefatti (CONTRIBUTING) |
| `scripts/test-eval-tier3.sh` | test offline di `eval-tier3.sh` con un `claude` stub: patch e fixture, controlli deterministici, parsing del grader, baseline via worktree, mappatura dell'A/B cieco | CI (`build-verify.yml`), sviluppatore |
| `scripts/test-policy-scan.sh` | test offline di `policy-scan.sh`: gate del verdetto e estrazione dall'output di `claude -p` con uno stub, nessun token | CI (`build-verify.yml`), sviluppatore |

### 4.4 Matrice CI

`.github/workflows/build-verify.yml` (PR e push su `main`):

- job `verify`: build + controllo sync di `dist/` + `claude plugin validate`;
- job `quality-gates` (con `CI=true`): `shellcheck -S warning` su tutti gli script, poi `validate-skills.sh --strict`, `validate-adapters.sh --strict`, `validate-doc-links.sh`, `validate-doc-coverage.sh`, `docs-inventory.sh --check`, `check-doc-impact.sh --base origin/<base> --strict` (solo sulle PR; checkout con `fetch-depth: 0`), `validate-adrs.sh`, `validate-consumer-paths.sh`, `run-evals.sh`, `run-hook-tests.sh`, `scripts/test-benchmark-headless.sh` (offline, `--dry-run`) `scripts/test-policy-scan.sh` e `scripts/test-eval-tier3.sh` (offline);
- job `policy-scan` (`continue-on-error: true`, gira solo se il secret `ANTHROPIC_API_KEY` è configurato): `scripts/policy-scan.sh --plugin-dir dist/devflow --bare`, verdetto consultivo che non blocca la PR.

`adapter-freshness.yml`: `check-adapter-versions.sh` ogni lunedì. `release-please.yml`: release.

---

## 5. Come eseguire le validazioni

Dalla root del repo; ogni comando esce 0 se passa. I risultati cambiano a ogni modifica, quindi vanno rieseguiti, non letti da questo documento.

| Comando | Cosa controlla |
| --- | --- |
| `bash templates/devflow/scripts/validate-skills.sh --strict` | struttura di tutti gli `SKILL.md` (core, adapter, common) |
| `bash templates/devflow/scripts/validate-adapters.sh [--strict]` | contratto degli adapter |
| `bash templates/devflow/scripts/run-evals.sh` | collisioni tra descrizioni, routing dei trigger, catalog drift di `agent.yaml` |
| `bash templates/devflow/scripts/validate-doc-links.sh` | path e link citati in README/CONTRIBUTING/docs (doc → sorgente) |
| `bash templates/devflow/scripts/validate-doc-coverage.sh` | ogni componente (skill, agente, hook, reference, script) è nominato nei documenti di inventario; niente risultati di test scritti a mano (sorgente → doc) |
| `bash templates/devflow/scripts/check-doc-impact.sh [--base origin/main] [--strict]` | i documenti con `covers:` che coprono file modificati sono stati aggiornati |
| `bash templates/devflow/scripts/docs-inventory.sh [--check]` | rigenera (o verifica) i blocchi `<!-- generated:… -->`: `inventory-counts`, `hooks-table` |
| `bash templates/devflow/scripts/validate-adrs.sh` | ADR del plugin in `docs/adr/` |
| `bash templates/devflow/scripts/validate-consumer-paths.sh` | assenza di path consumer legacy v2 |
| `bash templates/devflow/scripts/validate-mermaid.sh <file.md...>` | blocchi Mermaid dei file indicati |
| `bash templates/devflow/scripts/run-hook-tests.sh` | sintassi e test comportamentali di hook e script |
| `bash templates/devflow/scripts/check-adapter-versions.sh [--strict]` | freschezza di `Verified against` (richiede rete) |
| `bash scripts/build-plugin.sh` + `git status --porcelain -- dist/ .claude-plugin/` | rebuild e sync di `dist/` (vedi §1.8) |
