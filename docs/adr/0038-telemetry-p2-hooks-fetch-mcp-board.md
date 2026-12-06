# 0038 — Telemetria P2: profiling hook opt-in, fetch-cache, MCP per-tool, timeline board e benchmark headless

- **Status:** Accepted
- **Date:** 2026-12-06
- **Area:** telemetry
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** analysis doc 12 (removed after implementation; see git history) (§3 P2); plan doc 00 (removed after implementation; see git history) (P2, P5, P6); `docs/adr/0027-telemetry-schema-v2.md`; `templates/devflow/hooks/lib/payload.sh`; `templates/devflow/hooks/pre-fetch-cache.sh`; `templates/devflow/scripts/metrics.sh`; `templates/devflow/skills/devflow-board/scripts/board.sh`; `scripts/benchmark-headless.sh`
- **Enforced by:** `templates/devflow/hooks/tests/test-host-payloads.sh`; `templates/devflow/hooks/tests/test-fetch-cache.sh`; `templates/devflow/scripts/test-metrics.sh`; `templates/devflow/skills/devflow-board/scripts/test-board.sh`; `scripts/test-benchmark-headless.sh`; `templates/devflow/scripts/validate-adrs.sh`

## Context

L'[ADR 0027](0027-telemetry-schema-v2.md) ha introdotto lo schema v2 e gli stream principali sotto `.devflow-metrics/`, lasciando alla priorità P2 (fase 5) la chiusura di quattro osservabilità operative:
1. Misura dell'overhead dei singoli hook senza aggiungere latenza e I/O alle sessioni ordinarie.
2. Hit/miss rate della cache `WebFetch` (`pre-fetch-cache.sh`) per verificare l'efficacia della dedup HTTP senza loggare URL o contenuti.
3. Breakdown granulare per server e singolo tool MCP (`mcp_servers` + `mcp_tools`) con latenza media e `p90_ms`, oltre al recupero di eventuali timestamp storici sui log di run/feature nella board HTML.
4. Benchmark riproducibile a costo controllato per confrontare versioni della pipeline con supporto `--dry-run` a zero token.

Questo ADR emenda [ADR 0027](0027-telemetry-schema-v2.md) senza rompere gli stream o i campi esistenti (regola P6).

## Decision

1. **`hooks.jsonl` opt-in (`DEVFLOW_HOOK_PROFILE=1`):**
   - `templates/devflow/hooks/lib/payload.sh` (`df_read_input`) avvia il cronometro millisecondo (`df_now_ms`) e registra un handler `EXIT` solo quando `DEVFLOW_HOOK_PROFILE=1` (disabilitato per default a zero overhead).
   - Alla chiusura dello script hook, l'handler emette su `.devflow-metrics/hooks.jsonl` una riga `{schema:2, ts, hook, event, duration_ms, sync}` tramite `df_metric hooks`.
2. **`fetch-cache.jsonl` (sanitizzato):**
   - `templates/devflow/hooks/pre-fetch-cache.sh` emette su `.devflow-metrics/fetch-cache.jsonl` `{schema:2, ts, hit, status, age_sec}` su cache hit `304`, miss per assenza/scadenza validatore (`"miss"` / `"no_validator"`) e miss per HTTP diverso da `304` (nessun URL o prompt salvato, conforme P5).
3. **Aggregazione `metrics.sh` e breakdown MCP per tool:**
   - `templates/devflow/scripts/metrics.sh` legge opzionalmente `hooks.jsonl` e `fetch-cache.jsonl` (includendoli in `--export`), aggiunge `avg_ms` a `queries.mcp_servers[]`, espone `queries.mcp_tools[]` (`{server, tool, calls, errors, error_pct, avg_ms, p90_ms}`), `queries.fetch_cache` (`{requests, hits, misses, hit_rate_pct}`) e `hook_overhead` (`{events, total_ms, by_hook}`), mostrando le relative sezioni nella dashboard testuale quando presenti dati.
4. **Timeline di stato e metriche velocity in `board.sh`:**
   - `templates/devflow/skills/devflow-board/scripts/board.sh` legge `.devflow-metrics/features.jsonl`, `runs.jsonl` e `checks.jsonl`, popola per ogni task `status_timeline` e aggiunge alla radice di `board-data.json` / `board-data.js` l'oggetto `velocity` (feature completate, durata totale, pass rate verifiche, durata run orchestrati).
5. **Scaffold benchmark headless (`scripts/benchmark-headless.sh`):**
   - Viene aggiunto `scripts/benchmark-headless.sh` con fixture offline in `scripts/benchmarks/tasks.json`, flag `--dry-run`, `--runs`, `--compare`, `--out`, che genera run confrontabili e chiama `metrics.sh --compare` senza consumare token in modalità `--dry-run`.

## Consequences

- **Positives:**
  - Overhead degli hook misurabile in locale o in CI (`DEVFLOW_HOOK_PROFILE=1`) con impatto nullo quando la variabile non è impostata.
  - Verifica quantitativa della cache HTTP e degli strumenti MCP lenti o rumorosi direttamente in `devflow.metrics`.
  - Board e benchmark headless allineati allo stesso schema `.devflow-metrics/` con retrocompatibilità totale per workspace privi dei nuovi stream.
- **Negatives / Risks:**
  - `fetch-cache.jsonl` aggiunge una piccola scrittura JSONL su chiamate `WebFetch`; è mitigata dall'assenza di URL/payload e dalla rotazione standard `df_rotate` (cap 2 MiB).
  - Un handler `EXIT` negli hook può mascherare trap pre-esistenti se sovrascritto; `stop-learn-distill.sh` concatena esplicitamente `df_profile_hook_exit` nel proprio trap `EXIT` mantenendo l'exit code originale dell'hook.
