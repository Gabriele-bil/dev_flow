# 20 — Analisi: playbook degli anti-pattern dell'AI (`devflow/playbook.md`)

Snapshot 2026-12-04, branch `next`, plugin 2.2.0. Fonti: `skills/devflow-setup/SKILL.md`, `skills/devflow-init/SKILL.md`, `skills/devflow-learn/SKILL.md`, `skills/devflow-implement/SKILL.md`, `skills/devflow-plan/SKILL.md`, `skills/devflow-ship/SKILL.md` (Step 4b, Step 5), `skills/devflow-backprop/SKILL.md` (Step 6), `skills/devflow-pr/SKILL.md` (Step 2), `agents/code-reviewer.md`, `references/escalation-ladder.md`, `hooks/session-start-learnings.sh`, `hooks/post-edit-instinct-context.sh`, `hooks/stop-learn-distill.sh`, `scripts/verify-stamp.sh`.

Obiettivo: un file che `devflow.setup` crea nel progetto consumer, quasi vuoto all'inizio, e che si riempie man mano con **gli anti-pattern che l'AI ha introdotto in quel progetto e il modo in cui sono stati risolti**. Il file viene interrogato quando si pianifica e si implementa, così lo stesso errore non si ripete.

Relazioni: nell'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md) ogni brief di slice riceve le voci pertinenti; il `doc-keeper` di [17](17-analisi-doc-keeper.md) non scrive il playbook (§6); in [18](18-analisi-pr-risk-scoring.md) la ricomparsa di una voce del playbook nel diff è un segnale di rischio; [21](21-analisi-handoff-sessioni.md) riporta nell'handoff le voci aggiunte durante la sessione.

## 0. Decisioni prese (2026-12-04)

| # | Punto | Decisione |
| --- | --- | --- |
| D1 | Posizione del file | **`devflow/playbook.md`**. Sta fuori dall'hash degli stamp (§1.3), viene versionato e sta accanto a `devflow/config.md`. La cartella `devflow/` è sempre versionata nei progetti consumer, quindi il file arriva al team con le PR senza eccezioni in `.gitignore` |
| D2 | Rapporto con gli instincts | **Il playbook non sostituisce gli instincts, li affianca.** Gli instincts locali restano i segnali grezzi (churn, auto-capture); il playbook raccoglie gli anti-pattern verificati e condivisi dal team. `.devflow-instincts.shared.yaml` resta per le regole con `check_cmd` (§2.5) |
| D3 | Scrittura in interattivo | **Automatica, senza approvazione per voce.** Ship Step 5, backprop Step 6 e ladder scrivono direttamente la voce come `candidate`; la revisione avviene nel diff della PR o con `devflow.learn playbook review`. Le voci aggiunte a mano con `playbook add` nascono `active` |
| D4 | Scrittura in `run`/`auto` | Come D3: voce `candidate`, committata con la PR e rivista nel diff |
| D5 | Fonti | **Ship (finding confermati e corretti nel fix loop), backprop, escalation ladder, inserimento manuale.** Esclusi: import dei commenti di review umani sulle PR e anti-pattern di default per stack |
| D6 | Come viene interrogato | **Uno script fa la query in modo deterministico** (`playbook.sh query`) per path, step e dominio. Il file non viene mai caricato intero: max 5 voci per query, 3 nei brief dei sottoagenti |
| D7 | Contenuto iniziale | **Solo l'intestazione** (cos'è, formato di una voce, come si aggiunge) |
| D8 | `--force` di setup | **Non sovrascrive mai le voci.** Rigenera solo il blocco managed dell'intestazione |
| D9 | Limiti e ricorrenza | Max **3 voci nuove per feature** (dedup che incrementa `Seen`); **`Seen` ≥ 3** o ricomparsa dopo l'iniezione → proposta di `check_cmd` e stato `enforced`; formato `AP-NNN` con campi fissi; il reviewer marca **Required** un anti-pattern noto che ricompare |
| D10 | Bug `REGISTRY.md` in ship Step 5 (§1.3) | **Corretto su `next`** (2026-12-04), indipendente dal playbook: ship Step 5 registra le voci in `plan.md` `## Registry promotions`, `devflow.pr` Step 6 le scrive in `REGISTRY.md` dopo il push, `learn promote` ha la guardia. Il playbook non ne ha bisogno, perché sta in `devflow/` |

