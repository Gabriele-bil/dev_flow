# 0036 — Project AI anti-pattern playbook (`devflow/playbook.md`)

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** learning
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** analysis doc 20 (removed after implementation; see git history) (D1–D10); plan doc 00 (removed after implementation; see git history) (P7); `templates/devflow/scripts/verify-stamp.sh` (excludes `devflow/` from tree hash); `templates/devflow/skills/devflow-ship/SKILL.md` (confirmed/fixed review findings discarded after fix loop)
- **Enforced by:** `templates/devflow/scripts/test-playbook.sh` (`query|match|add|seen|status|enforce|check|prune|lint|stats|renumber`); `templates/devflow/scripts/test-metrics.sh` (`playbook.jsonl` recurrence rate); `templates/devflow/hooks/tests/test-post-edit-instinct-context.sh`; `templates/devflow/hooks/tests/test-session-start.sh`; `templates/devflow/scripts/test-docs-index.sh`; `templates/devflow/scripts/run-evals.sh`

## Context

Local `.devflow-instincts.yaml` captures noisy churn stubs and is gitignored; `.devflow-instincts.shared.yaml` stores one-line `trigger -> action` rules without concrete incident context; and confirmed findings fixed during `devflow.ship` review loops or `devflow.backprop` are not retained in a readable, versioned project memory.

## Options considered

1. **Versioned `devflow/playbook.md` alongside instincts, queried deterministically by `playbook.sh`** — lives in `devflow/` (committed, outside `verify-stamp.sh` hash, indexed by `devflow/README.md` with YAML frontmatter per ADR 0029), populated automatically as `candidate` entries from confirmed ship fixes, backprop, and Level 5 ladder blocks, and injected by path/step (max 5 entries, 3 in subagent briefs).
2. **Replace instincts with `PLAYBOOK.md` in root** — breaks working-tree hashes when updated in `devflow.ship` Step 5 and loses deterministic `check_cmd` enforcement in `.devflow-instincts.shared.yaml`. Rejected.

## Decision

`devflow.setup` and `devflow.init` create `devflow/playbook.md` (respecting ADR 0029 index frontmatter `summary`, `read_when`, `updated`, and preserving entries on `--force`). Confirmed findings fixed in `devflow.ship` Step 5, implementation gaps in `devflow.backprop` Step 6, and escalation Level 5 causes append up to 3 `candidate` `AP-NNN` entries per feature (deduplicating via `Seen` counter); `devflow.learn playbook` manages entries (`add`, `list`, `review`) and links `Seen >= 3` or recurring items to `check_cmd` rules (`enforced`). `playbook.sh query` selects matching entries by changed paths/step so the full file is never loaded into context, and `code-reviewer` elevates recurring injected entries to `Required`.

## Consequences

- `devflow.pr` stages `devflow/playbook.md` and summarizes added/incremented `candidate` entries in the PR body for human review (in both interactive and autonomous runs).
- `devflow/playbook.md` is never part of `doc-keeper`'s doc map; only `playbook.sh` and explicit pipeline steps write it.
- Telemetry emits v2 events (`playbook.query`, `playbook.add`, `playbook.seen`, `playbook.recurrence`) for `devflow.metrics`.
