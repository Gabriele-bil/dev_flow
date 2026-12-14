# Parallel Slice Orchestration (`devflow.implement` Step 4, ADR 0032)

DAG scheduler for `devflow.implement` when `**Complexity:**` is `standard`/`thorough`, `--sequential` is absent, host supports subagents, and `devflow-state.sh waves --json` returns ≥2 slices in at least one wave. Supports **availability-queue** scheduling (`scheduling: availability`, default per Doc 16 Fase 5) and optional **wave-barrier** fallback (`scheduling: wave`).


## Mode selection (Step 4)

- `--slice <N>` → **slice-by-slice mode**: implement only `Slice <N>` (after confirming its `deps:` slices are `[done]`), run Step 5–6 checks and slice checkpoint, mark `Slice <N>` entries `[done]`, keep `plan.md` `**Status:** implementing` while `[pending]` slices remain, and stop for human review with a proposed commit subject (never commit automatically during implement).
- `--sequential` → force classic linear Step 4 even when `waves` has parallel slices.
- **Orchestrated DAG mode** (default on `standard`/`thorough` interactive runs when `--sequential`/`--slice` are absent, host supports subagents, and `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN] --json` has ≥2 slices in at least one wave): confirm DAG once, implement `Slice 1` in main context, schedule `.ready_slices` via an availability queue (`scheduling: availability` default; `wave` barrier via `## Parallelism`) dispatching `${DEVFLOW_PLUGIN_ROOT}/agents/slice-implementer.md`, mark each completed slice `[done]` to unlock dependents immediately, run final Step 5–6 checks on drain, and reconcile `DEVIATIONS:`/`FLAGS:`/`REGISTRY:` in the orchestrator. Protocol below.
- **Sequential mode** (`quick` profile, `--sequential`, unsliced plan, single-slice waves, or host without subagents): implement all files from the plan in the exact order defined in the **File List**. Slice headings carrying `deps:` annotations: enter a slice only when every listed dep slice is fully `[done]` — File List order already satisfies this on sequential plans; the annotation matters when slices were reordered or a dep slice still has `[pending]` entries.

## Pre-conditions & Fallback

- **Sequential fallback:** `quick` profile, `--sequential` flag, unsliced plan (`waves` empty), single-slice waves only, or host without subagents → run classic sequential Step 4 (`Mode: single context` when host lacks subagents).
- **Disjointness gate:** `devflow-state.sh lint plan [NNN]` already verified no parallel (non-ancestor) slices share a File List path.
- **Parallelism config (`## Parallelism`, P6):** optional `devflow/config.md` `## Parallelism` keys:
  - `scheduling`: `availability` (default — dispatch ready slices as each dependency finishes) or `wave` (barrier per wave).
  - `max_slices`: max concurrent slice slots (default `3`), never exceeding `DEVFLOW_MAX_FANOUT` (default `5` in `hooks/pre-agent-fanout-cap.sh`).

## Availability-Queue Execution Protocol (`scheduling: availability` default)

1. **Inspect DAG & confirm once (interactive):** run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN] --json`. Show `Parallel waves: ...` and scheduling mode (`availability` vs `wave`), and confirm once with user before `Slice 1` (`--sequential` overrides to linear).
2. **Slice 1 (contracts):** implement `Slice 1` in the **main context** (holds architecture/contract overview). Call `devflow-state.sh mark-done <Slice 1 paths>`, `checkpoint`, and run Slice 1 Step 5–6 checks (`codegen` if triggered → `format` → `analyze`).
3. **Continuous DAG queue (`concurrency_cap = min(max_slices, DEVFLOW_MAX_FANOUT)`):**
   - Query `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN] --json` and inspect `.ready_slices` (slices not yet `done` whose every `deps:` slice is `[done]`).
   - Dispatch ready slices up to available free slots (`concurrency_cap - in_flight`); if extra slots remain while dispatching a single slice, `[P]` leaves inside that slice may fill remaining slots per `references/build-discipline.md`:
     - Claude Code: `Agent`, `subagent_type: "devflow:slice-implementer"`, `model` from `[route: light|mid|strong]` (`haiku`/`sonnet`/`opus`, default `sonnet`).
     - Antigravity: `invoke_subagent`, subagent `slice-implementer`, `Workspace: 'inherit'`, `Model` from `[route:]` (`light`→`flash_lite`, `mid`→`inherit`, `strong`→`pro`). If `invoke_subagent` blocks sequentially, dispatch ready slices in dependency order.
   - Prompt includes: `Slice: N`, `Files owned` (exact File List paths), `Contracts` (Slice 1 files + completed direct `deps:` contracts), verbatim 4-part briefs, `Carry forward` constraints, `Playbook:` subset (when `devflow/playbook.md` exists, via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/playbook.sh" query --plan devflow/features/[NNN]_[name]/plan.md --slice <N> --step implement --max 3 --feature [NNN]`), adapter + app dir + `steps/implement.md` path, and hard prohibition on `plan.md`/state/global stamps.
4. **On each completed slice (`SLICE: N · ...` — incremental backfill):**
   - Reconcile its `DEVIATIONS:`, `FLAGS:`, and queued `REGISTRY:` entries into `plan.md` in the orchestrator.
   - Verify no out-of-slice files were modified (`git status --porcelain`).
   - Mark Slice `N` `[done]` immediately (`devflow-state.sh mark-done <slice N paths>` + `slice-log`), refresh `checkpoint`, and re-query `devflow-state.sh waves [NNN] --json` so any downstream slices newly listed in `.ready_slices` dispatch immediately into the freed slot without waiting for slower sibling slices.
   - Honor `slice_break_files` (`## Sessions`): if total File List > threshold, write `handoff.md --reason slice-boundary` once in-flight slices settle and stop proposing `/clear`.
5. **Drain & final verification:** when no `ready_slices` or `in_flight` slices remain (or after each wave barrier when `scheduling: wave`):
   - Run Step 5 (`codegen` if touched files match triggers) → Step 6 (`verify-stamp.sh run format -- ...`, then `analyze` / `lint`).
   - Analyze failure: map `file:line` to owning slice and re-dispatch **only** affected slice(s) with error lines (`--fix` prompt); contract/unattributable errors fixed directly in orchestrator context.

## Failure & Escalation (Per Slice)

| Event | Action |
| --- | --- |
| `SLICE: N · failed` | Auto-escalate tier once (`light → mid → strong`) and re-dispatch slice `N` |
| Failed at `strong` | Apply `${DEVFLOW_PLUGIN_ROOT}/references/escalation-ladder.md` Level 2–3 in orchestrator; independent ready/in-flight slices continue |
| `SLICE: N · blocked` | Pause slice `N` and its downstream DAG dependents; allow independent `.ready_slices` to complete, then apply Level 4/5 (`handoff write --reason blocked`) |
| No `SLICE:` line (crash/max-turns) | Inspect `git status` + partial files on disk; **never** auto-redispatch the same slice more than once |
