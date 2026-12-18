# DevFlow

DevFlow is a **spec-driven development pipeline** that turns a raw idea into a reviewed, tested, and merged feature. Each step maps to a skill (and optional slash command) that defines inputs, steps, outputs, and success criteria.

The workflow is **technology-agnostic**: stack-specific rules live in **adapters** under [`templates/devflow/adapters/`](templates/devflow/adapters/). Today the **Flutter**, **Angular**, **Next.js**, **NestJS**, and **three.js** adapters ship with this repo; adding more stacks means adding a new adapter folder and switching [`templates/devflow/config.md`](templates/devflow/config.md).

---

## Pipeline

```text
idea
  └── devflow.task   (resolves [NEEDS CLARIFICATION] markers inline)
        └── devflow.plan   (optional consistency check before implement)
              └── devflow.implement
                    └── [beautify]   (optional — offered at implement exit, not a command)
                          └── devflow.test
                                └── devflow.ship
                                      └── devflow.pr
```

Each step produces an artifact that feeds the next. Do not skip steps.

**UI first:** `devflow.mockup <idea>` builds a clickable, UI-only mockup through `impeccable` — fake actions over fixture data, each marked `MOCK(P-NN.AN)` — plus `devflow/mockups/[slug]/spec.md`, which describes every page's information, states and actions with their real logic. `devflow.task devflow/mockups/[slug]/spec.md` then implements it for real, one page group at a time, until `mock-ledger.sh residual` finds no fake left.

**Autonomous entry point:** `devflow.auto <idea>` chains `task → plan → implement → [beautify] → test → ship → pr` (beautify only with `--beautify`) in total autonomy from a raw idea to an opened pull request (defensible defaults + decision flags instead of clarification pauses; halts only on major discrepancies like Critical blockers, and documents minor discrepancies in the PR body).

---

## Pipeline steps (entry points)

| Step | Skill | Input → Output |
| -------- | -------- | ---------------- |
| `devflow.init` | [`templates/devflow/skills/devflow-init/SKILL.md`](templates/devflow/skills/devflow-init/SKILL.md) | Project brief + interview → greenfield repo + live tech scaffold (Nx, Angular, Next.js, Flutter, NestJS, three.js) + `AGENTS.md` + `devflow/context/{registry,constitution,product}.md` + `ADR-001` in `devflow/adr/` + `project-blueprint.md` + ordered `001..NNN` `task.md` files |
| `devflow.setup` | [`templates/devflow/skills/devflow-setup/SKILL.md`](templates/devflow/skills/devflow-setup/SKILL.md) | Consumer repo context + adapter templates → `devflow/config.md` (`Layout version: 3`), `AGENTS.md`, `devflow/context/{registry,constitution,product}.md`, `devflow/**/README.md` |
| `devflow.brainstorm` | [`templates/devflow/skills/devflow-brainstorm/SKILL.md`](templates/devflow/skills/devflow-brainstorm/SKILL.md) | Fuzzy idea → framed problem + distinct directions → `devflow/ideas/[slug].md` brief |
| `devflow.mockup` | [`templates/devflow/skills/devflow-mockup/SKILL.md`](templates/devflow/skills/devflow-mockup/SKILL.md) | Idea or brief → clickable UI-only mockup built through `impeccable` (fake actions over fixtures, `MOCK(P-NN.AN)` markers) + `devflow/mockups/[slug]/spec.md` with the real logic of every action per page |
| `devflow.task` | [`templates/devflow/skills/devflow-task/SKILL.md`](templates/devflow/skills/devflow-task/SKILL.md) | Idea → `devflow/features/[NNN]_[name]/task.md` |
| `devflow.plan` | [`templates/devflow/skills/devflow-plan/SKILL.md`](templates/devflow/skills/devflow-plan/SKILL.md) | `task.md` → `plan.md` |
| `devflow.discover` | [`templates/devflow/skills/devflow-discover/SKILL.md`](templates/devflow/skills/devflow-discover/SKILL.md) | Architecture question → compared options + ADR in `devflow/adr/` |
| `devflow.blueprint` | [`templates/devflow/skills/devflow-blueprint/SKILL.md`](templates/devflow/skills/devflow-blueprint/SKILL.md) | Large idea → multi-PR blueprint with dependency graph + adversarial review |
| `devflow.auto` | [`templates/devflow/skills/devflow-auto/SKILL.md`](templates/devflow/skills/devflow-auto/SKILL.md) | Raw idea → full pipeline (`task → ... → pr`) in total autonomy to opened PR |
| `devflow.implement` | [`templates/devflow/skills/devflow-implement/SKILL.md`](templates/devflow/skills/devflow-implement/SKILL.md) | `plan.md` → code on `feat \| fix \| …/[NNN]_[name]` |
| beautify (optional step, no command) | [`templates/devflow/skills/devflow-beautify/SKILL.md`](templates/devflow/skills/devflow-beautify/SKILL.md) | Implemented files → polished code; offered by `devflow.implement` at exit, chained by `devflow.run` / `devflow.auto` per profile |
| `devflow.test` | [`templates/devflow/skills/devflow-test/SKILL.md`](templates/devflow/skills/devflow-test/SKILL.md) | Feature → unit + integration tests |
| `devflow.ship` | [`templates/devflow/skills/devflow-ship/SKILL.md`](templates/devflow/skills/devflow-ship/SKILL.md) | Feature → parallel review (code-reviewer + security-auditor from `standard` up) → gate before PR |
| `devflow.pr` | [`templates/devflow/skills/devflow-pr/SKILL.md`](templates/devflow/skills/devflow-pr/SKILL.md) | Branch → PR to `main` |
| `devflow.status` | [`templates/devflow/skills/devflow-status/SKILL.md`](templates/devflow/skills/devflow-status/SKILL.md) | — → current pipeline state dashboard |
| `devflow.doctor` | [`templates/devflow/skills/devflow-doctor/SKILL.md`](templates/devflow/skills/devflow-doctor/SKILL.md) | — → pre-flight diagnostic (MCP reachability, CLI tools, pipeline state) |
| `devflow.hotfix` | [`templates/devflow/skills/devflow-hotfix/SKILL.md`](templates/devflow/skills/devflow-hotfix/SKILL.md) | Bug description → compact task+plan → failing regression test → fix → full suite + verification → PR (no beautify, no ship review) |
| `devflow.resume` | [`templates/devflow/skills/devflow-resume/SKILL.md`](templates/devflow/skills/devflow-resume/SKILL.md) | Interrupted or `blocked` feature → state resynced / unblocked (user-confirmed) → correct step re-entered |
| `devflow.run` | [`templates/devflow/skills/devflow-run/SKILL.md`](templates/devflow/skills/devflow-run/SKILL.md) | Approved plan → implement → [beautify] → test unattended, stops before ship |
| `devflow.backprop` | [`templates/devflow/skills/devflow-backprop/SKILL.md`](templates/devflow/skills/devflow-backprop/SKILL.md) | Escaped bug → spec gap classified, AC tightened, regression test |
| `devflow.docs` | [`templates/devflow/skills/devflow-docs/SKILL.md`](templates/devflow/skills/devflow-docs/SKILL.md) | Consumer repo → `devflow/docs-audit.md` (`audit`) or synced docs on `doc/NNN_docs-sync` → `devflow.pr` (`sync`) |
| `devflow.worktree` | [`templates/devflow/skills/devflow-worktree/SKILL.md`](templates/devflow/skills/devflow-worktree/SKILL.md) | Feature → isolated git worktree with port offset for parallel work |
| `devflow.learn` | [`templates/devflow/skills/devflow-learn/SKILL.md`](templates/devflow/skills/devflow-learn/SKILL.md) | — → manage instincts (local vs shared team gotchas, promote to `devflow/context/registry.md`) |
| `devflow.metrics` | [`templates/devflow/skills/devflow-metrics/SKILL.md`](templates/devflow/skills/devflow-metrics/SKILL.md) | — → telemetry dashboard (tokens/cost, step duration, pass@1, error categories, feature funnel) |
| `devflow.board` | [`templates/devflow/skills/devflow-board/SKILL.md`](templates/devflow/skills/devflow-board/SKILL.md) | — → static, read-only, auto-updating HTML project board (`devflow/board/index.html`) with Kanban, Dependency DAG, Markdown viewer, and command timings |

