# Dependency DAG Rules

Shared by `devflow.blueprint` and `devflow.init`.

## Blockers & Unlocks

- Every step/task (`001..NNN`) declares explicit `Blockers` (`TASK-NNN` / `[NNN]` or `none`) and `Unlocks`.
- No implicit ordering: every prerequisite edge must be listed.
- Zero cycles: topological sort (`${DEVFLOW_PLUGIN_ROOT}/scripts/check-dag.sh`) must succeed. If a cycle exists, extract the shared contract into an earlier blocking step (`001`).

## Parallel-Safe Rules

Default is `parallel-safe: no`. Mark `yes` ONLY when ALL three hold:

1. No blocker in its list is open/unmerged.
2. No concurrent step with the same blockers owns overlapping files or directories (`lane: <name>` is disjoint).
3. Neither step mutates a shared contract, router table, or DB schema consumed by the other.

Validate tables deterministically with `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/check-dag.sh" <file>`.
