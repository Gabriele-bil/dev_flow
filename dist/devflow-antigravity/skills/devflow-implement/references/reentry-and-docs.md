# Re-Entry (`--fix`), Long Sessions & Handoffs, and Step 7c Docs (`devflow.implement`)

Reference details extracted from `SKILL.md` to keep the main entrypoint compact across hosts.

## Re-entry mode (`--fix`)

Targeted rework after the plan was already implemented. Callers: `devflow.ship` fix loop, `devflow.backprop` Step 5, or user with explicit findings.

- **Input:** list of findings (`file:line` + description) or File List paths. Empty list → stop.
- **Entry:** `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" set plan implementing` (documented backward transition).
- **Scope:** edit only files named by findings (+ direct callers when the fix changes a contract). Never touch other `[done]` markers or re-implement untouched files; new file needed → add File List entry `[done]` + **Traceability** row + `## Deviations` entry.
- **Test ownership (ADR 0034):** `--fix` and `slice-implementer` MUST NEVER edit tests registered by `test-author` (`.test-owned` / `.checkpoint.json` `test_author_files`; enforced by `pre-scope-guard.sh` — denied in run mode, warned interactively). Disputed failing tests route to arbitration in `devflow.test` / `devflow.ship`.
- **Skip:** Step 3 branch creation (verify branch only) and Step 7 registry unless a shared element changed.
- **Exit:** run Steps 5–6 (`codegen`, `format`, `analyze`) on touched files, delta Step 7c only if public contracts/configs/routes/CLI changed, and exit via Step 8 (`**Status:** implemented`, beautify offered only if UI/conventions changed). Re-entry never skips `devflow.test`.

## Long sessions, resume & boundary handoffs (ADR 0031)

- **Unconsumed `handoff.md`** (`devflow/features/[NNN]_[feature-name]/handoff.md`, `**Consumed:** —`): read it first (Step 1), load `## Read first` before general reads, honor `## Carry forward`, then `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`.

- At each slice checkpoint (every 5 files on unsliced plans), mark the slice's **File List** entries `[done]` in one call: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" mark-done <path> <path> …`; also before writing a handoff.
- Written files not yet marked `[done]` are re-checked, not rewritten, on resume (`devflow.resume`; fallback without state: re-read `plan.md`, locate first `[pending]`, confirm before continuing). Never re-implement `[done]` files unless asked.
- Per `${DEVFLOW_PLUGIN_ROOT}/references/handoff-file.md` → **Boundary & user-pause protocol**:
  1. After `mark-done` + `checkpoint`, if `plan.md` File List exceeds `slice_break_files` (`## Sessions`, default `8`) and `[pending]` slices remain in interactive mode → write `handoff.md` (`--reason slice-boundary`), stop, and suggest `/clear` + `/devflow-implement`.
  2. On host compaction pressure → write `handoff.md` (`--reason context-pressure`), stop, instruct restart + `devflow.resume`.
  3. On user chat pause → mark completed files `[done]`, checkpoint, write `handoff.md` (`--reason user-pause`), and print restart command.

## Step 7c - Docs (`doc-keeper`, ADR 0035)

Sync consumer documentation **before** `devflow.test` (and before `set plan implemented`) so verification stamps remain valid:

1. Build doc packet: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-packet.sh" [NNN]` (`**Complexity:** quick` → pass `--mode quick`: broken-ref checks + `product-status` only, no new prose; `--fix` re-entry → skip unless fixed files touched public contracts, configs, routes, or CLI flags, in which case pass `--delta "<fixed files>"`).
2. When `docs-packet.sh` reports matched `sync`/`managed` targets or proposal triggers (`Decision flags` / `## Architecture impact`), dispatch `${DEVFLOW_PLUGIN_ROOT}/agents/doc-keeper.md` (`sonnet`; hosts without subagents → run inline bounded strictly to `.devflow-docs-packet.md` allowed paths). Doc-keeper writes only `sync`/`managed` paths in `devflow/config.md` `## Docs` (never ADRs or `ARCHITECTURE.md` directly) and appends `propose` items to `devflow/features/[NNN]_[feature-name]/docs-proposals.md`.
3. If `devflow/docs/` or `devflow/context/` changed, run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-index.sh"`. If any doc outside `devflow/` changed (`README.md`, `docs/`, `CHANGELOG.md`), re-run `verify-stamp.sh run format` (when configured). Record telemetry: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/docs-packet.sh" log [NNN] --updated <n> --proposed <n>`.
