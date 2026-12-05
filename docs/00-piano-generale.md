# 00 — Piano generale: ordine di implementazione delle analisi 10–21

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: [flows/10-stato-attuale.md](flows/10-stato-attuale.md), le analisi 11–21 (sezioni §0 *Decisioni*, *Roadmap*, *Modifiche per file*) e `dev_flow/docs/adr/` (0000, 0020–0028: tutti `Accepted`, nessuno implementato).

Questo documento non ripete il contenuto delle analisi: stabilisce **in che ordine** portarle in DevFlow, perché, e quali conflitti tra le analisi vanno chiusi prima di iniziare.

---

## 1. Inventario

| Doc | Tema | Stato delle decisioni | ADR | Breaking |
| --- | --- | --- | --- | --- |
| [10](flows/10-stato-attuale.md) | Bug F1–F15, incongruenze C1–C20 | — (diagnosi) | coperte da 0020–0026, 0028 | No |
| [11](11-analisi-adr.md) | ADR del plugin + ADR consumer (livello B) | Chiuse | 0000, 0020–0026, 0028 scritti; 0001–0019 retroattivi da scrivere | No |
| [12](12-analisi-metriche.md) | Metriche, telemetria v2 | Chiuse (P0+P1) | 0027 scritto | No |
| [13](13-analisi-architettura-design-docs.md) | Layout `devflow/` con indici, `ARCHITECTURE.md`, `DESIGN.md` | Chiuse (D1–D19) | 2 ADR da scrivere | **Sì → 3.0.0** |
| [14](14-analisi-naming-e-struttura-skill.md) | Nomi al gerundio, `references/ scripts/ assets/`, terza persona | **Aperte (D1–D6)** | da scrivere (rinomina) | **Sì (parte A core) → 3.0.0** |
| [15](15-analisi-references-scripts-assets-per-skill.md) | Dettaglio per skill della parte B/C di 14 | **Aperte (E1–E4)** | — | No |
| [16](16-analisi-orchestratore-implementazione-parallela.md) | Orchestratore di slice in parallelo | Chiuse | da scrivere | No |
| [17](17-analisi-doc-keeper.md) | `doc-keeper` + `devflow.docs` | Chiuse | da scrivere | No |
| [18](18-analisi-pr-risk-scoring.md) | Score di rischio della PR, label, automerge | Chiuse | da scrivere | No |
| [19](19-analisi-test-author-e2e.md) | `test-author` separato + smoke e2e | Chiuse | 2 da scrivere | No |
| [20](20-analisi-playbook-anti-pattern.md) | `devflow/playbook.md` | Chiuse (D10 già fatto in `903a4a3`) | da scrivere | No |
| [21](21-analisi-handoff-sessioni.md) | Handoff tra sessioni | Chiuse | da scrivere; emenda 0023 | No |

---

## 2. Dipendenze

```mermaid
flowchart TD
    A10["10 + ADR 0020–0026, 0028<br/>fix funzionali"]
    M0["12 P0<br/>metrics.sh"]
    M1["12 P1 / ADR 0027<br/>envelope v2"]
    LOCK["16 fase 1<br/>lock, waves, lint"]
    C15["15 PR1 / 14-C<br/>terza persona"]
    B15["15 PR2–4 / 14-B<br/>spostamenti + script"]
    L13["13 fasi 1–4<br/>layout 3.0"]
    A14["14-A<br/>gerundio"]
    H21["21<br/>handoff"]
    O16["16 fasi 2–3<br/>orchestratore"]
    E19["19 fase 1<br/>smoke e2e"]
    T19["19 fase 2<br/>test-author"]
    P20["20<br/>playbook"]
    D17["17<br/>doc-keeper"]
    R18["18<br/>risk score"]

    A10 -->|"0021, 0022: dispatch in run/auto"| O16
    A10 -->|"0023 emendato"| H21
    A10 -->|"0028 ADR consumer"| D17
    M0 --> M1
    M1 -->|risk.jsonl| R18
    M1 -->|eventi| P20
    M1 -->|eventi| H21
    LOCK --> O16
    C15 --> B15
    B15 -->|"i file si spostano una volta sola"| A14
    A14 --> L13
    L13 -->|"path nuovi, setup riscritto"| P20
    L13 -->|"path nuovi, indici"| D17
    L13 -->|"setup genera risk-policy.json"| R18
    O16 -->|"nodo dopo l'ultima wave"| D17
    O16 -->|"brief per slice"| P20
    E19 -->|"segnale AC senza e2e"| R18
    E19 --> T19
```

