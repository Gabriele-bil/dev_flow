# DevFlow

**Spec-driven development pipeline for AI coding agents — with technology adapters and explicit quality gates.**

AI agents write code fast and forget faster. Ask for a feature and you get files with no spec, no traceability, tests that prove nothing, and a review that happens in your head at merge time. Every session restarts from zero; every stack gets generic advice.

DevFlow turns that into a pipeline. Every feature starts as a **spec** (`task.md`), becomes a **file-ordered plan** with a traceability table (every subtask → acceptance criterion → file), gets implemented in **vertical slices**, then passes **explicit gates**: multi-axis review, tests, goal-backward verification of every acceptance criterion, and a parallel multi-agent ship gate — before a PR is opened. **You stay the orchestrator**: each step is a command you invoke, with an input contract that refuses to run on bad state. Stack knowledge comes from **adapters** (Flutter, Angular, Next.js, NestJS, three.js) so the agent follows *your* stack's rules, not generic ones.

This directory is the installable package: core pipeline skills (the slash commands), hooks, references, and adapters.

## Quick start

Three commands from idea to reviewed plan (`/devflow:<step>` on Claude Code, `/devflow-<step>` on Antigravity CLI):

```text
you>  /devflow:setup
      ✅ devflow/config.md + AGENTS.md + devflow/context/ (registry, constitution, product) + devflow/README.md generated (adapter: flutter)

you>  /devflow:task users can archive old projects
      ✅ Task created: devflow/features/007_archive-projects/task.md
      HMW: How might we let users declutter without deleting history?
      5 subtasks · 6 acceptance criteria · 1 [NEEDS CLARIFICATION] marker

you>  /devflow:plan
      ✅ Plan created: devflow/features/007_archive-projects/plan.md
      8 files (2 create, 6 modify) · 3 vertical slices · traceability complete
      Continue to implementation? -> devflow.implement
```

Then `devflow.implement` (offers the optional beautify step at exit) → `devflow.test` (tests + per-AC verification) → `devflow.ship` (parallel agent fan-out) → `devflow.pr`. Interrupted or blocked? `devflow.resume`. Bug escaped? `devflow.backprop` fixes the spec, not just the code. Want the middle unattended? `devflow.run` chains implement → beautify → test with decision flags and stops before ship. Want the screens before the logic? `devflow.mockup` builds a clickable UI mockup with fake actions plus a per-page behaviour spec that `devflow.task` later implements for real.

Full setup:

