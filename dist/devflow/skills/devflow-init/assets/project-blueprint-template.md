# Project Blueprint Template (`devflow.init` Step 4.3)

```markdown
---
summary: Master project initialization blueprint and task dependency DAG.
read_when: Checking project-wide task order or parallel workstreams.
updated: [YYYY-MM-DD]
owner: devflow
---
> Index: [plans/README.md](README.md)

# Project Blueprint — [Project Name]

**ID:** BLUEPRINT-INIT
**Date:** [YYYY-MM-DD]
**Status:** approved
**ADRs:** devflow/adr/ADR-001-initial-architecture.md
**Tasks:** [N] total · [P] parallel-safe

---

## Objective

[2-3 sentences summarizing the product domain, target personas, chosen stack/workspace topology, and end-state capability.]

---

## Parallel Workstreams

- Foundation: `TASK-001` (`001_[slug]`) — must complete first
- Wave 1 (after `TASK-001`): `TASK-002` and `TASK-003` [parallel-safe]
- Wave 2 (after `TASK-002`, `TASK-003`): `TASK-004`

---

## Dependency Graph (DAG)

| Task ID | Feature Directory | App | Lane | Blockers | Unlocks | Parallel-Safe |
|---------|-------------------|-----|------|----------|---------|---------------|
| TASK-001 | `001_[slug]` | [app or —] | `lane: core` | none | TASK-002, TASK-003 | no |

---

## Page Coverage

<!-- UI apps only (devflow/design/pages.md); remove the section otherwise. -->

| Page | App | Tasks |
|------|-----|-------|
| P-01 [Sign in] | [app or —] | TASK-001 |

---

## Execution Guide

1. All `task.md` specifications (`001` to `[NNN]`) are pre-generated on `main`.
2. Run `/devflow:plan` (with no arguments) to plan `TASK-001` (`001_[first-feature]`), or run `/devflow:run` / `/devflow:auto` per task.
3. For `[parallel-safe]` waves, use `/devflow:worktree` to run concurrent sessions safely in isolated git worktrees.
```
