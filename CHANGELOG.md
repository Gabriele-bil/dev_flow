# Changelog

## [3.2.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v2.3.0...devflow-v3.2.0) (2026-12-07)


### Features

* **docs-audit (`5.1`, ADR 0035):** Added core skill `devflow.docs` (`audit` / `sync` via `doc/NNN_docs-sync` → `devflow.pr`), deterministic `scripts/docs-drift.sh` (broken links, missing package/make commands, `.env.example`/code env drift, stale `Covers:` globs, `product.md` mismatches, and `docs.audit` telemetry), read-only `audit` mode on `doc-keeper`, `devflow/docs-audit.md` excluded from `docs-index.sh --check`, and routing eval cases.
* **playbook-enforce (`5.2`, ADR 0036):** Added `playbook.sh check --promote-enforced`, `enforce` (`Detect:` + `Ratchet:` thresholds), full `prune --stale` cross-check against `playbook.jsonl` / `[playbook:AP-NNN]` / workspace globs, slice-scoped rule query injection in `slice-implementer`/`step-runner`, and post-injection recurrence tracking (`playbook.recurrence` vs `playbook.query`) in `metrics.sh`.
* **adr-backfill (`5.3`):** Completed retroactive ADRs `0005`–`0009` and `0011`–`0019`, populated active `Enforced by:` checks across `0029`–`0037` (zero `pending:` markers), and verified with `validate-adrs.sh`.
* **test-barrier-and-risk (`5.4`, `5.5`):** Added Level 2 `barrier_reads` (`+10`) score penalty in `pr-risk.sh`, Level 3 best-effort `PreToolUse` `Read`/`read_file` guard on `.test-barrier.paths` when `DF_AGENT_TYPE == "test-author"` in `pre-scope-guard.sh` / `hooks.json` / `build-antigravity.sh`, widened default `automerge.allowed_types` to `["docs", "tests", "ui"]` (`max_score: 15`, restricting `ui` automerge to `<= 50` non-core lines with `plan.md` and zero vetoes/gaps), and completed Doc 19 §4.4–4.5 rules (`--repeat-each 3` E2E flake checks, `devflow/test-quarantine.md` surfaced via `status-json.sh`, and optional `thorough` `mutation` command support).
* **availability-scheduling (`5.6`, ADR 0032):** Evolved DAG orchestration in `devflow-state.sh waves --json` (`.ready_slices`, per-slice `done`/`ready`, `parallel-cfg`), `config-template.md`, `devflow-implement/references/orchestration.md`, and `run-mode.md` from wave barriers to availability-queue scheduling (`scheduling: availability` default, `wave` fallback via `## Parallelism`).
* **telemetry-p2 (`5.7`, ADR 0038):** Amended ADR 0027 with ADR 0038; added opt-in `DEVFLOW_HOOK_PROFILE=1` hook timing stream (`.devflow-metrics/hooks.jsonl`) in `hooks/lib/payload.sh`, sanitized `fetch-cache.jsonl` hit/miss logging in `pre-fetch-cache.sh`, `DF_MCP_TOOL` extraction + per-tool & `avg_ms` MCP breakdown + `fetch_cache` + `hook_overhead` in `metrics.sh`, `velocity` + per-task `status_timeline` in `board.sh` and `board-template.html`, and reproducible `scripts/benchmark-headless.sh` (`--dry-run`, `--compare`).

### Bug Fixes & Hardening

* **audit-and-docs (`1c25f5c`, `6afe62b`, `fe70e72`):** Resolved plan-00 audit findings (handoff lifecycle, auto-run boundaries, E2E policy, and telemetry accuracy), refreshed docs to current behavior with `validate-doc-coverage.sh`, `check-doc-impact.sh`, and `docs-inventory.sh`, added ADRs `0041`–`0042`, and cleared `shellcheck 0.12` warnings across all scripts and hooks.
* **antigravity & telemetry (`df6ae85`, `e29c272`, `903a4a3`):** Aligned Antigravity CLI plugin manifests, `statusLine` helper, 24 KB skill body guardrails, context injection, per-turn token/cost telemetry, verify timeouts/`--stall` watchdog, and deferred `devflow/context/registry.md` promotions past the verified tree hash.

## 3.1.0 (2026-12-06)


### Features

* **product-status (`4.1`):** Deterministic `devflow-state.sh product-status` updates `devflow/context/product.md` (`planned` → `in-progress` in `devflow.implement`, `implemented` in `devflow.pr`), supporting both single-app and monorepo tables (`test-devflow-state.sh`).
* **pr-risk & automerge (`4.2`, `4.8`, ADR 0037):** Deterministic `scripts/pr-risk.sh`, read-only `agents/pr-risk-assessor.md`, optional P6 `## Risk policy`, `.devflow-metrics/risk.jsonl` calibration in `metrics.sh`, Step 5b PR risk comment + active `risk:*` / `automerge-candidate` labeling + native `gh pr merge --auto` on eligible `docs` PRs (`score <= 10`), and direct `gh pr merge` blocking in `hooks/pre-bash-destructive-guard.sh`.
* **e2e & testability (`4.3`, ADR 0033):** Mandatory `[e2e]`/`[api]`/`[unit]` AC tags in `task-template.md` / `check-task.md.sh`, `## Test plan` + Slice 1 selector/API Testability Contract + Pass J consistency check in `devflow.plan`, profile-based smoke E2E targets (`standard`: ≥1 flow; `thorough`: 1 per UC; graceful `PARTIAL` degradation), and E2E readiness checks in `doctor.sh`.
* **session handoffs (`4.4`, ADR 0031):** Explicit `handoff.md` lifecycle (`planned-boundary`, `slice-boundary`, `context-pressure`, `user-pause`, `blocked`, `auto-fallback`), optional P6 `## Sessions` in `devflow/config.md`, direct step routing on coherent restarts via `DF_SOURCE` in `hooks/session-start.sh`, synchronous `hooks/stop-handoff-state.sh` fallback, and `.devflow-metrics/handoffs.jsonl`.
* **parallel slice orchestration (`4.5`, ADR 0032):** Wave DAG execution in `devflow.implement` (`agents/slice-implementer.md`, `references/orchestration.md`), `deps:` / `Parallel waves:` checks + Pass K, optional P6 `## Parallelism`, `devflow-state.sh` locking + `slice-log` → `.devflow-metrics/slices.jsonl`.
* **AI anti-pattern playbook (`4.6a`, ADR 0036):** `devflow/playbook.md` (`assets/PLAYBOOK.template.md`, `scripts/playbook.sh`), `devflow.learn playbook`, automatic `candidate` capture from `ship`/`backprop`/`escalation-ladder` (capped 3/feature), deterministic injection into `plan`, `implement`, `review-packet.sh`, and `hooks/post-edit-instinct-context.sh`, `session-start.sh` candidate count summary, `code-reviewer` Required compliance rule, and `playbook.jsonl`.
* **doc-keeper & `## Docs` (`4.6b`, ADR 0035):** `agents/doc-keeper.md`, `scripts/docs-packet.sh`, optional P6 `## Docs` map in `devflow/config.md`, `devflow.implement` Step 7c (pre-`test` sync + `docs-proposals.md`), `## Documentation` PR body section, and `docs.jsonl`.
* **test-author separation (`4.6c`, ADR 0034):** `agents/test-author.md`, `scripts/test-brief.sh` (spec-only brief, `.test-owned` registration, `.devflow-observe.jsonl` barrier read audit, `tests.jsonl`), arbitration loop across `devflow.test` / `devflow.ship`, regression test dispatch in `devflow.hotfix`, and `pre-scope-guard.sh` protection (denied in run mode, warned interactively).
* **coordinated run mode (`4.7`):** Unified dispatch across `references/run-mode.md`, `references/model-selection.md`, `agents/step-runner.md`, `devflow.run`, and `devflow.auto` — orchestrator-level `implement` waves + `doc-keeper` + `test-author`, `Handoff:` prompt channel, orchestrator recovery lifebuoy, and `scripts/test-run-mode.sh`.

