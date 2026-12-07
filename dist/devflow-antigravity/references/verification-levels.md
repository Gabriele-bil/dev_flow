# Goal-Backward Verification

Four-level verification run by `devflow.test` (Step 6b) after tests pass. Works **backwards from the spec**: start from each acceptance criterion in `task.md`, not from what was implemented. A stubbed function with a passing unit test and clean review sails through forward-looking checks — this catches it.

## The four levels

| Level | Question | How to check |
| --- | --- | --- |
| **1 — Existence** | Do expected files, symbols, routes, migrations exist? | File on disk; symbol defined (grep declaration); route/migration present |
| **2 — Substantive** | Real code, not stubs? | Scan implementing files for stub signals (table below) |
| **3 — Wired** | Reachable in the running app? | Symbol imported/used **outside** its defining file; route registered; provider/middleware applied; UI reachable via navigation. Dead code = not satisfied |
| **4a — Runtime (CLI/Headless)** | Does backend/CLI behave end-to-end? | Run adapter **Verify (runtime)** command covering the AC (`ADAPTER.md` → **Test → Verify (runtime)**); fallback: integration targets from **Test → Commands**. No matching target → mark `N/A` |
| **4b — Browser/UI Workflow** | Does UI render and flow end-to-end in browser? | Web/UI adapters (`nextjs`, `angular`, `flutter`): run E2E/Playwright target or execute browser session to verify mounting, DOM presence, critical interactions, and zero console errors |

Levels 1–3 are pure static inspection (grep/read — cheap). Level 4a executes backend/CLI runtime targets. Level 4b executes browser/UI workflow verification for Web and UI adapters.

## Level 2 stub signals

| Signal | Example |
| --- | --- |
| Placeholder comments | `// TODO`, `// implement this`, `FIXME`, `HACK` |
| Hardcoded returns | `return true;`, `return [];`, `return "test"` where logic is expected |
| Empty error handling | empty `catch`/`except` block, swallowed error |
| Unimplemented throws | `UnimplementedError`, `NotImplementedException`, `throw new Error("not implemented")` |
| Disabled tests | `skip`, `xit`, `xdescribe`, `@Ignore` on tests covering the AC |
| Placeholder UI | lorem ipsum copy, empty `Container()`, `<div>placeholder</div>` |

## Level 3 rules

- Import from a barrel/re-export file alone does NOT count as wired — find a real call/render site.
- Route handler defined but not registered = not wired.
- Feature flag permanently off = not wired; note the flag in the report.

## Level 4b: UI/Browser & Mobile Workflow Verification (Web & Mobile Adapters)

Applicable when the adapter is Web/UI (`nextjs`, `angular`) or Mobile (`flutter`) and the acceptance criterion touches routes, screens, components, forms, or user-visible workflows.

### 4 Core UI & Runtime Verification Checks

1. **Mounting & Clean Runtime**: Target route or mobile screen mounts without unhandled runtime exceptions, crash logs, or fatal console errors.
2. **DOM / Widget Tree Presence**: Critical elements specified in the AC (form fields, submit buttons, state badges, headers) are rendered in the DOM or Flutter widget tree with accessible identifiers (`key`, semantics, ARIA, `testID`).
3. **Interactive Path & State Transition**: User interaction (typing into input, clicking/tapping submit, modal open/close, gestures) triggers the expected state change and visual confirmation.
4. **Responsive / Form Factor Adaptability**: Layout renders correctly across target viewport widths or device form factors if mandated by AC (e.g. mobile drawer vs desktop sidebar, phone vs tablet).

### Tooling & Execution Options

- **Automated Web E2E:** Execute adapter-defined browser specs (e.g. `pnpm exec playwright test --grep "[feature]"`, `npm run e2e`).
- **Automated Mobile E2E:** Execute mobile flows using Maestro (`maestro test .maestro/[feature].yaml`) or Flutter integration tests (`flutter test integration_test/features/[feature]/ -d emulator-[ID]`).
- **Interactive Browser/Device Agent:** In agentic environments equipped with browser or emulator tools (e.g. Playwright MCP, Chrome DevTools MCP, or emulator driver), navigate to dev server or launch app on emulator, execute the user interaction flow, verify console logs/device state, and record verification evidence.
- **Smoke E2E per profile (ADR 0033):** `quick` → optional; `standard` → at least 1 smoke E2E spec covering the primary user flow (`UC-1`); `thorough` → 1 smoke E2E spec per active Use Case (`UC-1..N`), using Slice 1 UI selectors / API contracts. Individual `[e2e]`/`[api]` ACs lacking a dedicated spec or runner remain `PARTIAL` (`L4a/L4b: N/A`, never `FAIL`); E2E specs run once and re-run only when their files change (`verify-stamp.sh --input`); a failing spec gets at most 3 root-cause fixes (no `retry(N)`), then goes to `devflow/test-quarantine.md` and its ACs stay `PARTIAL` (`L4b: quarantined`).
- **No browser/device runner available:** If no automated E2E exists and no browser/device tool is configured or running, mark `L4b: N/A` (verdict PARTIAL).

