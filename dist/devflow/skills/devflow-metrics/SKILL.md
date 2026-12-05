---
name: metrics
description: Display the local telemetry dashboard — token savings, estimated cost per feature, command durations (which pipeline step takes longest), context-window use and compactions, context injected by devflow hooks, tool/skill/subagent usage, pass@1. Use when inspecting pipeline metrics, token or context consumption, step timing, plugin usage, or running devflow.metrics.
argument-hint: "[--json] [--feature <name>] [--since <YYYY-MM-DD>] [--retro <feature>] [--compare <v1> <v2>] [--export ndjson|csv [--out <path>]]"
disallowed-tools: Write, Edit, NotebookEdit
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.metrics

**Arguments:** `$ARGUMENTS` — empty → show the dashboard for all features.

## Purpose

Aggregate and visualize the local telemetry folder `.devflow-metrics/` (gitignored, written by hooks, never leaves the machine) — the evidence base for improving the plugin:

- **Token savings**: characters and tokens filtered out by `post-bash-output-filter.sh` before entering prompt context.
- **Cost telemetry**: tokens (input, output, cache write/read, thinking) and estimated cost per feature, step, model.
- **Commands**: per devflow command — turns, avg/p50/p90 duration, tokens and context per turn, tool calls, compactions, subagent cost.
- **Context & memory**: context window in use per turn (avg/peak), prompt-cache reads, compactions (auto vs manual, context size at compaction), tokens injected by each devflow hook (orientation, instincts).
- **Tools**: calls, error %, error categories, exit codes, avg duration, output tokens fed back per tool; skills loaded, MCP servers, subagent runs.
- **Feature lifecycle & funnel**: features started vs completed, completion rate, planned vs touched files, code delta (LOC added/deleted, test LOC).
- **Workflow feedback**: user experience notes recorded at feature completion.
- **Usage**: sessions by source/host/plugin version/model/adapter, prompts, share of slash commands, devflow commands typed.
- **Quality & stability**: tool execution success (`tool_success_rate`, excluding no-match search / expected fail-first), retry loop counts, re-reads of the same file, checks run outside `verify-stamp.sh`, and tool calls per pipeline step, from `observe.sh`.
- **Velocity & queries**: feature lead time, time per status, agent vs human wait time (`features.jsonl`), API calls, human interventions (`ask` + free prompts), explore/edit ratio, and per-MCP latency/error rate.

File-by-file schema: `references/telemetry-schema.md`.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Environment and MCP diagnostics — use `devflow.doctor` instead
- Active pipeline step or branch progress — use `devflow.status` instead
- Managing learned rules or instincts — use `devflow.learn` instead

## Guards

Before executing the dashboard, verify required tools:

```bash
command -v jq >/dev/null 2>&1 || { echo "ERROR: jq not installed. Run: brew install jq"; exit 1; }
```

## Workflow

### Step 1 — Parse arguments

Identify flags from user invocation:

- `--json`: emit raw structured JSON payload (for CI, script consumers, or comparing plugin versions)
- `--feature <name>`: isolate metrics and turn breakdowns to a single feature
- `--since <YYYY-MM-DD>`: only rows from that date on (before/after a skill change)
- `--retro <feature>`: deterministic per-feature run-health score (0–100 across 6 weighted dimensions), top 5 detector hits, and **Candidate instincts** (feeds `devflow.pr` / `devflow.ship` Lessons step; combine with `--json` for machine output)
- `--compare <v1> <v2>`: compare plugin versions across tokens, cost, context, explore/semantic tool mix, lead time, and outcomes
- `--export ndjson|csv [--out <path>]`: write normalized local export (v1 + v2 rows) to stdout or a local file

### Step 2 — Execute metrics script

Run the standalone telemetry aggregator:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh" $ARGUMENTS
```

### Step 3 — Interpret key indicators

When presenting or inspecting dashboard numbers:

1. **Context Reduction %**: values >50% indicate bash output filter is effectively suppressing terminal noise.
2. **Cache Read Ratio**: high percentages (>40%) indicate prompt cache reuse across consecutive turns.
3. **Tool Success Rate**: percentages >90% indicate clean tool execution with minimal command failures (alias `pass_at_1_rate` kept in JSON for compatibility).
4. **Retry Loops**: any non-zero count highlights friction points in test or build commands.
5. **Context per turn / compactions**: a command whose avg context approaches the window, or frequent auto-compactions, is loading too much — candidate for on-demand references or subagent fan-out.
6. **Injected by hooks**: tokens devflow adds to every session before any work; growth here is a fixed cost on every turn.
7. **Tool output tokens / error %**: tools that flood context or fail often point at missing filters or unclear skill instructions.
8. **Command p90 duration**: long tails on one command show where the pipeline stalls.
9. **Feature Completion Rate %**: values <70% indicate pipeline drop-off or friction before ship/PR.
10. **Plan vs Touched Ratio**: large discrepancy between planned and touched files highlights scope creep or blind spots in planning.

## Anti-Patterns

| Anti-Pattern | Problem | Fix |
| --- | --- | --- |
| Treating estimated USD costs as exact invoices | Pricing tables drift and exclude provider-specific discounts | Treat telemetry costs as relative indicators between features |
| Ignoring low pass@1 rates | Hidden build or test flakes slow down pipeline execution | Inspect `.devflow-observe.jsonl` to identify failing tool calls |
| Committing local metric JSONL files | Pollutes git history with developer-specific telemetry | Keep `.devflow-metrics/` gitignored (init/setup add it) |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `.devflow-metrics/` (`turns`, `tools`, `context`, `sessions`, `prompts`, `subagents`, `filter-stats`, `features`, `feedback`, `checks`, `verifications`, `reviews`, `runs` `.jsonl`), `.devflow-observe.jsonl` (`.1`), `.devflow-learnings.jsonl` (`.1`), `.devflow-test-summary.json` |
| Executes | `${CLAUDE_PLUGIN_ROOT}/scripts/metrics.sh` |
| Related | `devflow.status`, `devflow.doctor`, `stop-metrics.sh`, `metrics-collect.sh`, `observe.sh`, `post-bash-output-filter.sh`, `references/telemetry-schema.md` |
