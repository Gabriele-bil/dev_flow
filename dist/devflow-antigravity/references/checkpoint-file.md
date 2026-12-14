# Checkpoint File (per feature)

Split out of `state-machine.md` so a skill loads only the contract it needs; statuses, transitions and the state file schema stay there.

`devflow/features/[NNN]_[name]/.checkpoint.json` — working context `[done]` markers cannot hold: mid-implement decisions, constraints discovered, errors already tried. Surviving file = interrupted-work signal.

Schema (6 fields max — no engine-oriented extras):

```json
{
  "step": "devflow.implement",
  "slice": "Slice 2 — state + data flow",
  "decisions": ["repository pattern over direct client — matches registry precedent"],
  "constraints": ["API rate limit 10 req/s — batch calls"],
  "errors_tried": ["mock returned null: fixed provider override, not the model"],
  "updated_at": "2026-07-17T10:00:00Z"
}
```

Lifecycle:

- Written by `devflow.implement` at each slice boundary (Step 4) and by `devflow.test` after each failed retry cycle
- Read by `devflow.resume` (Step 1, Step 2b diagnosis)
- Deleted by `devflow.pr` before staging (Step 2) — never committed
- Atomic rewrite: write `.checkpoint.json.tmp` → `mv`

Write it with `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" checkpoint [F] --step <step> --slice "<slice>" --decision "<d>" --constraint "<c>" --error "<error tried>"` (each array flag repeatable). Arrays are appended, never replaced; `step`/`slice` only when passed. Skipped when `jq` is missing.
