---
name: docs
description: "Audits consumer documentation for dead links, command or environment variable drift, stale coverage, and product-status mismatches, and syncs approved updates via doc/NNN_docs-sync PRs. Use when the user runs devflow.docs, asks to audit docs for drift, or wants to sync outdated documentation."
argument-hint: "[audit|sync]"
effort: medium
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.docs

**Arguments:** `$ARGUMENTS` — `audit` (default, read-only) | `sync` (apply approved audit actions on `doc/NNN_docs-sync` → `devflow.pr`).

## Purpose

Detect consumer documentation drift deterministically with `docs-drift.sh` + semantic `doc-keeper` audit (`devflow/docs-audit.md`) and sync approved updates cleanly on a `doc/NNN_docs-sync` branch.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **read-only-audit** — `audit` writes only `devflow/docs-audit.md` and `.devflow-metrics/docs.jsonl`; never edits tracked consumer docs
- **map-bounded-sync** — `sync` edits only `sync`/`managed` paths in `devflow/config.md` `## Docs` (and `product-status` via script); `propose` targets and ADR ideas stay proposals

## When NOT to Use

- Syncing docs inside an active feature — `devflow.implement` Step 7c runs `doc-keeper` automatically before `devflow.test`
- Creating or superseding an ADR — use `devflow.discover`
- Checking DevFlow environment prerequisites or broken plugin config — use `devflow.doctor`

## Input contract

