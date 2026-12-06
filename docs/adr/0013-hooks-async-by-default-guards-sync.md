# 0013 — Hooks async by default, guards synchronous

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/hooks/hooks.json`; `templates/devflow/CONTRIBUTING.md` (Adding Hooks); `docs/adr/0025-emulate-async-hooks-on-antigravity.md`; `docs/flows/07-hooks.md`
- **Enforced by:** `templates/devflow/hooks/tests/test-antigravity-build.sh` (`async:true` vs synchronous guard separation); `templates/devflow/scripts/run-hook-tests.sh`

## Context

Running telemetry, instinct distillation, index regeneration, and cache writes synchronously in `hooks.json` adds multi-second latency to every tool call and turn, whereas making security/config/stamp guards asynchronous would allow destructive or forbidden actions to execute before blocking.

## Options considered

1. **`async: true` for telemetry/accumulation/side-effect hooks; synchronous execution only for decision/context-emitting hooks (`PreToolUse` guards, `SessionStart`, `PreInvocation`, `Stop` notifications/state)** — preserves zero-bypass safety while keeping normal tool calls fast (and wrapped via `async-run.sh` on Antigravity per ADR 0025). Limitation: async hooks cannot emit blocking decisions.
2. **All hooks synchronous** — unacceptable latency on every tool call. Rejected.
3. **External background daemon** — violates ADR 0001 (Markdown + bash/jq only). Rejected.

## Decision

Every hook without a synchronous decision or immediate model/user context output (`observe.sh`, `metrics-collect.sh`, `stop-metrics.sh`, `stop-learn-distill.sh`, `post-edit-accumulate.sh`, `post-fetch-cache.sh`, `post-model-switch.sh`) runs with `async: true` in `hooks.json`; only safety guards and context/notification emitters run synchronously.

## Consequences

- Synchronous `PreToolUse` guards (`pre-config-protect.sh`, `pre-bash-destructive-guard.sh`, `pre-bash-stamp-guard.sh`, `pre-agent-fanout-cap.sh`, `pre-scope-guard.sh`) block deterministically before tool execution.
- All hook scripts avoid `set -e` and serialize shared JSON/JSONL writes through `df_json_update` / `df_append` in `hooks/lib/payload.sh`.
- `build-antigravity.sh` preserves the exact async vs synchronous split via `hooks/lib/async-run.sh` (ADR 0025).