Skills are the only entry point (2.0.0): there are no command wrappers. Each step `devflow.<step>` is invoked as:

| Host | Slash name | Example |
| --- | --- | --- |
| Claude Code | `/devflow:<step>` | `/devflow:plan 003` |
| Antigravity CLI | `/devflow-<step>` | `/devflow-plan 003` |

**Migrating from 1.x (Claude Code):** `/devflow:devflow.<step>` (command) and `/devflow:devflow-<step>` (skill) both become `/devflow:<step>` — e.g. `/devflow:devflow.ship` → `/devflow:ship`. The skill now runs with its own frontmatter (`effort`, `disable-model-invocation`) instead of being read as text by a command. Antigravity CLI names are unchanged (`/devflow-<step>`).

---

## Project docs (in your app repo)

| File | Role | Read by |
| ------ | ------ | --------- |
| `AGENTS.md` | Global agent operating rules (token-lean, setup-managed sections; `CLAUDE.md`/`GEMINI.md` optional `@AGENTS.md` stubs) | setup + all steps (as host memory/context) |
| `ARCHITECTURE.md` | Technical architecture overview, Mermaid diagram (~20 nodes), and `Verified at` SHA (root + `<app>/ARCHITECTURE.md` in monorepo) | plan, reviewer, blueprint, discover, ship |
| `DESIGN.md` & `PRODUCT.md` | Visual design system (`DESIGN.md`) and design brief (`PRODUCT.md`) — written by `impeccable` or DevFlow fallback (`owner: devflow`) per UI app | task, plan, implement (`[ui]`), beautify |
| `devflow/README.md` | Index-first documentation map (`~Tokens` + summaries across `devflow/**/README.md`) | all steps (index-first exploration) |
| `devflow/context/registry.md` | Shared patterns and conventions summary | setup + plan → pr |
| `devflow/context/constitution.md` | Architecture, stack, layout (`Layout version: 3` in `devflow/config.md`) | setup + plan → pr |
| `devflow/context/product.md` | Domain/feature roadmap & actor specs (distinct from root `PRODUCT.md` design brief; updated deterministically by `devflow-state.sh product-status`) | setup + task + implement + pr |
| `devflow/playbook.md` | Project AI anti-pattern playbook (`AP-NNN`), queried deterministically by `playbook.sh query` and maintained via `devflow.learn playbook` | plan, implement, ship, backprop |
| `devflow/design/ui-guidelines.md` | Stack UI implementation guidelines (theme token path, shared libs, states, a11y, i18n; `devflow/design/apps/<app>.md` in monorepo) | plan (`[ui]`), implement, beautify |
| `devflow/mockups/[slug]/spec.md` | Mockup behaviour spec from `devflow.mockup`: pages, states, every action (`P-NN.AN`) with mock behaviour and real logic, proposed contracts, open questions; `site/` holds the static mockup (`html` target) | task (source file), `mock-ledger.sh` |