## Procedure (per AC)

1. Locate implementing file(s) via `plan.md` → **Traceability** table (mandatory — makes this lookup free). Skip rows marked `[wont]` or `[retired]`.
2. Run levels in order; first failing level stops the chain for that AC.
3. **Clause Pinning & Break-It-to-Prove-It (`standard` / `thorough` profiles):**
   - Trace each clause of the AC to the exact test assertion (`test_file:line`) that pins it. "N tests cite this AC" or a green test suite alone is not proof.
   - **Break-it probe:** if a test assertion looks tautological or overly broad, mentally or temporarily invert the guard/return in the implementation file and confirm the test would fail. A test that passes either way proves nothing → **FAIL**.
   - **Canonical edges check:** verify tests cover the applicable edge from the table below:

| Domain | Canonical Edges to Test |
| --- | --- |
| **Numbers / Counts** | `0`, `1`, boundary `limit`, `limit + 1`, negative (`-1`) |
| **Dates / Times** | `today`, `yesterday`, timezone/day-boundary crossing |
| **Lists / Collections** | `empty ([])`, single element, `first` and `last` item |
| **Missing vs Zero** | Missing/unavailable input vs genuine `0` value |

4. Record verdict: **PASS** (all applicable levels pass + assertion pinned) · **FAIL** (any of 1–3 fails, 4a/4b executes and fails, or no assertion pins the AC) · **PARTIAL** (1–3 pass + pinned, 4a/4b is `N/A`).
5. AC with no Traceability row → **FAIL** (missing requirement — candidate for `devflow.backprop`).

## Report template — `verification.md`

Write to `devflow/features/[NNN]_[feature-name]/verification.md`:

```markdown
# Verification - [Feature Name]

**Feature:** [NNN]_[feature-name]
**Date:** [YYYY-MM-DD]
**Tree:** [<hash> from `verify-stamp.sh tree`, or `n/a` outside git]
**Result:** PASS | FAIL   (FAIL if any AC verdict is FAIL)

| # | Acceptance criterion | Files (Traceability) | Pinned Assertion (`file:line`) | L1 | L2 | L3 | L4a | L4b | Verdict |
|---|---------------------|----------------------|-------------------------------|----|----|----|-----|-----|---------|
| 1 | [criterion] | `path/file.ext` | `path/file.test.ext:42` | ✅ | ✅ | ✅ | ✅ | ✅ | PASS |

## Failures
(only if any FAIL)
- **AC [#]** failed **L[N]**: [evidence — file:line, stub signal, unpinned clause, console error, missing registration] → [fix pointer]

## Manual QA Steps
(include when feature touches UI or has any PARTIAL `L4: N/A` verdict; omit for backend/library features with full automated L4 coverage)
1. **Preconditions:** [required state, user role, or seed data]
2. **AC-[#] ([Scenario Title]):** [step-by-step action to perform] → **Expected:** [observable UI/system outcome]
```

## Gate rule

`devflow.test` sets `plan.md` `**Status:** tested` only when tests pass, `verification.md` **Result** is not FAIL, and `**Tree:**` matches current `verify-stamp.sh tree` (`n/a` outside git). `devflow.ship` input contract requires `verification.md` present with zero FAIL verdicts and matching `**Tree:**`.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Verifying forward from File List ("all files written = done") | Start from each AC; files are evidence, not the goal |
| Counting a passing unit test as Level 3 | Unit test imports the symbol directly; wiring means the app reaches it |
| Marking PARTIAL as PASS in summary | PARTIAL is explicit: runtime unproven; report it as such |
| Skipping verification because review was clean | Review is forward-looking; verification is goal-backward — different failure classes |
