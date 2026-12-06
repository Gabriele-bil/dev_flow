# 0018 — MCP baseline: code-review-graph instead of serena

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** adapters
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/references/mcp-catalog.md`; `templates/devflow/references/token-economy.md`; `templates/devflow/skills/devflow-doctor/scripts/doctor.sh`
- **Enforced by:** `templates/devflow/skills/devflow-doctor/scripts/test-doctor.sh`; `templates/devflow/scripts/validate-adapters.sh`

## Context

Full-file exploration and symbol tracing via `grep`/`Read` bloat prompt context on medium/large repositories, while legacy MCP setups (`serena`) added heavy startup overhead and brittle project initialization across hosts.

## Options considered

1. **Universal baseline of `context7`, `sequential-thinking`, and `code-review-graph` (replacing `serena`) with index-first exploration rules and graceful CLI fallback** — cuts exploration tokens while remaining zero-hard-dependency when an MCP server is absent (`DEGRADED` in `devflow.doctor`). Limitation: requires building/refreshing `.code-review-graph/graph.db` locally.
2. **Keep `serena` as universal semantic MCP** — heavier per-session footprint and inconsistent setup across stacks. Rejected.
3. **Require MCP servers as hard prerequisites** — blocks CI, headless runs, and environments without MCP configuration. Rejected.

## Decision

`code-review-graph`, `context7`, and `sequential-thinking` form the universal MCP baseline in `@devflow/references/mcp-catalog.md` (with stack-specific servers declared per adapter), governed by index-first exploration (`@devflow/references/token-economy.md`) and non-blocking `DEGRADED` diagnostics in `devflow.doctor`.

## Consequences

- Skills consult `code-review-graph` before raw `Grep`/`Read` when available and degrade cleanly to CLI searches when absent.
- `devflow.doctor` verifies MCP configuration across Claude Code (`.mcp.json` / `~/.claude.json`) and Antigravity (`mcp_config.json`) without blocking on missing optional servers.
- Blast-radius checks in `pr-risk-assessor` (ADR 0037) and `code-reviewer` reuse `code-review-graph` when built.
