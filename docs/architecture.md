---
covers:
  - templates/devflow/hooks/hooks.json
  - templates/devflow/references/state-machine.md
  - templates/devflow/references/checkpoint-file.md
  - templates/devflow/references/run-marker.md
  - templates/devflow/references/handoff-file.md
  - templates/devflow/references/escalation-ladder.md
  - templates/devflow/references/verification-levels.md
  - templates/devflow/adapters/ADAPTER.schema.md
  - scripts/build-plugin.sh
---
# DevFlow Architecture

How the plugin is put together and why. Companion to [`templates/devflow/README.md`](../templates/devflow/README.md) (component inventory).

## Design constraints

Three constraints shape everything below:

1. **Markdown + bash/jq only.** No runtime engine, no Node dependency. Skills are prompts an agent follows; hooks are POSIX-ish shell scripts. This keeps the plugin portable across hosts (Claude Code, Antigravity CLI) and auditable at a glance.
2. **User-gated by default.** Each pipeline step is a command the user invokes. Skills verify their own input contract and refuse to run on bad state; they do not invoke each other, except where [ADR 0002](adr/0002-user-gated-pipeline-and-listed-orchestrators.md) lists it: `devflow.implement` runs the optional beautify step when the user accepts it, `devflow.ship` routes to `devflow.pr` on gate pass (and runs its fix loop), `devflow.hotfix` executes `devflow.pr` at the end, and the orchestrators `devflow.run` / `devflow.auto` chain steps on purpose. Review and authoring work is delegated to read-only or scoped **agents** (`agents/*.md`), which are not skills.
3. **Adapters own stack truth.** Core skills are stack-agnostic; every stack-specific rule (commands, file layout, technology skills) lives in `adapters/<stack>/ADAPTER.md`.

## Pipeline

```mermaid
flowchart LR
    setup[devflow.setup] --> task[devflow.task]
    task --> plan[devflow.plan]
    plan -.optional.-> check[consistency check]
    plan --> implement[devflow.implement]
    implement -.optional.-> beautify[beautify step]
    beautify -.-> test
    implement --> test["devflow.test<br/>(+ goal-backward verification)"]
    test --> ship["devflow.ship<br/>(code + security review)"]
    ship --> pr["devflow.pr<br/>(+ risk score, labels, auto-merge)"]
    task -.3+ PRs.-> blueprint[devflow.blueprint] -.per step.-> plan
    mockup[devflow.mockup] -.spec.md.-> task
```

Every step consumes the previous step's `handoff.md` at entry and writes a fresh one at exit (`planned-boundary`), so a `/clear` between steps loses nothing ([ADR 0031](adr/0031-session-handoff.md)). `devflow.pr` deletes it.

Cross-cutting entry points, outside the happy path:

| Command | When |
| --- | --- |
| `devflow.init` | Greenfield project bootstrap — multi-phase interview, live stack scaffolding, DevFlow context + `ADR-001` + `project-blueprint.md` + ordered `001..NNN` `task.md` roadmap |
| `devflow.brainstorm` | Idea still fuzzy (no concrete actor or problem) — frames it, generates distinct directions via `brainstormer`, writes a brief in `devflow/ideas/` for `devflow.task` |
| `devflow.mockup` | UI wanted before real logic — clickable mockup through `impeccable` with fake handlers (`MOCK(P-NN.AN)`) plus `devflow/mockups/[slug]/spec.md` describing each action's real logic; `devflow.task` takes the spec and replaces the fakes ([ADR 0053](adr/0053-ui-mockup-with-behaviour-spec.md)) |
| `devflow.discover` | Architectural trade-offs unresolved — compares 2–3 viable options and writes a formal ADR in `devflow/adr/` (`Proposed` → `Accepted` on user confirmation; `--supersede ADR-NNN`) |
| `devflow.run` / `devflow.auto` | Opt-in autonomy — `run` chains `implement → [beautify] → test` unattended; `auto` runs the full pipeline from raw idea to opened PR |
| `devflow.hotfix` | Urgent bugfix — compact task+plan → failing regression test → fix → full suite + verification → PR |
| `devflow.resume` | Session interrupted (restart, compaction, break), plan `blocked`, or state drifted — resyncs/unblocks (user-confirmed), re-enters correct step |
| `devflow.backprop` | Bug escaped the pipeline — traces it to the acceptance criterion, tightens the spec, adds a regression test |
| `devflow.docs` | Consumer docs drifted — `audit` writes `devflow/docs-audit.md` (dead links, command/env drift, stale coverage, product-status mismatches); `sync` applies approved fixes on `doc/NNN_docs-sync` → test → ship → `devflow.pr` |
| `devflow.worktree` | Isolated git worktrees with automatic port offset for parallel features |
| `devflow.status` / `devflow.doctor` | Read-only pipeline state snapshot (`status`) and environment/MCP/state pre-flight diagnostic (`doctor`) |
| `devflow.learn` | Persistent project instincts (log/search/check/prune/promote to `REGISTRY.md`) |
| `devflow.metrics` / `devflow.board` | Local telemetry dashboard (`metrics`) and static HTML Kanban + DAG project board (`board`) |

