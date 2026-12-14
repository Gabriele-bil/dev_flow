# Pipeline State Machine

Single source of truth for DevFlow statuses and transitions. Cited by `references/orientation.md`, `devflow-status`, `devflow-resume`, and `hooks/pre-compact.sh`. Do not invent statuses outside this file.

## Where state lives

| Artifact | Field | Written by |
| --- | --- | --- |
| `task.md` | `**Status:**` | `devflow.task`, `devflow.pr` |
| `plan.md` | `**Status:**` + `[done]`/`[pending]` markers | pipeline skills at step boundaries |
| `devflow/adr/ADR-NNN-[title].md` | `**Status:**` (Accepted/Proposed) | `devflow.discover` |
| `.devflow-state.json` | derived cache — schema in **State file schema** below | `hooks/pre-compact.sh`, `hooks/post-task-create.sh`, skills via **Writing state** |
| `.devflow-observe-state.json` | hook counters (tool calls, session id, turn timing) | hooks only — skills never read or write it |
| `devflow/features/[NNN]_[name]/.checkpoint.json` | working context (step, slice, decisions, errors_tried) | `devflow.implement` (slice boundaries), `devflow.test` (retry loops); deleted by `devflow.pr` |
| `.devflow-run.json` | autonomous-run marker (feature, from, until) | `devflow.run` Step 0 or `devflow.auto` Step 0 (`devflow-state.sh run arm`); deleted at every run exit |
| `devflow/features/[NNN]_[name]/handoff.md` | session handoff (generated `## State` + narrative `Done this session`, `Next action`, `Read first`, `Carry forward`, `Open questions`, `Dead ends`; also carries Level 5 stuck-report) | pipeline skills via `devflow-state.sh handoff write`; marked `**Consumed:**` via `handoff consume`; deleted by `devflow.pr` |

`plan.md` is authoritative; `.devflow-state.json` is a derived cache. On conflict → trust `plan.md`, resync via `devflow.resume` (`devflow-state.sh sync`).

## State file schema

`.devflow-state.json` at project root. Canonical keys:

```json
{
  "feature": "003_user-profile",
  "feature_path": "devflow/features/003_user-profile",
  "app": "web",
  "branch": "feat/003_user-profile",
  "task_status": "draft",
  "plan_status": "implementing",
  "next_step": "devflow.implement",
  "progress": { "done": 4, "pending": 6, "total": 10 },
  "saved_at": "2026-07-17T10:00:00Z",
  "next_feature_number": 4
}
```

| Key | Type | Notes |
| --- | --- | --- |
| `feature` | string | feature dir name `NNN_name` — canonical key |
| `feature_path` | string | `devflow/features/NNN_name` |
| `app` | string | monorepo only (`**App:**` of the feature); omit in single-app repos |
| `branch` | string | `task.md` `**Branch:**` |
| `task_status` | string | `task.md` `**Status:**` (task statuses below) |
| `plan_status` | string | `plan.md` `**Status:**` (plan statuses below); absent before plan |
| `next_step` | string | `devflow.<step>` per status table |
| `progress` | object | `{done, pending, total}` File List markers |
| `saved_at` | string | ISO-8601 UTC of last write |
| `next_feature_number` | int | next free `NNN`; readers also accept legacy string form (`"004"`) |
| `plan_path` | string | snapshot by `hooks/pre-compact.sh` — workspace-relative `plan.md` |
| `done_files` / `pending_files` | string[] | snapshot by `hooks/pre-compact.sh` — File List paths per marker; read by `devflow.resume` |

Rules:

- `active_feature` = legacy alias of `feature`. Read `.feature // .active_feature`; never write it (snippet below deletes it on write).
- Merge, never overwrite: each writer sets only keys it owns; unknown keys preserved.
- Hook counters (tool-call count, session id, turn timing) live in `.devflow-observe-state.json`, owned by hooks — skills never read or write it.

## Active feature resolution

Every skill/command needing "the active feature" without explicit argument uses this order — never "highest `NNN`", "latest", or "most recently modified":

1. **Explicit argument** — feature dir (`NNN_name`), `NNN`, or path to its `task.md`/`plan.md`.
2. **State file** — `.feature // .active_feature` from `.devflow-state.json`, when `devflow/features/<feature>/` exists and feature not terminal.
3. **Lowest-numbered open feature** — ascending `devflow/features/[NNN]_*/`, first one that is:
   - not terminal (terminal = `plan.md` Status `pr-opened`, or no `plan.md` and `task.md` Status `done`)
   - not `blocked` (`plan.md` Status)
   - unblocked (every `TASK-NNN` in `task.md` `**Blockers:**` is terminal; `none`/absent = unblocked)
