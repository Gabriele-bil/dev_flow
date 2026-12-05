# 18 — Analisi: sottoagente che valuta il rischio della PR (score, tipologia, label, automerge)

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `skills/devflow-pr/SKILL.md`, `skills/devflow-ship/SKILL.md`, `skills/devflow-hotfix/SKILL.md`, `agents/code-reviewer.md`, `agents/security-auditor.md`, `agents/finding-validator.md`, `references/complexity-scoring.md`, `references/run-mode.md`, `scripts/review-packet.sh`, [12-analisi-metriche.md](12-analisi-metriche.md).

Obiettivo: dopo l'apertura di una PR, un agente le assegna uno **score di rischio** basato su regole, ne riconosce la **tipologia** (docs, test, UI, feature, config, dipendenze, migrazione…), rileva se tocca **moduli core**, e in base allo score mette una label:

| Label | Significato | Azione |
| --- | --- | --- |
| `risk:low` | Basso rischio | Candidata all'automerge |
| `risk:normal` | Rischio normale | Review veloce |
| `risk:high` | Alto rischio | Review attenta |

Relazioni: le PR solo-docs di [17](17-analisi-doc-keeper.md) sono il caso d'uso principale di `risk:low`; i segnali di qualità dei test di [19](19-analisi-test-author-e2e.md) (copertura e2e, test scritti da un agente separato) abbassano lo score.

## 0. Decisioni prese (2026-12-04)

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Chi calcola lo score | **Script deterministico** (`pr-risk.sh`). L'agente classifica e spiega, e può **alzare** la classe ma mai abbassarla |
| D2 | Dove stanno le regole | `devflow/risk-policy.json` nel consumer (letto con `jq`), default nel plugin, generato da `devflow.setup`; core = `core_paths` + `CODEOWNERS` |
| D3 | Chi fa il merge | **Mai DevFlow direttamente.** Con policy `automerge.mode: "native"` abilita l'auto-merge nativo di GitHub (`gh pr merge --auto`). Default `off` (solo label). Merge diretto bloccato dal destructive guard |
| D4 | Quando gira | **Solo nello Step 5b di `devflow-pr`**, subito dopo l'apertura della PR |
| D5 | Ricalcolo | **Escluso** per ora: niente comando `devflow.risk`, niente workflow CI. Lo score fotografa la PR all'apertura |
| D6 | Provider | Solo GitHub (`gh`). GitLab fuori roadmap |

Conseguenze sul resto del documento:

- §4.2 (`devflow.risk`) e §4.3 (CI) sono **fuori scope**; restano come idee per il futuro.
- Il rollout "shadow" (§6 fase 1) non può usare `devflow.risk --dry-run`: si fa con una nuova opzione di policy `labels: false` (Step 5b scrive solo il commento).
- **Calibrazione (deciso 2026-12-04):** il dato di rischio lo scrive `pr-risk.sh` in `.devflow-metrics/risk.jsonl`; gli esiti li calcola `metrics.sh` in una nuova sezione **Risk** di `devflow.metrics`. Nessun comando dedicato. Dettaglio in §5 e in [12](12-analisi-metriche.md) §4.2–4.3.
- **Rischio accettato (2026-12-04):** lo score viene calcolato una sola volta, all'apertura della PR. Con `automerge.mode: native` l'auto-merge resta attivo anche sui push successivi, che possono cambiare il rischio. Mitigazioni: `max_score` stretto e una guida di policy che dica esplicitamente che lo score non viene ricalcolato.

ADR da registrare: `0037-pr-risk-scoring.md` (include `risk.jsonl`, fuori perimetro ADR 0027). È una decisione di autonomia (DevFlow che influisce sul merge), quindi va anche nella tabella di `run-mode.md`.

---

## 1. Stato attuale

DevFlow oggi produce molte informazioni sul rischio, ma non le aggrega né le espone come segnale per chi deve fare la review:

| Informazione | Dove nasce | Dove finisce |
| --- | --- | --- |
| Complessità 0–20 e profilo `quick/standard/thorough` | `devflow.plan` Step 4d (`complexity-scoring.md`) | `plan.md` `**Complexity:**`; usato solo per dosare test e review |
| Profile floor (auth, pagamenti, sicurezza, migrazioni, input utente) | `complexity-scoring.md` | solo minimo `standard` |
| Finding di review (Critical / Required / Nit), discarded dal validator | `devflow.ship` | Ship Gate Report (in chat), eccezioni in `## Decision flags` |
| Decision flag, deviazioni, assunzioni | implement / run mode / task | body della PR (`## Autonomous Decisions & Discrepancies`) |
| "Irreversible after merge" (migrazioni, API pubbliche, dati) | `devflow-pr` Step 5 | body della PR, prosa libera |
| Verdetti di verifica (PASS / PARTIAL), coverage gaps | `devflow.test` Step 6b | `verification.md` |
| Hotfix (niente ship gate) | `devflow.hotfix` | nessun segnale esplicito in PR |