ADR da registrare: `0036-ai-anti-pattern-playbook.md`.

---

## 1. Stato attuale

### 1.1 Cosa esiste già per la conoscenza accumulata

| Strumento | Formato | Chi scrive | Chi legge | Limite per questo caso d'uso |
| --- | --- | --- | --- | --- |
| `.devflow-instincts.yaml` (locale, gitignored) | YAML `trigger → action`, `confidence` | `stop-learn-distill.sh` (churn ≥4 edit), `devflow.learn log`, ship Step 5 (`confidence: 0.5` in run mode) | `session-start-learnings.sh` (top 6 per confidence), `post-edit-instinct-context.sh` (per dominio, max 3) | Locale alla macchina, quindi il team non lo vede. Una riga per voce, senza il "perché" né il "come l'abbiamo risolto". Molto rumore dai churn stub ("File edited multiple times — review full flow before patching") |
| `.devflow-instincts.shared.yaml` (committato) | stesso YAML + `check_cmd`, `ratchet_max` | `devflow.learn promote` (confidence ≥ 0.85) | gli stessi hook, `devflow.learn check` | Promozione su soglia di confidence, che in pratica si raggiunge solo con `boost` manuali. Formato poco leggibile in PR |
| `REGISTRY.md` | Markdown, pattern e componenti **da usare** | setup, implement Step 7, `learn promote --registry` | plan Step 3, implement Step 1 | Conoscenza positiva ("usa X"), non negativa ("non fare Y, è già successo") |
| `constitution.md` | Regole architetturali | setup / init | plan Step 0b, implement | Regole decise a priori, non esperienza: rigenerata con `--force` |
| `plan.md` `## Deviations`, `[discarded]`, stuck-report | Prosa per feature | implement, ladder Level 5 | resume, pr | Resta nella cartella della feature: la feature successiva non la legge |
| Finding di ship (`code-reviewer`, `security-auditor`) | Report di ship gate | ship Step 1–3 | fix loop | Si perdono dopo il fix. È la fonte più ricca di anti-pattern reali e oggi non viene conservata |

### 1.2 Lacune

1. **Nessun posto versionato e leggibile per "l'AI ha sbagliato così, qui si fa così".** Gli instincts condivisi ci vanno vicino, ma il formato `trigger → action` di una riga perde l'esempio concreto, il motivo e la fonte (feature, finding). Chi apre il repository non li consulta.
2. **I finding di review corretti nel fix loop non diventano memoria.** Ship Step 5 (lessons decision) considera `## Deviations`, `## Decision flags`, stuck-report e scarti del validator, ma **non i finding confermati e già corretti**, cioè proprio gli anti-pattern concreti che l'AI ha introdotto.
3. **L'iniezione non è mirata.** `session-start-learnings.sh` inietta le 6 voci con più confidence a ogni sessione, a prescindere da cosa si sta toccando; `post-edit-instinct-context.sh` filtra solo per dominio inferito dall'estensione (`*.ts` → `typescript`), non per area del codice. Un anti-pattern specifico di `src/payments/**` arriva in ogni sessione TypeScript, oppure non arriva affatto se ha confidence bassa.
4. **Nessuna misura dell'efficacia.** C'è `prune --stale` (voci iniettate ≥20 volte e mai citate), ma niente misura se un anti-pattern noto **si è ripresentato** dopo essere stato iniettato, che è il segnale che conta davvero.
5. **La promozione a regola eseguibile c'è solo in backprop.** Backprop Step 6 ha il "Rigor repeat check" (2+ occorrenze → `check_cmd`); gli anti-pattern trovati in review non hanno un percorso equivalente.

### 1.3 Vincolo tecnico: gli stamp

