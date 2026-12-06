# Parallel Slice Orchestration (`devflow.implement` Step 4, ADR 0032)

Wave-based DAG scheduler for interactive `devflow.implement` when `**Complexity:**` is `standard`/`thorough`, `--sequential` is absent, host supports subagents, and `devflow-state.sh waves --json` returns ≥2 slices in at least one wave.

## Pre-conditions & Fallback

- **Sequential fallback:** `quick` profile, `--sequential` flag, unsliced plan (`waves` empty), single-slice waves only, or host without subagents → run classic sequential Step 4 (`Mode: single context` when host lacks subagents).
- **Disjointness gate:** `devflow-state.sh lint plan [NNN]` already verified no parallel (non-ancestor) slices share a File List path.
- **Wave cap (`## Parallelism`, P6):** optional `devflow/config.md` `## Parallelism` key `max_slices` (default `3`), never exceeding `DEVFLOW_MAX_FANOUT` (default `5` in `hooks/pre-agent-fanout-cap.sh`).

## Wave Execution Protocol

1. **Inspect DAG & confirm once (interactive):** run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" waves [NNN] --json`. Show `Parallel waves: ...` and confirm with user before Wave 1 (`--sequential` overrides to linear).
2. **Wave 1 (`Slice 1`, contracts):** implement `Slice 1` in the **main context** (holds architecture/contract overview). Mark `Slice 1` `[done]` (`mark-done`), checkpoint (`devflow-state.sh checkpoint`), and run Wave 1 Step 5–6 checks (`codegen` if triggered → `format` → `analyze`).
3. **Waves ≥ 2 (parallel dispatch):** for each wave:
   - Chunk wave slices by `min(max_slices, DEVFLOW_MAX_FANOUT)` (if remaining slots remain inside a single-slice wave, `[P]` leaves may use remaining slots per `references/build-discipline.md`).
   - Dispatch `${DEVFLOW_PLUGIN_ROOT}/agents/slice-implementer.md` per slice simultaneously:
     - Claude Code: `Agent`, `subagent_type: "devflow:slice-implementer"`, `model` from `[route: light|mid|strong]` (`haiku`/`sonnet`/`opus`, default `sonnet`).
     - Antigravity: `invoke_subagent`, subagent `slice-implementer`, `Workspace: 'inherit'`, `Model` from `[route:]` (`light`→`flash_lite`, `mid`→`inherit`, `strong`→`pro`). If `invoke_subagent` blocks sequentially, dispatch slices one by one (retaining tier routing and clean context).
   - Prompt includes: `Slice: N`, `Files owned` (exact File List paths), `Contracts` (Slice 1 files), verbatim 4-part briefs, `Carry forward` constraints, `Playbook:` subset (when `devflow/playbook.md` exists, extracted deterministically via `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/playbook.sh" query --plan devflow/features/[NNN]_[name]/plan.md --slice <N> --step implement --max 3 --feature [NNN]`), adapter + app dir + `steps/implement.md` path, and hard prohibition on `plan.md`/state/global stamps.
4. **Collect & reconcile (orchestrator only):**
   - Append returned `DEVIATIONS:` and `FLAGS:` to `plan.md` in ascending slice order.
   - Queue returned `REGISTRY:` candidates for Step 7.
   - Verify no out-of-slice files were touched via `git status --porcelain`.
5. **Wave-end checks & state (once per wave):**
   - Run Step 5 (`codegen` if wave files match triggers) → Step 6 (`verify-stamp.sh run format -- ...`, then `analyze` / `lint`).
   - Analyze failure: map `file:line` to owning slice and re-dispatch **only** affected slice(s) with error lines (`--fix` prompt); contract/unattributable errors fixed directly in orchestrator context.
   - Call `devflow-state.sh mark-done <wave paths>` + `devflow-state.sh checkpoint --step devflow.implement --slice "Wave <W>" ...`.
   - Honor `slice_break_files` (`## Sessions`): if total File List > threshold and `[pending]` slices remain, write `handoff.md --reason slice-boundary` and stop proposing `/clear`.

## Failure & Escalation (Per Slice)

| Event | Action |
| --- | --- |
| `SLICE: N · failed` | Auto-escalate tier once (`light → mid → strong`) and re-dispatch slice `N` |
| Failed at `strong` | Apply `${DEVFLOW_PLUGIN_ROOT}/references/escalation-ladder.md` Level 2–3 in orchestrator; independent slices in the current wave still finish |
| `SLICE: N · blocked` | Pause slice `N` and downstream DAG dependents; let independent slices in current wave finish, then apply Level 4/5 (`handoff write --reason blocked`) |
| No `SLICE:` line (crash/max-turns) | Inspect `git status` + partial files on disk; **never** auto-redispatch the same slice more than once |
