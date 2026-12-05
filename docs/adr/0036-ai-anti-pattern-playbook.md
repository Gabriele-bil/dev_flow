# 0036 — Project AI anti-pattern playbook (`devflow/playbook.md`)

- **Status:** Accepted
- **Date:** 2026-12-05
- **Area:** learning
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `docs/20-analisi-playbook-anti-pattern.md` (D1–D10); `docs/00-piano-generale.md` (P7); `templates/devflow/scripts/verify-stamp.sh` (excludes `devflow/` from tree hash); `templates/devflow/skills/devflow-ship/SKILL.md` (confirmed/fixed review findings discarded after fix loop)
- **Enforced by:** pending: `playbook.sh` (`query|add|seen|lint|renumber`) test suite and `docs-index.sh --check` frontmatter verification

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

## Implementation

- New `PLAYBOOK.template.md` in `devflow-setup` and `playbook.sh` (+ test suite) in `templates/devflow/scripts/`.
- Update `templates/devflow/skills/devflow-setup/SKILL.md`, `templates/devflow/skills/devflow-init/SKILL.md`, `templates/devflow/skills/devflow-learn/SKILL.md` (+ evals).
- Update `templates/devflow/skills/devflow-plan/SKILL.md`, `templates/devflow/skills/devflow-implement/SKILL.md`, `templates/devflow/skills/devflow-ship/SKILL.md`, `templates/devflow/skills/devflow-backprop/SKILL.md`, `templates/devflow/skills/devflow-pr/SKILL.md`, `templates/devflow/agents/code-reviewer.md`, `templates/devflow/references/escalation-ladder.md`, `templates/devflow/references/run-mode.md`, and `templates/devflow/scripts/metrics.sh`.