`devflow.setup` manages `AGENTS.md`, `ARCHITECTURE.md`, `devflow/context/{registry,constitution,product}.md`, `devflow/design/ui-guidelines.md`, `devflow/config.md` (`Layout version: 3`), and recursive `devflow/**/README.md` indexes (plus `DESIGN.md`/`PRODUCT.md` fallbacks when `impeccable` cannot run). By default it updates only `devflow-managed` blocks; pass `--force` to overwrite full files. Upgrading from 2.x? Run `/devflow.setup` (interactive) for atomic `git mv` migration — v3 drops legacy root path fallbacks (ADR 0029).

---

## Repository layout

```text
dev_flow/
├── templates/
│   └── devflow/                     # Plugin source — edit here
│       ├── manifest.json            # Plugin metadata (name, version, author)
│       ├── agent.yaml               # Machine-readable catalog of steps, agents, skills, adapters, hooks
│       ├── config.md                # Active adapter id
│       ├── AGENTS.md                # Global agent rules
│       ├── CONTRIBUTING.md
│       ├── ETHOS.md
│       ├── assets/                  # Shared templates (ADR, task, playbook, run report)
│       ├── evals/                   # Trigger-routing eval cases (Tier 2 run-evals.sh, Tier 2b run-live-trigger-evals.sh)
│       ├── hooks/
│       │   ├── hooks.json           # Lifecycle hook config
│       │   ├── *.sh                 # Hook scripts
│       │   ├── lib/                 # Shared hook helpers (payload, emit, async-run)
│       │   └── tests/               # Hook behavioral suites (run-hook-tests.sh)
│       ├── skills/                  # Core pipeline skills (devflow-*); each may ship references/, assets/, scripts/
│       │   ├── devflow-auto/
│       │   ├── devflow-backprop/
│       │   ├── devflow-beautify/        # optional step, no slash command
│       │   ├── devflow-blueprint/
│       │   ├── devflow-board/
│       │   ├── devflow-brainstorm/
│       │   ├── devflow-discover/
│       │   ├── devflow-docs/
│       │   ├── devflow-doctor/
│       │   ├── devflow-hotfix/
│       │   ├── devflow-implement/
│       │   ├── devflow-init/
│       │   ├── devflow-learn/
│       │   ├── devflow-metrics/
│       │   ├── devflow-mockup/
│       │   ├── devflow-plan/
│       │   ├── devflow-pr/
│       │   ├── devflow-resume/
│       │   ├── devflow-run/
│       │   ├── devflow-setup/
│       │   ├── devflow-ship/
│       │   ├── devflow-status/
│       │   ├── devflow-task/
│       │   ├── devflow-test/
│       │   └── devflow-worktree/
│       ├── adapters/
│       │   ├── ADAPTER.schema.md
│       │   ├── angular/             # angular-animations, -architecture, -aria, -component, -forms, -http, -routing, -state, -testing, -theme
│       │   ├── flutter/             # flutter-architecture, -supabase, -migrations, -theme, -riverpod, -models, -layout, -form
│       │   ├── nextjs/              # nextjs-architecture, -server, -components, -state, -ui, -forms, -testing, -metadata, -performance
│       │   ├── nestjs/              # nestjs-architecture, -error-handling, -security, -performance, -database, -api-design, -testing, -microservices
│       │   ├── threejs/             # threejs-architecture, -shaders, -animation, -physics
│       │   └── common/              # common-clean-code, -web-interface-guidelines, -caveman, -state-patterns, -threejs
│       ├── agents/
│       │   ├── brainstormer.md
│       │   ├── code-reviewer.md
│       │   ├── doc-keeper.md
│       │   ├── finding-validator.md
│       │   ├── plan-reviewer.md
│       │   ├── pr-risk-assessor.md
│       │   ├── security-auditor.md
│       │   ├── silent-failure-hunter.md
│       │   ├── slice-implementer.md
│       │   ├── step-runner.md
│       │   ├── task-reviewer.md
│       │   ├── test-analyzer.md
│       │   └── test-author.md
│       ├── references/
│       │   ├── adapter-resolution.md
│       │   ├── complexity-scoring.md
│       │   ├── connector-call-shapes.md
│       │   ├── connectors.md
│       │   ├── customizer.md
│       │   ├── dependency-dag.md
│       │   ├── design-skill.md
│       │   ├── discovery-axes.md
│       │   ├── escalation-ladder.md
│       │   ├── invest-criteria.md
│       │   ├── lead-review.md
│       │   ├── mcp-catalog.md
│       │   ├── model-selection.md
│       │   ├── orientation.md
│       │   ├── project-layout.md
│       │   ├── risk-policy.default.json
│       │   ├── run-mode.md
│       │   ├── security-checklist.md
│       │   ├── security-threat-model.md
│       │   ├── state-machine.md
│       │   ├── checkpoint-file.md
│       │   ├── run-marker.md
│       │   ├── handoff-file.md
│       │   ├── story-splitting.md
│       │   ├── testing-patterns.md
│       │   ├── token-economy.md
│       │   ├── review-examples.md
│       │   ├── untrusted-content.md
│       │   └── verification-levels.md
│       └── scripts/                 # Shared runtime + quality scripts (test-*.sh suites omitted below)
│           ├── agy-statusline.sh        # Antigravity TUI status line (Antigravity build only)
│           ├── check-adapter-versions.sh
│           ├── check-dag.sh
│           ├── check-doc-impact.sh      # Docs whose covers: frontmatter matches changed paths
│           ├── devflow-state.sh
│           ├── docs-drift.sh
│           ├── docs-index.sh
│           ├── docs-inventory.sh        # Regenerates counts / hooks table blocks in docs
│           ├── docs-packet.sh
│           ├── inventory-consumer-paths.sh
│           ├── metrics.sh
│           ├── mock-ledger.sh      # devflow.mockup spec ↔ MOCK(P-NN.AN) markers; residual fakes
│           ├── next-adr-number.sh
│           ├── playbook.sh
│           ├── pr-risk.sh
│           ├── run-evals.sh
│           ├── run-live-trigger-evals.sh
│           ├── run-hook-tests.sh
│           ├── test-brief.sh
│           ├── validate-adapters.sh
│           ├── validate-adrs.sh
│           ├── validate-consumer-paths.sh
│           ├── validate-doc-coverage.sh # Source → doc coverage, no snapshots
│           ├── validate-doc-links.sh
│           ├── vcs.sh
│           ├── follow-ups.sh
│           ├── validate-mermaid.sh
│           ├── validate-skills.sh
│           └── verify-stamp.sh
│       # Skill-local scripts: skills/devflow-board/scripts/board.sh,
│       # skills/devflow-doctor/scripts/doctor.sh, skills/devflow-ship/scripts/review-packet.sh, …
├── dist/
│   ├── devflow/                     # Claude Code build — do not edit directly
│   │   ├── .claude-plugin/          # Claude Code plugin manifest (generated)
│   │   └── ...                      # Mirror of templates/devflow/ (minus dev-only files)
│   └── devflow-antigravity/         # Antigravity CLI build — do not edit directly
│       ├── .antigravity-plugin/     # plugin.json (generated)
│       ├── hooks.json               # hooks/hooks.json translated to agy events/tools
│       ├── rules/                   # devflow-orientation.md (static routing rule)
│       └── ...                      # skills/agents with Claude-only frontmatter removed
├── scripts/
│   ├── benchmark-headless.sh        # Offline --dry-run / live harness; --compare-ref A/B with a +15% token regression gate
│   ├── benchmarks/                  # Benchmark tasks (tasks.json), Tier 3 cases, fixtures, goldens, grader + comparator prompts
│   ├── eval-tier3.sh                # Tier 3 behavioral evals: seeded-bug / clean-patch reviews, golden artifacts, baseline + blind A/B
│   ├── test-eval-tier3.sh           # Offline self-test for eval-tier3.sh (stub claude)
│   ├── test-benchmark-headless.sh   # Self-test for the benchmark harness
│   ├── build-plugin.sh              # Orchestrator: reads manifest.json, calls builders
│   ├── create-adapter.sh            # Scaffold a new technology adapter
│   ├── install-plugin.sh            # Unified local installer (Claude Code + Antigravity CLI)
│   ├── policy-scan.sh               # Anthropic directory policy self-scan of dist/devflow (claude -p, advisory)
│   ├── policy/                      # Policy prompt + schema from claude-plugins-official (Apache-2.0)
│   ├── test-policy-scan.sh          # Offline self-test for policy-scan.sh
│   └── builders/
│       ├── common.sh                # Shared helpers (ok/warn/fail/step)
│       ├── build-claude.sh          # Generates dist/devflow/ for Claude Code
│       └── build-antigravity.sh     # Generates dist/devflow-antigravity/ from dist/devflow/
├── .github/
│   └── workflows/
│       ├── adapter-freshness.yml    # CI: weekly check of adapter Verified against versions
│       ├── build-verify.yml         # CI: verify dist/ is in sync on every PR
│       └── release-please.yml       # CI: automated semver bump + GitHub Release on main push
├── release-please-config.json
├── .release-please-manifest.json
└── CHANGELOG.md
```