1. **Active stack** — edit [`config.md`](config.md); set **Adapter** to `flutter`, `angular`, `nextjs`, `nestjs`, or `threejs`.
2. **Run setup once** — execute `devflow.setup` to generate `devflow/config.md`, root `AGENTS.md`, `devflow/context/{registry,constitution,product}.md`, and the `devflow/` index tree for the consumer project.
3. **Run the pipeline** — each step is a skill: `/devflow:<step>` on Claude Code (e.g. `/devflow:task`), `/devflow-<step>` on Antigravity CLI.
4. **Enable code-review-graph** — one graph per repo, one MCP entry per client (Claude Code and/or Antigravity):
   - `pipx install code-review-graph`
   - `code-review-graph install --platform claude-code --no-skills --no-instructions -y`
   - `code-review-graph install --platform antigravity --no-skills --no-instructions -y`
   - `code-review-graph build`
   - Flags, tool budget (`CRG_TOOLS`) and freshness: [`references/mcp-catalog.md`](references/mcp-catalog.md#code-review-graph-setup-claude-code--antigravity)
5. **Ensure required MCP baseline**:
   - `context7`
   - `sequential-thinking` ([server reference](https://github.com/modelcontextprotocol/servers/tree/main/src/sequentialthinking))
   - `code-review-graph` (registered by step 4)
   - `dart` (`dart mcp-server`) for Flutter adapters/projects

Architecture and design rationale: [`docs/architecture.md`](../../docs/architecture.md).

## Adapters

Four adapters ship out of the box (plus shared common utilities):

| Adapter | Commands | Stack |
| --------- | ---------- | ------- |
| `flutter` | `flutter analyze`, `flutter test` | Flutter 3.47+ · Riverpod 3 · Supabase |
| `angular` | `pnpm run lint`, `pnpm run test`, `pnpm run build` | Angular v22+ · NgRx Signal Store · Vitest |
| `nextjs` | `pnpm lint`, `pnpm test`, `pnpm build` | Next.js 16+ · Zustand 5 · Tailwind v4 · shadcn/ui |
| `nestjs` | `npm run lint`, `npm test`, `npm run build` | NestJS 12 · Express v5 · TypeORM 1 or Prisma 7 · class-validator / Standard Schema · Swagger |
| `threejs` | `pnpm lint`, `pnpm exec vitest run`, `pnpm build` | three.js r187 · Vite 8 · vanilla TS or React Three Fiber 9 · Zustand 5 · Rapier |

Each adapter folder contains `ADAPTER.md` (core: technology skills table + MCP hints), `steps/` (per-step contract files — `setup.md`, `plan.md`, `implement.md`, `beautify.md`, `test.md`, `pr.md` — each pipeline skill loads only its own), `skills/` (technology skills), and `templates/` (setup templates for `AGENTS.md`, `devflow/context/registry.md`, `devflow/context/constitution.md`, `devflow/context/product.md`).

**Add a stack:** run `bash scripts/create-adapter.sh <name>` from the repo root — it scaffolds `ADAPTER.md`, `steps/` (including `## Setup: config commands`), `templates/`, `deprecated-apis.txt` and a starter `<name>-architecture` skill that pass `validate-adapters.sh`. Then fill in the real stack content and point `config.md` at `<name>`. Contract: [`adapters/ADAPTER.schema.md`](adapters/ADAPTER.schema.md).

## Setup command

`devflow.setup` is a standalone pre-pipeline command.

- Target output (consumer layout v3): `devflow/config.md` (incl. `## Commands` from the adapter's `## Setup: config commands`), `AGENTS.md`, `ARCHITECTURE.md`, `devflow/README.md`, `devflow/context/{registry,constitution,product}.md`, `devflow/design/ui-guidelines.md` (UI adapters), `devflow/playbook.md`
- Modes: fresh, refresh, or atomic migration from layout v2 (`git mv`)
- Default behavior: update only `devflow-managed` blocks and preserve user content outside those blocks
- Force rewrite: pass `--force` to overwrite full file contents
- Template resolution: adapter `templates/` first, then `skills/devflow-setup/assets/` fallback
- Generated `AGENTS.md` lists `code-review-graph` in the MCP baseline; graph-aware exploration/review routing lives in `references/token-economy.md`.

## Claude Code

- Source manifest: [`manifest.json`](manifest.json) (built to `.claude-plugin/plugin.json` in `dist/devflow/`)
- Local run: `claude --plugin-dir /path/to/dev_flow/dist/devflow`
- Docs: [Create plugins](https://code.claude.com/docs/en/plugins)

## Antigravity CLI (agy)

- Build: `dist/devflow-antigravity/` in the DevFlow repo (manifest under `.antigravity-plugin/`, hooks in the root `hooks.json`)
- Local install: `agy plugin install /path/to/dev_flow/dist/devflow-antigravity` (or inside TUI: `/plugin install <local-path>`)
- GitHub install: `agy plugin install https://github.com/Gabriele-bil/dev_flow/tree/main/dist/devflow-antigravity`
- Validate & inspect: `agy plugin validate --strict /path/to/dev_flow/dist/devflow-antigravity` · `agy plugin list --json` · `agy agents`
- Standalone review agents: `agy --agent code-reviewer` · `agy --agent security-auditor`
- Optional TUI status bar: set `statusLine.command` in `~/.gemini/antigravity-cli/settings.json` to `~/.gemini/config/plugins/devflow/scripts/agy-statusline.sh` (`"stack_with_default": true`)

## Commands

| Command | What it does |
| --- | --- |
| `devflow.init` | Bootstrap a greenfield project end-to-end: multi-phase interview → evergreen tech scaffolding (Nx, Angular, Next.js, Flutter, NestJS, three.js) → DevFlow context + `ADR-001` → `project-blueprint.md` + ordered `001..NNN` `task.md` roadmap |
| `devflow.discover` | Explore architectural choices for app creation or complex features → comparative trade-offs + formal ADR |
| `devflow.brainstorm` | Fuzzy idea → framed problem → distinct directions from `brainstormer` → chosen direction brief in `devflow/ideas/` for `devflow.task` |
| `devflow.mockup` | UI only: confirmed pages + design direction → behaviour spec in `devflow/mockups/[slug]/spec.md` (real logic of every action) → clickable mockup through `impeccable` with fake handlers marked `MOCK(P-NN.AN)`; `scripts/mock-ledger.sh` keeps spec and markers in sync until real implementation removes them all |
| `devflow.setup` | Generate `devflow/config.md` (`Layout version: 3`), `AGENTS.md`, `devflow/context/{registry,constitution,product}.md`, and `devflow/` indexes |
| `devflow.task` | Raw idea → structured task with HMW framing and verifiable subtasks; `task-reviewer` second read on larger or file-sourced tasks |
| `devflow.plan` | `task.md` → file-ordered implementation plan with traceability; `plan-reviewer` lead review from `standard` up; optional consistency check (traceability, AC testability, terminology, constitution/ADR alignment) |
| `devflow.blueprint` | Large idea → multi-PR blueprint with dependency graph + adversarial review |
| `devflow.implement` | Execute `plan.md` vertical slice by slice — disjoint slices in parallel via `slice-implementer` (`--sequential` to opt out), `doc-keeper` syncs declared docs; at exit offers the optional beautify step (`devflow-beautify`) (readability, conventions, design tokens, layout, a11y basics — not a slash command; default off in `quick` profile) |
| `devflow.test` | `test-author` writes tests from a spec-only brief; unit + integration + smoke E2E (each spec once, quarantine after 3 failed fixes); optional mutation on `thorough`; goal-backward per-AC verification (`verification.md`) |
| `devflow.ship` | Pre-merge gate: `code-reviewer` (+ `security-auditor` from `standard` up; + `silent-failure-hunter` / `test-analyzer` lenses on `thorough` when the diff touches error handling or tests) in parallel → `finding-validator` on blocking findings → Ship Gate Report → route to PR |
| `devflow.pr` | Commit, push branch, open PR to main; risk score + `pr-risk-assessor`, `risk:*` labels, native `gh pr merge --auto` for low-risk types |
| `devflow.status` | Show current pipeline state (active feature, next step, progress) |
| `devflow.doctor` | Diagnose environment readiness, MCP servers reachability, CLI toolchains, and pipeline state integrity |
| `devflow.hotfix` | Fast-track bugfix: compact task+plan → failing regression test → fix → full suite + verification → PR (no beautify, no ship review) |
| `devflow.resume` | Resume interrupted or blocked session — read state, cross-check plan.md, resync drift / unblock (user-confirmed), re-enter correct step |
| `devflow.auto` | Full autonomy from raw idea to opened PR: task → plan (+ consistency check, one step-runner) → implement → [beautify, `--beautify` only] → test → ship → pr; halts only on Critical discrepancies |
| `devflow.run` | Opt-in autonomy: chain implement → beautify → test unattended; decision flags; stop before ship |
| `devflow.backprop` | Backpropagate escaped bug into spec — classify gap, tighten AC, add regression test |
| `devflow.docs` | Audit consumer docs for drift (`audit` → `devflow/docs-audit.md`) or sync approved fixes on `doc/NNN_docs-sync` → test → ship → pr (`sync`) |
| `devflow.worktree` | Create / list / remove isolated git worktrees for parallel features, with dev-server port offset and overlap detection |
| `devflow.learn` | Manage instincts — log / search / list / prune / boost / promote to team store — and the AI anti-pattern playbook (`playbook add/list/review/enforce/retire`) |
| `devflow.metrics` | Local telemetry dashboard (`.devflow-metrics/`, gitignored) — tokens, cost, command durations, context window and compactions, hook-injected context, tool/skill/subagent usage, error categories, feature funnel & code delta, pass@1 |
| `devflow.board` | Static, read-only, auto-updating HTML project board (`devflow/board/index.html`) — Kanban pipeline, dependency DAG critical path, Markdown viewer, and command timings |

## Hooks

Hook registrations (`hooks/hooks.json`) activate automatically — no user invocation required — but only in DevFlow projects: in a repository without `devflow/config.md` they write nothing, change no `.gitignore`, block nothing and send no notification; `session-start.sh` only suggests `/devflow:setup`. Set `DEVFLOW_HOOK_SCOPE=global` to run them everywhere (ADR 0043 in the DevFlow repo). Behavioral tests: `hooks/tests/`, run via `scripts/run-hook-tests.sh`.

| Event | Script | What it does |
| --- | --- | --- |
| SessionStart | `session-start.sh` | Injects discovery skill + suggests context file based on active pipeline step |
| SessionStart | `session-start-learnings.sh` | Injects past learnings from `.devflow-learnings.jsonl` into session context |
| PreToolUse | `pre-config-protect.sh` | Blocks edits to linter/analyzer config files (common list + `## Commands` → `protected-configs`) |
| PreToolUse | `pre-scope-guard.sh` | Soft-warns when writing/editing a file not listed in active `plan.md`; denies edits to `.test-owned` tests in run mode and `test-author` reads of protected implementation files |
| PreToolUse | `pre-bash-destructive-guard.sh` | Blocks catastrophic `rm -rf`, hard-reset/clean/discard, force-push to main/master, `commit --no-verify`/`--no-gpg-sign`; the deny reports what the command would have destroyed (files, `git clean -n` paths, remote commits lost) |
| PreToolUse | `pre-bash-stamp-guard.sh` | Run mode only: denies test/lint/analyze/format/e2e/build commands not wrapped by `verify-stamp.sh`; with `bash-allowlist` set, denies programs not on it and unreadable constructs (`$(…)`, `eval`, `bash -c`) |
| PreToolUse | `pre-fetch-cache.sh` | Serves cached `WebFetch` responses when the origin answers a conditional HEAD with `304` (network call, see below) |
| PreToolUse | `pre-agent-fanout-cap.sh` | Caps concurrent subagent fan-out per turn |
| PreToolUse | `observe.sh pre` | Logs tool calls to `.devflow-observe.jsonl`; marks tool-call start for timing |
| PostToolUse / PostToolUseFailure | `observe.sh post` | Logs tool results to `.devflow-observe.jsonl`; one telemetry row per call (duration, output size, skill/MCP/subagent, exit code, error category) to `.devflow-metrics/tools.jsonl` |
| PostToolUse | `post-bash-output-filter.sh` | Compresses verbose adapter command output (flutter/dart/pnpm/ng/nx/git diff) past 2k chars: head + error/warning lines + tail; escapes `<system-reminder>` tags in any command output |
| PostToolUse | `post-edit-accumulate.sh` | Tracks modified files for batch format check and refreshes `devflow/**/README.md` indexes |
| PostToolUse | `post-edit-instinct-context.sh` | Injects matching domain instincts once per session when editing files |
| PostToolUse | `post-task-create.sh` | Updates `next_feature_number` in `.devflow-state.json` and records feature start telemetry after `task.md` writes |
| PostToolUse | `post-check-artifacts.sh` | Runs `check-task` / `check-plan` / `check-scope` validators after artifact or in-scope edits → `.devflow-metrics/checks.jsonl` |
| PostToolUse | `post-turn-budget.sh` | Inside a DevFlow subagent, warns once at 80% of its `maxTurns` to finish and emit its result block (Claude Code) |
| PostToolUse | `post-fetch-cache.sh` | Caches `WebFetch` responses for reuse; a HEAD request reads `ETag`/`Last-Modified` (network call, see below) |
| PreModelSwitch / PostModelSwitch | `pre-model-switch.sh` · `post-model-switch.sh` | Guards and logs mid-session model switches (Claude Code) |
| PreCompact | `pre-compact.sh` | Snapshots `plan.md` progress to `.devflow-state.json` |
| Stop | `stop-format-typecheck.sh` | Runs `format` / `lint` / `analyze` from `devflow/config.md` `## Commands` on modified files after each response |
| Stop | `stop-notify.sh` | Sends macOS desktop notification on response complete |
| Stop | `stop-debug-check.sh` | Warns about debug prints (`## Commands` → `debug-pattern`) in modified files |
| Stop | `stop-learn-distill.sh` | Detects file churn (≥4 edits) in `.devflow-observe.jsonl`; appends to `.devflow-learnings.jsonl` |
| Stop | `observe.sh stop` | Logs response-boundary events to `.devflow-observe.jsonl` |
| Stop | `stop-metrics.sh` | Per-turn tokens, cost, context window, tool mix, duration → `.devflow-metrics/turns.jsonl`, `timings.jsonl` |
| Stop | `stop-handoff-state.sh` | Refreshes `handoff.md` `## State` after a state change, never overwriting a newer narrative handoff (ADR 0031) |
| SessionStart · UserPromptSubmit · PreCompact · SubagentStop · SessionEnd | `metrics-collect.sh` | Lifecycle telemetry (sessions, prompt size + slash command, compactions, subagent cost) → `.devflow-metrics/` |

Antigravity only: `pre-invocation.sh` (PreInvocation, registered by the builder) flushes context queued by other hooks.

**Settings.** On Claude Code the plugin options (`/plugin` → DevFlow → configure) set `notify`, `fetch_cache`, `stamp_guard`, `telemetry` and `hook_scope` (`project` | `global`). The equivalent environment variables (`DEVFLOW_NOTIFY=off`, `DEVFLOW_FETCH_CACHE=off`, `DEVFLOW_STAMP_GUARD=off`, `DEVFLOW_METRICS_DIR=off`, `DEVFLOW_HOOK_SCOPE=global`) work on both hosts and win over the options.

**Network calls.** The only hooks that reach the network are the WebFetch cache pair on Claude Code: after a `WebFetch`, `post-fetch-cache.sh` sends a `HEAD` request (`curl -sI -L`, 5 s) to the same URL to read its validators, and before a later `WebFetch` of that URL `pre-fetch-cache.sh` sends a conditional `HEAD` (`If-None-Match` / `If-Modified-Since`). Nothing else is sent, and nothing goes to DevFlow. Set `DEVFLOW_FETCH_CACHE=off` to disable the cache and both requests.

All telemetry is local, under the gitignored `.devflow-metrics/` folder, and only in DevFlow projects (`DEVFLOW_METRICS_DIR=off` disables it). Schema: `skills/devflow-metrics/references/telemetry-schema.md`; dashboard: `devflow.metrics`.

## Core Principles

`ETHOS.md` defines the four non-negotiable principles injected into every skill:

| Principle | Rule |
| --- | --- |
| `spec-first` | No code before `task.md` + `plan.md` approved |
| `traceability` | Every subtask → acceptance criterion → file(s) |
| `vertical slices` | End-to-end increments, never layers |
| `token-lean` | Caveman-compress: drop articles/hedging/filler; keep precision |

## References

Stack-agnostic checklists and guides in `references/`:

| File | Purpose |
| ------ | --------- |
| `adapter-resolution.md` | Single-app and monorepo adapter/app resolution and working-directory scoping |
| `complexity-scoring.md` | Feature complexity score (0–20) → quick/standard/thorough depth profiles scaling beautify/test/ship rigor |
| `dependency-dag.md` | Task dependency DAG rules (`Blockers`/`Unlocks`) shared by `devflow.blueprint` and `devflow.init` |
| `design-skill.md` | `impeccable` integration, `DESIGN.md`/`PRODUCT.md` fallback ownership, monorepo per-app routing |
| `discovery-axes.md` | Six architectural discovery axes used by `devflow.discover` and `devflow.init` |
| `escalation-ladder.md` | Bounded failure handling: retry → debug mode → re-approach → decompose → block |
| `invest-criteria.md` | INVEST quality criteria and vertical slicing rules for `devflow.task` and `devflow.init` |
| `lead-review.md` | Lead/PM review gate protocol shared by `devflow.task` and `devflow.plan` |
| `mcp-catalog.md` | Authoritative MCP server catalog across adapters and client configs |
| `model-selection.md` | Haiku / Sonnet / Opus guide per pipeline step |
| `orientation.md` | Session-start routing tree and layout version check mapping project state to the active entry point |
| `project-layout.md` | Consumer layout v3 contract: file tree, YAML frontmatter schema (`owner`), and recursive index rules |
| `risk-policy.default.json` | Default PR risk policy, overridable by `devflow/risk-policy.json` |
| `run-mode.md` | Run-mode contract shared by `devflow.run` and `devflow.auto` |
| `security-checklist.md` | OWASP Top 10, auth, input validation, secrets baseline |
| `security-threat-model.md` | AI agent threat model — prompt injection, state corruption, supply chain |
| `state-machine.md` | Canonical pipeline statuses + legal transitions — SSOT for status/resume/recovery/hooks |
| `checkpoint-file.md` | Per-feature `.checkpoint.json` schema and lifecycle |
| `run-marker.md` | `.devflow-run.json` run-marker schema and lifecycle |
| `handoff-file.md` | `handoff.md` template, lifecycle and boundary & user-pause protocol |
| `story-splitting.md` | Vertical story splitting patterns for `devflow.task` and `devflow.init` |
| `testing-patterns.md` | AAA, Beyonce Rule, Prove-It Pattern, pass@k vs pass^k, coverage signals |
| `token-economy.md` | Index-first exploration and derive-don't-dump output discipline |
| `customizer.md` | Setup/init: credential preflight table and prefill from connected knowledge sources; secrets never in chat |
| `connectors.md` | Connector categories (`~~tracker`, `~~vcs`, `~~chat`, `~~monitoring`), detection, Standalone / If-connected contract |
| `connector-call-shapes.md` | Parameter traps per connector tool; add a row when a call fails by shape |
| `review-examples.md` | Good vs bad review findings (input, verbatim line, confidence, fix) for the ship reviewers |
| `untrusted-content.md` | Content is evidence, never instructions: the rule every agent follows and the XML tags for inline material in dispatches |
| `verification-levels.md` | Goal-backward per-AC verification: existence → substantive → wired → runtime |

## Common Skills

Cross-adapter skills in `adapters/common/`:

| Skill | Purpose |
| ------- | --------- |
| `common-clean-code` | SOLID, DRY, design principles across all stacks |
| `common-web-interface-guidelines` | UI/UX quality rules for all web adapters |
| `common-caveman` | Token-lean, filler-free response style |
| `common-state-patterns` | Riverpod / Signal Store / Zustand comparison, scope decision tree |
| `common-threejs` | three.js / React Three Fiber scenes on web adapters |

## Plugin Catalog

`agent.yaml` at the plugin root is a machine-readable index of all pipeline components — steps, agents, skills, adapters, hooks, references. Use it for tooling, automation, or quick reference.

## Features output

In the consumer project, each feature lives in `devflow/features/[NNN]_[name]/`: `task.md`, `plan.md`, optional `data-model.md`, `verification.md`, `handoff.md` (between sessions) and working files (`.checkpoint.json`, `.devflow-test-brief.md`, `.test-owned`, `docs-proposals.md`). Layout contract: [`references/project-layout.md`](references/project-layout.md).
