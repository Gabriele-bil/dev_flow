# Goal-Backward Verification (`devflow.test` Step 6b)

**`--changed <files>`** (ship fix loop, `quick`/`standard`): re-verify only ACs whose **Traceability** files intersect the list; copy other rows from existing `verification.md` unchanged and note `carried over` in evidence. Missing `verification.md` or `thorough` → full verification.

After all tests pass, verify **backwards from the spec** per `${DEVFLOW_PLUGIN_ROOT}/references/verification-levels.md`:

1. Locate implementing file(s) for each `task.md` AC via `plan.md` → **Traceability**.
2. Run L1–L3 via targeted lookups (one index query or `grep -n` per symbol/registration/caller; L2 stub scan = `grep -nE 'TODO|FIXME|not implemented|placeholder'` over Traceability files; never full-file reads):
   - **Level 1 (Existence)**: file on disk, symbol defined, route present.
   - **Level 2 (Substantive)**: no stubs, placeholders, or hardcoded returns.
   - **Level 3 (Wired)**: reachable in app flow, registered route/provider, not dead code.
   - **Level 4a (Runtime CLI/API)**: execute adapter `Verify (runtime)` target or integration spec.
   - **Level 4b (UI / Browser & Mobile Workflow)**: Web (`nextjs`, `angular`) and Mobile (`flutter`) → Playwright/e2e target, Maestro flow, or browser/device agent flow verifying mounting, interactions, clean transitions, zero crashes/console errors.
   - Depth per profile: `quick` → L1–L3; `standard` → L1–L3 + L4 when defined + clause pinning (`file:line`); `thorough` → L4 mandatory (missing → PARTIAL) + break-it probe & canonical edges.
   - **"None left" ACs:** run exact search command in Traceability row; verify zero hits outside documented allow-list (any remaining hit = **FAIL**).
3. Ensure `format` stamp is fresh, capture `TREE=$(bash "${DEVFLOW_PLUGIN_ROOT}/scripts/verify-stamp.sh" tree 2>/dev/null || echo "n/a")`, and write `devflow/features/[NNN]_[feature-name]/verification.md` with `**Tree:** $TREE` using `verification-levels.md` template (including `Pinned Assertion (file:line)` + `## Manual QA Steps` for UI or PARTIAL `L4: N/A`).
4. Any **FAIL** verdict → do NOT set `tested`; fix or report (`devflow.backprop` for spec gap).
