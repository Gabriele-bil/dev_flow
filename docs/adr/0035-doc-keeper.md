# 0035 — `doc-keeper` agent, doc map, and docs audit/sync skill

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** analysis doc 17 (removed after implementation; see git history) (D1–D6); plan doc 00 (removed after implementation; see git history) (P3); `templates/devflow/scripts/verify-stamp.sh` (feature docs outside `devflow/` invalidate tree hash if edited after `devflow.test`); `templates/devflow/skills/devflow-init/SKILL.md` (`product.md` feature-status initialized as `planned` and never updated)
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`product-status`); `templates/devflow/scripts/test-docs-packet.sh`; `templates/devflow/scripts/test-docs-drift.sh`; `templates/devflow/scripts/test-docs-index.sh`; `templates/devflow/scripts/validate-skills.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

Consumer documentation (`product.md` feature-status table, `README.md`, API docs, `CHANGELOG.md`) drifts from implemented code because no pipeline step updates it automatically. Any edit to root/docs files after `devflow.test` also invalidates `verification.md` tree stamps.

## Options considered

1. **Run `doc-keeper` at the end of `devflow.implement` (before `devflow.test`), restricted by a `## Docs` doc map in `devflow/config.md`** — keeps `verification.md` stamps valid, lets `devflow.ship` review doc updates in the same PR, keeps `ARCHITECTURE.md` owned by `devflow.ship` (`Mode: propose` in doc map), and adds `devflow-docs` (`audit|sync`) for on-demand drift maintenance.
2. **Run `doc-keeper` in `devflow.pr` and exclude all `*.md` files from `verify-stamp.sh`** — weakens tree-hash verification for product Markdown/MDX files and skips code-review of doc changes. Rejected.

## Decision

A `doc-keeper` subagent runs at the end of `devflow.implement` (after the final wave and `registry.md` update, before formatting and `devflow.test`; and in delta mode inside `implement --fix` when public contracts change). It writes only paths listed in `devflow/config.md` → `## Docs` according to their mode (`sync`, `managed`, `propose`, `off`): `ARCHITECTURE.md` uses `Mode: propose` because `devflow.ship` owns its updates (ADR 0029); `CHANGELOG.md` uses `Mode: sync` (`## [Unreleased]`) unless a release generator is detected (`Mode: off`); ADRs are never modified (`propose` only). Deterministic `devflow-state.sh product-status` updates `product.md` feature-status from `implement` and `devflow.pr`. Standalone `devflow-docs` (`audit|sync`) detects and fixes long-term doc drift via `docs-drift.sh` (without CI templates or `session-start.sh` reminders).

## Consequences

- `devflow/config.md` gains an optional `## Docs` section (missing keys/section degrade cleanly).
- `devflow.run` and `devflow.auto` permit `sync`/`managed` doc updates automatically (logged in `## Documentation` of the PR body).
- Adds a new public `devflow-docs` command (`audit` / `sync`) with corresponding Tier-2 routing evals.