Feature folders (in the consumer project) use zero-padded ids (`001`, `002`, …) and `kebab-case` names confirmed with the user.

---

## Build system

The plugin uses a manifest-driven build: source lives in `templates/devflow/`, built output in `dist/devflow/` (Claude Code) and `dist/devflow-antigravity/` (Antigravity CLI), both committed. Run the build after any change to skills, adapters, or hooks:

```bash
# Rebuild dist/ after any source change
bash scripts/build-plugin.sh

# Validate all SKILL.md files
bash templates/devflow/scripts/validate-skills.sh

# Validate all adapters against ADAPTER.schema.md
bash templates/devflow/scripts/validate-adapters.sh
```

The build is **idempotent** — it recreates both `dist/` trees from scratch on every run. Requires `jq` (`brew install jq`); runs `agy plugin validate` on the Antigravity tree when `agy` is installed.

---

## Plugins (Claude Code & Antigravity CLI)

DevFlow ships one build per host, generated from the same source: [`dist/devflow/`](dist/devflow/) for Claude Code and [`dist/devflow-antigravity/`](dist/devflow-antigravity/) for Antigravity CLI (`agy`). Cursor is no longer supported (removed in 2.0.0).

### What works on each host

| Feature | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Pipeline skills, adapters, references | ✅ `/devflow:<step>` | ✅ `/devflow-<step>` |
| User-only skills (`disable-model-invocation`: pr, hotfix, ship, auto, …) | ✅ run only on `/` | ✅ run only on `/` (honored by agy 1.4.9) |
| Hidden steps (`user-invocable: false`: beautify, offered by implement) | ✅ not in the `/` menu | ⚠️ field stripped — still listed as `/devflow-beautify` |
| Read-only skills (`disallowed-tools`: status, metrics, resume) | ✅ Write/Edit denied | ⚠️ field stripped — read-only by the skill's rules only |
| Review subagents (`agents/`) | ✅ read-only tools, `model: sonnet` | ✅ read-only tools (`read_file`, `run_command`), subagent model tiers (`flash_lite` / `inherit` / `pro`), `mainAgent: false` for internal agents |
| Per-step model in `devflow.run` / `devflow.auto` | ✅ `sonnet` step-runners, `opus` only on `thorough` | ✅ subagent `Model` mapped to `flash_lite` / `inherit` / `pro`; main skills run on session model |
| Destructive-command / config-protect / scope guards | ✅ | ✅ (`run_command`, `write_file`, `edit_file`) |
| Observe log, instincts, churn learning | ✅ | ✅ |
| Format + typecheck on Stop, debug-print check | ✅ (shown as `systemMessage`) | ✅ (queued to `user_markdown` on next `PreInvocation` + agy log) |
| Token/cost metrics | ✅ tokens + cost | ✅ tokens + relative Gemini cost estimate + thinking/slash commands |
| Session-start orientation + instincts | ✅ injected as context | ✅ `SessionStart` `injectSteps` + `PreInvocation` flush + `dist/devflow-antigravity/rules/devflow-orientation.md` |
| Pre-compaction state snapshot | ✅ | ❌ no PreCompact event |
| Model-switch guard + audit | ✅ | ❌ no model-switch events |
| Retry-loop detection on failed tools | ✅ (`PostToolUseFailure`) | ✅ (`error` field) |
| Bash output filtering, WebFetch cache | ✅ | ❌ no output rewrite / no tool output in payload |