## Artifacts and state model

Every feature lives in `devflow/features/NNN_name/`:

| Artifact | Written by | Contains |
| --- | --- | --- |
| `task.md` | task | HMW framing, scope, subtasks, acceptance criteria |
| `plan.md` | plan (then updated by every step) | Architecture decisions, **Traceability table** (subtask → AC → files), ordered File List with `[done]`/`[pending]` markers, `**Status:**` |
| `data-model.md` | plan (conditional) | Technology-agnostic entity definitions |
| `verification.md` | test Step 6b | Per-AC verdict table (existence / substantive / wired / runtime), `**Tree:**` hash, `## Test independence`, coverage gaps |
| `handoff.md` | every step exit, Level 5 block, `stop-handoff-state.sh` fallback | Script-owned `## State` + short narrative for the next session (≤60 lines); consumed by the next step, deleted by pr |
| `.checkpoint.json` | implement | Slice-boundary working context for resuming mid-implementation |
| `.devflow-test-brief.md` · `.test-owned` | test (`test-brief.sh`) | Spec-only brief for `test-author`; list of test files implement `--fix` must not edit ([ADR 0034](adr/0034-test-author-separation.md)) |
| `docs-proposals.md` | implement Step 7c (`doc-keeper`) | Out-of-map documentation proposals, surfaced in the PR body |

Project-level files written by the pipeline: `devflow/mockups/[slug]/spec.md` (mockup behaviour spec, kept in step with the `MOCK(P-NN.AN)` markers by `scripts/mock-ledger.sh`, [ADR 0053](adr/0053-ui-mockup-with-behaviour-spec.md)), `devflow/follow-ups.md` (deferred work, one `FU-NNN` per entry, written only through `scripts/follow-ups.sh`, [ADR 0049](adr/0049-follow-ups-registry.md)), `devflow/rules/*.md` (project guard rules, [ADR 0046](adr/0046-project-guard-rules-in-devflow-rules.md)), `devflow/playbook.md` (AI anti-patterns `AP-NNN`, [ADR 0036](adr/0036-ai-anti-pattern-playbook.md)), `devflow/test-quarantine.md` (E2E specs still failing after 3 fixes, [ADR 0039](adr/0039-e2e-run-once-quarantine-after-three-fixes.md)), `devflow/docs-audit.md` (`devflow.docs audit`), `devflow/risk-policy.json` (optional override of `references/risk-policy.default.json`).

**`plan.md` is the authoritative state.** `.devflow-state.json` at the consumer root is a derived cache written by hooks and by skills at step boundaries. Statuses and legal transitions are defined once in [`references/state-machine.md`](../templates/devflow/references/state-machine.md); the per-feature checkpoint, the run marker and the session handoff have their own contracts in [`checkpoint-file.md`](../templates/devflow/references/checkpoint-file.md), [`run-marker.md`](../templates/devflow/references/run-marker.md) and [`handoff-file.md`](../templates/devflow/references/handoff-file.md), so a step loads only the one it needs:

