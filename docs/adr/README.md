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
| [0005](0005-verification-and-ship-bound-to-tree-hash.md) | Verification and ship bound to the working-tree hash | Accepted (retroactive) | 2026-12-05 | quality |
| [0006](0006-complexity-profiles.md) | Complexity profiles 0–20 (quick / standard / thorough) | Accepted (retroactive) | 2026-12-05 | quality |
| [0007](0007-five-level-bounded-escalation-ladder.md) | Five-level bounded escalation ladder | Accepted (retroactive) | 2026-12-05 | autonomy |
| [0008](0008-goal-backward-verification-separate-from-review.md) | Goal-backward verification, separate from review | Accepted (retroactive) | 2026-12-05 | quality |
| [0009](0009-ship-review-fanout-and-finding-validator.md) | Ship review through subagent fan-out and finding-validator | Accepted (retroactive) | 2026-12-05 | quality |
| [0010](0010-run-mode-marker-step-runner-decision-flags.md) | Run mode: marker file, step-runner subagents, and decision flags | Accepted (retroactive) | 2026-12-05 | autonomy |
| [0011](0011-session-model-main-thread-per-step-subagents.md) | Session model in the main thread, per-step models in subagents | Accepted (retroactive) | 2026-12-05 | autonomy |
| [0012](0012-smaller-command-surface-optional-beautify.md) | Smaller command surface: clarify/analyze/rollback/recovery removed, beautify optional | Accepted (retroactive) | 2026-12-05 | foundation |
| [0013](0013-hooks-async-by-default-guards-sync.md) | Hooks async by default, guards synchronous | Accepted (retroactive) | 2026-12-05 | hooks |
| [0014](0014-local-only-telemetry-without-content.md) | Local-only telemetry without content | Accepted (retroactive) | 2026-12-05 | telemetry |
| [0015](0015-two-hosts-from-one-source.md) | Two hosts from one source | Accepted (retroactive) | 2026-12-05 | hosts |
| [0016](0016-dist-committed.md) | Build output (`dist/`) is committed | Accepted (retroactive) | 2026-12-05 | build |
| [0017](0017-local-team-instincts-promoted-to-registry.md) | Local/team instincts promoted to `devflow/context/registry.md` | Accepted (retroactive) | 2026-12-05 | learning |
| [0018](0018-mcp-baseline-code-review-graph.md) | MCP baseline: code-review-graph instead of serena | Accepted (retroactive) | 2026-12-05 | adapters |
| [0019](0019-tier2-routing-evals-gate-descriptions.md) | Tier-2 routing evals gate skill descriptions | Accepted (retroactive) | 2026-12-05 | quality |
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
| [0038](0038-telemetry-p2-hooks-fetch-mcp-board.md) | Telemetria P2: profiling hook opt-in, fetch-cache, MCP per-tool, timeline board e benchmark headless | Accepted | 2026-12-06 | telemetry |
| [0039](0039-e2e-run-once-quarantine-after-three-fixes.md) | E2E specs run once per content; quarantine after three fixes (amends 0033) | Accepted | 2026-12-06 | quality |
| [0040](0040-risk-labels-and-automerge-on-by-default.md) | Risk labels and native automerge are on by default (amends 0037) | Accepted | 2026-12-06 | autonomy |
| [0041](0041-adapters-declare-ui-capability.md) | Adapters declare their UI capability in `ADAPTER.md` | Accepted | 2026-12-06 | adapters |
| [0042](0042-antigravity-skips-inert-hooks.md) | The Antigravity build does not register hooks that are inert on agy | Accepted | 2026-12-06 | hosts |
| [0043](0043-hooks-act-only-in-devflow-projects.md) | Hooks act only in DevFlow projects | Accepted | 2026-12-14 | hooks |
| [0044](0044-blocking-correctness-findings-are-proven-by-a-failing-test.md) | Blocking correctness findings are proven by a failing test | Accepted | 2026-12-14 | quality |
| [0045](0045-acceptance-criteria-fingerprint-locked-at-plan-ready.md) | Acceptance criteria fingerprint locked at plan ready | Accepted | 2026-12-14 | state |
| [0046](0046-project-guard-rules-in-devflow-rules.md) | Project guard rules in devflow/rules/ | Accepted | 2026-12-14 | hooks |
| [0047](0047-format-typecheck-stop-hook-wakes-claude-asynchronously.md) | Format/typecheck Stop hook wakes Claude asynchronously | Accepted | 2026-12-14 | hooks |
| [0048](0048-connectors-by-category.md) | Connectors by category | Accepted | 2026-12-14 | foundation |
| [0049](0049-follow-ups-registry.md) | Versioned follow-ups registry | Accepted | 2026-12-14 | state |
| [0050](0050-ui-page-inventory.md) | UI page inventory in devflow/design/pages.md | Accepted | 2026-12-16 | foundation |
| [0051](0051-init-phase-commits-and-readme.md) | devflow.init commits in phases and writes the project README | Accepted | 2026-12-16 | foundation |
| [0052](0052-threejs-adapter-and-shared-skill.md) | three.js knowledge as a shared skill plus a standalone adapter with variants | Accepted | 2026-12-17 | adapters |
| [0053](0053-ui-mockup-with-behaviour-spec.md) | UI mockup with fake actions and a per-page behaviour spec | Accepted | 2026-12-18 | foundation |

All ADRs `0000`–`0053` are reflected in the codebase and carry active `Enforced by` checks (zero `pending:` entries remaining).