4. **Ask user** — nothing resolves, or user intent contradicts the result. List open features (`NNN_name` + status).

Resolved feature must still pass the calling skill's input contract (e.g. `devflow.implement` needs `plan.md` Status `ready`/`implementing`). Contract fails → stop, report feature + status, suggest the step it needs — never hop silently to another feature. Status always read from `plan.md` (then `task.md`), never from the state file.

Script form (steps 1–3): `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" resolve [argument]` — prints `NNN_name`; exit 1 → step 4.

## task.md statuses

```text
draft → done
clarified → done      (legacy: features created before devflow.clarify was folded into devflow.task — read, never written)
```

## plan.md statuses

| Status | Meaning | Set by | next_step |
| --- | --- | --- | --- |
| `ready` | Plan approved, not started | `devflow.plan` Step 5 | `devflow.implement` |
| `implementing` | Implement in progress (first pass or `--fix` re-entry) | `devflow.implement` entry (Step 4) / re-entry mode | `devflow.implement` (resume) |
| `implemented` | All File List entries `[done]` | `devflow.implement` exit (Step 8) | `devflow.test` — beautify is an optional step offered at implement exit, not a command |
| `beautified` | Beautify step applied | `devflow-beautify` exit (Step 6) | `devflow.test` |
| `tested` | Tests pass + `verification.md` has no FAIL | `devflow.test` exit (Step 7) | `devflow.ship` |
| `shipped` | Ship gate passed | `devflow.ship` Step 5 | `devflow.pr` |
| `pr-opened` | PR open toward the repo base branch (`devflow-state.sh base`) | `devflow.pr` Step 6 (committed & pushed) | `devflow.task` (pipeline complete — next feature) |
| `blocked` | Escalation ladder Level 5 | any skill per `references/escalation-ladder.md` | `devflow.resume` |

## Legal transitions

```text
ready → implementing → implemented → beautified → tested → shipped → pr-opened
beautify declined, `quick` profile, hotfix fast-track: ready → implementing → implemented → tested → shipped → pr-opened
any active status → blocked          (escalation ladder Level 5)
blocked → <reset status> | ready  (devflow.resume Step 2b, user-confirmed plan.md reset)
implemented | beautified | tested | shipped → implementing   (devflow.implement --fix re-entry)
implemented | beautified | tested | shipped → ready          (devflow.plan --revise re-entry, user-confirmed)
tested | shipped requires verification.md with zero FAIL verdicts and **Tree:** matching verify-stamp.sh tree (n/a outside git); shipped records **Shipped tree:** <hash> in plan.md
```

Backward transitions — always written to `plan.md`, never silent:

- `implemented`+ → `implementing` — `devflow.implement --fix` re-entry. Callers: `devflow.ship` fix loop (user chose fix, or run-mode grader loop), `devflow.backprop` Step 5 (user-confirmed). Re-entry then walks forward again: `implemented → beautified → tested` (`devflow.ship` fix loop: `implemented → tested`, beautify skipped) — `verification.md` always regenerated
- `implemented`+ → `ready` — `devflow.plan --revise` re-entry (user-confirmed from `devflow.ship` `Rework: plan` finding; `implementing → ready` requires explicit user confirmation + `set plan ready --force`). Touched `[done]` File List entries reset to `[pending]`; `## Deviations` history preserved; `**Plan reworks:**` incremented; `verification.md` invalidated mechanically by tree hash
- `blocked` → reset status — `devflow.resume` Step 2b, user-confirmed (table below)

## Unblock reset table

Used by `devflow.resume` Step 2b for `blocked`, an invalid status, `implemented`+ with `[pending]` entries left, or `tested`/`shipped` without a valid `verification.md` (missing, Result FAIL, or `**Tree:**` mismatch → reset as if blocked during `devflow.test`):

| Blocked during | Reset `plan.md` Status to | Resume step |
| --- | --- | --- |
| `devflow.implement` | `implementing` (`ready` when no `[done]` yet) | `devflow.implement` |
| beautify step | `implemented` | `${DEVFLOW_PLUGIN_ROOT}/skills/devflow-beautify/SKILL.md` (re-offered, user may decline → `devflow.test`) |
| `devflow.test` | `beautified` (`implemented` when beautify was skipped) | `devflow.test` |
| `devflow.ship` | `tested` | `devflow.ship` |
| unknown | `[pending]` left → `implementing`; all `[done]` → `implemented` | per status table |

## Writing state

Skills never edit `**Status:**` lines or state JSON by hand — `scripts/devflow-state.sh` writes the markdown and merges the cache in one call, identical on both hosts. Run from the project root; `[F]` = feature argument (omitted → **Active feature resolution**):

