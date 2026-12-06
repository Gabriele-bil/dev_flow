---
name: backprop
description: Backpropagates a bug or failing test into the spec — traces failure to its acceptance criterion via traceability, classifies the gap, tightens task.md, adds regression test. Use when a bug found after implement reveals a spec gap.
argument-hint: "[bug-description-or-test-path]"
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.backprop

**Arguments:** `$ARGUMENTS` — empty → ask the user for the observed failure before Step 1.

Spec backpropagation. A bug that escaped the pipeline means the spec was wrong, not only the code. Fix the spec, add a regression test, log the gap category — the next feature must not repeat it.

## Purpose

Close the loop between runtime failures and `task.md`: trace behavior → acceptance criterion → gap class → tightened criterion + named regression test + logged instinct.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## When NOT to Use

- Bug is a pure implementation slip fully covered by an existing AC (AC correct, code wrong) — fix code + regression test directly, no spec change
- Feature has no `task.md`/`plan.md` (pre-DevFlow code) — open a `devflow.task` for the fix instead
- User wants new behavior, not a fixed gap — scope change belongs in `devflow.task`
- Pipeline is stuck or state corrupted — `devflow.resume`

## Input contract

- [ ] `devflow/config.md` has `**Layout version:** 3` (missing/`< 3` → stop: `Obsolete DevFlow layout → run /devflow:setup to upgrade`)
- [ ] Bug description or failing test provided (via `$ARGUMENTS` or user message)
- [ ] `task.md` and `plan.md` exist for the affected feature (with **Traceability** table)

Any item fails → stop, report which.

## Workflow

### Step 1 — Capture failure

Pin down: observed behavior, expected behavior, trigger conditions. If a failing test path was given, run it and paste the raw failure. No fix attempts yet.

### Step 2 — Trace to spec

1. Identify implementing file(s) or failing test from the failure (stack trace, test target).
2. Trace them to their `AC-N` and `UC-N` via `bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-backprop/scripts/trace-ac.sh" "<test-name-or-file>"` (reverse lookup in `plan.md` **Traceability** and **File List** → acceptance criterion and use case in `task.md`).
3. Record nearest AC, or note absence as the classification signal.

### Step 3 — Classify the gap

Use taxonomy in `references/backprop-patterns.md`:

| Class | Meaning |
| --- | --- |
| **missing criterion** | Behavior belongs to an existing use case (`UC-N`); no AC covered it |
| **incomplete criterion** | An AC exists but is too weak (happy-path only, boundary unstated) |
| **missing requirement** | Whole behavior absent from spec — no use case, no AC |

Also tag the **gap family** (`input-validation`, `error-handling`, `concurrency`, `integration`, `state-lifecycle`, `auth`, or `other`) from the same reference — the exact slug becomes the instinct domain `backprop-[family]`.

### Step 4 — Tighten the spec (user approves)

Propose, then apply after approval:

- **missing criterion** → add `AC-N (UC-N)` under the existing use case in `task.md` → `## Acceptance Criteria`
- **incomplete criterion** → rewrite the AC: observable, falsifiable, boundary explicit
- **missing requirement** → add a use case (`UC-N`) + AC; large scope → route to `devflow.task` instead
- Update `plan.md` **Traceability** row(s) for the new/changed AC
- Append entry to `task.md` → `## Notes` using `assets/gap-log-entry.md`.
- Record deterministic escape event: `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" backprop [NNN] --ac <AC-ID> --gap <class>`

### Step 5 — Regression test

Name it before writing: `[test file path] :: [test name referencing the AC]`. Test must fail on current code (Prove-It — run it between `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" red on --test <path>` and `red off`), pass after fix. Write it per the adapter test step file (`${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/test.md`) conventions. Code fix itself: trivial → apply now; non-trivial → `devflow.implement --fix <affected File List entries>` re-entry mode (backward transition per `${CLAUDE_PLUGIN_ROOT}/references/state-machine.md`, user-confirmed), then the optional beautify step offered at implement exit (`${CLAUDE_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md` — not a command) → `devflow.test` again. Trivial inline fix on a plan past `implemented` → still re-run `devflow.test` (regenerates `verification.md`) before ship. Slice `deps:` annotations present in **File List** → scope re-entry to the affected slice plus downstream slices listing it in `deps`; untouched independent slices stay `[done]`.

### Step 6 — Log the gap (Rigor systemic rule)

1. Derive a structured `cause_key` (`gap:<family>:<short-slug>` or `test:<file>::<title>`). Log instinct via `devflow.learn log`: trigger = gap family + `cause_key`, action = the tightened-criterion pattern, domain = `backprop-[family]`.
2. **Rigor repeat check (2+ occurrences or `--never-again`):** Count existing instincts with the same `cause_key` or `backprop-[family]` domain. On **2+ entries** (or immediately if user says "never again"):
   - Propose an executable `check_cmd` (with optional `ratchet_max` count for legacy code) that fails on the pre-fix state (*Red*) and passes on the fixed state (*Green*), OR a standing `devflow.task` Step 4 clarification question if not statically checkable.
   - Once approved by user: a `check_cmd` is set on the family instinct; a standing question is logged as instinct `domain: clarify`, trigger `"clarifying any task.md"`, action `"ask: <question>"`, confidence `0.9` (`references/backprop-patterns.md` → **Systemic rule**). Either way, promote it to `.devflow-instincts.shared.yaml` (`devflow.learn promote --force`) so `devflow.learn check` and every teammate's `devflow.task` Step 4 pick it up.
3. **AI Playbook candidate (ADR 0036):** when the escape stemmed from a repeatable AI anti-pattern on concrete files and `devflow/playbook.md` exists, record a `candidate` entry (`cap 3/feature`): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh" add --status candidate --source backprop --feature [NNN] --seen "[NNN]_[feature-name] (backprop <AC-ID>)" ...`.

### Step 7 — Notify

Respond using `assets/report-template.md`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Rewriting task.md Summary/scope during backprop | Touch only AC, use case, Traceability, Notes — scope changes go through devflow.task |
| Classifying every gap as "missing requirement" | Check existing use cases first; most gaps are incomplete criteria |
| Fixing unrelated code "while tracing" | Trace is read-only until Step 4 approval |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md`, `devflow/features/[NNN]_[feature-name]/plan.md` (Traceability) |
| Reads | `references/backprop-patterns.md`, `assets/gap-log-entry.md`, `assets/report-template.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/test.md` (Test conventions) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-backprop/scripts/trace-ac.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh` (`backprop`), `${CLAUDE_PLUGIN_ROOT}/scripts/playbook.sh` (`add`) |
| Writes | `task.md` — AC added/tightened, `## Notes` backprop entry |
| Writes | `plan.md` — Traceability row for changed AC |
| Writes | regression test file per adapter conventions |
| Writes | `.devflow-instincts.yaml` via `devflow.learn log`; `.devflow-instincts.shared.yaml` via `devflow.learn promote` (systemic rule, user-approved); `devflow/playbook.md` (`candidate` entries) |
| Related | `devflow-learn` (instinct store), `devflow-task` (Step 4 receives proposed standard questions), `devflow-test` (verification feeds backprop candidates) |
