# Token Economy — Exploration and Output Discipline

Shared reference for pipeline skills. Two rule families: read less (index-first), emit less (derive-don't-dump). "Caveman-compress" in a skill's Core Principles = the rules of `${DEVFLOW_PLUGIN_ROOT}/adapters/common/skills/common-caveman/SKILL.md`. Ported from tokless gap analysis (`docs/tokless-gap-analysis.md` in plugin repo).

## Index-first exploration

Applies to any structural question about existing code: how does X work, who calls Y, where is Z, blast radius, subsystem structure.

```text
Project has code-index MCP (code-review-graph / other graph or LSP index)?
├─ YES → one semantic query FIRST. Source + relationships in one call.
│        Trust result — no re-grep, no re-search, no re-read of returned
│        source. Full AST/semantic parse; safe to edit from.
│        grep/Read only for what index does not cover (configs, docs,
│        .env) — after index narrows scope.
└─ NO  → grep/Read as usual. Do not call absent index tools.
```

Rules:

- **Index first, never as fallback.** Semantic query before any grep/Read chain — not after grep churn fails.
- **Trust results.** Re-grep/re-read of source the index returned = pure waste.
- **One call replaces the chain.** One semantic query replaces grep→read→grep→read.
- **code-review-graph routing.** Orientation → `get_minimal_context_tool`; who calls / where is → `query_graph_tool` or `semantic_search_nodes_tool`; blast radius of a changed contract → `get_impact_radius_tool`; review scope → `detect_changes_tool` + `get_review_context_tool`. Graph stale after a branch switch outside git hooks → `code-review-graph update --brief`, then query.
- **Detection at orientation.** Session start: note which index MCP is available; record for the session. Absent → normal tools, zero behavior change.

## Index-first documentation

Applies to project documentation under `devflow/` and root/app architecture & design files (see `${DEVFLOW_PLUGIN_ROOT}/references/project-layout.md`).

```text
Need project documentation?
├─ Mandatory direct reads (devflow/context/constitution.md, registry.md, product.md)
│    → open directly from their known paths (no index hop)
└─ All other docs (devflow/docs/**, adr/, architecture/, design/, ideas/, plans/, features/)
     → read devflow/README.md → read <section>/README.md
     → open a file ONLY if its "Read when" column matches the task or task.md/plan.md cites it
```

Rules:

- **Descend one index level at a time.** Never scan or open every file in `devflow/docs/`, `devflow/adr/`, or `devflow/ideas/` speculatively.
- **Monorepo scoping.** When `task.md`/`plan.md` specifies `**App:** <name>`, read root `ARCHITECTURE.md`/`DESIGN.md`/`PRODUCT.md` plus that app's files only — never open sibling apps' docs unless the task explicitly touches cross-app contracts.
- **Do not confuse product files.** `PRODUCT.md` (at root or `<app>/PRODUCT.md`, owned by `impeccable` or `devflow` fallback) is the **design brief** (brand, audience, platform). `devflow/context/product.md` is the **DevFlow product spec** (domain, features, status).

## Derive, don't dump

Applies to steps running builds, tests, diffs, or any verbose command.

- Batch related commands into one invocation; filter at source (`| tail -20`, `| grep -E 'FAIL|error'`) — never dump full output for analysis.
- State the derived answer ("3 tests fail, all in auth_test.py, same root cause"); quote only decisive lines.
- Decision needs >200 lines of source → extract relevant section; never paste wholesale.
- Re-run of same check → report delta only.
- **Evidence rules win.** Where a skill mandates evidence, cite it exactly — for checks, the `scripts/verify-stamp.sh` result line (counts + log path); the log holds the full output. Derive-don't-dump governs intermediate runs and analysis, not mandated evidence.