## 3.0.0 (2026-12-05)


### ⚠ BREAKING CHANGES

* **Consumer Layout v3 (ADR 0029 — no legacy fallback):** Consumer context and ADRs move under `devflow/`:
  * `REGISTRY.md` → `devflow/context/registry.md`
  * `constitution.md` → `devflow/context/constitution.md`
  * `docs/product.md` → `devflow/context/product.md`
  * `docs/adr/` → `devflow/adr/`
  * `CLAUDE.md` / `GEMINI.md` are no longer generated (root `AGENTS.md` is the sole agent instructions file; optional `@AGENTS.md` stub is preserved or cleaned up on migration).
  * Legacy fallback `docs/design.md` is removed; UI projects use root/per-app `DESIGN.md`, `PRODUCT.md`, and `devflow/design/ui-guidelines.md` (or `devflow/design/apps/<app>.md` in monorepo).
  * `devflow/config.md` now requires `**Layout version:** 3`; skills refuse obsolete layouts and stop with instructions to run `/devflow.setup` (never migrates automatically inside run mode).

### Migration Guide (2.x → 3.0.0)

1. Ensure git working tree is clean (`git status`).
2. Run **`/devflow.setup`** interactively in your consumer repository (do **not** start `/devflow.run` or `/devflow.auto` before migrating).
3. Review the previewed atomic migration plan and confirm:
   * `devflow.setup` moves `REGISTRY.md`, `constitution.md`, `docs/product.md`, and `docs/adr/` using `git mv`, rewrites relative links, prepends YAML frontmatter + index backlinks, updates `devflow/config.md` (`**Layout version:** 3`), generates recursive `devflow/**/README.md` indexes, drafts `ARCHITECTURE.md` (+ `<app>/ARCHITECTURE.md`), and ensures `DESIGN.md`, `PRODUCT.md`, and `devflow/design/ui-guidelines.md` for UI apps.
4. Run **`/devflow.doctor`** to verify `Layout Version: v3`, `Docs Indexes`, `Architecture`, and `Design Context` report clean health.

### Features

* **layout:** Canonical v3 consumer layout contract (`references/project-layout.md`), recursive `scripts/docs-index.sh` (`--check`, YAML frontmatter `summary`/`read_when`/`updated`/`owner`, D8/D9/D11), index-first `token-economy.md` rule, `scripts/inventory-consumer-paths.sh`, and CI guard `scripts/validate-consumer-paths.sh`
* **migration:** Atomic `git mv` 2.x → 3.0.0 migration in `devflow.setup` (`references/migration.md`, `managed-blocks.sh frontmatter`), `.gitignore` tracking check in `ensure-gitignore.sh`, async index regeneration in `hooks/post-edit-accumulate.sh`, and single-app + monorepo v3 fixture tests (`test-v3-fixtures.sh`)
* **architecture:** `ARCHITECTURE.template.md` (root + per-adapter stack templates), Step 3c in `devflow.setup`, `devflow.init` initial `ARCHITECTURE.md`, `## Architecture impact` gate in `plan-template.md` / `check-plan.sh` / `consistency-check.md`, `devflow.discover` & `devflow.ship` automatic sync before verification stamp, D19 doc exclusions in `verify-stamp.sh`, bash + optional `mmdc` Mermaid validator (`scripts/validate-mermaid.sh`), and `Verified at` drift detection in `devflow.doctor`
* **design:** Guaranteed `DESIGN.md` & `PRODUCT.md` per UI app (`impeccable` preferred; DevFlow `owner: devflow` fallback when unavailable, greenfield, declined, or run mode — ADR 0030, verified D17 on monorepo), stack `UI-GUIDELINES.template.md` for Angular/Flutter/Next.js, D14 brand/tone + UI component library questions in `devflow.init`, `[ui]` gating in `plan`, brief injection in `implement` / `beautify`, `doctor` `FAIL` guard + `ship` advisory
* **skills:** Standardized skill directories across all 23 core skills (`references/`, `scripts/`, `assets/`), deterministic `devflow-doctor` diagnostics (`doctor.sh` JSON + `--fix`), and consumer ADR lifecycle checks (ADR 0028)

## [2.3.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v2.2.0...devflow-v2.3.0) (2026-11-17)


### Features

