# Architecture Decision Records — DevFlow plugin

Decisions about how the plugin itself is built. Consumer-project ADRs (`ADR-NNN`, written by `devflow.discover` / `devflow.init`) are a different thing and live in each project's `docs/adr/`.

How to write one: [0000](0000-record-architecture-decisions.md) and [template.md](template.md). An ADR is required when a change touches a contract (state machine, consumer file layout, `hooks.json`, adapter interface, hosts/builder, public commands, telemetry schema).

## Index

| ADR | Title | Status | Date | Area |
| --- | --- | --- | --- | --- |
| [0000](0000-record-architecture-decisions.md) | Record plugin architecture decisions as ADRs | Accepted | 2026-12-04 | foundation |
| [0001](0001-markdown-bash-jq-only.md) | Markdown + bash/jq only, no external runtime | Accepted (retroactive) | 2026-12-05 | foundation |
| [0002](0002-user-gated-pipeline-and-listed-orchestrators.md) | User-gated pipeline; skills do not chain each other except listed orchestrators | Accepted (retroactive) | 2026-12-05 | foundation |
| [0003](0003-adapters-own-stack-truth.md) | Adapters own stack truth | Accepted (retroactive) | 2026-12-05 | adapters |
| [0004](0004-plan-md-is-authoritative-state.md) | `plan.md` is authoritative state; `.devflow-state.json` is a derived cache | Accepted (retroactive) | 2026-12-05 | state |
| [0010](0010-run-mode-marker-step-runner-decision-flags.md) | Run mode: marker file, step-runner subagents, and decision flags | Accepted (retroactive) | 2026-12-05 | autonomy |
| [0020](0020-task-status-clarified-is-read-only.md) | The `clarified` task status is read, never written | Accepted | 2026-12-04 | state |
| [0021](0021-devflow-auto-commits-and-pushes.md) | `devflow.auto` commits and pushes the feature branch; `devflow-pr` opens the PR | Accepted | 2026-12-04 | autonomy |
| [0022](0022-orchestrator-runs-task-and-plan-reviewers.md) | In autonomous runs the orchestrator launches the task and plan reviewers | Accepted | 2026-12-04 | autonomy |
| [0023](0023-resume-diagnoses-and-hands-off.md) | `devflow.resume` diagnoses and hands off; the stuck-report is a file | Accepted | 2026-12-04 | state |
| [0024](0024-hooks-read-stack-commands-from-config.md) | Hooks read stack commands from `devflow/config.md` | Accepted | 2026-12-04 | hooks |
| [0025](0025-emulate-async-hooks-on-antigravity.md) | Emulate async hooks on Antigravity in the generated wrapper | Accepted | 2026-12-04 | hosts |
| [0026](0026-antigravity-plugin-paths-resolved-at-runtime.md) | Antigravity plugin paths are resolved at runtime, one build for every scope | Accepted | 2026-12-04 | build |
| [0027](0027-telemetry-schema-v2.md) | Telemetry schema v2: outcome events from deterministic scripts | Accepted | 2026-12-04 | telemetry |
| [0028](0028-consumer-adr-lifecycle.md) | Lifecycle of the ADRs DevFlow writes in consumer projects | Accepted | 2026-12-04 | state |
| [0029](0029-consumer-layout-v3-no-legacy-paths.md) | Consumer layout 3.0 without legacy path fallback | Accepted | 2026-12-05 | state |
| [0030](0030-devflow-writes-design-and-product-fallback.md) | DevFlow writes `DESIGN.md` and `PRODUCT.md` when impeccable cannot | Accepted | 2026-12-05 | foundation |
| [0031](0031-session-handoff.md) | Session handoff at pipeline boundaries (amends 0023) | Accepted | 2026-12-05 | state |
| [0032](0032-parallel-slice-orchestration.md) | Parallel slice orchestration in implement and run mode | Accepted | 2026-12-05 | autonomy |
| [0033](0033-e2e-smoke-per-feature.md) | Smoke E2E per feature and testability contract | Accepted | 2026-12-05 | quality |
| [0034](0034-test-author-separation.md) | Separate `test-author` subagent from implementation | Accepted | 2026-12-05 | quality |
| [0035](0035-doc-keeper.md) | `doc-keeper` agent, doc map, and `devflow-docs` (`audit`/`sync`) | Accepted | 2026-12-05 | state |
| [0036](0036-ai-anti-pattern-playbook.md) | Project AI anti-pattern playbook (`devflow/playbook.md`) | Accepted | 2026-12-05 | learning |
| [0037](0037-pr-risk-scoring.md) | PR risk scoring, labeling, and native automerge | Accepted | 2026-12-05 | autonomy |

Remaining queued ADRs not yet implemented still carry an `## Implementation` section and a `pending:` entry in **Enforced by**.

## Backlog — retroactive ADRs to write (`Accepted (retroactive)`)

| ADR | Title | Area |
| --- | --- | --- |
| 0005 | Verification and ship bound to the working-tree hash | quality |
| 0006 | Complexity profiles 0–20 (quick / standard / thorough) | quality |
| 0007 | Five-level bounded escalation ladder | autonomy |
| 0008 | Goal-backward verification, separate from review | quality |
| 0009 | Ship review through subagent fan-out and finding-validator | quality |
| 0011 | Session model in the main thread, per-step models in subagents | autonomy |
| 0012 | Smaller command surface: clarify/analyze/rollback/recovery removed, beautify optional | foundation |
| 0013 | Hooks async by default, guards synchronous | hooks |
| 0014 | Local-only telemetry without content (enforced by `templates/devflow/hooks/tests/test-metrics-collect.sh` T2b) | telemetry |
| 0015 | Two hosts from one source | hosts |
| 0016 | `dist/` is committed | build |
| 0017 | Local/team instincts promoted to `REGISTRY.md` | learning |
| 0018 | MCP baseline: code-review-graph instead of serena | adapters |
| 0019 | Tier-2 routing evals gate skill descriptions | quality |

Remaining write order: 0005–0009, 0011, 0013, then 0012, 0014–0019.