Lacune:

1. **Nessun segnale strutturato per il reviewer umano.** Tutto è prosa nel body: chi apre la lista delle PR non sa quali guardare per prime.
2. **Il profilo di complessità è calcolato prima del codice.** Misura la stima del plan, non il diff reale; una feature `quick` può finire per toccare un modulo core.
3. **Nessuna nozione di "modulo core".** Il profile floor usa categorie generiche (auth, pagamenti…), non i path critici di quel progetto.
4. **Nessuna valutazione per PR non DevFlow** (dipendenze aggiornate da bot, PR di colleghi senza pipeline).
5. **Nessun ciclo di apprendimento**: non si sa se le PR giudicate tranquille poi causano revert o hotfix.

---

## 2. Modello di score

### 2.1 Principio

Lo score deve essere **riproducibile e spiegabile**: stessa PR → stesso score, e ogni punto deve venire da una regola leggibile. Per questo lo calcola uno script (`pr-risk.sh`, bash + jq + git, in linea con i vincoli del plugin). L'agente aggiunge ciò che uno script non vede (es. "questo cambio di firma rompe chi chiama da un altro modulo"), ma il suo contributo può solo **alzare** la classe, con motivazione. Abbassare richiede una persona (label cambiata a mano, tracciata).

### 2.2 Tipologia della PR