`verify-stamp.sh:57` calcola l'hash escludendo solo `devflow/` e `.devflow-*`. Il punto più naturale per aggiungere voci al playbook è ship Step 5, dopo `devflow.test`: un file nella root (`PLAYBOOK.md`) cambierebbe l'hash e `set plan shipped` / `check-shipped` si fermerebbero (stesso problema analizzato in [17](17-analisi-doc-keeper.md) §1.3). `devflow/playbook.md` è escluso per costruzione. È il motivo principale di D1.

Bug esistente (verificato sul codice, non con un test end-to-end): ship Step 5 può lanciare `devflow.learn promote` con scrittura su `REGISTRY.md` **prima** di `set plan shipped`. `devflow-state.sh:304-311` rifiuta `shipped` quando il tree corrente è diverso dal `**Tree:**` di `verification.md`, e `REGISTRY.md` fa parte dell'hash. Una promozione su `REGISTRY.md` in quel punto blocca quindi il passaggio a `shipped` ("verification.md was produced on tree … run devflow.test"). Correzione possibile: rinviare la scrittura su `REGISTRY.md` a `devflow.pr`, oppure proporla nel body della PR. Per D10 va su un fix separato, prima del lavoro sul playbook.

---

## 2. Il playbook

### 2.1 Divisione dei ruoli (D2)

| Livello | Dove | Natura | Ciclo di vita |
| --- | --- | --- | --- |
| Segnale grezzo | `.devflow-instincts.yaml` | Non verificato, locale, automatico (churn, auto-capture) | Decade, `prune` |
| **Anti-pattern verificato** | **`devflow/playbook.md`** | **Successo davvero in questo progetto, risolto, con fonte. Condiviso** | `candidate → active → enforced → retired` |
| Regola eseguibile | `.devflow-instincts.shared.yaml` (`check_cmd` + `ratchet_max`) | Controllo deterministico | `devflow.learn check` |
| Regola architetturale | `constitution.md` | Decisione di progetto | setup, ADR |
| Pattern da usare | `REGISTRY.md` | Conoscenza positiva | implement Step 7 |

Percorso di promozione: instinct ripetuto → voce di playbook → (se ricorre ancora o è controllabile staticamente) `check_cmd` collegato alla voce → (se è diventata una regola di progetto) proposta di voce in `constitution.md` o di ADR, e la voce passa a `retired` con il rimando.

### 2.2 Struttura del file

