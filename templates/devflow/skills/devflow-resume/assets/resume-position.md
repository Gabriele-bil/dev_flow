# Resume Position Template (`devflow.resume` Step 3)

```text
📍 Resume position

Feature:       [NNN]_[feature-name]
App:           [app]   <!-- monorepo only, from plan.md's App field; omit line in single-app -->
Plan status:   [status]  →  next: [next_step]
Progress:      [done]/[total] files done
First pending: [file path, if mid-implement]
Checkpoint:    [slice + last decision + last error tried, if .checkpoint.json present]
Handoff:       [Reason + Next action from handoff.md; note if already consumed/outdated]
Read first:    [bullets from handoff.md ## Read first, if present]
Carry forward: [bullets from handoff.md ## Carry forward, if present]
Open questions:[bullets from handoff.md ## Open questions, if present]
[Drift note, if state file resynced] · [Drift: <planned files changed since Verified at>, if any] · [Unblocked: blocked → <status>, if Step 2b ran]
[Stale run marker found — resume interactively (disarm .devflow-run.json) or re-arm devflow.run / devflow.auto?, if present]

Confirm position and consume handoff to proceed with [next_step]? (yes / no / different step)
```
