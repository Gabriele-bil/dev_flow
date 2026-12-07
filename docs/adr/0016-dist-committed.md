# 0016 — Build output (`dist/`) is committed

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** build
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `.github/workflows/build-verify.yml`; `scripts/build-plugin.sh`; `AGENTS.md`
- **Enforced by:** `.github/workflows/build-verify.yml` (fails if `build-plugin.sh` leaves uncommitted diff under `dist/` or `.claude-plugin/`); `scripts/build-plugin.sh`

## Context

Users install DevFlow directly from GitHub (`claude plugin install`, Antigravity plugin URLs, or `scripts/install-plugin.sh`) without cloning and building from `templates/devflow/` locally. Relying on an installer build step would require `jq` and build scripts on every install or fail on static marketplace clones.

## Options considered

1. **Commit `dist/devflow/`, `dist/devflow-antigravity/`, and `.claude-plugin/marketplace.json` in git and verify parity in CI (`.github/workflows/build-verify.yml`)** — zero-build installation directly from git refs and verifiable diffs on every PR. Limitation: PRs touching `templates/devflow/` must re-run `scripts/build-plugin.sh` and commit `dist/`.
2. **Gitignore `dist/` and publish release tarballs only** — breaks direct GitHub/branch installs and `next` branch testing. Rejected.
3. **Compile on install** — fails when host plugin installers simply copy repo subdirectories. Rejected.

## Decision

Generated plugin distributions (`dist/devflow/`, `dist/devflow-antigravity/`) and `.claude-plugin/marketplace.json` are tracked in git, built exclusively via `bash scripts/build-plugin.sh` from `templates/devflow/`, and checked for zero drift in `.github/workflows/build-verify.yml`.

## Consequences

- Contributors never edit `dist/` directly (`AGENTS.md`); every source edit runs `bash scripts/build-plugin.sh` before commit.
- `build-plugin.sh` verifies that every `@devflow/scripts/*.sh` cited in skills/agents/references is listed in `RUNTIME_SH` and executable on both hosts.
- Pull requests touching `templates/devflow/` show generated host diffs explicitly in review.