```text
task.md: draft → done          (legacy `clarified` still read)
plan.md: ready → implementing → implemented → [beautified] → tested → shipped → pr-opened
         any active status → blocked (escalation ladder) → devflow.resume (user-confirmed reset)
         implemented+ → implementing (implement --fix) · implemented+ → ready (plan --revise, user-confirmed)
```

`tested` and `shipped` are refused by `devflow-state.sh set plan` unless `verification.md` has zero FAIL verdicts and its `**Tree:**` matches the current tree ([ADR 0005](adr/0005-verification-and-ship-bound-to-tree-hash.md)). They are also refused when `task.md`'s acceptance criteria no longer match the `**AC fingerprint:**` recorded at `plan ready` ([ADR 0045](adr/0045-acceptance-criteria-fingerprint-locked-at-plan-ready.md)); `devflow.backprop` and `plan --revise` re-record it.

Failure handling is a single bounded ladder ([`references/escalation-ladder.md`](../templates/devflow/references/escalation-ladder.md)): 3 retries → debug mode (max 2 hypotheses) → re-approach the plan → decompose the slice → block with a structured stuck-report.

## Quality gates

Forward-looking and goal-backward checks are deliberately separate:

- **task / plan review** — `task-reviewer` (≥ 3 use cases or file/ticket input) and `plan-reviewer` (`standard`/`thorough`) give a second read before the artifact is written; `devflow.auto` dispatches both from the orchestrator.
- **plan consistency check** — optional Step 5b of `devflow.plan` (always on in `devflow.auto`): passes A–K — traceability, AC testability, terminology, constitution and ADR alignment, product fidelity, architecture impact, test plan, parallel-slice disjointness. Read-only.
- **implement** — vertical slices; disjoint slices run in parallel through `slice-implementer` on an availability queue built from the plan DAG ([ADR 0032](adr/0032-parallel-slice-orchestration.md), `--sequential` opts out); Step 7c dispatches `doc-keeper` to sync declared docs ([ADR 0035](adr/0035-doc-keeper.md)); `devflow/playbook.md` rules are injected before edits.
- **beautify** — optional step offered at implement exit (not a command): readability, conventions, design tokens, layout, a11y basics.
- **test** — tests are written by `test-author` from a spec-only brief, never from implementation bodies ([ADR 0034](adr/0034-test-author-separation.md)). Adapter unit/integration targets, smoke E2E per profile ([ADR 0033](adr/0033-e2e-smoke-per-feature.md)): each E2E spec runs once, keyed on its files, with at most 3 fix attempts before quarantine ([ADR 0039](adr/0039-e2e-run-once-quarantine-after-three-fixes.md)); optional mutation testing on `thorough`. Then **goal-backward verification** ([`references/verification-levels.md`](../templates/devflow/references/verification-levels.md)): start from each acceptance criterion, locate its files via the Traceability table, prove it exists, is real code (not a stub), is wired into the app, and — where the adapter defines runtime targets — behaves end-to-end.
- **ship** — `code-reviewer` (incl. scope fidelity and playbook compliance) plus `security-auditor` from the `standard` profile up, in parallel; `finding-validator` re-checks every Critical/Required finding against the cited code before it gates ([ADR 0009](adr/0009-ship-review-fanout-and-finding-validator.md)); one gate report, confirmed Critical findings block. Coverage is already gated by test.
- **pr** — `pr-risk.sh` scores the diff, `pr-risk-assessor` may only raise the risk class, `risk:*` labels are applied and low-risk types get native `gh pr merge --auto` ([ADR 0037](adr/0037-pr-risk-scoring.md), [ADR 0040](adr/0040-risk-labels-and-automerge-on-by-default.md)).
- **hotfix** — no beautify, no ship review: a regression test (by `test-author`) seen failing then passing, the full suite and `verification.md` are the gate.

