# 0040 — Risk labels and native automerge are on by default (amends 0037)

- **Status:** Accepted
- **Date:** 2026-12-06
- **Area:** autonomy
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/adr/0037-pr-risk-scoring.md` (default `off` after a `labels: false` shadow phase); commits `1d9a61b`, `0e3c915` (labels on, automerge `native` on `docs`/`tests`/`ui`); maintainer decision 2026-12-06; `templates/devflow/references/risk-policy.default.json`
- **Enforced by:** `templates/devflow/scripts/test-pr-risk.sh` (T2: default policy has `labels_enabled: true`, `automerge_mode: native`, docs PR `eligible`); `templates/devflow/hooks/tests/test-pre-bash-destructive-guard.sh` (direct `gh pr merge` without `--auto` still blocked)

## Context

ADR 0037 kept labels off and native auto-merge `off` by default until a 2–4 week shadow phase showed zero false-lows. The shipped default policy enables both: `labels_enabled: true`, `automerge.mode: native`, `allowed_types: [docs, tests, ui]`, `max_score: 15`.

## Options considered

1. **On by default, policy-gated** — every hard veto of 0037 still applies (migration/security → `risk:high`, core paths ≥ `normal`, failing/missing checks block auto-merge, `never_automerge_paths`), so only low-score `docs`/`tests`/`ui` PRs auto-merge. Limitation: no shadow data calibrated the weights; `ui` stays within the threshold only because its base score equals `max_score`.
2. **Off by default until shadow data (original 0037)** — safer, but delays the benefit for every consumer. Rejected by the maintainers.

## Decision

Amends ADR 0037 on the default only: `risk-policy.default.json` ships with labels enabled and native auto-merge (`gh pr merge --auto`) on for `docs`, `tests` and `ui` PRs with score ≤ `max_score`. Consumers opt out with `labels_enabled: false` / `automerge.mode: off` in `devflow/risk-policy.json` or `Automerge: off` in `devflow/config.md`. Scoring, vetoes, the merge guard and `risk.jsonl` calibration are unchanged.

## Consequences

- `risk.jsonl` remains the calibration source; a false-low (auto-merged PR later reverted or hot-fixed) should lower `max_score` or remove a type from `allowed_types`.
- Changing a weight or `max_score` can widen the `ui` window; keep `ui` base score = `max_score` or add an explicit size rule.
