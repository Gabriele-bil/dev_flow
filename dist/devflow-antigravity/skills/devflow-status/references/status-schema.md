# Status Schema — `devflow.status --json`

Machine-readable pipeline status for CI and scripts. `devflow.status --json` runs `scripts/status-json.sh` and outputs the JSON object only — no prose, no dashboard.

## Output object

```json
{
  "schema_version": 1,
  "generated_at": "2026-07-17T10:00:00Z",
  "adapter": "flutter",
  "app": "",
  "feature": "003_user-profile",
  "plan_path": "devflow/features/003_user-profile/plan.md",
  "plan_status": "implementing",
  "next_step": "devflow.implement",
  "complexity": "standard",
  "progress": { "done": 4, "pending": 6, "total": 10 },
  "pending_files": ["lib/features/profile/profile_page.dart"],
  "checkpoint_present": true,
  "state_drift": false,
  "quarantined_tests": 0,
  "health": "healthy"
}
```

| Field | Source | Notes |
| --- | --- | --- |
| `schema_version` | constant `1` | bump on breaking change to this file |
| `generated_at` | emitter run time (UTC ISO-8601) | not `.devflow-state.json` `saved_at` |
| `adapter` | `devflow/config.md` `**Adapter:**` line (single-app) or `## Apps` table row for the resolved app (monorepo) | `"unknown"` when unparsable |
| `app` | `plan.md` `**App:**` line | `""` in single-app repos (no `## Apps` table) |
| `feature`, `plan_path` | `state-machine.md` → **Active feature resolution** | explicit argument wins |
| `plan_status` | `plan.md` `**Status:**` (authoritative) | legal values: `state-machine.md` |
| `next_step` | status → step mapping in `state-machine.md` | |
| `complexity` | `plan.md` `**Complexity:**` profile | `"standard"` when tag missing |
| `progress`, `pending_files` | `[done]`/`[pending]` markers in File List | |
| `checkpoint_present` | `.checkpoint.json` existence in feature dir | surviving file = interrupted work |
| `state_drift` | `plan_status` ≠ `.devflow-state.json` `plan_status` | informational — plan.md wins |
| `quarantined_tests` | `devflow/test-quarantine.md` entry count (`0` when absent) | E2E specs still failing after 3 fix attempts + pre-existing baseline flakes (ADR 0033 amended) |
| `health` | validation below | `healthy` / `no-pipeline` / `inconsistent` |

## Exit codes

| Exit | `health` | Condition |
| --- | --- | --- |
| 0 | `healthy` | plan exists, status legal, markers consistent |
| 1 | `no-pipeline` | no `devflow/config.md`, or resolved feature has no `plan.md` (none resolved, or not yet planned) |
| 2 | `inconsistent` | status not in `state-machine.md` tables, or status `implemented`+ with `[pending]` entries remaining |

`state_drift: true` alone does NOT set exit 2 — state file is a derived cache; `plan.md` wins.

## Emitter script

Run by `devflow.status` Step 0 (`--json`) and `Learnings:` (`--learnings`):

- `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-status/scripts/status-json.sh" [feature]` — requires `jq`; emits schema_version 1 JSON and exits `0` (`healthy`), `1` (`no-pipeline`), or `2` (`inconsistent`).
- `bash "${DEVFLOW_PLUGIN_ROOT}/skills/devflow-status/scripts/status-json.sh" --learnings` — emits the one-line `Learnings:` summary when `.devflow-learnings.jsonl` or `.devflow-instincts.yaml` exists.

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Adding fields without bumping `schema_version` | Additive fields OK at same version; renamed/removed/retyped fields → bump + document |
| Emitting prose around the JSON in `--json` mode | Single JSON object on stdout, nothing else — consumers parse it |
| Reading `.devflow-state.json` as the status source | plan.md is authoritative; state file only feeds `state_drift` |
| Exit 2 on `state_drift` alone | Drift is informational; exit 2 reserved for real corruption |