Dipendenze dure (senza queste il lavoro va rifatto):

1. **0021/0022 → 16, 19, 17, 20, 21 in run mode.** Tutte riscrivono `run-mode.md` → *Step dispatch*. Prima va stabilizzato il modello "orchestratore che lancia agenti tra due step-runner" (0022), poi ci si appendono gli altri.
2. **0023 ↔ 21.** 21 emenda 0023 (handoff non cancellato, resume non obbligatorio). Implementarli separatamente vuol dire riscrivere `devflow-resume` due volte: vanno fatti insieme.
3. **12 P1 (envelope v2) → telemetria di 18, 20, 21, 16.** `risk.jsonl` e gli eventi di playbook/handoff nascono già in v2.
4. **14-B/15 → 14-A.** 15 lo dice esplicitamente: la rinomina va dopo gli spostamenti, così i file si muovono una volta.
5. **13 fase 2 → 17, 20, 18.** 17 lavora su `docs/product.md` (diventa `devflow/context/product.md`) e sugli indici; 20 e 18 aggiungono file in `devflow/` e passi a `setup`, che 13 riscrive per la migrazione.
6. **16 (interattivo) → 17 fase 2 e 20 fase 4.** Il doc-keeper è il nodo finale del grafo; il playbook inietta voci nei brief delle slice.

Dipendenze morbide (conviene, non è obbligatorio): 19 fase 1 prima di 18 (il segnale "AC utente senza e2e" vale +10); 11 fase 1 (ADR 0001–0004, 0010) prima del 3.0.0, perché il refactor tocca proprio quelle fondamenta.

---

## 3. Cose da chiudere prima di iniziare (fase 0)

