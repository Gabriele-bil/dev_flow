# 0014 — Local-only telemetry without content

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** telemetry
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-metrics/references/telemetry-schema.md`; `templates/devflow/hooks/lib/payload.sh` (`df_metric`, `df_metrics_dir`); `templates/devflow/hooks/metrics-collect.sh`
- **Enforced by:** `templates/devflow/hooks/tests/test-metrics-collect.sh` (T2b prompt privacy); `templates/devflow/scripts/test-metrics.sh`

## Context

Evaluating pipeline efficiency, hook context cost, and failure modes requires quantitative measurements across sessions and plugin versions, but storing prompt text, source code, or full command outputs in logs or shipping telemetry externally would leak sensitive repository and user data.

## Options considered

1. **Local gitignored `.devflow-metrics/` JSONL logs storing only counts, sizes, durations, tool/step names, and sanitized error categories (with `DEVFLOW_METRICS_DIR=off` opt-out and 2 MiB rotation)** — zero network egress, privacy-safe, and auditable locally via `devflow.metrics`. Limitation: cross-machine aggregation requires explicit user-triggered `metrics.sh --export`.
2. **Remote OpenTelemetry / SaaS collector** — leaks private project metadata and adds configuration/network failure modes. Rejected.
3. **Store prompt/output excerpts for debugging** — risks persisting secrets or proprietary code in logs. Rejected.

## Decision

All DevFlow telemetry is written strictly locally under `.devflow-metrics/` (automatically gitignored, opt-out via `DEVFLOW_METRICS_DIR=off`), stores only metadata (token counts, durations, status/tool names, char lengths), and never records prompt text, file bodies, or unredacted tool output.

## Consequences

- `test-metrics-collect.sh` explicitly asserts that prompt text never appears in `prompts.jsonl` or `sessions.jsonl`.
- Every new telemetry event (ADR 0027, ADR 0031, ADR 0035, ADR 0036, ADR 0037) inherits `df_metric` rotation, gitignore protection, and privacy constraints.
- Data leaves `.devflow-metrics/` only when the user explicitly runs `metrics.sh --export ndjson|csv`.
