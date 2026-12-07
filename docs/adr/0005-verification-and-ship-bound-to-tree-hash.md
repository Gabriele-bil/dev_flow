# 0005 — Verification and ship bound to the working-tree hash

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/scripts/verify-stamp.sh`; `templates/devflow/scripts/devflow-state.sh` (`check-shipped`, `set plan tested|shipped`); `templates/devflow/hooks/pre-bash-stamp-guard.sh`; `templates/devflow/references/state-machine.md`
- **Enforced by:** `templates/devflow/scripts/test-verify-stamp.sh`; `templates/devflow/scripts/test-devflow-state.sh` (`check-shipped`); `templates/devflow/hooks/tests/test-pre-bash-stamp-guard.sh`

## Context

Agents previously bypassed stale verification reports by claiming tests had passed before minor late edits, or re-ran identical format/analyze/test commands across `implement`, `beautify`, `test`, `ship`, and `pr`. Conversely, trusting commit SHAs missed uncommitted working-tree changes.

## Options considered

1. **Deterministic working-tree content hash via temporary git index (`verify-stamp.sh`)** — excludes `devflow/`, `.devflow-*`, `devflow/**/README.md`, and `ARCHITECTURE.md` (ADR 0029), stamps each check against the exact tree hash, and binds `verification.md` (`**Tree:**`) and `plan.md` (`**Shipped tree:**`) to that hash. Limitation: requires `git` for tree hashing (degrades to `n/a` outside git).
2. **Commit SHA stamps** — misses uncommitted edits during `implement` / `test` / `ship` and breaks `devflow.auto` intermediate commits (ADR 0021). Rejected.
3. **Self-reported agent test checklists** — unverifiable and prone to stale passes after late edits. Rejected.

## Decision

`verify-stamp.sh` computes a deterministic working-tree hash (excluding `devflow/`, `.devflow-*`, and `ARCHITECTURE.md`) for every stamped check (`format`, `lint`, `analyze`, `test`, `e2e`, `build`), `devflow-state.sh` refuses `tested`/`shipped` without a matching `verification.md` `**Tree:**`, and `devflow.pr` hard-stops (`check-shipped`) if code changes after `devflow.ship`.

## Consequences

- Identical trees skip redundant re-runs (`fresh ... skipped`) across `implement → beautify → test → ship → pr`.
- Any post-test or post-ship code edit mechanically invalidates stamps and forces delta re-verification before PR creation.
- Run mode (`pre-bash-stamp-guard.sh`) blocks unstamped raw test/lint/build commands while `.devflow-run.json` is active.