| Command | Effect |
| --- | --- |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan <status> [F]` | `plan.md` `**Status:**` + cache (`plan_status`, `next_step`, `progress`, `branch`, `app`, `next_feature_number`). Refuses (exit 2) an illegal transition, and `tested`/`shipped` without `verification.md`, with Result FAIL, or with missing/mismatched `**Tree:**`; `shipped` records `**Shipped tree:** <hash>` in `plan.md` |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" set task <status> [F]` | same for `task.md` (`task_status`) |
| `… set plan <status> [F] --force` | user-confirmed backward reset outside **Legal transitions** (`devflow.resume` Step 2b, re-plan) |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" mark-done <path> [F]` | File List entry `[pending]` → `[done]`, progress refreshed |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" sync [F]` | rebuild the cache from `plan.md`/`task.md` (after writing a new `task.md`/`plan.md`; `devflow.resume` on drift) |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" drift [F]` | compare `plan.md` File List paths against `git diff <Verified-at-sha>..HEAD`; lists changed planned files or `drift: clean` |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" check-shipped [F]` | compare working tree against `plan.md` `**Shipped tree:**`; exits 2 on missing field or mismatch (hard stop before PR commit/push) |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" lint plan [F]` | deterministic `plan.md` structure lint (`**Status:**`, Traceability, File List markers/paths, placeholders, slice test targets); exits 2 with `file:line` findings |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" status [F]` | one line: statuses, next step, progress |
| `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff write\|show\|consume\|lint` | write/read/consume/lint extended `handoff.md` (`write` generates `## State`, carries forward unresolved `Open questions`/`Dead ends`; `consume` sets `**Consumed:** <ts>` instead of deleting) |

Merge, never overwrite: unknown keys preserved, legacy `active_feature` dropped. No `jq` → markdown still written, cache skipped. Corrupt cache → delete it, `sync` (`devflow.resume`). Full snapshot (file lists) still refreshed by `hooks/pre-compact.sh` at compaction.

## AC fingerprint (ADR 0045)

`devflow-state.sh set plan ready` (first plan or `--revise`) writes `**AC fingerprint:** <hash>` in `plan.md` — a hash of `task.md` `## Acceptance Criteria`, checkbox state ignored. `set plan tested` and `set plan shipped` refuse when the current ACs hash differently (exit 2), unless `--force` (user-confirmed). `devflow-state.sh backprop` re-records it, because backprop is the sanctioned way ACs change. `devflow-state.sh ac-check [F]` prints the comparison (exit 2 on change) for skill input contracts. Plans without the field (written before ADR 0045) are not checked.

## Checkpoint, run marker, handoff

Each has its own file — read only the one the step needs:

| File | Contract |
| --- | --- |
| `devflow/features/[NNN]_[name]/.checkpoint.json` | `${DEVFLOW_PLUGIN_ROOT}/references/checkpoint-file.md` — schema, lifecycle, `devflow-state.sh checkpoint` |
| `.devflow-run.json` | `${DEVFLOW_PLUGIN_ROOT}/references/run-marker.md` — schema, lifecycle, grader-loop fields (behavior: `run-mode.md`) |
| `devflow/features/[NNN]_[name]/handoff.md` | `${DEVFLOW_PLUGIN_ROOT}/references/handoff-file.md` — template, lifecycle, **Boundary & user-pause protocol** (ADR 0031) |

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Inventing a status (`in-review`, `wip`) | Only statuses in this file; new status = edit this file first |
| Skipping a status ("implement + beautify in one go") | Each boundary writes its status — resume and hooks depend on it |
| Editing `.devflow-state.json` or `**Status:**` by hand | `devflow-state.sh set`; state file is derived cache |
| Setting `tested` with FAIL verdicts in `verification.md` | FAIL = not tested; fix or backprop first |
| Editing code after verification/ship without re-running test+ship | Tree-bound verification (`**Tree:**`, `**Shipped tree:**`) refuses `tested`/`shipped` and blocks `devflow.pr` |
| Committing `.checkpoint.json` | `devflow.pr` deletes it before staging; checkpoint is session context, not project history |
| Treating a stale `.devflow-run.json` as active autonomy | Run mode dies with its session; resume asks before re-arming |
| Writing handoff.md as a log dump or >60 lines | Script owns `## State`; narrative ≤60 lines (`handoff lint`), next session needs delta + `Read first` |
| Rewriting checkpoint wholesale each slice (losing prior decisions) | `devflow-state.sh checkpoint` appends; never write the file by hand |
