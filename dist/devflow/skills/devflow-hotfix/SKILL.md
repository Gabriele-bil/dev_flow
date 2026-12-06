---
name: hotfix
description: "Fast-tracks critical bugfixes and targeted patches: chains a compact task and plan, a failing regression test, the minimal fix, the full test suite with verification, then a PR, skipping beautify and the ship review. Use when the user runs devflow.hotfix, reports an urgent bug, or asks for a quick patch without the full pipeline."
argument-hint: "<bug-or-issue-description>"
disable-model-invocation: true
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.hotfix

## Purpose

Fast path for critical bugs and regressions: compact `task.md` + `plan.md`, regression test red → green, minimal fix, full suite + `verification.md`, PR. Skips `beautify` and the `ship` review — the failing-then-passing regression test and the green suite are the gate; the PR review is the human one.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`
- **regression-tested** — every hotfix ships a test that failed before the fix and passes after
- **minimal scope** — root cause only, 1–3 files; anything bigger is a feature

## When NOT to Use

- New feature or refactor — use `devflow.task` or `devflow.auto`
- Multi-PR work or migrations — use `devflow.blueprint`
- Fix touches auth, payments, or security boundaries — use the full pipeline (ship's `security-auditor` gate)
- Already mid-pipeline on a feature — continue its normal steps

## Input contract

- [ ] Bug description in `$ARGUMENTS` (symptom, error, or broken behavior) — empty → ask
- [ ] `devflow/config.md` present with `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`); monorepo → target **App** known (ask — never guess)
- [ ] Working tree has no unrelated source/config changes (stash or commit first)

Any item fails → stop, report check, touch nothing.

## Workflow

Transitions: `ready → implementing → implemented → tested → shipped → pr-opened`. Every boundary: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan <status>`.

### Step 1 - Diagnose + compact spec

1. Diagnose root cause (file/function) read-only, before writing anything.
2. `NNN` = `.devflow-state.json` `next_feature_number`, else highest `devflow/features/` prefix + 1 (never reuse). Dir `[NNN]_hotfix-[kebab-name]`.
3. `task.md` and `plan.md` from `assets/hotfix-spec-template.md`: `task.md` header (`**Status:** draft`, `**Branch:** fix/[NNN]_hotfix-[kebab-name]`, `**App:**` monorepo only), Problem = symptom, Objective = fixed behavior, `UC-1`, `AC-1 (UC-1)` fixed behavior (Gherkin), `AC-2 (UC-1)` regression test fails before fix and passes after, root cause in `## Notes`.
4. `plan.md` header (`**Status:** ready`, `**Complexity:** N (quick)`, `**App:**` copied), Overview = root cause, Traceability row per AC, File List 1–3 `[pending]` entries, regression test first.
5. `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" branch fix/[NNN]_hotfix-[kebab-name]`.

### Step 2 - Failing test, then fix

1. Resolve adapter + app per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`; read `steps/test.md`, `steps/implement.md`. Status `implementing`.
2. Build specification brief (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh" [NNN]`) and dispatch `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md` to write the AC-2 regression test (without reading any fix; hosts without subagents write inline from `.devflow-test-brief.md` and record `Mode: single context — test author not separated` in `verification.md`), then run `test-brief.sh register [NNN] <test path>` and execute the test between `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" red on --test <path>` and `red off`. Must FAIL **on its assertion** for the reported reason (Prove-It — a broken import, compile error, or fixture error is not a failure seen; record the failure line). Passes or fails elsewhere → root cause or test wrong → back to Step 1.1.
3. Minimal fix at root cause, File List files only. Needs >3 files or design → stop, route `devflow.task`.
4. Regression test passes; adapter format + analyze clean (monorepo: `(cd "<app-path>" && …)`). Mark entries `[done]`; Status `implemented`.

### Step 3 - Verify

1. Full adapter test suite; failures per `${CLAUDE_PLUGIN_ROOT}/references/escalation-ladder.md` (Level 1 retries → Level 2 debug → Level 3 re-approach → Level 4 decompose — a fix needing more than 3 files routes `devflow.task` instead — → Level 5 `blocked` with stuck-report).
2. `verification.md` per `${CLAUDE_PLUGIN_ROOT}/references/verification-levels.md` — AC-1, AC-2 with evidence, zero FAIL. Status `tested`, then `shipped`.

### Step 4 - PR

Execute `${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/SKILL.md` exactly — base-branch detection, artifact cleanup, commit, push, PR body, `pr-opened` + task `done`, follow-up status commit and push. Never hand-roll `gh pr create`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Regression test written green-first | Failing test before fix, every time |
| Scope creep into refactors | Root cause only; cleanups get their own task |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | Bug report from `$ARGUMENTS`, codebase, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, adapter `steps/test.md` + `steps/implement.md` |
| Reads | `assets/hotfix-spec-template.md`, `${CLAUDE_PLUGIN_ROOT}/references/verification-levels.md` |
| Runs (conditional) | `${CLAUDE_PLUGIN_ROOT}/scripts/test-brief.sh`, `${CLAUDE_PLUGIN_ROOT}/agents/test-author.md` (Step 2 regression test) |
| Writes | `devflow/features/[NNN]_hotfix-[name]/task.md`, `plan.md`, `verification.md`, fix files, regression test, `.devflow-state.json` (via `devflow-state.sh`) |
| Side effects | Branch `fix/*` from up-to-date base |
| Next step | `devflow-pr` (executed in Step 4) |
