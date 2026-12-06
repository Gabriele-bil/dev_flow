# Escalation Ladder

Unified failure-handling ladder for `devflow.implement`, `devflow.beautify`, `devflow.test`.
Replaces per-skill "retry 3× then stop" clauses. Bounded at every level — no infinite loops, no silent stalls.

## Ladder

| Level | Trigger | Action |
| --- | --- | --- |
| **1 — Bounded retry** | Command or test fails | Max **3 attempts**. Each attempt must change something material (fix, mock setup, root cause) — never rerun unchanged |
| **2 — Debug mode** | 3 failed attempts | Stop patching. Read **full** error output. Form ONE explicit hypothesis. Design minimal probe (log line, isolated run, single-file test). Max **2 hypotheses** |
| **3 — Re-approach** | 2 failed hypotheses | Reread `task.md` + `plan.md`. Question the plan step — wrong file order, missing dependency, flawed local decision. For a deviation **confined to the current entry**, log in `plan.md` → `## Deviations` the moment settled |
| **4 — Decompose** | Re-approach fails | Split current slice into smaller sub-steps in `plan.md` **File List** (user approves). Retry smallest step first. **Run mode:** no approval channel — skip to Level 5 (re-planning is a human decision) |
| **5 — Block** | Identical error text across 2 consecutive rounds, or Level 4 exhausted | Set `plan.md` `**Status:** blocked` (`devflow-state.sh set plan blocked`). Write stuck-report to `handoff.md` (`devflow-state.sh handoff write [F] --step <step> --next devflow.resume --reason blocked --body -`), AND emit stuck-report to user. Never falsify progress |

## Level rules

- Levels are strictly ordered — no skipping down (retry #7 disguised as "debug"), no skipping up (blocking before retries spent).
- Attempt counter resets per distinct failure, not per session. Same error after "fix" = same failure, counter continues.
- "Identical error text" = same error class + message; line numbers may differ.
- Level 3 deviations require user visibility: state old approach → new approach → reason.
- **Shape-changing workaround (immediate stop):** a workaround that adds files/areas not in the File List, changes a contract later slices or ACs rely on, delivers other than the entry's 4-part brief, or abandons the prescribed approach bypasses Levels 1–3 — **stop immediately** (whatever the attempt count) and jump to Level 4 (interactive: user approves a plan change) or Level 5 (run mode: block — re-planning is a human decision).
- **Keep/discard edit accounting:** at Level 5, report every file edited so far with a `keep` or `discard` verdict; mark any `## Deviations` line from a failed approach `[discarded]` so `devflow.resume` does not treat it as outranking the plan. Never revert edits on your own.

## Stuck-report format (Level 5)

Persist in `devflow/features/[NNN]_[feature-name]/handoff.md` via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write [F] --step <step> --next devflow.resume --reason blocked --body -` (so `devflow.resume` finds it across restarts) **and** emit to the user:

```text
🛑 BLOCKED: [step] on [feature]

Failure:    [command/test + exact error, 1-3 lines]
Attempts:   [N] retries, [N] hypotheses tested
Tried:      [bullet per approach + why it failed]
Suspicion:  [best current theory, marked as unverified]
Plan state: [done]/[pending] counts; deviations logged: [yes/no]
Edits:      [each touched file → keep | discard (reason); never reverted automatically]
Playbook candidate: [AP-NNN title (scope · fix) | none]

Options:
  1. [most promising manual intervention]
  2. [alternative — e.g. re-plan the slice]
  3. Waive this step with documented exception
```

When `Playbook candidate` identifies a known, reproducible AI anti-pattern (and `devflow/playbook.md` exists), record it automatically (`--status candidate --source ladder`).

## Cross-model rescue & Subtask Tier Auto-Escalation

- **Subtask route escalation (`[route: light | mid | strong]`):** When a slice or file entry tagged `[route: light]` or `[route: mid]` in `plan.md` exhausts Level 1 (3 failed attempts), automatically escalate execution one tier up (`light → mid`, `mid → strong` per `${DEVFLOW_PLUGIN_ROOT}/references/model-selection.md`) before entering Level 3/4 re-planning.
- **Cross-model rescue (optional variant):** Hosts supporting per-agent model switching: at Level 2, one hypothesis may come from a fresh agent on a different model family (fresh perspective, zero shared context blind spots). Counts against the 2-hypothesis budget. Skip on hosts without model routing.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Retry #4+ with cosmetic variations | Level 1 caps at 3; move to debug mode |
| "Debugging" by adding speculative fixes | Level 2 = one hypothesis, one minimal probe |
| Deleting failing test to unblock | Never. Failing test is signal; escalate the ladder |
| Blocking without stuck-report | Report format is mandatory — user needs state to help |
| Same error twice, still retrying | Two identical rounds = Level 5, stop |