- [ ] `devflow/config.md` has `**Layout version:** 3` (resolve via `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] Workspace is a project root with `README.md`, `devflow/docs/`, or `devflow/context/product.md`

## Workflow

### Step 1 - Parse Mode

Inspect `$ARGUMENTS`:
- Empty or `audit` → run **Audit mode** (Steps 2–4).
- `sync` → run **Sync mode** (Steps 5–6).

### Step 2 - Deterministic Drift Scan (`audit`)

Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-drift.sh" --json --log` (exit `0` = clean, exit `1` = drift detected, exit `64` = invalid args — never abort audit on exit `1`). Capture `freshness_score`, per-doc scores, and findings across all five axes:

1. Dead markdown links and inline file paths (`broken_refs`)
2. Missing `package.json` (`npm`/`pnpm`/`yarn`/`bun`) or `Makefile` commands (`broken_cmds`)
3. Environment variable mismatches across `.env.example`, source code, and docs (`env_drift`)
4. Stale `## Docs` `Covers` globs lagging behind code commits (`stale_docs`)
5. `devflow/context/product.md` feature-status mismatches or orphan rows (`product_drift`)

### Step 3 - Semantic Audit (`doc-keeper`)

When `docs-drift.sh` flags `stale_docs > 0` or doc issues (and host supports subagents):
- Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (`sonnet`) in **read-only audit mode** passing ONLY the flagged doc paths and `docs-drift.sh` findings.
- `doc-keeper` verifies whether flagged sections still match referenced code (`path:line` citations) and returns proposed fixes without editing any file.
- Hosts without subagents: inspect only flagged sections inline using `${CLAUDE_PLUGIN_ROOT}/references/token-economy.md`.

### Step 4 - Write `devflow/docs-audit.md`

Write `devflow/docs-audit.md` with YAML frontmatter (`summary`, `read_when`, `updated`, `owner: devflow`), `> Index: [devflow/README.md](README.md)`, overall `freshness_score` (`0–100`), per-doc freshness table, deterministic findings, semantic findings (`path:line`), and concrete sync actions.

Report summary and stop (read-only):

```text
Docs Audit: freshness <score>/100 · stale: <n> · broken_refs: <n> · cmds: <n> · env: <n> · product: <n>
Report: devflow/docs-audit.md
Next: review actions, then run /devflow:docs sync
```

### Step 5 - Prepare Sync Branch (`sync`)

1. If `devflow/docs-audit.md` is missing or older than latest commits, run Steps 2–4 first. If zero actionable items exist → report clean and stop.
2. Present proposed `sync`/`managed`/`product-status` actions and confirm scope with user (unless `.devflow-run.json` active).
3. Resolve next feature number `NNN` from `.devflow-state.json` (`next_feature_number` or highest `devflow/features/NNN_*` + 1) and create branch `doc/NNN_docs-sync` from base (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" base` → `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" branch doc/NNN_docs-sync`).
4. Write compact `devflow/features/NNN_docs-sync/task.md` (`**Branch:** doc/NNN_docs-sync`, `**Status:** draft`) and `plan.md` (`**Status:** ready`, `**Complexity:** 2 (quick)`) listing ONLY the approved `sync`/`managed` docs in `## File List`, then `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" sync NNN_docs-sync` (cache from the new files).

### Step 6 - Execute Sync & Open PR

1. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implementing NNN_docs-sync`, then build doc packet (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh" NNN_docs-sync`) and dispatch `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (`sonnet`) to apply approved `sync`/`managed` updates (writes `propose`-only items to `devflow/features/NNN_docs-sync/docs-proposals.md`; never edits `devflow/adr/` or `ARCHITECTURE.md` directly).
2. Fix `devflow/context/product.md` feature-status mismatches deterministically via `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" product-status <feature> <status>`.
3. Run `bash "${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh"` and format check (`verify-stamp.sh run format` if adapter configures one), mark each entry `[done]` (`devflow-state.sh mark-done <path> NNN_docs-sync`), `devflow-state.sh set plan implemented NNN_docs-sync`, then hand off to `devflow.test` → `devflow.ship` → `devflow.pr` (legal path `ready → implementing → implemented → tested → shipped → pr-opened`; produces low-risk `docs`-only PR on `doc/NNN_docs-sync`).

## Common Rationalizations

| Thought | Reality |
| --- | --- |
| "Audit can quickly fix obvious typos in README.md" | `audit` is strictly read-only except `devflow/docs-audit.md`; edits wait for `sync` on `doc/NNN_docs-sync` |
| "Edit `ARCHITECTURE.md` or ADRs directly during sync" | `ARCHITECTURE.md` belongs to `devflow.ship` (`Mode: propose`) and ADRs use `devflow.discover` |
| "Run `doc-keeper` on every doc in the repo" | Scan deterministically with `docs-drift.sh` first; dispatch `doc-keeper` only on flagged docs |

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Modifying consumer docs during `devflow.docs audit` | Keep `audit` read-only; emit `devflow/docs-audit.md` and defer edits to `devflow.docs sync` |
| Committing doc sync directly to `main` or `next` | Branch `doc/NNN_docs-sync` with compact `task.md`/`plan.md` and route through `devflow.pr` |
| Rewriting untouched prose sections | Update only sections with verified drift citing `path:line` |

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/config.md` (`## Docs`), consumer docs (`README.md`, `CONTRIBUTING.md`, `ARCHITECTURE.md`, `devflow/docs/**`, `devflow/context/product.md`), `.env.example`, `package.json`, `Makefile`, `devflow/docs-audit.md` (`sync`) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/scripts/docs-drift.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/docs-packet.sh` (`sync`), `${CLAUDE_PLUGIN_ROOT}/scripts/docs-index.sh` (`sync`), `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` |
| Dispatches | `${CLAUDE_PLUGIN_ROOT}/agents/doc-keeper.md` (`audit` read-only on flagged docs; `sync` for map-bounded edits) |
| Writes | `devflow/docs-audit.md`, `.devflow-metrics/docs.jsonl` (`docs.audit`); `sync` additionally writes `doc/NNN_docs-sync` feature docs (`plan.md` Status `ready → implementing → implemented` via `devflow-state.sh`) and approved `sync`/`managed` docs |
| Next step | `audit`: `/devflow:docs sync` · `sync`: `devflow.test` → `devflow.ship` → `devflow.pr` |
