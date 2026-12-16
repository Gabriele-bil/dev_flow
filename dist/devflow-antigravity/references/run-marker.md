# Run Marker (autonomous mode)

Split out of `state-machine.md` so a skill loads only the contract it needs; statuses, transitions and the state file schema stay there.

`.devflow-run.json` at project root — presence switches pipeline skills to **run mode**: behavior contract (autonomy policy, decision flags, discrepancy classes, disarm) in `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md`. This file owns the marker schema only.

Shared by two orchestrators, distinguished by `from`/`until` vocabulary:

- `devflow.run` — `from`/`until` ∈ `implement` | `beautify` | `test` | `ship`; `feature` known upfront (task.md + plan.md already exist)
- `devflow.auto` — `until: "pr"`; raw idea → `from: "task"`, `feature` `null` until its `task` step writes `task.md`, then updated in place; `task.md` / `plan.md` entry → `from` ∈ `plan` | `implement` | `beautify` | `test` | `ship` | `pr` (`skills/devflow-auto/references/entry-points.md`) with `feature` set at arm time; chains every step from `from` to open PR, stopping only on major discrepancies and recording minor discrepancies in the PR description

```json
{
  "active": true,
  "feature": "003_user-profile",
  "from": "task",
  "until": "pr",
  "orchestrator": "devflow.auto",
  "started_at": "2026-07-17T10:00:00Z",
  "ship_grader_iterations": 2,
  "ship_grader_iteration_count": 0
}
```

Lifecycle:

- Written by `devflow.run` Step 0 (after user confirmation) or `devflow.auto` Step 0 (immediately on execution) with `devflow-state.sh run arm --orchestrator <o> --from <x> --until <y> [--feature F]`; no other skill arms run mode. `run arm` refuses a stale marker (exit 2), adds the file to `.gitignore`
- Deleted by the owning orchestrator (`devflow.run` or `devflow.auto`) on every exit path (complete, contract failure, block, handoff) — `devflow-state.sh run disarm`; `run feature <NNN_name>` sets `feature` after `devflow.auto`'s task step (written by the `devflow-task` step-runner); `run status` prints it
- Never committed — the arming orchestrator appends it to `.gitignore` when present
- Stale marker (found at session start, no run in progress) → `devflow.resume` asks: continue interactively (delete marker) or re-arm the orchestrator named in `from`/`until` (`devflow.run` or `devflow.auto`); corrupted → `devflow-state.sh run disarm` (user-confirmed)

Optional fields, read by `devflow-ship` Step 4b (autonomous grader loop):

- `ship_grader_iterations` — max auto-resend cycles for a Required-only (zero Critical) Ship Gate verdict before surfacing the report instead of looping again. Absent → default 2.
- `ship_grader_iteration_count` — running counter for the current feature's ship gate, incremented by `devflow.ship` on each auto-resend (`devflow-state.sh run bump`, exit 3 at the cap), starting at 0 on every `run arm` (each run gets a fresh marker — `run arm` refuses an existing one, so a counter is never carried across runs). Critical findings ignore this counter entirely — they always hard-stop regardless of iterations remaining.