Creato da `devflow.setup` (e da `devflow.init`) da un nuovo template `PLAYBOOK.template.md` (rispetta il contratto degli indici di [13](13-analisi-architettura-design-docs.md) §2.2: frontmatter YAML `summary`/`read_when`/`updated` e riga nell'indice `devflow/README.md`):

```markdown
---
summary: Project AI anti-pattern playbook with verified fixes
read_when: Before planning, implementing, or reviewing code in touched paths (via playbook.sh query)
updated: 2026-12-05
---

# AI Playbook

<!-- devflow-managed:start:playbook-intro -->
Anti-pattern che l'AI ha introdotto in questo progetto e come sono stati risolti.
Letto da plan, implement e dai reviewer di ship per le sole voci pertinenti
(`playbook.sh query`). Una voce = un errore realmente accaduto, con la sua fonte.
Aggiungere: `/devflow.learn playbook add` o accettare la proposta di ship / backprop.
Formato: vedi la voce di esempio commentata qui sotto. Non scrivere regole generiche.
<!-- devflow-managed:end:playbook-intro -->

<!-- Esempio (commentato):
### AP-001 — Nuovo client HTTP invece di `ApiClient`
- **Status:** active
- **Scope:** `src/features/**/*.service.ts` · steps: plan, implement · domain: typescript
- **Seen:** 2 — 004_pet-profile (ship R2), 007_orders (ship R1)
- **Anti-pattern:** wrapper `fetch` locale nella cartella della feature.
- **Why wrong:** salta l'interceptor di auth e il retry; token scaduto → 401 non gestito.
- **Fix:** iniettare `ApiClient` da `src/shared/http/api-client.ts`; estenderlo, non duplicarlo.
- **Detect:** `grep -rln "fetch(" src/features | wc -l` · ratchet 0
-->

## Entries
```

Regole di formato, pensate per essere lette da bash (stesso approccio delle tabelle in `devflow/config.md`, ADR 0024):

- heading `^### AP-[0-9]{3} — ` come chiave; id progressivi, mai riusati;
- campi fissi in lista, in quest'ordine. `Scope`, `Status`, `Seen`, `Anti-pattern`, `Fix` sono obbligatori; `Why wrong` e `Detect` sono opzionali;
- `Scope` contiene glob di path (il filtro principale), step della pipeline e dominio;
- `Seen` contiene il contatore e le fonti, con feature e id del finding o del gap;
- massimo ~8 righe per voce: niente transcript, niente codice oltre una riga.

Budget: intestazione ≤ ~150 token. Il file può crescere quanto serve perché non viene mai caricato intero (§3).

### 2.3 Stati di una voce

| Status | Significato | Iniettata? |
| --- | --- | --- |
| `candidate` | Scritta in automatico da ship, backprop o ladder (interattivo e run/auto) e non ancora rivista | Sì, marcata `(candidate)`; il reviewer di ship non la usa come regola Required |
| `active` | Approvata dall'utente o passata con la PR | Sì |
| `enforced` | Ha un `Detect` con `check_cmd` registrato in `.devflow-instincts.shared.yaml` | Sì; inoltre `devflow.learn check` la fa fallire in modo deterministico |
| `retired` | Il rischio non esiste più (codice rimosso) o la voce è diventata regola in `constitution.md` / ADR | No; resta nel file come storico, con motivo e rimando |

### 2.4 Chi scrive le voci

| Fonte | Quando | Cosa diventa voce |
| --- | --- | --- |
| **ship Step 5** (lessons decision), nuovo input | Dopo il gate, prima di `set plan shipped` | Finding confermati (Step 3b) con `Rework: implement` **corretti nel fix loop**, raggruppati per causa. Il finding fornisce già file, riga, descrizione e fix |
| **backprop Step 6** | Dopo il log del gap | Gap di tipo "l'AI ha implementato X invece di Y" (non i gap di spec puri, che restano instincts `backprop-*`) |
| **escalation ladder Level 3/5** | Re-approach o stuck-report | Approcci `[discarded]` con causa nota ("provato A: rompe B") |
| **implement** (deviazione) | Step 7b | Solo se la deviazione corregge un errore dell'AI nel plan, non una scelta di design |
| **Manuale** | In qualsiasi momento | `devflow.learn playbook add` (anche "l'AI ha rifatto X" detto in chat) |
| **Promozione di instinct** | `devflow.learn promote <id> --playbook` | Instinct locale con evidenza ripetuta, riscritto nel formato della voce |

Dedup prima di scrivere (`playbook.sh match`): stesso glob in `Scope` + sovrapposizione di token nel titolo/anti-pattern ≥ 0.6 (stessa soglia Jaccard di `learn log` Step 2) → **incrementa `Seen` e aggiunge la fonte** invece di creare una nuova voce. Un `Seen` che cresce è il segnale più utile del file (§2.5).

Limite per feature: ≤ 3 voci nuove (come ship Step 5 fa oggi per gli instincts), per evitare che il file diventi un elenco di ogni finding.

### 2.5 Ricorrenza → regola eseguibile

Una voce `active` che si ripresenta (`Seen` ≥ 3, oppure un reviewer la ritrova dopo che era stata iniettata, §3.4) indica che la prosa non basta. Si applica lo stesso "Rigor repeat check" di backprop Step 6:

1. proposta di `check_cmd` che fallisce sullo stato pre-fix e passa sullo stato corretto (con `ratchet_max` per il codice legacy);
2. su approvazione: voce in `.devflow-instincts.shared.yaml` con `playbook: AP-NNN`, e la voce del playbook passa a `enforced`;
3. se non è controllabile staticamente: proposta di regola in `constitution.md` (managed) o di ADR (rimando a [11](11-analisi-adr.md)).

---

## 3. Interrogazione

### 3.1 Script `playbook.sh`

Nuovo `scripts/playbook.sh`, solo bash + awk (niente `yq`: il file è markdown):

```text
playbook.sh query [--paths <p>...] [--step plan|implement|ship] [--domain <d>] [--max N] [--format brief|full]
playbook.sh match --title "<t>" --scope "<glob>"     # dedup: id esistente o niente
playbook.sh add|seen|status <AP-NNN> ...            # scritture atomiche (tmp + mv)
playbook.sh lint                                     # formato, id unici, campi obbligatori
playbook.sh stats                                    # voci per stato, Seen, ultime aggiunte
```

`query --format brief` restituisce una riga per voce, citabile come oggi gli instincts:

```text
• AP-001 [src/features/**/*.service.ts] Nuovo client HTTP invece di ApiClient → iniettare ApiClient (src/shared/http/api-client.ts) [playbook:AP-001]
```

Match: un path passato in `--paths` corrisponde a un glob di `Scope`; voci senza glob compatibili ma con dominio uguale entrano solo se c'è spazio sotto `--max` (default 5). Le voci `retired` non escono mai.

### 3.2 Punti di lettura nella pipeline

| Step | Quando | Query | Uso |
| --- | --- | --- | --- |
| `devflow.plan` Step 3 (reuse audit) | Prima dell'analisi | `--step plan --paths <aree toccate dal task>` | Evitare di pianificare l'anti-pattern (es. il plan che prevede un nuovo client HTTP). Una voce che cambia una scelta → citata in Architecture decisions con `[playbook:AP-NNN]` |
| **`devflow.implement` Step 1** | Context loading, per batch/slice | `--step implement --paths <file del batch>` | Vincoli espliciti per i file in lavorazione, al pari di `constitution.md` |
| implement `[P]` / slice dell'orchestratore [16](16-analisi-orchestratore-implementazione-parallela.md) | Nel brief di ogni sottoagente | `--paths <file della slice> --max 3` | Il sottoagente non legge `devflow/playbook.md`: riceve solo le righe pertinenti |
| `devflow.ship` Step 1 | Nel review packet | `--paths <file del diff> --format full` | Il `code-reviewer` riceve le voci come regole di progetto (§3.4) |
| `devflow.test` | Facoltativo | `--step test` | Solo per voci con `steps: test` (es. "mock che maschera il bug") |

Nessun dump a inizio sessione. `session-start.sh` aggiunge al massimo una riga ("Playbook: N voci attive, M candidate da rivedere") quando ci sono candidate.

### 3.3 Hook di rinforzo

`post-edit-instinct-context.sh` viene esteso, o affiancato da un `post-edit-playbook-context.sh`: quando un Write/Edit tocca un path che corrisponde allo `Scope` di una voce, inietta la riga brief **una volta per sessione** (stessa dedup via `.devflow-observe-state.json` già usata per gli instincts). È la garanzia per le sessioni lunghe in cui la query di Step 1 è uscita dal contesto. Sincrono, timeout 5s, solo awk sul file: nessun I/O pesante.

### 3.4 Chiusura del ciclo nel `code-reviewer`

Nuova regola in `agents/code-reviewer.md`: se il diff ripete una voce `active`/`enforced` del packet, il finding cita `[playbook:AP-NNN]` ed è almeno **Required**. Effetti:

- la ricomparsa di un anti-pattern noto non passa come Nit;
- ship Step 5 riceve il segnale "voce iniettata ma ignorata" → `seen` + valutazione Rigor (§2.5);
- telemetria: tasso di ricomparsa per voce (§5).

---

## 4. Integrazione per skill

### 4.1 `devflow.setup` / `devflow.init`

- Step 2: aggiungere `PLAYBOOK.template.md` ai template letti (fallback `skills/devflow-setup/templates/`, come gli altri; gli adapter possono sovrascriverlo ma per D6 non aggiungono voci).
- Step 7: `devflow/playbook.md` mancante → crearlo. File esistente → aggiornare solo `playbook-intro`. **Con `--force` vale la stessa regola**: eccezione esplicita alla riga "file exists + `--force`: overwrite full file", perché il contenuto del playbook non è derivabile dal questionario e perderlo significa perdere l'esperienza accumulata.
- Step 8 (notify): una riga "Playbook creato: si popola con ship, backprop e `/devflow.learn playbook add`".
- `devflow.init` Step 3: stesso file, stesse regole.
- Nessuna domanda nel questionario: il file non ha placeholder.

### 4.2 `devflow.learn`

Nuovo sotto-comando `playbook` (meglio di un nuovo skill: stesso dominio della conoscenza accumulata e nessuna collisione di trigger da gestire negli eval):

| Sub-comando | Azione |
| --- | --- |
| `playbook add` | Raccoglie i campi (Step 0 di `log`: prima cerca regole esistenti in `constitution.md`, `REGISTRY.md`, playbook), dedup con `match`, scrive |
| `playbook list [--status s]` | `playbook.sh stats` + elenco brief |
| `playbook review` | Passa in rassegna le `candidate`: approva (`active`), riscrive, scarta |
| `playbook retire <id> <motivo>` | `retired` con motivo e rimando |
| `promote <id> --playbook` | Instinct → voce |
| `check` | Include le voci `enforced` (via il `check_cmd` collegato) |

`prune --stale` ottiene l'equivalente per il playbook: voci `active` mai uscite da una query in N feature → proposta di `retired` (path non più esistenti nello `Scope`).

### 4.3 `devflow.ship` Step 5

Tra gli input della lessons decision va aggiunto: "finding confermati corretti nel fix loop". Nuovo esito accanto a `run | skip`: per ogni gruppo di finding con la stessa causa, `match` → `seen` su voce esistente oppure voce nuova, scritta come `candidate` senza chiedere conferma (D3), sia in interattivo sia in run mode. Il notify di ship elenca le voci scritte, così l'utente può correggerle subito. La riga `**Lessons:**` in `plan.md` elenca gli id toccati (`playbook: AP-004 new, AP-001 seen`).

### 4.4 `devflow.backprop` Step 6 e `escalation-ladder.md`

- Backprop: quando il gap è "implementazione sbagliata con AC corretto", oltre all'instinct scrive una voce `candidate` (o incrementa `Seen`); il Rigor repeat check conta anche `Seen`.
- Ladder Level 5: lo stuck-report ha già `errors_tried` e keep/discard; nuova riga "Playbook candidate" quando la causa è nota e riproducibile.

### 4.5 `devflow.pr`

- Step 2: `devflow/playbook.md` entra fra gli "expected paths" da stageare, così le voci aggiunte in ship arrivano nella PR.
- Body della PR: nuova riga in `## Decisions worth knowing` (o sezione `## Playbook`) con le voci aggiunte o incrementate. In `auto` è il punto in cui un umano rivede le `candidate` (D4).

### 4.6 Run mode

Nuove righe in `references/run-mode.md` → Autonomy policy:

| Action | `run` | `auto` |
| --- | --- | --- |
| Aggiungere voce `candidate` al playbook / incrementare `Seen` | ✅ | ✅ |
| Portare una voce ad `active` / `retired`, collegare `check_cmd` | ❌ (decision flag) | ❌ (decision flag) |

---

## 5. Telemetria

Schema v2 ([12](12-analisi-metriche.md), ADR 0027):

| Evento | Campi |
| --- | --- |
| `playbook.query` | `step`, `ids[]`, `paths_count`, `feature` |
| `playbook.add` | `id`, `source` (`ship` / `backprop` / `ladder` / `manual` / `promote`), `status` |
| `playbook.seen` | `id`, `seen`, `source` |
| `playbook.recurrence` | `id`, `feature`: il reviewer ha ritrovato una voce che era stata iniettata nella stessa feature |

Indicatore principale per `devflow.metrics`: **tasso di ricomparsa** = `recurrence` / feature in cui la voce è stata iniettata. Una voce con tasso alto va resa `enforced`; una voce mai interrogata va verso `retired`.

---

## 6. Rischi

| Rischio | Mitigazione |
| --- | --- |
| Il file diventa un dump di tutti i finding (rischio più alto con la scrittura automatica, D3) | ≤ 3 voci nuove per feature; dedup con `Seen`; solo finding confermati e corretti; regola "una voce = un errore accaduto con fonte"; stato `candidate` finché qualcuno non la rivede; `playbook.sh lint` in ship prima della scrittura |
| Voci generiche ("scrivi codice pulito") | `Scope` con glob obbligatorio e `Fix` concreto con path/simbolo; `playbook.sh lint` rifiuta voci senza glob o senza path nel `Fix` |
| Doppioni con instincts / REGISTRY / constitution | Step 0 di `learn log` esteso al playbook; divisione dei ruoli §2.1; voce `retired` quando diventa regola |
| Costo in token | Query per path, `--max` 3–5, formato brief di una riga; il file non entra mai intero nel contesto |
| Voci che invecchiano quando il codice cambia | `prune --stale` per playbook: glob di `Scope` che non matcha più nulla → proposta di `retired` |
| Il `doc-keeper` ([17](17-analisi-doc-keeper.md)) riscrive il playbook | Il playbook non entra nella doc map; ci scrivono solo `playbook.sh` e gli skill elencati |
| Conflitti di merge tra branch paralleli che aggiungono voci | Id assegnati al momento della scrittura: su conflitto, `playbook.sh lint` segnala id duplicati e `playbook.sh renumber` li riassegna. Le voci sono blocchi indipendenti, quindi il merge testuale di solito è banale |

---

## 7. Modifiche per file

| File | Modifica |
| --- | --- |
| `skills/devflow-setup/templates/PLAYBOOK.template.md` | Nuovo template (intestazione managed + voce di esempio commentata + `## Entries`) |
| `skills/devflow-setup/SKILL.md` | Step 2 (template), Step 7 (creazione, eccezione a `--force`), Step 8, output checklist, I/O Reference |
| `skills/devflow-init/SKILL.md` | Step 3: crea `devflow/playbook.md` |
| `scripts/playbook.sh` (+ `hooks/tests/` o test di script) | `query`, `match`, `add`, `seen`, `status`, `lint`, `stats`, `renumber` |
| `skills/devflow-learn/SKILL.md` (+ `references/`) | Sotto-comando `playbook`, `promote --playbook`, `check` esteso, Step 0 esteso; descrizione aggiornata → `run-evals.sh` |
| `skills/devflow-plan/SKILL.md` | Step 3: query `--step plan`; citazione `[playbook:AP-NNN]` |
| `skills/devflow-implement/SKILL.md` | Step 1 context loading: query per batch; brief `[P]` con le righe pertinenti; I/O |
| `skills/devflow-ship/SKILL.md` | Step 1 packet con voci `full`; Step 5 nuovo input + scrittura voci; I/O |
| `agents/code-reviewer.md` | Regola "ripete voce del playbook → almeno Required, cita `[playbook:AP-NNN]`" |
| `skills/devflow-backprop/SKILL.md` | Step 6: proposta di voce |
| `references/escalation-ladder.md` | Stuck-report: riga "Playbook candidate" |
| `skills/devflow-pr/SKILL.md` | Step 2 expected paths; body della PR |
| `references/run-mode.md` | Righe di autonomia |
| `hooks/post-edit-instinct-context.sh` (o nuovo hook + `hooks.json`) | Iniezione per `Scope` una volta per sessione → `run-hook-tests.sh` |
| `hooks/session-start.sh` | Riga facoltativa sulle `candidate` |
| `scripts/metrics.sh`, `skills/devflow-metrics/SKILL.md` | Eventi e tasso di ricomparsa |
| `docs/adr/0036-ai-anti-pattern-playbook.md` | Nuovo ADR |

## 8. Roadmap

1. **Template + setup/init + `playbook.sh` (query, add, lint) + `learn playbook add/list`.** Il file esiste, si popola a mano e si interroga in implement Step 1. Costo basso, valore immediato.
2. **Fonti automatiche**: ship Step 5 (finding corretti), backprop Step 6, ladder; `candidate` in run mode; `devflow.pr` lo committa.
3. **Chiusura del ciclo**: packet del `code-reviewer`, regola Required, `seen`/`recurrence`, hook per `Scope`, query in plan.
4. **Rigor**: `enforced` con `check_cmd`, `prune --stale`, tasso di ricomparsa in `devflow.metrics`, brief per slice nell'orchestratore di [16](16-analisi-orchestratore-implementazione-parallela.md).
