# Mockup Spec as Source (`devflow.task` Step 3)

Source file `devflow/mockups/[slug]/spec.md`, written by `devflow.mockup` (ADR 0053): per-page actions with fake handlers in code marked `MOCK(P-NN.AN)` and their real logic in `### P-NN.AN` blocks.

- **Scope:** one page group per task (pages sharing data and flow); a spec spanning 3+ PRs → `devflow.blueprint` with the spec as source.
- **Use cases:** cite page and action IDs — `UC-1 (P-03.A2) — Owner archives a pet`. Information blocks → Read UCs; `fake` mutations/submits → Write UCs.
- **Acceptance criteria:** lift each `### P-NN.AN` block — `Acceptance` lines as-is, plus one AC per `Errors` cause, one negative AC per `Permissions` restriction, loading/empty/error states from the page's `States` line.
- **Unknowns:** spec `## Open questions` rows touching the scope are `user-decision` (Step 4); `(assumed)` lines → `## Assumptions & Risks` as `[safe-default]`.
- **Contracts:** spec `## Contracts` rows are `proposed` — copy them as assumptions, never as decided API.
- **Subtask (always):** replace the fakes for the cited IDs and flip their rows to `real` in the spec — verified by `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/mock-ledger.sh" residual <code_root> --ids <IDs>` exit 0 (`code_root:` from the spec frontmatter).