Classificazione deterministica per glob sui file cambiati (globs dell'adapter + `risk-policy.json`). Una PR può avere più tipi; il **tipo primario** è quello col rischio base più alto.

| Tipo | Glob tipici (default, sovrascrivibili) | Rischio base |
| --- | --- | --- |
| `docs` | `*.md`, `docs/**`, `*.mdx` (se non eseguiti), commenti | 0 |
| `tests` | glob di test dell'adapter (`*.spec.ts`, `*_test.dart`, `test/**`, `e2e/**`, `.maestro/**`) | 5 |
| `ui` | `*.tsx`/`*.html`/`*.scss`, `lib/ui/**`, widget Flutter | 15 |
| `feature` | codice applicativo non classificato altrove | 20 |
| `config` | file di config app, `*.json`/`*.yaml` non di dipendenze | 25 |
| `ci` | `.github/**`, `.gitlab-ci.yml`, Dockerfile, IaC | 35 |
| `deps` | `package.json` (dipendenze), lockfile, `pubspec.yaml` | 30 (patch) / 45 (major) |
| `migration` | glob migrazioni dell'adapter (`migrations/**`, `prisma/migrations/**`) | 60 |
| `security` | auth, permessi, crypto, sessioni (glob in policy) | 60 |

### 2.3 Segnali e pesi

Score finale 0–100 = rischio base del tipo primario + somma dei segnali, con tetto a 100. Pesi di default nel plugin, modificabili in `risk-policy.json`.

| Gruppo | Segnale | Fonte | Punti (default) |
| --- | --- | --- | --- |
| Dimensione | righe cambiate (escluse test, docs, lockfile, codegen) | `git diff --numstat` | 0 (≤50) · 5 (≤200) · 15 (≤500) · 25 (>500) |
| | file cambiati | idem | 0 (≤5) · 5 (≤15) · 10 (>15) |
| Superficie | tocca **moduli core** (`core_paths`) | policy + CODEOWNERS | +25 |
| | cambia API pubblica / contratti esportati | diff di export, route, DTO; righe "Irreversible after merge" | +15 |
| | cancella o rinomina file non di test | `git diff --name-status` | +5 |
| | nuova dipendenza / major bump | diff dei manifest | +10 / +15 |
| Evidenza | rapporto righe di test / righe di codice < soglia | numstat | +10 |
| | `verification.md` con verdetti PARTIAL | `verification.md` | +5 per AC, max +15 |
| | AC con interazione utente senza e2e | `verification.md` (L4 N/A) | +10 |
| | `## Coverage gaps` non vuoto | `verification.md` | +5 |
| Processo | profilo `thorough` | `plan.md` | +10 |
| | decision flag aperti (run/auto) | `plan.md` | +3 ciascuno, max +15 |
| | Required accettati come eccezioni a ship | `plan.md` Decision flags | +10 ciascuno |
| | hotfix (nessun ship gate) | branch `fix/` + plan hotfix | +10 |
| | PR non creata da DevFlow (nessun `plan.md`) | assenza artefatti | +10 (meno evidenza) |
| Storico | file con molti fix recenti (churn) | `git log --since` sui path | +5 |
| | path già coinvolti in backprop / revert | `devflow/features/*/` + `git log --grep=revert` | +10 |

### 2.4 Veti (regole dure)

Indipendenti dallo score, applicati dopo:

| Condizione | Effetto |
| --- | --- |
| Tipo `migration` o `security` | almeno `risk:high` |
| Tocca `core_paths` | almeno `risk:normal` |
| Qualsiasi Critical confermato nella storia della feature (anche se poi risolto) | almeno `risk:normal` |
| PR `docs` + `tests` soltanto, nessun file in `core_paths`, CI verde | massimo `risk:low` anche con molte righe |
| Check CI rossi o mancanti | mai automerge (la label resta, l'automerge no) |
| Autore in `never_automerge_authors` o file in `never_automerge_paths` | mai automerge |

### 2.5 Soglie

| Score | Label |
| --- | --- |
| 0–20 | `risk:low` (+ `automerge-candidate` se nessun veto lo impedisce) |
| 21–50 | `risk:normal` |
| 51–100 | `risk:high` |

Le soglie stanno in policy. Partire conservativi: nelle prime settimane (§6) `risk:low` mette solo la label, l'automerge resta spento anche se configurato.

### 2.6 `risk-policy.json`

```json
{
  "version": 1,
  "thresholds": { "low": 20, "normal": 50 },
  "core_paths": ["src/core/**", "src/auth/**", "libs/shared/data-access/**"],
  "security_paths": ["src/auth/**", "**/*guard*", "**/*crypto*"],
  "use_codeowners": true,
  "types": { "migration": ["prisma/migrations/**"] },
  "weights": { "core_paths": 25, "public_api": 15 },
  "labels": { "low": "risk:low", "normal": "risk:normal", "high": "risk:high", "automerge": "automerge-candidate" },
  "automerge": {
    "mode": "off",
    "method": "squash",
    "max_score": 10,
    "allowed_types": ["docs", "tests"],
    "never_automerge_paths": [".github/**"],
    "never_automerge_authors": []
  }
}
```

`automerge.mode`: `off` (default, solo label) · `label` (aggiunge `automerge-candidate`, il merge lo fa un'automazione esterna del team) · `native` (DevFlow abilita l'auto-merge di GitHub). Anche in `native` lo score deve stare sotto `max_score` (più stretto della soglia `low`) e il tipo dentro `allowed_types`: l'automerge vero è un sottoinsieme di `risk:low`.

`core_paths` vuoto e `use_codeowners: true` → i path con owner in `CODEOWNERS` contano come core. Senza né l'uno né l'altro, `devflow.setup` propone i candidati (cartelle con più import entranti, guardando gli import con il code index se disponibile) e chiede conferma.

---

## 3. L'agente `pr-risk-assessor`

### 3.1 Perché serve oltre allo script

Lo script vede path e numeri. L'agente legge il diff e risponde a domande che richiedono giudizio:

- il cambio di firma rompe chiamanti in altri moduli? (blast radius, con il code index se disponibile);
- un file `ui` contiene in realtà logica di dominio o di permessi?
- la PR "docs" modifica snippet eseguiti, esempi di config o istruzioni di sicurezza?
- c'è un comportamento cambiato non coperto dagli AC (scope creep)?

### 3.2 Definizione

- `agents/pr-risk-assessor.md`, read-only come `code-reviewer` (stessi vincoli di tool).
- Modello: `sonnet`; `haiku` quando lo script ha già classificato la PR come `docs`/`tests` pura (basta confermare).
- Input: output JSON di `pr-risk.sh` + il packet di review già esistente (`review-packet.sh`; per PR non DevFlow, un packet ridotto senza AC).
- Output:

```text
RISK: low | normal | high · score: <script score> · adjusted: <none | +class: reason>
TYPE: primary=feature · also=tests,ui
CORE: yes — src/core/session.ts (core_paths)
WHY:
- +25 core_paths: src/core/session.ts
- +15 public API: `createSession()` signature changed (src/core/session.ts:42), 3 callers in apps/admin
- -  : tests/feature ratio 0.8
REVIEW FOCUS:
- src/core/session.ts:42-80 — callers in apps/admin not updated in this PR
AUTOMERGE: no — score above max_score
```

`REVIEW FOCUS` è il valore pratico per chi fa la review: dice dove guardare, coerente con la sezione "Review guide → Where judgment matters" che `devflow-pr` già scrive.

### 3.3 Regole per l'agente

- Può proporre di alzare la classe con una motivazione che cita `path:line`. Non può abbassarla.
- Non commenta lo stile né ripete finding di ship: valuta il rischio, non la qualità.
- Finding che sembrano bug veri → li elenca in `REVIEW FOCUS`, non blocca nulla (il gate è ship, non questo agente).

---

## 4. Integrazione

### 4.1 `devflow-pr` — nuovo Step 5b

Dopo `gh pr create`, prima dello Step 6:

1. `bash "@devflow/scripts/pr-risk.sh" --pr <n> --json > .devflow-risk.json`
2. dispatch `pr-risk-assessor` (contesto principale: `devflow-pr` gira sempre nel contesto dell'orchestratore o dell'utente, quindi può lanciare sottoagenti);
3. label: `gh label create` idempotente al primo uso (colori fissi: verde / giallo / rosso), poi `gh pr edit <n> --add-label …`; rimuove eventuali label di rischio precedenti;
4. commento sulla PR con la tabella `WHY` + `REVIEW FOCUS` (un commento, aggiornato in place ai ricalcoli: marker HTML `<!-- devflow-risk -->` per ritrovarlo);
5. automerge solo se `mode: native`, classe finale `low`, score ≤ `max_score`, tipo ammesso, nessun veto: `gh pr merge <n> --auto --<method>`. GitHub farà il merge solo quando check e review richieste saranno soddisfatti.
6. Report finale di `devflow-pr`: una riga `Risk: low (8/100) · automerge enabled | label only`.

### 4.2 Comando `devflow.risk [PR#]`

Skill `devflow-risk` per:

- ricalcolare dopo nuovi push (lo score dipende dal diff);
- valutare PR non create da DevFlow (bot di dipendenze, colleghi);
- `--dry-run`: stampa score e motivazioni senza toccare label né merge.

### 4.3 CI (opzionale)

Workflow di esempio `adapters/common/templates/pr-risk.yml`: a ogni `pull_request` esegue `pr-risk.sh` (solo la parte deterministica, nessun LLM, niente segreti di modelli in CI) e aggiorna la label. Così le label restano corrette anche dopo push fatti fuori da DevFlow. L'agente resta locale.

### 4.4 Run mode

| Action | `run` | `auto` |
| --- | --- | --- |
| Calcolo score + label + commento di rischio | — (non apre PR) | ✅ |
| Abilitare auto-merge nativo (policy `native`) | ❌ | ✅ solo con policy esplicita |
| Merge diretto (`gh pr merge` senza `--auto`) | ❌ | ❌ |

Va aggiornato anche `pre-bash-destructive-guard.sh`: oggi blocca force-push e simili; aggiungere il blocco di `gh pr merge` **senza** `--auto` quando lo lancia un agente, così il merge diretto non è possibile nemmeno per errore.

### 4.5 Hotfix

`devflow.hotfix` chiama `devflow-pr`, quindi passa dallo Step 5b. Con il +10 "nessun ship gate" e i veti, un hotfix su un modulo core non può essere `low`. Un hotfix urgente su path non core può esserlo: è voluto (la regressione è già coperta da un test visto fallire e poi passare).

---

## 5. Calibrazione e telemetria

Lo score vale solo se predice qualcosa. In linea con [12-analisi-metriche.md](12-analisi-metriche.md):

Dove si salva:

| Dato | File | Scritto da | Quando |
| --- | --- | --- | --- |
| Score della PR | `.devflow-metrics/risk.jsonl` | `pr-risk.sh`, deterministico (Step 5b), con l'eventuale `adjusted_by_agent` aggiunto dallo Step 5b dopo la risposta dell'agente | una riga per PR, all'apertura |
| Esiti | **nessun file**: calcolati a lettura | `metrics.sh` sezione **Risk** | quando si apre `devflow.metrics` |

Righe e campi:

| Evento | Campi |
| --- | --- |
| `risk.jsonl` | envelope v2 (ADR 0027) + `pr`, `feature`, `score`, `class`, `adjusted_by_agent`, `types`, `core`, `automerge`, `files` (path cambiati, per il join con gli esiti) |
| Esiti (derivati) | `reverted` (commit `Revert "…"` sul branch base che cita il merge della PR), `hotfix_within_14d` (feature `fix/` con file in comune, da `features.jsonl`), `backprop_linked` (evento `backprop` di [12](12-analisi-metriche.md) §4.2 sui file della PR); con `--with-gh`: `merged_after_h`, `review_rounds`, `label_changed_by_human` |

Perché così: gli esiti arrivano giorni o settimane dopo l'apertura, quindi un evento scritto al momento sarebbe sempre incompleto. Calcolarli a lettura da git, da `features.jsonl` e da `risk.jsonl` non richiede comandi da ricordare e funziona offline. `gh` serve solo per tempi di merge e label cambiate a mano, ed è opt-in (`--with-gh`), coerente con l'ADR 0027 (nessuna uscita automatica di dati: qui si leggono dati da GitHub, non se ne inviano).

KPI:

- tasso di "falsi bassi": PR `low` con revert / hotfix / backprop entro 14 giorni. **Deve tendere a zero**; se supera una soglia, abbassare `max_score` o spegnere l'automerge;
- tempo di merge per classe (verifica che `normal` sia davvero "review veloce");
- quante volte l'agente alza la classe e quante volte una persona la abbassa (se le persone abbassano spesso, i pesi sono troppo alti).

`devflow.metrics` ottiene una sezione "Risk" con questi numeri.

---

## 6. Rollout

1. **Shadow** — script + agente scrivono solo il commento e `.devflow-risk.json`, nessuna label. 2–4 settimane per confrontare con il giudizio dei reviewer.
2. **Label** — label attive, `automerge.mode: off`.
3. **Automerge su docs** — `mode: native`, `allowed_types: ["docs"]`, `max_score: 5`.
4. **Allargamento** — `tests`, poi eventualmente `ui` piccole fuori dai core path, solo se i falsi bassi restano a zero.

---

## 7. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Automerge di una PR dannosa classificata male | Default `off`; auto-merge solo nativo (branch protection e check restano); `max_score` più stretto di `low`; veti; rollout a fasi; KPI falsi bassi |
| Gaming (spezzare una modifica in PR piccole per restare `low`) | I core path e i veti non dipendono dalla dimensione; storico dei path |
| Score diverso tra locale e CI | Stesso script, stessa policy versionata nel repo; l'agente può solo alzare |
| Label proliferanti / conflitti con label del team | Nomi configurabili in policy; rimozione delle sole label di rischio di DevFlow |
| `gh` senza permessi di label/merge | Degrado: commento soltanto, riga di avviso nel report |
| Consumer non su GitHub | Fase successiva con `glab` (merge when pipeline succeeds), stessa policy |

---

## 8. Modifiche per file

| File | Modifica |
| --- | --- |
| `scripts/pr-risk.sh` (+ `scripts/test-pr-risk.sh`) | Calcolo deterministico: tipi, segnali, veti, JSON in uscita |
| `references/risk-policy.default.json` | Policy di default (pesi, soglie, glob per adapter) |
| `adapters/<stack>/ADAPTER.md` | Glob di test, UI e migrazioni per la classificazione |
| `agents/pr-risk-assessor.md` | Nuovo agente read-only |
| `skills/devflow-pr/SKILL.md` | Step 5b; riga Risk nel report |
| ~~`skills/devflow-risk/SKILL.md`~~ | Escluso (D4/D5): nessun comando dedicato |
| `skills/devflow-setup/SKILL.md` | Generazione di `devflow/risk-policy.json`, proposta dei core path |
| `references/run-mode.md` | Righe di autonomia |
| `hooks/pre-bash-destructive-guard.sh` (+ test) | Blocco di `gh pr merge` senza `--auto` |
| `scripts/pr-risk.sh` → `.devflow-metrics/risk.jsonl` | Una riga per PR (envelope v2) |
| `scripts/metrics.sh`, `skills/devflow-metrics/` (+ `telemetry-schema.md`) | Sezione Risk con esiti calcolati a lettura; flag `--with-gh` |

## 9. Roadmap

1. **Shadow**: `pr-risk.sh` + policy di default (`labels: false`) + `pr-risk-assessor` + Step 5b in `devflow-pr` (solo commento e `.devflow-metrics/risk.jsonl`) + test.
2. **Label**: attivazione delle label di rischio dopo 2–4 settimane di calibrazione in shadow.
3. **Automerge**: `automerge.mode: native` su `docs` dietro policy esplicita, guardia `gh pr merge` nel destructive guard, ADR 0037.
4. **Calibrazione ed estensione**: telemetria degli esiti e allargamento a `tests` / `ui` piccole se i falsi bassi restano a zero (esclusi CI e `glab` per D5/D6).
