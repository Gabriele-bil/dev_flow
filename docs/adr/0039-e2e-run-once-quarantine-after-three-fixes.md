# 0039 — E2E specs run once per content; quarantine after three fixes (amends 0033)

- **Status:** Accepted
- **Date:** 2026-12-06
- **Area:** quality
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/adr/0033-e2e-smoke-per-feature.md` (rejected 3× repeat and quarantine list); commit `9fdbed6` (3× repeat + `test-quarantine.md` shipped against 0033); maintainer decision 2026-12-06; `templates/devflow/scripts/verify-stamp.sh`; `templates/devflow/skills/devflow-test/SKILL.md`
- **Enforced by:** `templates/devflow/scripts/test-verify-stamp.sh` (`--input` freshness: source edits keep the stamp, spec edits invalidate it, prefix check honours inputs); `templates/devflow/skills/devflow-status/scripts/test-status-json.sh` (`quarantined_tests`)

## Context

ADR 0033 rejected repeating E2E specs 3× and a quarantine list (CI cost, false blocks), but `devflow.test` shipped both. Re-running every E2E spec on every tree change is also the slowest step of the pipeline: E2E stamps were keyed on the whole working-tree hash, so any source edit re-ran unchanged specs.

## Options considered

1. **Run once, keyed on the spec's own files; bounded fix loop; quarantine after 3 fixes** — `verify-stamp.sh run e2e:<scope> --input <spec>…` keeps a passing spec fresh until one of its files changes; a failing spec gets at most 3 root-cause fixes, then is logged to `devflow/test-quarantine.md` and its ACs stay `PARTIAL`. Limitation: a source change that breaks an unchanged spec is caught only when the spec is re-run (next edit, `--force`, or CI).
2. **Repeat 3× before stamping (shipped in 9fdbed6)** — catches flakiness early, triples E2E runtime. Rejected.
3. **No quarantine, Escalation Ladder on every failing spec (original 0033)** — blocks the pipeline on environment-dependent E2E failures. Rejected.

## Decision

Amends ADR 0033 on flaky/failing E2E handling: each E2E spec runs **once** and is re-run only when its input files change (`verify-stamp.sh --input`); on failure the root cause is fixed (never `retry(N)`) and the spec re-run, up to **3 fix attempts**; a spec still failing after the third fix is appended to `devflow/test-quarantine.md` (`path | reason | date | feature`) and its `[e2e]`/`[api]` ACs are recorded `PARTIAL` (`L4b: quarantined`), never `FAIL`. Unit tests keep the Escalation Ladder.

## Consequences

- `devflow.test` passes `--input` for every E2E stamp; `verify-stamp.sh check e2e*` compares input hashes for those stamps instead of the tree hash.
- Quarantined specs are visible in `devflow.status` (`quarantined_tests`) and remain `PARTIAL` evidence for the PR risk score (ADR 0037).
- The rest of ADR 0033 (AC tags, `## Test plan`, smoke spec per profile, testability contract) is unchanged.
