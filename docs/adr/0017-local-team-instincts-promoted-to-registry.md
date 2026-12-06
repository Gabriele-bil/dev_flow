# 0017 — Local/team instincts promoted to devflow/context/registry.md

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** learning
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-learn/SKILL.md`; `templates/devflow/skills/devflow-learn/scripts/instincts.sh`; `templates/devflow/hooks/stop-learn-distill.sh`; `templates/devflow/hooks/session-start-learnings.sh`
- **Enforced by:** `templates/devflow/skills/devflow-learn/scripts/test-instincts.sh`; `templates/devflow/scripts/test-learning-hooks.sh`; `templates/devflow/hooks/tests/test-revert-decay.sh`

## Context

Automatic churn signals and session discoveries are noisy and machine-local when kept in one store, while forcing manual edits to `devflow/context/registry.md` during verified pipeline runs breaks working-tree hashes (`verify-stamp.sh`).

## Options considered

1. **Two-tier instinct stores (`.devflow-instincts.yaml` gitignored local vs `.devflow-instincts.shared.yaml` committed team with `check_cmd`/`ratchet_max`) + confidence-gated promotion (`>= 0.85`) to `devflow/context/registry.md` (deferred past verified tree when `tested`/`shipped`)** — separates raw churn from team rules, works without external memory servers, and preserves tree-hash stamps. Limitation: requires `yq` and `jq` for instinct YAML manipulation.
2. **External memory database / MCP only** — breaks offline portability and cannot be reviewed in git PRs. Rejected.
3. **Commit all local churn instincts directly** — floods team git diffs with machine-specific noise. Rejected.

## Decision

Raw learnings and churn stubs live in gitignored `.devflow-instincts.yaml`, decay on reverts (`test-revert-decay.sh`), prune when `< 0.3` or stale (`prune --stale`), and promote at confidence `>= 0.85` to committed `.devflow-instincts.shared.yaml` and `devflow/context/registry.md` (deferred to `plan.md` `## Registry promotions` when `plan` is `tested`/`shipped` and applied in `devflow.pr` Step 6).

## Consequences

- `devflow.learn check` runs executable Rigor `check_cmd` rules and `ratchet_max` caps from `.devflow-instincts.shared.yaml` alongside `devflow/playbook.md` `Detect:` checks (ADR 0036).
- `devflow/playbook.md` (ADR 0036) complements instincts with incident-backed anti-patterns without replacing `.devflow-instincts.shared.yaml` Rigor rules.
- `session-start-learnings.sh` and `post-edit-instinct-context.sh` inject bounded subsets (`<= 6` at start, `<= 3` per domain on edit) and log IDs to `instincts.jsonl` for stale pruning.
