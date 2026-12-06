---
name: doctor
description: "Diagnoses the DevFlow environment before a run: checks that MCP servers are configured for the client, CLI toolchains, the active adapter configuration, pipeline state integrity and, optionally, the startup context budget. Supports --json, --fix and --context. Use when the user runs devflow.doctor, asks to diagnose the environment or MCP servers, audits startup context, or troubleshoots pipeline prerequisites."
argument-hint: "[--json] [--fix] [--context]"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.doctor

**Arguments:** `$ARGUMENTS` — empty → run diagnostics read-only (no `--json`, no `--fix`).

Pre-flight diagnostic health check for DevFlow. Assesses environment readiness across MCP servers, CLI toolchains, project configuration, and pipeline state.

## Purpose

Validate that the consumer environment satisfies all DevFlow operational prerequisites before or during pipeline execution. Detects MCP servers missing from client configuration (presence only — servers are never started or queried), missing compilers/linters, and corrupted pipeline state, providing immediate remediation instructions.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **zero-hard-dependency** — MCP absences degrade cleanly to CLI fallback; doctor identifies degradation levels without blocking progress unless a required CLI tool is missing
- **actionable-remediation** — every warning or failure includes an exact copy-paste command or config snippet
- **idempotent-and-safe** — diagnostic inspections never mutate workspace state unless `--fix` is supplied

## When NOT to Use

- User wants to resume an interrupted feature — use `devflow.resume`
- User wants to diagnose a failing test or pipeline step — use `devflow.resume` (blocked/inconsistent state) or `devflow.backprop`

## Workflow

### Step 1 - Parse Arguments

Inspect `$ARGUMENTS`:

- If `--json` is present: run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-doctor/scripts/doctor.sh" --json` (forward `--fix` and/or `--context` if also passed) directly and emit only the raw JSON payload with its exit code. Stop here.
- If `--fix` is present: pass `--fix` to the diagnostic script to apply safe, additive repairs: reset corrupted `.devflow-state.json` to `{}`, create `.gitignore` if missing and append `.devflow-state.json` / `.devflow-metrics/`, append a missing `## Commands` table (or per-app blocks) to `devflow/config.md` from adapter defaults, regenerate `devflow/adr/README.md` and the recursive `devflow/**/README.md` indexes (`docs-index.sh`).
- If `--context` is present: pass `--context` to `doctor.sh` to audit estimated startup token cost per source (`AGENTS.md`, `devflow/context/constitution.md`, `devflow/context/registry.md`, `devflow/context/product.md`, `devflow/README.md`, skill descriptions, instincts, MCP schemas) and propose reversible trims (complements `devflow.metrics`, which tracks runtime hook-injected context).

### Step 2 - Execute Environment Diagnostics

Run `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-doctor/scripts/doctor.sh"` and capture its structured report across the 4 core inspection axes:

1. **MCP Baseline Verification**:
   - Universal baseline: `context7`, `sequential-thinking`, `code-review-graph` (code graph).
   - Stack-specific core: `dart` (Flutter), `angular-cli` + `playwright` (Angular), `next-devtools` + `playwright` (Next.js), `openapi` (NestJS).
   - Conditional infrastructure: `supabase`, `postgres`, `sentry`, `shadcn` (Next.js + `components.json`) (checked against project dependencies).
2. **CLI Toolchain Availability**:
   - Universal binaries: `git`, `gh`, `jq`; `code-review-graph` CLI + built graph (`.code-review-graph/graph.db`).
   - Active adapter binaries: `flutter`/`dart`, `node`/`pnpm`/`npm`/`ng`/`nest`.
   - Design skill (UI adapters only): `impeccable` — absent → `DEGRADED`, `[ui]` files fall back to `DESIGN.md` tokens (`${CLAUDE_PLUGIN_ROOT}/references/design-skill.md`).
3. **Pipeline & State Integrity**:
   - `devflow/config.md` validity, `**Layout version:** 3` check (obsolete → `FAIL`, run `devflow.setup`), and adapter resolution.
   - Root Markdown allowlist check (D1 — warns on extra root `*.md` such as `CLAUDE.md` / `GEMINI.md`), plus `docs-index.sh --check` recursive index validation (`--fix` regenerates indexes).
   - `.devflow-state.json` syntax and active feature synchronization.
   - E2E smoke target readiness (Playwright config/binary, Maestro / `integration_test/`, or NestJS `test/jest-e2e.json` per ADR 0033).
   - Git working tree status (clean vs dirty) and active branch.
   - Project instincts count in `.devflow-instincts.yaml`.
4. **Startup Context Audit (`--context` only)**:
   - Estimated startup tokens (`bytes / 4`) for governing docs (`AGENTS.md` >2000 token threshold, `devflow/context/registry.md` >3000 threshold, `devflow/context/constitution.md`, `devflow/context/product.md`, `devflow/README.md`), core + adapter skill descriptions, recorded instincts (>25 threshold), and configured MCP server schema overhead.
   - Reversible trim suggestions for any source exceeding budget.

### Step 3 - Present Diagnostic Dashboard

Emit the human-readable dashboard using `assets/dashboard-template.txt` with severity indicators:

- `✓ [OK]`: Prerequisite fully met.
- `⚠ [DEGRADED]`: MCP or optional tool absent; pipeline functions using native CLI fallbacks.
- `✗ [CRITICAL]`: Required compiler/CLI or valid git state missing; execution blocked.

### Step 4 - Provide Remediation Plan

If any warnings or errors are found, apply `references/remediation.md`:

- Display specific copy-paste terminal commands to install missing binaries.
- `doctor.sh` only names each missing server (`Configure MCP server '<name>'`); compose the ready-to-copy configuration block yourself for the detected client (Antigravity `mcp_config.json` or Claude Code `.mcp.json`) from `${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md`, following `references/remediation.md`.
- Suggest running `devflow.setup --mcp` to automatically configure MCP servers for the project.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Treating absent MCP servers as fatal errors | Mark as `DEGRADED (CLI fallback active)`; DevFlow is designed to degrade cleanly. |
| Mutating files during diagnostic check without `--fix` | Read-only inspection by default; require explicit `--fix` flag for automatic repairs. |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | Client MCP configs (`mcp_config.json`, `.mcp.json`, `~/.claude.json`), project `config.md`, `.devflow-state.json`, `.devflow-instincts.yaml`, `devflow/adr/*.md`, system `PATH`, `assets/dashboard-template.txt`, `references/remediation.md`, `${CLAUDE_PLUGIN_ROOT}/references/mcp-catalog.md` (remediation blocks) |
| Writes | None by default. With `--fix`: `.devflow-state.json` (corrupt → `{}`), `.gitignore` (created if missing; entries appended), `devflow/config.md` (missing `## Commands` appended), `devflow/adr/README.md`, `devflow/**/README.md` indexes |
| Next step | If healthy: proceed to current pipeline step (`devflow.task`, `devflow.implement`, etc.). If degraded: apply recommended MCP configurations. |
