# 0029 — Consumer layout 3.0 without legacy path fallback

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/13-analisi-architettura-design-docs.md` (D1, D3, D5–D13, D15, D18, D19); `templates/devflow/references/token-economy.md` (index-first rule covers code only); `templates/devflow/skills/devflow-doctor/scripts/doctor.sh` (token checks across scattered root docs); `templates/devflow/scripts/verify-stamp.sh`
- **Enforced by:** pending: new `validate-consumer-paths.sh` and `docs-index.sh --check` in `templates/devflow/scripts`, plus layout version check in `templates/devflow/skills/devflow-doctor/scripts/doctor.sh`

## Context

Consumer projects accumulate DevFlow-managed markdown files across root (`constitution.md`, `REGISTRY.md`, `CLAUDE.md`, `GEMINI.md`), `docs/`, and `devflow/`. Only `devflow/adr/` (today `docs/adr/`) has an index, so agents read full files and root clutters. `ARCHITECTURE.md` does not exist yet in brownfield or monorepo setups.

## Options considered

1. **Single 3.0 layout in `devflow/` with generated indexes and no legacy fallback** — `devflow.setup` detects legacy layouts, migrates via `git mv`, records `Layout version` in `devflow/config.md`, and skills refuse to run on unmigrated layouts. Eliminates dual-path branches across 60+ files.
2. **Support both 2.x and 3.0 paths with runtime fallback** — avoids forced migration, but doubles path resolution and testing surface in every skill, hook, and script. Rejected.

## Decision

Consumer root keeps only `AGENTS.md`, `README.md`, `CHANGELOG.md`, `LICENSE`, `CONTRIBUTING.md`, `DESIGN.md`, `PRODUCT.md`, and `ARCHITECTURE.md` (no `CLAUDE.md` or `GEMINI.md`). All other DevFlow and project docs live under `devflow/` (`devflow/context/{constitution,registry,product}.md`, `devflow/adr/`, `devflow/docs/`, `devflow/design/`) with `README.md` indexes generated recursively from YAML frontmatter (`summary`, `read_when`, `updated`). Legacy 2.x paths are not supported at runtime; `devflow.setup` owns one-shot migration in 3.0.0. `devflow.ship` updates `ARCHITECTURE.md` automatically before computing the verification stamp, and `verify-stamp.sh` excludes `ARCHITECTURE.md` and `devflow/**/README.md` indexes from the tree hash.

## Consequences

- Breaking change for existing 2.x consumer repos: requires running `devflow.setup` once on upgrade to 3.0.0.
- Every skill, hook, script, and adapter template citing consumer doc paths must be audited and verified by `validate-consumer-paths.sh`.
- `devflow.ship` remains the sole automatic writer of `ARCHITECTURE.md` (before stamp computation); `doc-keeper` keeps `ARCHITECTURE.md` in `Mode: propose`.

## Implementation

- New `project-layout.md` reference, `docs-index.sh`, `validate-mermaid.sh`, and `validate-consumer-paths.sh` under `templates/devflow/`.
- Update `templates/devflow/references/token-economy.md` (index-first docs rule) and `templates/devflow/scripts/verify-stamp.sh` (exclude `ARCHITECTURE.md` and `devflow/**/README.md`).
- Update `templates/devflow/skills/devflow-setup/SKILL.md` (migration flow + `Layout version`), `templates/devflow/skills/devflow-doctor/scripts/doctor.sh`, `templates/devflow/skills/devflow-ship/SKILL.md`, hooks, board, and adapter templates.
- Update `templates/devflow/scripts/validate-skills.sh`, `run-evals.sh`, `run-hook-tests.sh`, `validate-doc-links.sh`, and `scripts/build-plugin.sh`.