### Unified Installer (Recommended)

Install or link DevFlow across all detected platforms (Antigravity, Claude Code) with a single command:

```bash
# Install to all detected platforms (auto-detects ~/.gemini, ~/.claude)
bash scripts/install-plugin.sh

# Or install to a specific platform:
bash scripts/install-plugin.sh antigravity
bash scripts/install-plugin.sh claude
```

### Install via Claude Code marketplace

```text
/plugin marketplace add Gabriele-bil/dev_flow
/plugin install devflow@devflow
```

Skills are namespaced — use them as `/devflow:task`, `/devflow:plan`, etc.

### Install locally (Claude Code)

```bash
claude --plugin-dir ./dist/devflow
```

### Install on Antigravity CLI (`agy`)

```bash
# Validate the built plugin first (zero errors/warnings)
agy plugin validate --strict ./dist/devflow-antigravity

# Install locally from a cloned repo
agy plugin install ./dist/devflow-antigravity

# Or install directly from GitHub (subfolder URL)
agy plugin install https://github.com/Gabriele-bil/dev_flow/tree/main/dist/devflow-antigravity
```

Inside `agy`, verify loaded components with `/hooks`, `/skills`, `/agents`, or `/plugin list` (CLI: `agy plugin list --json` and `agy agents`). You can also launch standalone review sessions directly with `agy --agent code-reviewer` or `agy --agent security-auditor`, or script structured headless checks via `agy -p ... --output-format json --json-schema ...`. Hook payload fixtures and capture notes: [`templates/devflow/hooks/tests/fixtures/antigravity/README.md`](templates/devflow/hooks/tests/fixtures/antigravity/README.md).

More detail: [`templates/devflow/README.md`](templates/devflow/README.md).

### Recommended companion plugin: code-review-graph

Use `code-review-graph` for blast-radius aware reviews with one setup:

- `pipx install code-review-graph` (or `pip install code-review-graph`)
- `code-review-graph install` (auto-detects configured platforms, including Claude Code)
- `code-review-graph build` (initial graph indexing per repository)

### Recommended companion skill: impeccable (UI design)