* **build:** Include version in plugin.json generation ([d77a3b3](https://github.com/Gabriele-bil/dev_flow/commit/d77a3b3bb5185e8ddfc0a8cc82a92835b23170d4))
* **code-reviewer:** Add contract omissions lens and pattern-mirroring check ([3e5622e](https://github.com/Gabriele-bil/dev_flow/commit/3e5622e6f6e03e3cadacb3dba817d4e0970cb571))
* **doctor:** Add --context startup token audit and trim recommendations ([b7a9486](https://github.com/Gabriele-bil/dev_flow/commit/b7a948699eae0f84c4ee2e1f98cd50d2a6c346a6))
* **implement,ladder:** Log deviations at settle time and stop on shape-changing workarounds ([ac0217a](https://github.com/Gabriele-bil/dev_flow/commit/ac0217a6888778454a4f484b0c9736d800843cd5))
* **learn:** Add discoverability diagnosis before logging duplicate instincts ([2e4bbc4](https://github.com/Gabriele-bil/dev_flow/commit/2e4bbc4f9d05b50d43ae0cf4cf714beb19fde2d8))
* **mcp:** Replace serena with code-review-graph, add openapi and shadcn MCPs ([51892c9](https://github.com/Gabriele-bil/dev_flow/commit/51892c9400aa57ff722ef757fcd566ab8f15bd7a))
* **metrics:** Enhance telemetry with feature lifecycle and feedback tracking ([e7e9dff](https://github.com/Gabriele-bil/dev_flow/commit/e7e9dff8860ec6a1b665041c40cf966ea73088a4))
* **plan,implement,resume:** Pin verified commit in plan.md and add drift check ([4c00ace](https://github.com/Gabriele-bil/dev_flow/commit/4c00acef9626dbab6c4b803265e7e6cea256aa24))
* **plan,test:** Require exact search and baseline hits for none-left ACs ([7f129a1](https://github.com/Gabriele-bil/dev_flow/commit/7f129a176a04d9374b81eb0701b8439346a56b48))
* **plan:** Add planning guardrails for prescribed checks, cascades, sweeps, and live state ([6e7e140](https://github.com/Gabriele-bil/dev_flow/commit/6e7e14069adf53b010d44720924b8b002396b1af))
* **plan:** Add Readiness review axis and self-containment grep pass ([1411935](https://github.com/Gabriele-bil/dev_flow/commit/141193551c9b90ed81248f1d5b240c50073970fd))
* Planning & review guardrails, slice implementation mode, context audit, and code-review-graph MCP ([76e9a91](https://github.com/Gabriele-bil/dev_flow/commit/76e9a91766d7fe5dcecd4aa8b03d191be5fe0427))
* **pr:** Make PR body reviewer-oriented and respect repository PR templates ([d930af3](https://github.com/Gabriele-bil/dev_flow/commit/d930af3047c9fe08528c9d062fe03f819d90531c))
* **task,plan,agents:** Add finding-validator challenge pass on task and plan reviews ([6290e55](https://github.com/Gabriele-bil/dev_flow/commit/6290e5532ed2f6c874993b98a94b7ee6943102e3))
* **task,plan,implement,hotfix:** Require fail-first regression test and reproduction for fixes ([891477c](https://github.com/Gabriele-bil/dev_flow/commit/891477c09d916277084195113b7ea7f9b2cf7d91))
* **task,plan,implement:** Add --slice implement mode, Try-it slice cue, and requirement source tags ([fd62b30](https://github.com/Gabriele-bil/dev_flow/commit/fd62b30025ca45990e2978fe2744053d737b287d))
* **task,plan,implement:** Recommend fresh-context handoff in phase notifications ([7e55d18](https://github.com/Gabriele-bil/dev_flow/commit/7e55d18f4fc653b052906988c301bb5cb3352d3d))
* **test:** Add manual QA steps section to verification.md for UI and partial ACs ([e61519e](https://github.com/Gabriele-bil/dev_flow/commit/e61519ebad43969b54a08ae92e95b9bd4ceb22f7))


### Bug Fixes

* **hooks:** Remove redundant case patterns in observe.sh for shellcheck ([a930d75](https://github.com/Gabriele-bil/dev_flow/commit/a930d75a5104f0cfc31bc2808543c439a289463e))
* **plan,task:** Clarify optional external /grill-me skill reference ([e7a5d34](https://github.com/Gabriele-bil/dev_flow/commit/e7a5d34f520cfae1d66fae66c9e5bf7fbfa31e6e))

## [2.2.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v2.1.0...devflow-v2.2.0) (2026-11-10)


### Features

* **agents:** Add plan-reviewer engineering-lead gate for plan and blueprint ([474ea8c](https://github.com/Gabriele-bil/dev_flow/commit/474ea8cd61e6053f923968bcf9bad04d71d6bc02))
* **agents:** Add task-reviewer product-manager gate for devflow.task ([6194f4c](https://github.com/Gabriele-bil/dev_flow/commit/6194f4c4293b7d595e7d98e789b9726a30045555))
* **board:** Redesign project board UI and UX with impeccable standards ([24af13d](https://github.com/Gabriele-bil/dev_flow/commit/24af13d4981e6c7dfa58e83a20419e015ab4535e))
* Brainstorm skill, task/plan review gates, board redesign, and impeccable UI routing ([aefd737](https://github.com/Gabriele-bil/dev_flow/commit/aefd7376f46f873a14cbe2c6b5367ac510e372a4))
* **brainstorm:** Add devflow.brainstorm skill and brainstormer agent ([21ca6c7](https://github.com/Gabriele-bil/dev_flow/commit/21ca6c7610c4969583bd7514923e16a172174f22))
* **design:** Route UI design to the impeccable skill ([f55f59b](https://github.com/Gabriele-bil/dev_flow/commit/f55f59b7c1b21da155fc88e7bc1929172c66c885))
* Enhance devflow process with status updates and clean working tree requirements ([b018f29](https://github.com/Gabriele-bil/dev_flow/commit/b018f29bdea065ae60d77e10682912252af1a40a))


### Bug Fixes

* **installer:** Sync global config and staging paths for Antigravity ([3ba894b](https://github.com/Gabriele-bil/dev_flow/commit/3ba894bfaa80be70bcc80ab5e3a73616d35f601a))

## [2.1.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v2.0.0...devflow-v2.1.0) (2026-11-06)


### ⚠ BREAKING CHANGES

* /devflow.beautify is no longer a slash command on Claude Code.
* /devflow.clarify, /devflow.analyze, /devflow.rollback and /devflow.recovery no longer exist; blocked plans route to devflow.resume.

### Features

* Make beautify an optional step offered by devflow.implement ([bd6beab](https://github.com/Gabriele-bil/dev_flow/commit/bd6beab81e28e01cee691ea46c99daed6ec68451))
* **metrics:** Local telemetry folder for plugin usage, durations, tokens and context ([775ea5e](https://github.com/Gabriele-bil/dev_flow/commit/775ea5ed82a22e72e47811d8e79fcad328f1f8b9))
* **metrics:** Local telemetry folder for plugin usage, durations, tokens and context ([610ade6](https://github.com/Gabriele-bil/dev_flow/commit/610ade6204fa60c10c8ad1dcbf744a33d97cd3d8))
* Remove clarify, analyze, rollback, recovery commands; slim ship and hotfix ([4d2fd29](https://github.com/Gabriele-bil/dev_flow/commit/4d2fd290b223c82ef14b0e88e3d504e76d7ed925))
* Slim command set, local telemetry folder, and auto pipeline token optimizations ([01fbbbd](https://github.com/Gabriele-bil/dev_flow/commit/01fbbbd9d82e4dc136210e4d1dcca772e4a37e26))


### Bug Fixes

* Update references from `registry.md` to `REGISTRY.md` across multiple templates and scripts ([a5272cc](https://github.com/Gabriele-bil/dev_flow/commit/a5272cc9c3fcec6ff13c02bb7bdeb1e4d510662a))


### Performance Improvements

* **auto:** Cut tokens and time in the unattended pipeline ([14c0d34](https://github.com/Gabriele-bil/dev_flow/commit/14c0d3433030dd6f95206d156cd921d9ee96c123))
* **auto:** Cut tokens and time in the unattended pipeline ([c025c68](https://github.com/Gabriele-bil/dev_flow/commit/c025c68ba62d8ac7249e02f7e71a6bd275afcbea))


### Tests

* **hooks:** Silence shellcheck SC2034 on eval-read ROW in test-metrics-collect ([4330bf1](https://github.com/Gabriele-bil/dev_flow/commit/4330bf1208b5202dee0a0bb2594f9f187cda69d4))

## [2.0.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.19.0...devflow-v2.0.0) (2026-10-31)


### ⚠ BREAKING CHANGES

* on Claude Code /devflow:devflow.<step> and /devflow:devflow-<step> are replaced by /devflow:<step>. Antigravity CLI names (/devflow-<step>) are unchanged. The dev-only lint-skills command is removed; run scripts/validate-skills.sh directly.
* Antigravity users install from dist/devflow-antigravity (agy plugin install ./dist/devflow-antigravity); dist/devflow no longer contains plugin.json, .antigravity-plugin/ or hooks.antigravity.json.
* the Cursor plugin (.cursor-plugin/, hooks.cursor.json) is no longer built or installable. Cursor users should remove ~/.cursor/plugins/local/devflow and switch to Claude Code or Antigravity CLI.

### Features

* **adapters:** Keep adapters reachable, current and free of removed APIs ([e45adb0](https://github.com/Gabriele-bil/dev_flow/commit/e45adb06cf7cc54c3e4effa955bf62cd443a00fb))
* Add 'scripts' directory to installation process for Antigravity ([da8baa5](https://github.com/Gabriele-bil/dev_flow/commit/da8baa5e2e527d6d380b3832644994c473cafb97))
* Add new 'init' command modes and refactor command options ([c7cc911](https://github.com/Gabriele-bil/dev_flow/commit/c7cc911bd87e6773c5185f0dbe17bf0c144d6658))
* **build:** Name each host's own question tool in its build ([95b2909](https://github.com/Gabriele-bil/dev_flow/commit/95b2909e237a2915ca49059fb3ebba087656e671))
* DevFlow v2 skills-first architecture, multi-host builds, and adapter updates ([bd56cc5](https://github.com/Gabriele-bil/dev_flow/commit/bd56cc54574a9bd13a2c10d185467ec7d78b47ca))
* Drop Cursor support ([7f93ca2](https://github.com/Gabriele-bil/dev_flow/commit/7f93ca297d2e2759ac443e0fd41adbba2db04b67))
* Improvements ([f621664](https://github.com/Gabriele-bil/dev_flow/commit/f6216643bc9733da46c277e95e8d3e104827e452))
* Make skills the only entry point, invoked as /devflow:&lt;step&gt; ([6cf8d97](https://github.com/Gabriele-bil/dev_flow/commit/6cf8d97a3c8b7929b5359cc5f690345ff98c78f7))
* **models:** Session model in the main context, per-step models in subagents ([a759df2](https://github.com/Gabriele-bil/dev_flow/commit/a759df29a68dd671dc6d2385224f78a91bbbc650))
* Ship a dedicated Antigravity CLI build with working hooks ([c4b3585](https://github.com/Gabriele-bil/dev_flow/commit/c4b35851552769df28b4d60d9eb7f43f14e01fbd))
* **ship:** Give reviewers one review packet instead of five cold starts ([c778720](https://github.com/Gabriele-bil/dev_flow/commit/c778720e4c7171dd3877c42f38cf0356af4bc51a))
* **skills:** Deny file writes in read-only skills on Claude Code ([d3265ec](https://github.com/Gabriele-bil/dev_flow/commit/d3265ecd779b02e4d63c66e1d7f278be441640e3))
* **state:** Move pipeline state into devflow-state.sh ([6ef76e6](https://github.com/Gabriele-bil/dev_flow/commit/6ef76e677f820c5900f1fe92ea19425f65c02531))
* **verify:** Run each check once per state of the code ([a01c107](https://github.com/Gabriele-bil/dev_flow/commit/a01c1074e24cdb51380e69c4ec5b0c28dea43537))


### Bug Fixes

* **adapters/angular:** Bring the Angular adapter up to Angular 22 and trim it ([4623ff2](https://github.com/Gabriele-bil/dev_flow/commit/4623ff25ac61d76ac32042c07710b5999f71b54a))
* **adapters/angular:** Code samples that fail with Angular 22 ([90cb110](https://github.com/Gabriele-bil/dev_flow/commit/90cb11035da23261dd3b2817fd4127da347386dd))
* **adapters/common:** Framework-neutral, consistent shared skills ([ab68a40](https://github.com/Gabriele-bil/dev_flow/commit/ab68a4029a0c916f75c3e497f6a519b09313f69b))
* **adapters/flutter:** Bring the Flutter adapter up to date and trim it ([9690008](https://github.com/Gabriele-bil/dev_flow/commit/96900083a5feb03d208896845cb2b7404cfbd071))
* **adapters/flutter:** Code samples that fail with freezed 3 and Riverpod 3 ([772bb8e](https://github.com/Gabriele-bil/dev_flow/commit/772bb8ea8cc6417f60be822ad0ed14eebaeb519f))
* **adapters/nestjs:** Bring the NestJS adapter up to NestJS 12 and trim it ([d919d52](https://github.com/Gabriele-bil/dev_flow/commit/d919d52dad557d2ad466c75355d21904bf4385a4))
* **adapters/nestjs:** Code samples that fail with NestJS 12, BullMQ and Jest 30 ([644f630](https://github.com/Gabriele-bil/dev_flow/commit/644f630c19e01ce6d4af5a04e0d1e0db3063e2e7))
* **adapters/nextjs:** Bring the Next.js adapter up to Next 16.4 and trim it ([32e530b](https://github.com/Gabriele-bil/dev_flow/commit/32e530b857a567a6b4ebd623946a15a56445ea17))
* **adapters/nextjs:** Code samples that fail with Next.js 16, Zod 4 and Jest 30 ([d31f6f5](https://github.com/Gabriele-bil/dev_flow/commit/d31f6f5072cfc84248a2a54cb15c9f059b890cf0))
* **agy:** Keep disable-model-invocation so user-only skills stay manual ([fb097a1](https://github.com/Gabriele-bil/dev_flow/commit/fb097a163e376335bb4ddef7e57917645537545f))
* **agy:** Keep ship reviewers read-only on Antigravity ([890c445](https://github.com/Gabriele-bil/dev_flow/commit/890c445de662829ddcea356ffce85663697d4b34))
* **build:** Resolve @devflow/ plugin paths for each host ([1c5a624](https://github.com/Gabriele-bil/dev_flow/commit/1c5a6248f7c2a68e9e96ca32310732447dcba673))
* **doctor:** Report optional dependencies, Antigravity hook install and canonical state ([aa82e14](https://github.com/Gabriele-bil/dev_flow/commit/aa82e14d5f42c5df7011cb88b54a107c37f7dbaa))
* **hooks:** Close destructive-guard bypasses and repair instinct and accumulator hooks ([1e38077](https://github.com/Gabriele-bil/dev_flow/commit/1e380773f8bd9c91bddae4a00666f03e24307974))
* **hooks:** Parse real host payloads and emit host-correct output ([fe4709d](https://github.com/Gabriele-bil/dev_flow/commit/fe4709dfc89bb70d4ecf637925e3567e0131d83d))
* **hooks:** Suggest the slash command that exists on each host ([812f2c4](https://github.com/Gabriele-bil/dev_flow/commit/812f2c4a0735ce08f4dda13c20d4199e25c43337))
* **pipeline:** Repair re-entry, ship loop, hotfix and recovery contracts ([6082055](https://github.com/Gabriele-bil/dev_flow/commit/6082055c5c2d04610b27641e0126897212675bc8))
* **pr:** Stage expected paths only and build the PR body from evidence ([c2fb97b](https://github.com/Gabriele-bil/dev_flow/commit/c2fb97b5a295404a24239205459e155da130899b))
* **quality:** Back every checklist item and report count with evidence ([8bcf7eb](https://github.com/Gabriele-bil/dev_flow/commit/8bcf7eb9cbe683de21020d23e5ca3d230621cc31))
* **skills:** Resolve instructions that contradicted each other ([aa94710](https://github.com/Gabriele-bil/dev_flow/commit/aa94710b58b29aba1d344fd5ed9704df19b58143))
* **state:** Canonical state schema and single active-feature resolution ([db5afe4](https://github.com/Gabriele-bil/dev_flow/commit/db5afe4d340c2e917717b5861e14e646363e4bf8))


### Performance Improvements

* **beautify:** Polish only, skip it in the quick profile, ask once ([e06e8b1](https://github.com/Gabriele-bil/dev_flow/commit/e06e8b13ea9cca4605939ccf31e8f8cc95837bce))
* **hooks:** Send each instinct once per session ([49fc26e](https://github.com/Gabriele-bil/dev_flow/commit/49fc26e247543c0c331419fe0a342fd3d8629ff1))
* **pipeline:** Run independent work in parallel ([a679918](https://github.com/Gabriele-bil/dev_flow/commit/a679918b107beff5635626f3f4d6d959f93e89a0))
* **ship:** Re-review and re-verify only what the fix changed ([1fa5e74](https://github.com/Gabriele-bil/dev_flow/commit/1fa5e7481e8ad37b220f90220a897217f312fbd6))
* **skills:** Batch independent questions in one call ([accbb74](https://github.com/Gabriele-bil/dev_flow/commit/accbb7401e1ff84d6b5a814d58f7eb3a48680e0f))
* **skills:** Load anti-pattern catalogs on demand, slim devflow-task ([6818c15](https://github.com/Gabriele-bil/dev_flow/commit/6818c15af5be964aaaa77326aac5d42d9c05ec25))
* **skills:** Reference the ethos in one line instead of copying it ([76799b0](https://github.com/Gabriele-bil/dev_flow/commit/76799b0ae500adedb58e74dd98acc3e58a3f1690))

## [1.19.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.18.0...devflow-v1.19.0) (2026-10-26)


### Features

* Add devflow.board read-only board and command timing telemetry ([13e6514](https://github.com/Gabriele-bil/dev_flow/commit/13e65148545356fbf03a3d7589163221ee3d8a06))
* Add devflow.init for greenfield bootstrap and multi-task roadmaps ([bc0adec](https://github.com/Gabriele-bil/dev_flow/commit/bc0adec9544ada759028924e79de5a84e9c9af9e))
* Greenfield project bootstrap (devflow.init) & static read-only project board with timing telemetry (devflow.board) ([208c3cf](https://github.com/Gabriele-bil/dev_flow/commit/208c3cf727898657b67b6b6d36099bd7cc93baee))
* Greenfield Project Bootstrap & Multi-Task Roadmap Initialization (devflow.init) ([9cbd7e3](https://github.com/Gabriele-bil/dev_flow/commit/9cbd7e3def07b26fd254c39249aad5698535e79f))
* Static Read-Only Auto-Updating DevFlow Project Board & Command Timing Telemetry (devflow.board) ([35b06d6](https://github.com/Gabriele-bil/dev_flow/commit/35b06d6c1977a3e511af258553d3457dd87d5e8f))

## [1.18.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.17.0...devflow-v1.18.0) (2026-10-26)


### Features

* Add AI E2E testing conventions and ephemeral PR screenshots ([fdc2cf4](https://github.com/Gabriele-bil/dev_flow/commit/fdc2cf4ec3521200beed2d95d1bac74a4a272f3f))
* Add Clarity skill ([214c799](https://github.com/Gabriele-bil/dev_flow/commit/214c799217ca2c5fd0f0c58df33a92468190e29c))
* AI E2E Testing & Ephemeral PR UI Screenshots ([d7e165b](https://github.com/Gabriele-bil/dev_flow/commit/d7e165b126533365c379412af0849d9b25f50452))
* Autonomous end-to-end PR flow, E2E/UI screenshots, Agile BDD tasks, and scope/verification guards ([c76f794](https://github.com/Gabriele-bil/dev_flow/commit/c76f79457573edf5057ac57cab5d7450329dc79d))
* Enable end-to-end autonomous delivery to PR in devflow.auto ([6bb0411](https://github.com/Gabriele-bil/dev_flow/commit/6bb0411aac662ad5f15e3e6f1786ce6bb96db2c3))
* Enable End-to-End Autonomous Delivery to PR in devflow.auto ([b62e58f](https://github.com/Gabriele-bil/dev_flow/commit/b62e58f21925f3fff49e0ed1f75994c8320d22ef))
* Enhance DevFlow task templates and guidelines ([b623f45](https://github.com/Gabriele-bil/dev_flow/commit/b623f45307250df9e7198a91e02a08c12322235f))
* Enhance DevFlow templates and skills with new checks and guidelines ([deaf414](https://github.com/Gabriele-bil/dev_flow/commit/deaf414393572cde5ffaed490072b53d03eddbd5))
* Refine documentation across multiple skills in DevFlow ([5c95d8e](https://github.com/Gabriele-bil/dev_flow/commit/5c95d8e88aa8159b828bd1f2176da345f9671899))
* **task:** Restructure devflow-task with agile use cases and product-only format ([7167a89](https://github.com/Gabriele-bil/dev_flow/commit/7167a895853e6a7c3be21c44df031d2d50dacc54))


### Bug Fixes

* Improve clarity and correctness in documentation and scripts ([3a60ad7](https://github.com/Gabriele-bil/dev_flow/commit/3a60ad7eab6608789e9c8e0cb26fcfae88018e69))
* Refactor SKILL.md files to standardize argument hints and descriptions ([c9a8bd2](https://github.com/Gabriele-bil/dev_flow/commit/c9a8bd2717fc196b015df5171fbfff49d798c9a9))

## [1.17.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.16.0...devflow-v1.17.0) (2026-09-27)

### Features

* Add adapter validation and creation scripts, update adapter schemas, and add dependency ordering rules to planning steps ([a115fb7](https://github.com/Gabriele-bil/dev_flow/commit/a115fb70bac6ccbc2791ef1f2258fa0b0fedb4cc))
* Add devflow.discover command and devflow-discover skill for architectural discovery and ADR generation ([713fe4d](https://github.com/Gabriele-bil/dev_flow/commit/713fe4ddf3061bc1d0a763acd88d4bc3b2d3dc6b))
* Add devflow.doctor diagnostic command, skill, script, and --mcp setup support ([66e56b9](https://github.com/Gabriele-bil/dev_flow/commit/66e56b9fff9653c6fb34ea3ac9a5f8e4b2806e51))
* Add devflow.hotfix and devflow.rollback commands and skills with git checkpointing support ([84832be](https://github.com/Gabriele-bil/dev_flow/commit/84832bec43dcb72bb0f0fd809b649950d0e4397c))
* Add MCP catalog reference and dynamic mcp-baseline configuration across templates and adapters ([ac268c0](https://github.com/Gabriele-bil/dev_flow/commit/ac268c0cdc060e63211b293f6efc5ef30923fcef))
* Add unified plugin installation script and enhance build metadata generation ([50b2779](https://github.com/Gabriele-bil/dev_flow/commit/50b27797dbdab5451f842018117e9d390c89d5d3))
* Introduce structured interactive interview standards and ADR tracking across devflow skills ([2c38bec](https://github.com/Gabriele-bil/dev_flow/commit/2c38bece7f7fb7a10cf8f119b2d688b67590c3a7))

## [1.16.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.15.0...devflow-v1.16.0) (2026-09-13)

### Features

* Add devflow-worktree skill, fanout cap hook, and edit instinct context hook ([05a43eb](https://github.com/Gabriele-bil/dev_flow/commit/05a43eb61c5a12403552c5a2aa7c823ea4a045aa))

## [1.15.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.14.0...devflow-v1.15.0) (2026-09-11)

### Features

* Add .claude settings for MCP permissions and document token economy guidelines in CLAUDE.md ([0e938fd](https://github.com/Gabriele-bil/dev_flow/commit/0e938fd25b79dc6a58315b875181edf75cc476f2))
* Add tool/context configurations to agents and skills, update plugin manifest metadata, and add timeouts to hook commands ([1a0a9fc](https://github.com/Gabriele-bil/dev_flow/commit/1a0a9fc45d9b96c4836085ae75e44a63961a684a))
* Upgrade to Next.js 15 and React 19 standards, include NestJS in manifest, and update architectural patterns across adapters. ([9d1710f](https://github.com/Gabriele-bil/dev_flow/commit/9d1710fa9df97d7b0aa93a39b343dfa813ef356f))

## [1.14.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.13.0...devflow-v1.14.0) (2026-09-04)

### Features

* Add token/cost tracking hooks and update task refinement documentation with EARS phrasing requirements ([2ca4f87](https://github.com/Gabriele-bil/dev_flow/commit/2ca4f875488101c4b7e0a757057f48af427d2ab3))
* Introduce devflow.auto orchestrator for end-to-end task-to-implementation automation with decision-flagging logic. ([89fa379](https://github.com/Gabriele-bil/dev_flow/commit/89fa379cc2bf8ce60221f8998c3041bcf2e8cf68))

## [1.13.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.12.0...devflow-v1.13.0) (2026-08-27)

### Features

* Add .antigravity-plugin support to build verification and release configuration, and enhance destructive guard tests to support branch context. ([214c23c](https://github.com/Gabriele-bil/dev_flow/commit/214c23c257556b5c7715504529e79bc53ca3edd8))
* Add support for protected code blocks to devflow-beautify skill documentation ([83693e0](https://github.com/Gabriele-bil/dev_flow/commit/83693e02f2eeb44afb709f9612897b677b96a9c3))

## [1.12.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.11.0...devflow-v1.12.0) (2026-08-11)

### Features

* Implement NestJS adapter with comprehensive step workflows, skill definitions, and architectural pattern references. ([35e9d18](https://github.com/Gabriele-bil/dev_flow/commit/35e9d183d098125b99b728719aa0fae4354ab51c))

## [1.11.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.10.0...devflow-v1.11.0) (2026-08-10)

### Features

* Implement pre-bash-destructive-guard hook and add learning revert decay tracking. ([7af5e85](https://github.com/Gabriele-bil/dev_flow/commit/7af5e85a73b6ec88fbced273df8d7fdd52547097))

## [1.10.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.9.0...devflow-v1.10.0) (2026-07-19)

### Features

* Add filter savings telemetry and record tokless port completion ([939a69e](https://github.com/Gabriele-bil/dev_flow/commit/939a69ed27c8b3c89c731d97cca62d436de3f17b))
* Add measure-session-tokens.sh for A/B evidence on instruction-level changes ([23ca89c](https://github.com/Gabriele-bil/dev_flow/commit/23ca89cad7e0191a5107d08f543209cd59e44e96))
* Expand shell command filtering, optimize locale-safe confidence math, and introduce token economy guidelines for index-first exploration ([bf4a2c8](https://github.com/Gabriele-bil/dev_flow/commit/bf4a2c8be3b61baabb13ec75768386916c358523))

### Bug Fixes

* Add it_IT locale regression test and explicit trigger phrasing for flutter-supabase skill ([c830ea3](https://github.com/Gabriele-bil/dev_flow/commit/c830ea3c9f2b98deeb34dafcb26b7bfaf11cea19))

## [1.9.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.8.0...devflow-v1.9.0) (2026-07-17)

### Features

* Add scope fidelity axis to code review, implement backprop and resume commands, and update documentation. ([e7b6c83](https://github.com/Gabriele-bil/dev_flow/commit/e7b6c83b129b5cb8324a83a4509ebec76b1c40aa))
* Add structured workflow step definitions for flutter, angular, and nextjs adapters ([66ddedc](https://github.com/Gabriele-bil/dev_flow/commit/66ddedcc5d7bab29e1d6bdef686507c5cdaf0469))
* Expand DevFlow agent capabilities with new blueprint, clarify, analyze, and ship skills while adding specialized adapter skills for Flutter, Angular, Next.js, and common utilities. ([be4a733](https://github.com/Gabriele-bil/dev_flow/commit/be4a7336c7945b56aa595537bbedd468ce98cc8c))
* Implement devflow.run command for autonomous multi-skill execution with decision flagging and design token awareness ([7e0a378](https://github.com/Gabriele-bil/dev_flow/commit/7e0a3788ef38161b72f65fc27284d2e332c604d6))
* Introduce complexity-based depth profiles for skill agent fan-out, expand review coverage, and implement new validation hooks. ([66e44fb](https://github.com/Gabriele-bil/dev_flow/commit/66e44fbfcbbb3323e26e479b8b5df996056f076f))

## [1.8.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.7.0...devflow-v1.8.0) (2026-06-28)

### Features

* Add Antigravity CLI plugin support via build-antigravity script and manifest generation ([4931fd8](https://github.com/Gabriele-bil/dev_flow/commit/4931fd843b253a7cfd01b7a5b7e8d0784a74a294))
* Initialize tokensave ([97c4a74](https://github.com/Gabriele-bil/dev_flow/commit/97c4a74774bf7a2bed1d889a9dbd5632d10c4459))

### Bug Fixes

* Blueprint destination directory ([d23e0af](https://github.com/Gabriele-bil/dev_flow/commit/d23e0af2661ae8c799e61d4684b0a4e0f239330d))

## [1.7.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.6.0...devflow-v1.7.0) (2026-06-11)

### Features

* Add Step 4c to devflow-plan for data-model.md extraction and update adapter guides to use it as the source of truth for entities. ([c3cd548](https://github.com/Gabriele-bil/dev_flow/commit/c3cd5488ff126566ad2f32c2a8a07d6b2986681e))
* Introduce devflow.analyze skill to verify cross-artifact consistency between task.md and plan.md before implementation. ([0e0a0f7](https://github.com/Gabriele-bil/dev_flow/commit/0e0a0f73ca6e8578c78602ba7bee76891f249e3d))
* Introduce devflow.clarify skill to resolve task ambiguity before planning and update task lifecycle statuses ([8c7e09b](https://github.com/Gabriele-bil/dev_flow/commit/8c7e09b96beaa12ea67ceba32687d3bcbb1cd48b))

## [1.6.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.5.0...devflow-v1.6.0) (2026-06-08)

### Features

* Add angular-animations skill and expand angular-http dependency injection patterns ([fdf5ba8](https://github.com/Gabriele-bil/dev_flow/commit/fdf5ba8473d51f178844ff77d68fc1fbc4f425e9))
* Upgrade Angular documentation to v22 ([8c83a7a](https://github.com/Gabriele-bil/dev_flow/commit/8c83a7a0f332f7020f5d8a514a122bed8187e103))

## [1.5.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.4.0...devflow-v1.5.0) (2026-05-29)

### Features

* Add Angular CONSTITUTION.template.md ([c75dc4d](https://github.com/Gabriele-bil/dev_flow/commit/c75dc4d2961b0b4d9dc56562b5d25a0e8d4623c9))
* Add Flutter CONSTITUTION.template.md ([6147edd](https://github.com/Gabriele-bil/dev_flow/commit/6147eddd059299327f2ac2729178d0302b34f0d3))
* Add global fallback CONSTITUTION.template.md ([7b30771](https://github.com/Gabriele-bil/dev_flow/commit/7b3077143c446bf434a4aca47a95b783f1051e7b))
* Add Next.js CONSTITUTION.template.md ([7e3a2a5](https://github.com/Gabriele-bil/dev_flow/commit/7e3a2a5700938264b01e774d9ec2851eeb32f10d))
* **setup:** Add constitution fields to placeholder map ([99bc29d](https://github.com/Gabriele-bil/dev_flow/commit/99bc29d2732528cb8c99d9628bfd0dc578e3ea58))
* **setup:** Add constitution.md to setup summary and quality checklist ([eb736eb](https://github.com/Gabriele-bil/dev_flow/commit/eb736eb8b3a411cc56a0f84091439a9c4577cc63))
* **setup:** Add constitution.md token budget and write rules ([e35682f](https://github.com/Gabriele-bil/dev_flow/commit/e35682f28aea1e2d6c5bb1017148e05ffb9662de))
* **setup:** Extend codebase scan for naming-conventions and add constitution adapter defaults ([ca15e1b](https://github.com/Gabriele-bil/dev_flow/commit/ca15e1b3106150e992a72e1326abc9285469f19d))
* **setup:** Load CONSTITUTION.template.md and add architecture questionnaire topic ([6a2cf06](https://github.com/Gabriele-bil/dev_flow/commit/6a2cf0694ded135e4c9b1d49b5a4be3c7cd595b2))

## [1.4.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.3.0...devflow-v1.4.0) (2026-05-27)

### Features

* Enhance DevFlow with new skills and recovery features ([3de2eb0](https://github.com/Gabriele-bil/dev_flow/commit/3de2eb0ce9371c3433f70f69a9fd502c414a82e7))

## [Unreleased]

### Features

* **skills:** Add `devflow-recovery` skill — diagnoses stuck/corrupted pipeline in 5 failure categories and proposes targeted recovery with user confirmation before any destructive action
* **skills:** Add `common-state-patterns` skill — cross-adapter state management guide (Riverpod / NgRx Signal Store / Zustand) with scope decision tree and unified mental model
* **references:** Add `model-selection.md` — Haiku/Sonnet/Opus recommendations per pipeline step with anti-patterns for model misuse
* **references:** Add `security-threat-model.md` — AI agent threat model covering prompt injection, state corruption, memory poisoning, and supply chain attacks for DevFlow's architecture
* **references:** Expand `testing-patterns.md` — add pass@k vs pass^k metrics, verification checkpoints pattern, and coverage quality signal table
* **commands:** Add `devflow.recovery` command entry point
* **contributing:** Make `## Anti-Patterns` a required section in all core pipeline skills (was optional)
* **validate-skills:** Enforce `## Anti-Patterns` presence in all core skill validation
* **build:** Add catalog integrity check to `build-plugin.sh` — prints skill/agent/reference counts and fails if skills drop below baseline
* **agent.yaml:** Register `devflow-recovery`, `common-state-patterns`, `model-selection`, and `security-threat-model` in plugin catalog

### Documentation

* **README:** Add `devflow.recovery`, `devflow.blueprint`, `devflow.status`, `devflow.learn` to commands table
* **README:** Update agents table to list all five agents (code-reviewer, security-auditor, test-engineer, accessibility-auditor, docs-reviewer)
* **README:** Add `model-selection.md` and `security-threat-model.md` to references section
* **README:** Add `common-state-patterns` to common adapter skills
* **README:** Fix repository layout tree — add missing skills and references
* **plugin README:** Update quick start (all three adapters listed); add References and Common Skills sections; fix commands table

## [1.3.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.2.0...devflow-v1.3.0) (2026-05-26)

### Features

* Add devflow.blueprint skill for multi-PR planning with dependency graph and adversarial review ([0fe759c](https://github.com/Gabriele-bil/dev_flow/commit/0fe759cc2c7eaedf9b2b2feb2499150330008256))
* **hooks:** Register observe.sh stop as Stop lifecycle hook ([db8b460](https://github.com/Gabriele-bil/dev_flow/commit/db8b4607af178ffb0f7a352102eaa5835891bc0d))
* Implement retry-loop detection in observe.sh to log consecutive error events and prevent duplicate entries in learnings ([04e8ca5](https://github.com/Gabriele-bil/dev_flow/commit/04e8ca5fa8499c5fca34d6a7ff76bfe2add0bb46))
* Introduce devflow-ship skill for pre-merge gate process, enabling parallel dispatch of code-reviewer, security-auditor, and test-engineer agents ([a23a4d5](https://github.com/Gabriele-bil/dev_flow/commit/a23a4d5351fc45ee1e548f89b89dd363cd0d7f42))
* Migrate learning system to structured instincts in YAML format ([4b5ba31](https://github.com/Gabriele-bil/dev_flow/commit/4b5ba31f824dbc93965a787364885d7dce3e67ca))
* **observe:** Add stop event handler for compact advisory ([e0203ba](https://github.com/Gabriele-bil/dev_flow/commit/e0203ba6690b16c7fec4a8e8cb8116f836e00e55))
* **observe:** Add tool-call counter and step-change compact advisory ([6063dc9](https://github.com/Gabriele-bil/dev_flow/commit/6063dc9ea602223ab25e812841ef223e433dd18c))

## [1.2.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.1.0...devflow-v1.2.0) (2026-05-22)

### Features

* Add flutter-architecture skill and update flutter-layout to prefer Row/Column spacing parameter over SizedBox ([6669e79](https://github.com/Gabriele-bil/dev_flow/commit/6669e79e15b4437811e61b054a5b4eb5fee4b512))

## [1.1.0](https://github.com/Gabriele-bil/dev_flow/compare/devflow-v1.0.0...devflow-v1.1.0) (2026-05-22)

### Features

* Add accessibility-auditor and docs-reviewer agents to devflow orchestration ([0b0b3e0](https://github.com/Gabriele-bil/dev_flow/commit/0b0b3e0ee1f725edd9a412bf5461f847c217e1e8))
* Add antigravity support ([d38e9db](https://github.com/Gabriele-bil/dev_flow/commit/d38e9dbe6c2d42c6962efacc607cbecbd868b2b5))
* Add common-caveman skill definition for token-efficient technical responses ([e56f05f](https://github.com/Gabriele-bil/dev_flow/commit/e56f05fe7a54832fa0f91a2a1a804f2944af3687))
* Add common-clean-code skill and integrate into implementation and planning workflows ([649355c](https://github.com/Gabriele-bil/dev_flow/commit/649355cdae792c6fa2feb55309487d9f628eb6ca))
* Add common-web-interface-guidelines skill and integrate into ADAPTER schema and Next.js workflow ([36a200e](https://github.com/Gabriele-bil/dev_flow/commit/36a200ecc9f106c0d02a110ffe15fd857a49e778))
* Add DevFlow configuration agent, pipeline hooks, and standardized context templates ([62f311f](https://github.com/Gabriele-bil/dev_flow/commit/62f311fbd5213e514cbce56dbd502c17bda73ac5))
* Add I/O references and standardized formatting to skill definitions while introducing new devflow status, validation, and hook scripts. ([9d555da](https://github.com/Gabriele-bil/dev_flow/commit/9d555dad57f4cc7f78c75998c28e006417f4c3a8))
* Add marketplace.json configuration for devflow plugin registration ([51e2f38](https://github.com/Gabriele-bil/dev_flow/commit/51e2f387c90ac6509d72cf72c320615fcc6504e5))
* Add Next.js adapter support to agent configuration and define UI/UX architecture skills ([1154830](https://github.com/Gabriele-bil/dev_flow/commit/1154830ed49b57305de57feefc28e60728f3d680))
* Add nextjs-metadata and nextjs-performance skills and update existing Next.js skill documentation ([dd0bd04](https://github.com/Gabriele-bil/dev_flow/commit/dd0bd04baca13bc546da1eaca457b59280c8e322))
* Add preflight check in session-start for unconfigured config.md ([b9a7d2d](https://github.com/Gabriele-bil/dev_flow/commit/b9a7d2d83b4c94b4368dd88d7f3f8498241e771d))
* Add support for Next.js stack detection in SKILL.md documentation ([c75589e](https://github.com/Gabriele-bil/dev_flow/commit/c75589ebb8b8343b585c1cefb997d040e8532e57))
* Implement automated task numbering via .devflow-state.json and hooks to eliminate redundant directory scans. ([4984855](https://github.com/Gabriele-bil/dev_flow/commit/4984855ead12df72815bd4efa00a7c0cb3b530a6))
* Implement devflow learning system including core principles, session hooks, and validation scripts ([51bb1a2](https://github.com/Gabriele-bil/dev_flow/commit/51bb1a259d545bf7194a7b0d73dde929318f0f1c))
* Improve AI generation quality across DevFlow pipeline ([527ec5c](https://github.com/Gabriele-bil/dev_flow/commit/527ec5c94cfec92d808d9d93862d965a9c9a967a))
* Introduce DevFlow plugin with core components, agents, skills, and configuration files ([3854ae6](https://github.com/Gabriele-bil/dev_flow/commit/3854ae607bda3014293c9cd764d10ea6509950c7))
* Introduce PRODUCT.template.md for Flutter adapter and update setup command to generate product context documentation ([616b697](https://github.com/Gabriele-bil/dev_flow/commit/616b6979af8cd806633c5dba5c44f729d317bda9))

### Bug Fixes

* Add .devflow-state.json to .gitignore ([3cf94f2](https://github.com/Gabriele-bil/dev_flow/commit/3cf94f272ef06f8efee1050390be37e6fce0825e))
* Add missing I/O Reference section to common-web-interface-guidelines skill ([c559816](https://github.com/Gabriele-bil/dev_flow/commit/c55981665a33431391d9e7fa4adfda90d97ca7c2))
* Plugin structure ([7853fbd](https://github.com/Gabriele-bil/dev_flow/commit/7853fbdf5b8181b1c5c9adf08a96bbbb95329dd9))
* Remove description from hooks ([bf345e0](https://github.com/Gabriele-bil/dev_flow/commit/bf345e0d82d173babf65d2687e66ce1db5a2e0af))
* Setup ([804cff7](https://github.com/Gabriele-bil/dev_flow/commit/804cff7347b9be41d8f7b25098eb418bfedab1c4))
* Update plugin.json — add Next.js to description and declare hooks path ([f4de0b1](https://github.com/Gabriele-bil/dev_flow/commit/f4de0b196da62f35ff34fa3aa1e46f89406454ce))

## Changelog
