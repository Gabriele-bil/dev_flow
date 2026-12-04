# 0027 — Telemetry schema v2: outcome events from deterministic scripts

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** telemetry
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-metrics/references/telemetry-schema.md`; `templates/devflow/scripts/metrics.sh` (quality = tool-call success; verification verdicts grepped from markdown in `--retro`; `--feature` not applied to Quality); `templates/devflow/scripts/devflow-state.sh` (`status_change` rows with `ts` on every transition, never aggregated into lead time); `scripts/measure-session-tokens.sh` (orphaned); analysis C10
- **Enforced by:** pending: tests in `templates/devflow/hooks/tests/` and `templates/devflow/scripts/test-*` for each new event and for v1/v2 mixed reading; existing privacy test `hooks/tests/test-metrics-collect.sh` T2b keeps covering prompts

## Context

Local telemetry covers tokens, durations and tool usage well, but cannot answer four questions: how long a feature takes from task to PR and where it waits; whether the produced code passes verification and review the first time; how many bugs escape; how often the agent has to ask the human. Rows carry no schema version, attribution to a feature relies on `.devflow-state.json` at write time, and `pass_at_1_rate` measures tool calls, not quality.

## Options considered

1. **Schema v2 with outcome events emitted by scripts the pipeline already runs** (`devflow-state.sh`, `verify-stamp.sh`) — reliable, since no metric depends on the model remembering an instruction.
2. **Ask skills to log outcomes** (as `devflow-state.sh feedback` from `devflow.pr` today) — a skipped instruction silently loses the row. Rejected for new metrics.
3. **Rely on the host's native telemetry (OpenTelemetry)** — no notion of feature, step or pipeline state. Rejected as primary source.

## Decision

- **Envelope v2** on every row: `schema: 2`, `run_id` (when `.devflow-run.json` is armed), `plugin_version`, `host`, `feature_source`, `pricing_version` on cost rows.
- **Feature attribution:** the git branch when it matches `feat/NNN_*` (per worktree), otherwise `.devflow-state.json`; `feature_source` records which.
- **New events:** `checks.jsonl` from `verify-stamp.sh`; `verifications.jsonl` on the transition to `tested`; `reviews.jsonl` from a `devflow-state.sh review-log` call at ship synthesis; `features.jsonl` events `backprop` and `gate`; `runs.jsonl` from `run arm`/`bump`/`disarm`; `tools.jsonl` kinds `ask` (AskUserQuestion / ask_question) and `explore` (Grep/Glob).
- **`metrics.sh`:** Velocity section (lead time, time per status, agent vs human time), Quality split into outcomes and tool stability, Queries section, `--feature` applied to every section, `--compare` by plugin version, `--export ndjson|csv` to a local file.
- **`pass_at_1_rate`** becomes `tool_success_rate`, excluding no-match searches and expected fail-first test runs; `pass_at_1_rate` stays in the JSON as a deprecated alias for one minor version.
- **v1 rows** (no `schema`) are read as v1; existing files are not migrated.
- **`scripts/measure-session-tokens.sh`** is removed; its explore/semantic columns move into `--compare`.
- **Data stays local.** The only way out is a file written by `--export`, at the user's request.
- Scope: P0 and P1 of the analysis roadmap. P2 (opt-in `hooks.jsonl`, fetch-cache hit rate, MCP latency/errors, headless benchmark, board timeline) needs a follow-up ADR or amendment.

## Consequences

- CI consumers of `metrics.sh --json` see renamed fields (alias for one version) and new sections.
- Privacy rules are unchanged: counts, sizes, names; no prompt text, file content or tool output. `checks.jsonl` stores pass/fail counts, never test output.
- New events are low-frequency (one row per check, transition or review) and use the existing 2 MiB rotation.

## Implementation

- `templates/devflow/hooks/lib/emit.sh` (`df_metric` envelope), `hooks/lib/payload.sh` (kinds, branch attribution).
- `templates/devflow/scripts/devflow-state.sh` (`verifications`, `review-log`, `backprop`, `gate`, `runs`), `scripts/verify-stamp.sh` (`checks`).
- `templates/devflow/scripts/metrics.sh` and `skills/devflow-metrics/SKILL.md` (I/O table aligned to the script), `templates/devflow/skills/devflow-metrics/references/telemetry-schema.md`.
- `templates/devflow/skills/devflow-ship/SKILL.md` (review-log call), `devflow-backprop`, `devflow-task`/`devflow-plan` (gate rows).
- Delete `templates/devflow/scripts/measure-session-tokens.sh`.
- `run-hook-tests.sh`, `validate-skills.sh --strict`, `run-evals.sh` if descriptions change, `validate-doc-links.sh`, `build-plugin.sh`.