## Hook map

Hooks are automation the agent doesn't have to remember. All in `templates/devflow/hooks/`, registered in `hooks.json`. They act only in DevFlow projects ([ADR 0043](adr/0043-hooks-act-only-in-devflow-projects.md)): without `devflow/config.md` in the workspace every hook exits through `df_read_input`, except the one-line `/devflow.setup` hint from `session-start.sh`; `DEVFLOW_HOOK_SCOPE=global` opts back in.

| Event | Hook | Role |
| --- | --- | --- |
| SessionStart | `session-start.sh` | Inject discovery skill + active-step context hint |
| SessionStart | `session-start-learnings.sh` | Inject past learnings |
| PreToolUse | `pre-config-protect.sh` · `pre-scope-guard.sh` | Block edits to protected configs (`## Commands` → `protected-configs`); soft-warn on edits outside active `plan.md`, deny edits to `.test-owned` tests in run mode and implementation reads by `test-author` (`Read` matcher) |
| PreToolUse | `pre-bash-destructive-guard.sh` | Block catastrophic `rm -rf`, hard-reset/clean/discard, force-push to main/master, `commit --no-verify`/`--no-gpg-sign`, `gh pr merge` without `--auto` |
| PreToolUse | `pre-bash-stamp-guard.sh` | Run mode only: deny test/lint/analyze/format/e2e/build commands not wrapped by `verify-stamp.sh` (`DEVFLOW_STAMP_GUARD=off` disables) |
| PreToolUse / PostToolUse | `pre-fetch-cache.sh` · `post-fetch-cache.sh` · `pre-agent-fanout-cap.sh` | WebFetch response cache and subagent fan-out cap |
| PreToolUse / PostToolUse / PostToolUseFailure | `observe.sh` | Tool-call log (`.devflow-observe.jsonl`: edited and read paths, Bash commands), retry-loop detection, tool-call telemetry (durations, exit codes, error categories) |
| PostToolUse | `post-bash-output-filter.sh` · `post-edit-accumulate.sh` · `post-edit-instinct-context.sh` · `post-task-create.sh` | Compress verbose CLI output, track modified files (+ refresh indexes and board), inject matching instincts and playbook rules, maintain feature-number counter & feature lifecycle start |
| PostToolUse | `post-check-artifacts.sh` | Run deterministic `check-task` / `check-plan` / `check-scope` validators after `task.md`, `plan.md` or in-scope source edits → `.devflow-metrics/checks.jsonl` |
| PostToolUse | `post-turn-budget.sh` | Inside a DevFlow subagent, warns once at 80% of the agent's `maxTurns` to wrap up and emit its result block (Claude Code only) |
| PreModelSwitch / PostModelSwitch | `pre-model-switch.sh` · `post-model-switch.sh` | Guard and audit mid-session model switches |
| PreCompact | `pre-compact.sh` | Snapshot plan progress → `.devflow-state.json` + resume reminder |
| Stop | `stop-format-typecheck.sh` · `stop-debug-check.sh` · `stop-notify.sh` · `stop-learn-distill.sh` · `stop-metrics.sh` | Format/lint/analyze (asyncRewake on Claude Code: wakes the model only on issues, ADR 0047) and debug-print scan from `devflow/config.md` `## Commands`, notification, churn-based learning distillation, per-turn token/cost/timing telemetry |
| Stop | `stop-handoff-state.sh` | Fallback: refresh `handoff.md` `## State` after a state change, never overwriting a newer narrative handoff |
| Lifecycle events | `metrics-collect.sh` · `devflow-state.sh` | Session, prompt, compaction, subagent telemetry, feature funnel completion, and workflow feedback (`.devflow-metrics/`) |
| PreInvocation (Antigravity only) | `pre-invocation.sh` | Flush context queued by other hooks into the next turn (registered by `build-antigravity.sh`, not in `hooks.json`) |

On Antigravity, async hooks are wrapped by `hooks/lib/async-run.sh` ([ADR 0025](adr/0025-emulate-async-hooks-on-antigravity.md)).

