# Hotfix Spec Templates

Used by `devflow.hotfix` Step 1 — compact `task.md` and `plan.md` written together for targeted bugfixes (1–3 files, `quick` profile).

## `task.md` template

```markdown
# Task - [Hotfix Title]

**ID:** TASK-[NNN]
**Date:** [YYYY-MM-DD]
**Status:** draft
**Branch:** fix/[NNN]_hotfix-[kebab-name]
**App:** [name] <!-- omit entire line when devflow/config.md has no ## Apps table -->
**ADRs:** [ADR-NNN, ... or "none"]

---

## Goal & Value

- **Problem:** [Symptom, broken behavior, and reproduction evidence.]
- **Objective:** [Fixed behavior and regression guard.]

---

## User Story

**As a** [affected user or external actor]
**I want to** [intended behavior without the defect]
**So that** [restored outcome]

---

## Use Cases & Scenarios

### UC-1: [Affected Flow] (Hotfix) *(Idea | Ticket)*
- **Preconditions:** [State before trigger]
- **User Flow:**
  1. [Trigger]
  2. [Expected fixed response]
- **Outcome:** [Restored behavior]

---

## Acceptance Criteria

- [ ] **AC-1 (UC-1) — Fixed Behavior:** GIVEN [initial state] WHEN [trigger] THEN [correct behavior]
- [ ] **AC-2 (UC-1) — Regression Test:** GIVEN [broken precondition] WHEN [test runs before fix] THEN [fails on assertion] AND [passes after minimal fix]

---

## Scope Boundaries

**In scope**
- [Root-cause fix within 1–3 files + regression test]

**Out of scope (Not doing)**
- [Unrelated refactors or feature changes]

---

## Assumptions & Risks

- [Risk or assumption, or "none"]

---

## Notes

- **Root cause:** [File, function, and failure mechanism]
```

## `plan.md` template

```markdown
# Plan - [Hotfix Title]

**ID:** PLAN-[NNN]
**Task:** [link to task.md]
**App:** [name] <!-- omit entire line in single-app repos -->
**ADRs:** [devflow/adr/ADR-NNN-...md or "none"]
**Date:** [YYYY-MM-DD]
**Verified at:** [short-sha] ([YYYY-MM-DD])[, dirty tree]
**Status:** ready
**Complexity:** [N] (quick)

---

## Overview

[Root cause and minimal fix summary.]

---

## Architecture impact

none <!-- a hotfix never changes architecture; if it would, stop and route devflow.task -->

---

## Traceability

| Use Case / Subtask | Acceptance criteria | File(s) |
|---------------------|---------------------|---------|
| UC-1 | AC-1 (UC-1) | [fix file(s)] |
| UC-1 | AC-2 (UC-1) | [regression test file] |

---

## File List

### 001. `[path/to/regression.test.ext]` - create [pending]
- **Change:** Failing regression test proving AC-2 before production fix
- **Contract:** Fails on assertion for reported defect, passes after fix
- **Test:** Exact test command for this file
- **Out of scope:** Unrelated test suites

### 002. `[path/to/fixed/file.ext]` - modify [pending]
- **Change:** Minimal root-cause fix for AC-1
- **Contract:** Existing callers and public signatures preserved
- **Test:** Regression test + full adapter suite
- **Out of scope:** Refactors outside root cause
```