Angular, Next.js and Flutter projects: install [impeccable](https://github.com/pbakaus/impeccable) and DevFlow coordinates UI design with it — `devflow.setup` installs it automatically at project scope when Node or Claude plugin CLI is available (`npx impeccable install` / `claude plugin`), runs `/impeccable init` + `/impeccable document` (`PRODUCT.md`, `DESIGN.md`) interactively (root and per UI app in monorepo), and writes compatible DevFlow fallbacks (`owner: devflow`) plus `devflow/design/ui-guidelines.md` (`apps/<app>.md` in monorepo) whenever `impeccable` is unavailable, declined, greenfield, or in run mode (ADR 0030). `devflow.plan` tags `[ui]` files and loads `ui-guidelines.md`; `devflow.implement` passes them to `impeccable` (or reads `DESIGN.md` directly); `devflow.beautify` verifies compliance; `devflow.doctor` / `devflow.ship` flag missing files or suggest `/impeccable document`. `devflow.mockup` uses it to design every page of a clickable mockup before any real logic exists (fallback: `DESIGN.md` + its craft passes).

Manual install:

```text
/plugin marketplace add pbakaus/impeccable
/plugin install impeccable@impeccable
```

Any host (Antigravity included): `npx impeccable install` from the project root. Contract: [`templates/devflow/references/design-skill.md`](templates/devflow/references/design-skill.md).

### Required MCP baseline

| Adapter | MCP servers |
| --------- | ------------- |
| Angular | `context7`, `sequential-thinking` |
| Flutter | `context7`, `sequential-thinking`, `dart`, `supabase` |
| Next.js | `context7`, `sequential-thinking` |
| NestJS | `context7`, `sequential-thinking` |
| three.js | `context7`, `sequential-thinking`, `playwright` |

---

## Agents

Specialized agents live in [`templates/devflow/agents/`](templates/devflow/agents/): the code reviewers and finding validator are dispatched by `devflow.ship`, the brainstormer by `devflow.brainstorm`, the task reviewer by `devflow.task`, the plan reviewer by `devflow.plan` / `devflow.blueprint`, the slice implementer and doc keeper by `devflow.implement`, the test author by `devflow.test` / `devflow.hotfix`, the PR risk assessor by `devflow.pr`, the step runner by `devflow.run` / `devflow.auto`:

| Agent | File | Role |
| ------- | ------ | ------ |
| Step Runner | [`agents/step-runner.md`](templates/devflow/agents/step-runner.md) | Runs one pipeline step — or a step group (`task → plan` in `devflow.auto`, `implement --fix → test` in the ship fix loop) — in its own context for `devflow.run` / `devflow.auto` (Claude Code: per-step model); returns a `RESULT:` line |
| Finding Validator | [`agents/finding-validator.md`](templates/devflow/agents/finding-validator.md) | Re-checks each Critical/Required ship finding against the cited `file:line`; discards only what the code disproves, so a false positive never starts a fix loop |
| Brainstormer | [`agents/brainstormer.md`](templates/devflow/agents/brainstormer.md) | Generates distinct product directions for a framed problem — value mechanism, riskiest assumption, smallest test, size — in a clean context |
| Task Reviewer | [`agents/task-reviewer.md`](templates/devflow/agents/task-reviewer.md) | Product-manager second read of a draft `task.md` (≥ 3 use cases or file/ticket input): source fidelity, product overlap, INVEST, BDD criteria, async states, scope boundaries |
| Plan Reviewer | [`agents/plan-reviewer.md`](templates/devflow/agents/plan-reviewer.md) | Engineering-lead critique of a draft `plan.md` (`standard`/`thorough`) or blueprint before it is written: codebase fit, reuse, contracts-first slicing, dependencies, risks, over-engineering |
| Code Reviewer | [`agents/code-reviewer.md`](templates/devflow/agents/code-reviewer.md) | 7-axis code review: correctness, readability, architecture, security, performance, scope fidelity, simplicity, and `devflow/playbook.md` compliance |
| Silent Failure Hunter | [`agents/silent-failure-hunter.md`](templates/devflow/agents/silent-failure-hunter.md) | `thorough` ship lens: empty or log-and-continue catch blocks, swallowed rejections, fallbacks that mask failures, ignored error results |
| Test Analyzer | [`agents/test-analyzer.md`](templates/devflow/agents/test-analyzer.md) | `thorough` ship lens: tests that cannot fail, mocks of the unit under test, unprotected acceptance-criteria edge cases |
| Security Auditor | [`agents/security-auditor.md`](templates/devflow/agents/security-auditor.md) | Exploitable vulnerabilities, threat modeling, secure coding |
| PR Risk Assessor | [`agents/pr-risk-assessor.md`](templates/devflow/agents/pr-risk-assessor.md) | Read-only PR risk assessment for `devflow.pr` Step 5b (blast radius, `WHY` / `REVIEW FOCUS`, one-way risk escalation; paired with `risk:*` labels and native `gh pr merge --auto` for `docs`) |
| Slice Implementer | [`agents/slice-implementer.md`](templates/devflow/agents/slice-implementer.md) | Implements one disjoint `plan.md` vertical slice inside wave orchestration (`devflow.implement` / run mode), returning structured `SLICE:` results |
| Doc Keeper | [`agents/doc-keeper.md`](templates/devflow/agents/doc-keeper.md) | Updates `sync`/`managed` docs declared in `## Docs` (and writes out-of-map proposals to `docs-proposals.md`) at `devflow.implement` Step 7c |
| Test Author | [`agents/test-author.md`](templates/devflow/agents/test-author.md) | Writes acceptance, unit, integration, and E2E tests exclusively from `.devflow-test-brief.md` without reading implementation function bodies (ADR 0034) |

`devflow.ship` runs `code-reviewer` (plus `security-auditor` on `standard`/`thorough` profiles) in parallel, synthesizes reports into a Ship Gate Report, and routes to `devflow.pr` only if no blockers are found.

---

## References

Shared checklists and patterns in [`templates/devflow/references/`](templates/devflow/references/):

| File | Purpose |
| ------ | --------- |
| [`accessibility-checklist.md`](templates/devflow/skills/devflow-beautify/references/accessibility-checklist.md) | WCAG 2.1 AA checklist (`devflow-beautify`) — keyboard, screen readers, touch targets |
| [`adapter-resolution.md`](templates/devflow/references/adapter-resolution.md) | Single-app and monorepo adapter/app resolution and working-directory scoping |
| [`complexity-scoring.md`](templates/devflow/references/complexity-scoring.md) | Feature complexity score (0–20) → `quick` / `standard` / `thorough` depth profiles |
| [`dependency-dag.md`](templates/devflow/references/dependency-dag.md) | Task dependency DAG rules (`Blockers`/`Unlocks`) shared by `devflow.blueprint` and `devflow.init` |
| [`design-skill.md`](templates/devflow/references/design-skill.md) | `impeccable` integration, `DESIGN.md`/`PRODUCT.md` fallback ownership (`owner: devflow`), and monorepo per-app routing |
| [`discovery-axes.md`](templates/devflow/references/discovery-axes.md) | Six architectural discovery axes used by `devflow.discover` and `devflow.init` |
| [`escalation-ladder.md`](templates/devflow/references/escalation-ladder.md) | Bounded failure handling: retry → debug mode → re-approach → decompose → block |
| [`invest-criteria.md`](templates/devflow/references/invest-criteria.md) | INVEST quality criteria and vertical slicing rules for `devflow.task` and `devflow.init` |
| [`lead-review.md`](templates/devflow/references/lead-review.md) | Lead/PM review gate protocol shared by `devflow.task` (Step 5b) and `devflow.plan` (Step 4f) |
| [`mcp-catalog.md`](templates/devflow/references/mcp-catalog.md) | MCP server catalog across adapters — universal baseline, stack-specific, client configs |
| [`model-selection.md`](templates/devflow/references/model-selection.md) | Haiku / Sonnet / Opus guide per pipeline step |
| [`orientation.md`](templates/devflow/references/orientation.md) | Session-start routing tree mapping project state and layout version to the active pipeline entry point |
| [`project-layout.md`](templates/devflow/references/project-layout.md) | Consumer layout v3 contract, root allowlist, YAML frontmatter schema, and recursive index rules |
| [`risk-policy.default.json`](templates/devflow/references/risk-policy.default.json) | Default PR risk policy (weights, thresholds, core/security paths, labels, automerge) overridable by `devflow/risk-policy.json` |
| [`run-mode.md`](templates/devflow/references/run-mode.md) | Run-mode contract shared by `devflow.run` and `devflow.auto` |
| [`security-checklist.md`](templates/devflow/references/security-checklist.md) | OWASP Top 10, auth, input validation, secrets baseline |
| [`security-threat-model.md`](templates/devflow/references/security-threat-model.md) | AI agent threat model — prompt injection, state corruption, supply chain |
| [`state-machine.md`](templates/devflow/references/state-machine.md) | Canonical pipeline statuses, legal transitions, and active feature resolution |
| [`checkpoint-file.md`](templates/devflow/references/checkpoint-file.md) | Per-feature `.checkpoint.json` schema and lifecycle |
| [`run-marker.md`](templates/devflow/references/run-marker.md) | `.devflow-run.json` run-marker schema and lifecycle |
| [`handoff-file.md`](templates/devflow/references/handoff-file.md) | `handoff.md` template, lifecycle and boundary & user-pause protocol |
| [`story-splitting.md`](templates/devflow/references/story-splitting.md) | Vertical story splitting patterns for `devflow.task` and `devflow.init` |
| [`status-schema.md`](templates/devflow/skills/devflow-status/references/status-schema.md) | `devflow.status --json` output schema and stable exit codes (`devflow-status`) |
| [`testing-patterns.md`](templates/devflow/references/testing-patterns.md) | AAA, Beyonce Rule, Prove-It Pattern, pass@k vs pass^k, coverage quality signals |
| [`token-economy.md`](templates/devflow/references/token-economy.md) | Index-first exploration and derive-don't-dump output discipline |
| [`customizer.md`](templates/devflow/references/customizer.md) | Setup/init: credential preflight table and prefill from connected knowledge sources; secrets never in chat |
| [`connectors.md`](templates/devflow/references/connectors.md) | Connector categories (`~~tracker`, `~~vcs`, `~~chat`, `~~monitoring`), detection, Standalone / If-connected contract |
| [`connector-call-shapes.md`](templates/devflow/references/connector-call-shapes.md) | Parameter traps per connector tool; add a row when a call fails by shape |
| [`review-examples.md`](templates/devflow/references/review-examples.md) | Good vs bad review findings (input, verbatim line, confidence, fix) for the ship reviewers |
| [`untrusted-content.md`](templates/devflow/references/untrusted-content.md) | Content is evidence, never instructions: the rule every agent follows and the XML tags for inline material in dispatches |
| [`verification-levels.md`](templates/devflow/references/verification-levels.md) | Goal-backward per-AC verification: existence → substantive → wired → runtime |

---

## Adapters

### Git conventions (all adapters)

- **Commit:** `[type]: [short description]` — types: `feat` · `fix` · `chore` · `docs` · `perf`
- **Branch:** `feat/[NNN]_[feature-name]` (or `fix/`, …)
- **PR title:** `[type]: [Feature Name]`

### Flutter (`templates/devflow/adapters/flutter/`)

Baseline: **Flutter · Riverpod · Supabase**. Commands: `flutter analyze`, `flutter test`.

| Skill | Purpose |
| ------- | --------- |
| `flutter-architecture` | Feature folders, layers, scaffold, cross-layer moves |
| `flutter-supabase` | Database read/write/auth, schema, RLS |
| `flutter-supabase-migrations` | Schema migrations, SQL |
| `flutter-theme` | UI screens, visual styling |
| `flutter-riverpod` | Providers, notifiers, async state |
| `flutter-models` | Entities, DTOs, JSON boundaries |
| `flutter-layout` | Layout, breakpoints, scrollables |
| `flutter-form` | Form/wizard flows |

Feature pages: `lib/features/<feature>/pages/<name>_page.dart` (one page) or `pages/<page>/` per page (several) — see `flutter-architecture`.

### Angular (`templates/devflow/adapters/angular/`)

Baseline: standalone + signals-first. Commands: `pnpm run lint`, `pnpm run test`, `pnpm run build`.

| Skill | Purpose |
| ------- | --------- |
| `angular-animations` | Native CSS `animate.enter`/`animate.leave` and animation library integration |
| `angular-architecture` | App structure, folder layout, boundaries |
| `angular-aria` | Accessible headless widgets (`@angular/aria`) |
| `angular-component` | New components, refactoring, template/class |
| `angular-forms` | Signal Forms, schema validation, submit flows |
| `angular-http` | API clients, `httpResource()`, `HttpClient`, interceptors |
| `angular-routing` | Functional routes, guards, resolvers, lazy loading, SSR/hydration |
| `angular-state` | Global & local state management with NgRx Signal Store |
| `angular-testing` | Vitest + TestBed testing patterns |
| `angular-theme` | Theme & styling with Tailwind |

### Next.js (`templates/devflow/adapters/nextjs/`)

Baseline: **Next.js 16 App Router (Cache Components) · Zustand · Tailwind CSS 4 + shadcn/ui · Server Actions + API Routes · Jest + RTL · Playwright**. Commands: `pnpm lint`, `pnpm test`, `pnpm build`.

| Skill | Purpose |
| ------- | --------- |
| `nextjs-architecture` | App structure, folder layout, route segments, parallel/intercepting routes |
| `nextjs-server` | Server Components, Server Actions, API Routes, data fetching, `'use cache'` |
| `nextjs-components` | Client Components, React hooks, interactivity, hydration errors |
| `nextjs-state` | Zustand stores, client state management |
| `nextjs-ui` | shadcn/ui, Tailwind, design tokens, dark mode, responsive |
| `nextjs-forms` | React Hook Form, Zod validation, form flows, Server Actions |
| `nextjs-testing` | Jest + RTL, unit/integration tests, coverage |
| `nextjs-metadata` | SEO, metadata, OG images, `generateMetadata`, sitemap, robots |
| `nextjs-performance` | Image optimization, font loading, script strategies, bundling |

### NestJS (`templates/devflow/adapters/nestjs/`)

Baseline: **NestJS 12 · TypeORM 1 or Prisma 7 · class-validator or Standard Schema · @nestjs/swagger · @nestjs/jwt + Passport · @nestjs/testing + Supertest**. Commands: `npm run lint`, `npm run test`, `npm run build`.

| Skill | Purpose |
| ------- | --------- |
| `nestjs-architecture` | Modules, DI, repository pattern, provider scopes, `ConfigModule` |
| `nestjs-error-handling` | HTTP exceptions, exception filters, async error handling, structured logging |
| `nestjs-security` | Input validation, guards, JWT auth, rate limiting, output sanitization |
| `nestjs-performance` | Async lifecycle hooks, lazy loading, query optimization, caching, graceful shutdown |
| `nestjs-database` | N+1 avoidance, migrations, transactions (TypeORM 1 or Prisma 7 — project choice) |
| `nestjs-api-design` | DTOs/serialization, interceptors, pipes, versioning, API-consumer accessibility (OpenAPI, RFC 7807 errors) |
| `nestjs-testing` | `TestingModule` unit tests, Supertest e2e, mocking external services |
| `nestjs-microservices` | `@MessagePattern`/`@EventPattern`, BullMQ queues, Terminus health checks |

### three.js (`templates/devflow/adapters/threejs/`)

Standalone 3D web apps on Vite (three.js inside Next.js or Angular stays on those adapters and loads `common-threejs`). Two variants chosen at setup: `vanilla` TypeScript or React + React Three Fiber. Baseline: **three.js (WebGLRenderer default, WebGPU + TSL by plan) · Vite · TypeScript · Zustand · Rapier on demand · Vitest + Playwright canvas screenshots**. Commands: `pnpm lint`, `pnpm exec tsc -b`, `pnpm exec vitest run`, `pnpm build`.

| Skill | Purpose |
| ------- | --------- |
| `threejs-architecture` | Folder layout per variant, app owner of renderer and loop, scene/state/UI separation, systems, asset manifest |
| `threejs-shaders` | GLSL `ShaderMaterial` on WebGL, TSL NodeMaterials and `RenderPipeline` on WebGPU, uniforms, precompile |
| `threejs-animation` | glTF clips, procedural motion, camera controls, pointer/keyboard input, raycasting |
| `threejs-physics` | Rapier: fixed timestep, worker decision, colliders from collision meshes, sync, deterministic tests |

### Common (`templates/devflow/adapters/common/`)

| Skill | Purpose |
| ------- | --------- |
| `common-clean-code` | Shared clean code patterns across all stacks |
| `common-web-interface-guidelines` | UI/UX quality rules applied during beautify on all web adapters |
| `common-caveman` | Token-lean, filler-free response style for plans and reviews |
| `common-state-patterns` | Cross-adapter state management guide — Riverpod / Signal Store / Zustand comparison, scope decision tree, unified mental model |
| `common-threejs` | three.js / React Three Fiber on web adapters — version-pinned APIs, WebGL vs WebGPU + TSL, dispose, glTF pipeline, frame budget, visual verification |