## Adapter contract

An adapter is a directory under `adapters/<name>/`:

- `ADAPTER.md` + `steps/*.md` — the contract: technology-skills table, MCP baseline, `dev_port`, per-step files (`setup.md`, `plan.md`, `implement.md`, `beautify.md`, `test.md`, `pr.md`) with exact commands and pre-handoff checklists. `adapters/<name>/steps/setup.md` → `## Setup: config commands` holds the defaults (`format`, `lint`, `analyze`, `test`, `debug-pattern`, `protected-configs`, `dev-port`) that `devflow.setup` writes into `devflow/config.md` `## Commands`, where hooks and scripts read them ([ADR 0024](adr/0024-hooks-read-stack-commands-from-config.md)).
- `skills/<adapter>-<domain>/SKILL.md` — technology skills, loaded on demand when touched file paths match a row of `adapters/<name>/steps/implement.md` → skill load decision matrix (never preemptively).
- `templates/` — setup templates (`AGENTS`, `ARCHITECTURE`, `REGISTRY`, `CONSTITUTION`, `PRODUCT`, plus `UI-GUIDELINES` for UI adapters).
- `deprecated-apis.txt` — banned APIs grepped by `validate-adapters.sh`; optional `scripts/` with stack checkers (`check-<adapter>.sh`).

Full checklist: [`adapters/ADAPTER.schema.md`](../templates/devflow/adapters/ADAPTER.schema.md). `bash scripts/create-adapter.sh <name>` scaffolds a skeleton that passes `validate-adapters.sh`.

Core skills read `devflow/config.md` → resolve the active adapter → follow its sections. Adding a stack = adding a directory; core skills don't change.

## Repo layout and build

```text
templates/devflow/          ← source of truth (edit here)
dist/devflow/               ← Claude Code build output, committed
dist/devflow-antigravity/   ← Antigravity CLI build output, committed
scripts/build-plugin.sh     ← manifest-driven build for Claude Code / Antigravity CLI
```

`build-plugin.sh` reads `templates/devflow/manifest.json` (identity, description, optional `marketplace` block for `displayName` / `category` / `tags`, and the Claude Code plugin options in `userConfig`) and writes `plugin.json` for both hosts plus `.claude-plugin/marketplace.json` (with its `$schema`). Runtime scripts that skills call at plugin level (`templates/devflow/scripts/`, e.g. `devflow-state.sh`, `verify-stamp.sh`, `vcs.sh`) are copied into `dist/devflow/scripts/`; a script a skill references but the build does not ship fails the build.

Quality tooling on the plugin itself:

| Check | Command |
| --- | --- |
| Structural lint (frontmatter, sections, style) | `bash templates/devflow/scripts/validate-skills.sh --strict` |
| Adapter contract & deprecated APIs lint | `bash templates/devflow/scripts/validate-adapters.sh` |
| Documentation link & command integrity (doc → source) | `bash templates/devflow/scripts/validate-doc-links.sh` |
| Documentation coverage (source → doc), no snapshots | `bash templates/devflow/scripts/validate-doc-coverage.sh` |
| Docs covering changed paths were updated (`covers:` frontmatter) | `bash templates/devflow/scripts/check-doc-impact.sh --base origin/main` |
| Generated doc inventories (counts, hooks table) | `bash templates/devflow/scripts/docs-inventory.sh --check` |
| Plugin ADR integrity | `bash templates/devflow/scripts/validate-adrs.sh` |
| No legacy v2 consumer paths (ADR 0029) | `bash templates/devflow/scripts/validate-consumer-paths.sh` |
| Trigger routing + description collisions (Tier-2 evals) | `bash templates/devflow/scripts/run-evals.sh` |
| Hook behavioral tests | `bash templates/devflow/scripts/run-hook-tests.sh` |
| Rebuild | `bash scripts/build-plugin.sh` |
| Anthropic directory policy self-scan (advisory, uses tokens) | `bash scripts/policy-scan.sh` |