| # | Problema | Dove | Proposta |
| --- | --- | --- | --- |
| P1 | **Numerazione ADR in conflitto**: 14 e 16 prenotano entrambi 0029; 13 chiede due ADR senza numero; 19 dà due nomi diversi alla 0033 | 13 §6, 14 §2.6, 16 §0, 19 §0 | Riassegnare nell'ordine di questo piano (tabella §6) |
| P2 | **Decisioni aperte di 14 (D1–D6) e 15 (E1–E4)** | 14 §0, 15 §0 | Decidere prima della fase 2; senza D6 non parte nemmeno la PR della terza persona |
| P3 | **Chi aggiorna `ARCHITECTURE.md`**: 13 D12 dice `ship` (prima dello stamp), 17 D1 dice doc-keeper a fine implement | 13 §3.2, 17 §2 | Proprietario unico. Raccomandazione: `ship` resta proprietario (è già escluso dall'hash per D19); nella doc map di 17 `ARCHITECTURE.md` ha `Mode: propose` |
| P4 | **Roadmap non allineate alle decisioni**: 18 §9 cita ancora `devflow.risk --dry-run`, CI e `glab` (esclusi da D5/D6; lo shadow si fa con `labels: false`); 17 §8 cita il template GitHub Actions (escluso da D5); 19 §8 cita FAIL da `standard`, ripetizione 3× e la fase 3 (tutti decaduti) | 17, 18, 19 | Fa fede la §0 di ogni doc; correggere le roadmap per non indurre in errore chi implementa |
| P5 | `risk.jsonl` è fuori dal perimetro dell'ADR 0027 | 12 §7 | Va nell'ADR di 18, non in un emendamento della 0027 |
| P6 | **Sezioni nuove in `devflow/config.md`**: `## Commands` (0024), `Layout version` (13), `## Parallelism` (16), `## Docs` (17), `## Sessions` (21), più `devflow/risk-policy.json` (18) e `devflow/playbook.md` (20) | vari | Regola comune: ogni sezione è facoltativa, chiave mancante = default (come già deciso per 0024). Solo `Layout version` richiede migrazione; le altre si aggiungono con `setup` senza bump di layout |
| P7 | `devflow/playbook.md` deve rispettare il contratto degli indici di 13 (frontmatter `summary`/`read_when`/`updated`, riga in `devflow/README.md`) | 13 §2.2, 20 §2.2 | Aggiornare il template di 20 quando lo si scrive |

Fase 0 produce solo documenti nel repo del plugin:

- correzioni P1–P7 nei doc di analisi;
- ADR `Accepted` (con `## Implementation`, come 0020–0028) per tutte le decisioni già chiuse: 13 (×2), 16, 17, 18, 19 (×2), 20, 21. 14 solo dopo P2;
- `scripts/validate-adrs.sh` (da ADR 0000), così ogni ADR successivo è validato.

---

## 4. Il piano

### Fase 1 — Stabilizzazione 2.x (non breaking)

Obiettivo: chiudere i bug di [10](flows/10-stato-attuale.md) e mettere le fondamenta che servono a tutto il resto. Release minor 2.3.x.

| Ordine | Lavoro | Chiude | Note |
| --- | --- | --- | --- |
| 1.1 | ADR 0020 (`clarified` read-only) | C2 | Banale, solo `devflow-state.sh` + reference |
| 1.2 | ADR 0021 + 0022 (`devflow.auto`: commit/push, reviewer lanciati dall'orchestratore) | F1, F2 | Priorità massima secondo 10; stabilizza *Step dispatch* prima che 16–21 lo tocchino |
| 1.3 | ADR 0023 **insieme a 21 fase 1** (schema esteso di `handoff.md`, `devflow-state.sh handoff *`, `consume` al posto di `rm`) | F3, F4 | Resume si riscrive una volta sola; scrivere direttamente la versione emendata dall'ADR di 21 |
| 1.4 | ADR 0024 (comandi di stack da `config.md`) | F6, F7, F15 | Introduce `## Commands`: primo uso della regola P6 |
| 1.5 | 16 fase 1 (lock in `devflow-state.sh`, `waves`, lint di disgiunzione) | parte di F13 | Invisibile al consumer; il lock serve anche a handoff e metriche |
| 1.6 | 12 P0 (Velocity, `--feature` ovunque, `kind: ask/explore`, `tool_success_rate`) | C10 | Solo `metrics.sh` + `payload.sh` |
| 1.7 | 12 P1 = ADR 0027 (envelope v2, `checks`/`verifications`/`reviews`/`backprop`, `--compare`, `--export`) | — | Prerequisito di 18, 20, 21 |
| 1.8 | ADR 0028 (ciclo di vita degli ADR consumer) | — | Prima di 17 (il doc-keeper propone ADR secondo questo contratto) |
| 1.9 | Pulizia drift residuo di 10 (C1, C3–C9, C11–C20, F5, F8, F11–F14) | — | Una o più PR piccole; F5 prima di 21 fase 2 (`pre-compact.sh`) |
| ∥ | ADR 0025 + 0026 (Antigravity) | F9, F10 | Binario parallelo: tocca solo builder e launcher |
| ∥ | 11: ADR retroattivi fase 1 (0001–0004, 0010) | — | Binario documentale parallelo; da finire prima della fase 3 |

### Fase 2 — Ristrutturazione delle skill (non breaking)

Obiettivo: dare a ogni skill la struttura `references/ scripts/ assets/` **prima** che le funzionalità di 16–21 aggiungano file nuove alle skill, così nessun file si sposta due volte. Richiede P2.

| Ordine | Lavoro | Note |
| --- | --- | --- |
| 2.1 | 15 PR1 = 14 parte C (description in terza persona + controllo nel validator) | Da sola: `run-evals.sh` deve misurare solo il cambio di description |
| 2.2 | 15 PR2 (template → `assets/`, reference con un solo utente nella skill, fine delle letture tra skill) | |
| 2.3 | 15 PR3 (script esistenti nelle skill: `board.sh`, `doctor.sh`, `review-packet.sh`, `status-json.sh`) | `run-hook-tests.sh` per l'hook di `board.sh` |
| 2.4 | 15 PR4 (script operativi nuovi: `instincts.sh`, `worktree.sh`, `open-pr.sh`, `managed-blocks.sh`) | `managed-blocks.sh` servirà a 13, 17 e 20 |
| 2.5 | Giro manuale di `devflow.run` su un progetto di prova | Rischio 3 di 15: il modello smette di leggere ciò che è stato spostato |
| ∥ | 15 PR5 (script `check-*.sh` delle core) | Binario continuo: `check-plan.sh` va esteso quando 16 e 19 cambiano il plan template |
| ∥ | 15 PR6 (adapter, una PR per stack) | Binario continuo, anche durante le fasi 3–4 |

### Fase 3 — Release 3.0.0 (breaking, una sola migrazione)

Obiettivo: tutte le modifiche che rompono il consumer escono insieme, così `setup` migra una volta e `Layout version` cambia una volta (13 D18). Si sviluppa su `next` in sequenza, si rilascia su `main` solo a fase completa.

| Ordine | Lavoro | Note |
| --- | --- | --- |
| 3.1 | 13 fase 1 (`project-layout.md`, `docs-index.sh`, `validate-consumer-paths.sh`, regola index-first) | Invisibile al consumer |
| 3.2 | 14-A adapter (rinomina delle skill degli adapter) | Non sono comandi slash: non breaking, ma conviene farla qui |
| 3.3 | 14-A core (gerundio, mappa passo → skill in `manifest.json`, alias in `metrics.sh`/`board.sh`, check in `doctor`) | Se P2 decide di non rinominare, si salta |
| 3.4 | 13 fase 2 (audit dei path D15, cambio path, `Layout version`, migrazione in `setup`, check in `doctor`) | L'audit gira dopo 3.3, così l'inventario dei path è definitivo |
| 3.5 | 13 fase 3 (`ARCHITECTURE.md`, aggiornamento in `ship` prima dello stamp, esclusione dall'hash) | Applica P3 |
| 3.6 | 13 fase 4 (`DESIGN.md`/`PRODUCT.md`, primo task: prova di impeccable in monorepo, D17) | Se D17 fallisce si riapre D2 di 13 e la release aspetta |
| 3.7 | README, CHANGELOG di migrazione, aggiornamento di `flows/01` | |

### Fase 4 — Funzionalità della pipeline (3.x, non breaking)

Obiettivo: le nuove capacità, ognuna con la sua sezione di config facoltativa (P6). Prima in **interattivo**, poi tutte insieme in **run mode** (4.7), perché toccano tutte la stessa tabella di dispatch.

| Ordine | Lavoro | Perché qui |
| --- | --- | --- |
| 4.1 | 17 fase 1 (`devflow-state.sh product-status` da implement e pr) | Deterministico, costo minimo, chiude la lacuna più costosa di 17; usa già il path nuovo di `product.md` |
| 4.2 | 18 fase 1 shadow (`pr-risk.sh` + policy di default + Step 5b in `devflow-pr` con `labels: false` + `risk.jsonl`) | Parte presto perché lo shadow richiede 2–4 settimane di calendario; il resto del piano avanza nel frattempo |
| 4.3 | 19 fase 1 (tag AC `[e2e]/[api]/[unit]`, `## Test plan`, smoke e2e per profilo, contratto di testabilità) | Cambia task e plan template prima dell'orchestratore; dà a 18 il segnale "AC senza e2e" |
| 4.4 | 21 fasi 2–3 (handoff a ogni confine di step, consiglio `/clear`, `## Sessions`, `session-start.sh` con step diretto, pausa in chat, fallback nello Stop hook) | Tocca entrata/uscita di tutte le skill della pipeline: meglio prima che 16, 19 e 20 aggiungano altri passi |
| 4.5 | 16 fase 2 (`slice-implementer` + Step 4 orchestrato in implement interattivo) | Misurare su 3–5 feature reali prima di andare avanti |
| 4.6a | 20 fasi 1–3 (template, `playbook.sh`, `learn playbook`, fonti automatiche da ship/backprop/ladder, regola Required nel `code-reviewer`) | Dopo 3.0 (setup riscritto) e dopo 21 (ship/pr già toccati) |
| 4.6b | 17 fase 2 (doc map `## Docs` + doc-keeper come Step 7c di implement) | Dopo 16 fase 2: è il nodo dopo l'ultima wave |
| 4.6c | 19 fase 2 (`test-author` in `devflow.test`, arbitrato, divieto di modifica nel fix loop) | Dopo 19 fase 1 |
| 4.7 | **Run mode, in un solo blocco coordinato**: 16 fase 3 (implement nel contesto dell'orchestratore), 17 fase 3, test-author in dispatch, 20 `candidate` in run/auto, 21 fase 4 (campo `Handoff:` negli step-runner, salvagente) | Una sola riscrittura di `run-mode.md` → *Step dispatch* e di `model-selection.md`, sopra 0021/0022 già stabili |
| 4.8 | 18 fasi 2–3 (label attive, poi automerge nativo su `docs` dietro policy, guardia `gh pr merge` nel destructive guard) | Solo con i dati dello shadow e falsi bassi a zero |

### Fase 5 — Rifinitura (guidata dalla telemetria)

| Lavoro | Condizione |
| --- | --- |
| 17 fase 4 (`devflow.docs audit`/`sync`, `docs-drift.sh`) | Doc-keeper stabile in pipeline |
| 20 fase 4 (`enforced` con `check_cmd`, `prune --stale`, tasso di ricomparsa, brief per slice) | 16 in run mode |
| 16 fase 5 (scheduling a disponibilità invece che a wave) | Solo se la telemetria lo giustifica |
| 19 fase 4 (audit della barriera, poi blocco se l'host lo consente) | Dipende dall'host |
| 18 fase 4 (allargamento dell'automerge a `tests`, poi `ui` piccole) | Falsi bassi a zero |
| 12 P2 (`hooks.jsonl`, fetch-cache, MCP, banco headless, board) | Richiede nuovo ADR o emendamento di 0027 |
| 11: ADR retroattivi fasi 3–4 | Binario documentale |

---

## 5. File caldi: dove le analisi si sovrappongono

Questi file vengono modificati da più analisi. L'ordine del §4 serve soprattutto a non riscriverli più volte nello stesso punto.

| File | Toccato da | Ordine di modifica |
| --- | --- | --- |
| `references/run-mode.md` (*Step dispatch*, righe di autonomia) | 0021, 0022, 0028, 16, 17, 18, 19, 20, 21 | 1.2 → 1.8 → 4.2 (riga Risk) → **4.7 blocco unico** → 4.8 |
| `skills/devflow-pr/SKILL.md` | 0021, 0028, 13, 17, 18, 20, 21 | 1.2 → 1.8 → 3.x path → 4.1 → 4.2 (Step 5b) → 4.4 → 4.6a |
| `skills/devflow-implement/SKILL.md` | 13, 16, 17, 19, 20, 21 | 3.x → 4.4 → 4.5 (Step 4) → 4.6a (Step 1) → 4.6b (Step 7c) → 4.7 |
| `skills/devflow-setup/` + `config-template.md` | 0024, 13, 17, 18, 20, 21 | 1.4 → 3.4 (migrazione) → 4.2 → 4.4 → 4.6a → 4.6b |
| `scripts/devflow-state.sh` | 0020, 0021, 0023/21, 0027, 0028, 16, 17 | 1.1 → 1.3 → 1.5 (lock: dopo, tutto passa dal lock) → 1.7 → 1.8 → 4.1 |
| `skills/devflow-plan/references/plan-template.md` + `consistency-check.md` | 13 (`Architecture impact`), 16 (`deps:`, wave), 19 (`## Test plan`) | 3.5 → 4.3 → 4.5; `check-plan.sh` (15 PR5) segue ciascuno |
| `skills/devflow-ship/SKILL.md` | 0027, 0028, 13, 20, 21 | 1.7 → 1.8 → 3.5 → 4.4 → 4.6a |
| `skills/devflow-resume/SKILL.md` + `orientation.md` | 0023, 21 | **1.3 una volta sola** (la nota di 0023 "orientation invariato" è superata da 21 D7) |
| `hooks/session-start.sh`, `pre-compact.sh` | 21, 20 (facoltativo), F5 | 1.9 (F5) → 4.4 |
| `scripts/metrics.sh` | 0027, 18, 20, 21 | 1.6 → 1.7 → poi solo nuove sezioni |
| `agents/code-reviewer.md` | C6, 20 | 1.9 → 4.6a |

---

## 6. Numerazione ADR proposta (risolve P1)

| ADR | Titolo | Da | Scritto in |
| --- | --- | --- | --- |
| 0029 | Consumer layout 3.0 senza supporto ai vecchi path | 13 | fase 0 |
| 0030 | DevFlow scrive `DESIGN.md`/`PRODUCT.md` quando impeccable non può | 13 | fase 0 |
| 0031 | Nomi delle skill al gerundio, id dei passi invariati | 14 | dopo P2 |
| 0032 | Handoff tra sessioni (emenda 0023) | 21 | fase 0 |
| 0033 | Orchestrazione parallela delle slice | 16 | fase 0 |
| 0034 | Smoke e2e per feature | 19 | fase 0 |
| 0035 | Separazione del `test-author` | 19 | fase 0 |
| 0036 | `doc-keeper` e doc map | 17 | fase 0 |
| 0037 | Playbook degli anti-pattern | 20 | fase 0 |
| 0038 | Score di rischio della PR e automerge nativo (include `risk.jsonl`) | 18 | fase 0 |

I numeri seguono l'ordine di implementazione del §4. Vanno corretti i riferimenti nei doc 13, 14, 16–21.

---

## 7. Gate per ogni PR

Da `CLAUDE.md` del plugin, da applicare a ogni passo del piano:

- `validate-skills.sh --strict` dopo ogni modifica a una `SKILL.md`;
- `run-evals.sh` se cambiano description o trigger (critico in 2.1, 3.2–3.3 e per i nuovi comandi/agenti di 16–20);
- `run-hook-tests.sh` se cambiano hook o script;
- `validate-doc-links.sh` se si spostano path citati nei doc (fase 2 e 3);
- `validate-adrs.sh` (dalla fase 0);
- `build-plugin.sh` sempre, e `agy plugin validate --strict` quando cambia il builder.

---

## 8. Riepilogo

1. **Fase 0** — chiudere P1–P7, scrivere gli ADR delle decisioni già prese, `validate-adrs.sh`.
2. **Fase 1 (2.3.x)** — ADR 0020–0028 + 21 fase 1 + lock di 16 + metriche P0/P1: bug corretti e fondamenta per tutto il resto.
3. **Fase 2** — struttura `references/ scripts/ assets/` e terza persona (15/14-B/C), prima che arrivino file nuovi.
4. **Fase 3 (3.0.0)** — layout di 13 + rinomina di 14-A in un'unica migrazione.
5. **Fase 4 (3.x)** — 17 product-status, 18 shadow, 19 e2e, 21 handoff, 16 orchestratore, 20 playbook, 17 doc-keeper, 19 test-author in interattivo; poi un solo blocco per il run mode; poi label e automerge di 18.
6. **Fase 5** — rifinitura guidata dai dati.
