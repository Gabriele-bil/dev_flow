# PR Body Template (`devflow.pr` Step 5)

```markdown
## Summary
[2-4 sentences describing what the feature does, why it was built,
and how it fits into the product.]

## Decisions worth knowing
[≤5 bullets: what was chosen or departed from plan.md, why (or "nothing records why — worth confirming"), and `path:line` in diff. Sourced from plan.md ## Deviations, ## Decision flags, Architecture decisions, and any `devflow/playbook.md` `candidate`/incremented entries added in this feature.]

## Review guide
- **Where judgment matters:** [files/ranges requiring careful human review and why]
- **Irreversible after merge:** [migrations, public API/contract changes, persisted data changes — or "none"]
- **Mechanical changes:** [remaining files grouped as mechanical wiring/renames/codegen]

## Autonomous Decisions & Discrepancies
<!-- Included when running under devflow.auto or when decision flags / discrepancies exist in plan.md / task.md -->
[List discrepancies, defensible defaults, `## Decision flags`, assumptions, non-critical review exceptions, and **Suggested ADRs** (`/devflow-discover <topic>` for any `[adr-candidate]` flag).]

## Testing
[What the tests cover (unit, integration/e2e flows and targets), then the Step 3 stamp lines as printed — counts come from them, never from memory. Verification: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" report` → its Verification line.]

## Documentation
[`UPDATED` paths (`path:line`) synced by `doc-keeper`, plus any `PROPOSED` entries from `docs-proposals.md` — or "no doc changes".]

## Checklist
[Bullets from the adapter PR step file + repo-wide items below. Every bullet ticked `- [x]` with its evidence: a Step 3 stamp line (lint, analyze, format, test, e2e, build), the Ship Gate report (architecture, conventions, docs, coverage gaps), or a file.]
- [x] No TODO or placeholder comments in changed files — [evidence]
- [x] `devflow/context/registry.md` updated for new patterns, or no new patterns — [evidence; entries in `plan.md` `## Registry promotions` → "deferred to the status commit: <names>"]

Closes TASK-[NNN]
```
