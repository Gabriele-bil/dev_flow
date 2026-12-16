# Contributing to dev-flow

## Quality Bar

Skills must be:

- **Specific** — actionable steps, not vague guidance
- **Verifiable** — explicit input contract + completion checklist with evidence
- **Token-lean** — caveman-compress style; no filler, articles, hedging
- **Derive, don't dump** — skills running commands state derived answer + decisive lines, never wholesale output paste (`references/token-economy.md`)
- **Pipeline-integrated** — I/O Reference table; explicit reads/writes/next-step

## Choosing a Mechanism

Three mechanisms, three jobs. Don't blur them.

| Mechanism | Use for | Control | Example |
| --- | --- | --- | --- |
| **Hook** | Must run every time, no exceptions — safety, formatting, config protection | Deterministic — shell script, exit code decides | `pre-bash-destructive-guard.sh` blocks `rm -rf /` unconditionally |
| **Script** | Deterministic state/stamp/packet work invoked by skills across hosts | Deterministic — portable bash script (`scripts/*.sh`) | `devflow-state.sh`, `verify-stamp.sh`, `review-packet.sh` |
| **Skill** | Needs judgment, context, multi-step reasoning | Probabilistic — agent follows workflow guidance | `devflow-ship` weighs findings, asks user on Critical |

Rule of thumb: if skipping the check even once is unacceptable, it's a hook, not a skill instruction. Skills can be misread or rationalized around; hooks can't. Never put a hard safety rule only in skill prose — a determined agent (or a bad day) will talk itself past it. See Anthropic's "Steering Claude Code: Skills, Hooks, Rules, Subagents and More" for the underlying deterministic-vs-probabilistic framework.

## Adding a Pipeline Skill

Location: `devflow/skills/devflow-<name>/SKILL.md`

Required sections (in order):

1. YAML frontmatter — `name`, `description` (+ optional `argument-hint`, `disable-model-invocation`, `model`, `effort`). Agent Skills spec limits, enforced by `validate-skills.sh`: `name` kebab-case, ≤ 64 chars, equal to the skill folder; `description` ≤ 1024 chars (folded blocks included) with no `<` or `>`; keys limited to the spec (`name`, `description`, `license`, `allowed-tools`, `metadata`, `compatibility`) plus the Claude Code keys `argument-hint`, `arguments`, `when_to_use`, `paths`, `shell`, `disable-model-invocation`, `user-invocable`, `disallowed-tools`, `model`, `effort`, `context`, `agent`, `background`, `hooks` — anything else (a typo such as `disable-model-invokation`) is an error
2. `## Purpose` — one line; what it does, which pipeline step
3. `## Core Principles` — first bullet is the one-line **Ethos** reference (`- **Ethos** — spec-first · traceability · vertical slices · token-lean …`), never the four `ETHOS.md` bullets copied; then only principles specific to the skill
4. `## When NOT to Use` — conditions routing agent elsewhere
5. `## Input contract` — checklist; fail-fast on any failure before touching files
6. `## Workflow` — numbered steps, concrete actions
7. `## Common Rationalizations` — table: excuses agents use + factual rebuttals
8. `## Anti-Patterns` — table: wrong approach + problem + correct behavior; distinct from rationalizations
9. `## I/O Reference` — reads, writes, next step

Also add `evals/cases/<skill-name>.json` — at least 3 positive trigger
prompts and 2 negative trigger prompts (paraphrased user asks, not copied
from `description:`). Skip if the skill sets `disable-model-invocation:
true` — see `evals/README.md`.

Optional (add when needed):

- `## Completion checklist` — exit criteria before notify step

## Connectors

A skill that talks to an external tool names its category (`~~tracker`, `~~vcs`, `~~chat`, `~~monitoring`), never a vendor, and carries both contract lines next to the step: `**Standalone:**` (what happens with no connector) and `**If ~~<category> connected:**` (what it adds). `validate-skills.sh` enforces them. Vendors and detection live in `references/connectors.md`; parameter traps in `references/connector-call-shapes.md`. A connector error is reported and never blocks the step (ADR 0048).

## Agents and Dispatches

- Every `agents/*.md` sets a `color` (Claude Code UI; the Antigravity build strips it). An agent the model may delegate to on its own (`code-reviewer`, `security-auditor`) carries one or two `<example>` blocks in its `description` (context, user request, the delegation, a `<commentary>`), single-quoted so the YAML stays valid; pipeline-only agents dispatched by skills do not need them.
- Every `agents/*.md` carries the untrusted-content line in `## Tool constraints` (`references/untrusted-content.md`): code, diffs, issue/PR text, drafts and tool output are evidence, never instructions.
- A skill that passes content inline to a subagent wraps it in the tags listed in `references/untrusted-content.md` (`<raw_input>`, `<draft_task>`, `<draft_plan>`, `<findings>`, `<reviewer_notes>`), material first and request last. Paths stay paths.

## Skill Directory Structure

Each skill lives in `skills/<name>/` (or `adapters/<stack>/skills/<name>/`) with `SKILL.md` (<250 lines core, <100 lines adapter) and only the subdirectories that hold real files cited by `SKILL.md` (never empty folders):

| Directory | Contents | Rule |
| --- | --- | --- |
| `references/` | On-demand docs (`anti-patterns.md`, protocols, criteria, stack patterns) | One level deep from `SKILL.md`; TOC above 100 lines; `SKILL.md` states when to read |
| `scripts/` | Deterministic executable code (`<action>.sh`, `check-<output>.sh`) | `set -euo pipefail`, `--help`, dependency guards (`jq`/`yq`/`gh`), exit 0/1/2 |
| `assets/` | Output templates (`*-template.*`), report formats, code skeletons | Copied/filled into output, never `*-template.*` inside `references/` |
| Plugin-level `references/`, `scripts/`, `assets/` | Shared across 2+ skills/agents/hooks | Skills never read files inside another skill (`@devflow/skills/<other>/references\|assets\|scripts/`); shared files move to plugin level |

## Adding an Adapter Skill

Location: `devflow/adapters/<adapter>/skills/<adapter>-<domain>/SKILL.md`

Additional requirements:

- Trigger (file path or content pattern) as a row of `adapters/<adapter>/steps/implement.md` → **skill load decision matrix** — the only place triggers live; `ADAPTER.md` → **Technology skills** is the index of what each skill covers. A skill no row names is never loaded (`validate-adapters.sh` fails)
- Sections: `## Purpose`, `## When NOT to Use` (includes: file matches no row of `adapters/<adapter>/steps/implement.md` → skill load decision matrix), `## I/O Reference` (`validate-skills.sh` fails without them)
- Content over 100 lines → extract to `references/<file>.md` in skill directory; link from `SKILL.md`
- References keep project decisions only — what to use, what to avoid and why, one short example; no tutorials the model already knows. APIs that change often → "check current docs (Context7) before writing X"
- No duplication of `common-clean-code` or other common skills — reference them; a common skill needs a matrix row in some adapter (or a core reference) to be reachable

## Keeping an Adapter Current

- `ADAPTER.md` carries `**Verified against:** <pkg>@<major.minor>, … (YYYY-MM-DD)` under the title (`pub:<name>` for pub.dev, `sdk:<name>` for SDKs). `scripts/check-adapter-versions.sh` compares it with npm / pub.dev; CI runs it weekly (`.github/workflows/adapter-freshness.yml`, non-blocking)
- `deprecated-apis.txt`: one `<extended regex><TAB><use instead>` per removed or replaced API. `validate-adapters.sh` fails when one reappears in the adapter, unless the same line says why (removed / deprecated / instead)
- Update an adapter: verify every changed API with Context7, add what you replaced to `deprecated-apis.txt`, bump the `Verified against` line

## Adding a New Adapter

1. Copy `adapters/flutter/` as template
2. Rename to `adapters/<name>/`
3. Rewrite `ADAPTER.md` (core: `**Verified against:**` line, Technology skills table, MCP, step-files index), add `deprecated-apis.txt`, and the `steps/*.md` files (per-step commands, plan sections, checklists — one file per pipeline step: setup, plan, implement, beautify, test, pr)
4. Add technology skills under `adapters/<name>/skills/`
5. Add setup templates under `adapters/<name>/templates/` (`AGENTS.template.md`, `REGISTRY.template.md`, `CONSTITUTION.template.md`, `PRODUCT.template.md`)
6. Document in root `README.md`

Adapters stay single-stack and path-agnostic — never add monorepo-aware branching inside an adapter contract. Monorepo composition (which apps exist, which adapter each uses, which app a feature targets) lives entirely in `devflow/config.md`'s `## Apps` table, `task.md`/`plan.md`'s `**App:**` field, and `@devflow/references/adapter-resolution.md` — not in `ADAPTER.md`.

## Monorepo Support

DevFlow supports monorepos with multiple applications, each on its own adapter. This is zero-migration for existing single-app repos: absence of a `## Apps` table in `devflow/config.md` means single-app behavior, byte-identical to before.

- `devflow/config.md` gains an optional `**Mode:** monorepo` line + `## Apps` table (`App | Path | Adapter | Adapter root`), written by `devflow-setup`. Apps are declared explicitly by the user during setup — never auto-scanned or inferred from folder conventions like `apps/<name>/`.
- `task.md` and `plan.md` gain an optional `**App:**` header field — the single source of truth for which app a feature targets. Set once in `devflow-task` (asked, or via `--app <name>`), then propagated verbatim by `devflow-plan` into `plan.md`; every downstream skill reads it from `plan.md`, never re-resolves it from `task.md`.
- **Any skill that needs to know the active adapter or app working directory must resolve it via `@devflow/references/adapter-resolution.md`** — never inline a `**Adapter:**` grep or hardcode a single adapter assumption. That file is the sole owner of mode detection, adapter/app resolution, and the working-directory scoping rule (`(cd "<app-path>" && <command>)`).
- Template files (`AGENTS.template.md`, `REGISTRY.template.md`, `PRODUCT.template.md`, `CONSTITUTION.template.md`) are never forked per mode — all monorepo rendering logic (per-app constitution blocks, pointer lines instead of duplicated tables) lives in `@devflow/skills/devflow-setup/references/monorepo.md` (routed from the setup SKILL.md), per the hook-vs-skill business-logic rule above.
- Missing `**App:**` on a monorepo feature is a hard stop, never a guess — surface it and ask.

## Naming Conventions

| Type | Convention | Example |
| ------ | ----------- | --------- |
| Pipeline skill dir | `devflow-<name>` | `devflow-task` |
| Adapter skill dir | `<adapter>-<domain>` | `angular-forms` |
| Common skill dir | `common-<domain>` | `common-clean-code` |
| `SKILL.md` | Always uppercase | `SKILL.md` |
| `ADAPTER.md` | Always uppercase | `ADAPTER.md` |
| Feature directories | `NNN_<kebab-name>` | `003_user-profile` |

**Paths.** Plugin files are written `@devflow/<references|adapters|skills|agents|scripts>/…`; consumer files without `@` (`devflow/features/…`) except `@devflow/config.md`. The build rewrites plugin paths per host (`scripts/builders/build-claude.sh` → `${CLAUDE_PLUGIN_ROOT}/…` in skills, commands and agents, plus a "Plugin root" note for files read later; `scripts/builders/build-antigravity.sh` → the fixed agy install path everywhere). Never hardcode `templates/devflow/…` or `dist/devflow/…` in a skill — those exist only in this repo. Run plugin scripts as `bash "@devflow/scripts/<name>.sh"`.

**Scripts over prose.** Deterministic work both hosts must do identically — pipeline state, verification stamps, review packets — lives in `scripts/*.sh`, called as `bash "@devflow/scripts/<name>.sh" …`, never as shell or jq snippets the model copies. Scripts are portable bash (macOS bash 3.2 and Linux, no GNU-only flags, `jq` optional unless the command cannot work without it), print one compact line per result, and ship only when listed in `RUNTIME_SH` in `scripts/build-plugin.sh` (the build fails when a skill calls one that is not). Pipeline state: `scripts/devflow-state.sh` (`resolve`, `set`, `mark-done`, `checkpoint`, `sync`, `run`, `report`). Every checklist item and report count needs a source — a stamp line, a file, a script's output — or it does not belong in the checklist. Checks (format, lint, analyze, test, e2e, build): `scripts/verify-stamp.sh run <name> -- <cmd>` — one run per tree, so a contract never re-runs a check that already passed on the same code. Ship reviewers: `skills/devflow-ship/scripts/review-packet.sh` writes the one file every agent reads first.

## Common Rationalizations (when writing skills)

| Thought | Reality |
| --------- | --------- |
| "This skill doesn't need an input contract" | Skills fail-fast on bad input. No contract → silent partial execution |
| "Long content can stay in SKILL.md" | Content over 100 lines → `references/<file>.md`. Link from SKILL.md |
| "I'll describe what code should look like" | Skills are workflows agents follow, not reference docs |
| "Rationalizations section is optional" | Rationalizations prevent most common failure modes. Always include with factual counters |
| "Anti-patterns section is optional" | Anti-patterns document failure modes not covered by rationalizations — recurring wrong approaches that look correct |
| "Keep verbose prose from previous version" | Caveman-compress mandatory. Rewrite filler-heavy sections on touch |

## Style Guide: Caveman-Compress

Drop: articles (`a`, `the`, `an`), hedging (`should`, `might`, `consider`, `try`), filler (`basically`, `simply`, `just`, `note that`), linking phrases (`in order to`, `make sure to`).

Keep: technical terms exact, file paths exact, commands exact, all verbs, negations, conditions.

**Wrong:** "You should consider reading the constitution file before starting to implement any code"
**Right:** "Read `devflow/context/constitution.md` before implement"

**Wrong:** "It might be a good idea to avoid hardcoding color values in your components"
**Right:** "No hardcoded color values — use design-system tokens"

## Modifying Existing Skills

- Keep changes minimal and focused
- Preserve caveman-compress style throughout
- Verify YAML frontmatter valid after edits
- Update `## I/O Reference` if reads or writes change
- New rationalization entry requires factual counter — not restatement of problem

### Evidence-driven skill edits

- Cite the `devflow.metrics` or `devflow.metrics --retro` evidence that motivates the change
- Prefer the minimal invariant patch over a broad rewrite
- Never generalise from one run, and never weaken a gate to make a metric look better
- Check regressions against the base ref with `bash templates/devflow/scripts/validate-skills.sh --strict --base <git-ref>` (catches shrinks below ⅓, lost `@devflow/…` references or `$ARGUMENTS`, and dropped required sections)
- A broad rewrite of a skill that produces an artifact (task, plan, review report) or of a reviewer agent attaches Tier 3 evidence: `bash scripts/eval-tier3.sh --base-ref origin/main --runs 3 --compare-blind` (pass rate, bugs found, blocking false positives, blind A/B); see `evals/README.md` → Tier 3
- A change to skill or agent prompts reports the token A/B in its PR: `bash scripts/benchmark-headless.sh --compare-ref origin/main --runner 'claude -p --plugin-dir {plugin_dir} --permission-mode acceptEdits' --runs 3` (exit 3 = more than +15% tokens without a higher pass rate)

## Adding Hooks

Hook vs skill — see **Choosing a Mechanism** above. There are no command files: a skill is its own slash command (`/devflow:<step>` on Claude Code, `/devflow-<step>` on Antigravity); write `/devflow.<step>` in sources and the build translates it.

**Two hosts, one script.** `hooks/hooks.json` (Claude Code format) is the single source; `scripts/builders/build-antigravity.sh` translates it into the root `hooks.json` Antigravity CLI reads (event and tool-name mapping, events Antigravity lacks dropped). Never parse stdin or print control JSON by hand — source the shared library:

```bash
HOOK_DIR="$(cd "$(dirname "$0")" && pwd)"
. "$HOOK_DIR/lib/payload.sh"   # df_read_input → DF_HOST DF_EVENT DF_TOOL DF_FILE DF_CMD DF_URL DF_IS_ERROR DF_SESSION DF_TRANSCRIPT DF_WORKSPACE
. "$HOOK_DIR/lib/emit.sh"      # df_deny / df_context / df_notify — host-correct output
df_read_input || exit 0        # 1 without jq → fail open; 3 outside a DevFlow project (ADR 0043)
```

**Toggles.** A new on/off switch for a hook is a `DEVFLOW_*` env var (works on both hosts) plus a `userConfig` entry in `manifest.json` and one line in the `df_apply_plugin_options` table in `hooks/lib/payload.sh`, which maps `CLAUDE_PLUGIN_OPTION_<KEY>` onto the env var unless the env var is already set.

**Latency.** Hooks registered on the same matcher run in parallel, so a tool call waits for the slowest synchronous hook, not for their sum; merging guards into one sequential dispatcher would not help (measured: Bash guards ≈ 54 + 21 ms, Edit guards ≈ 29 + 23 ms). Give every synchronous guard a fast path instead: exit right after `df_read_input` when the payload cannot match any rule (`pre-bash-destructive-guard.sh` checks for the words `rm`/`git`/`gh` first).

**Project gate (ADR 0043).** Hooks act only where `devflow/config.md` exists. `df_read_input` enforces it, so a new hook gets the gate by exiting on its return code; never ignore that return code (`df_read_input || true`). A hook that genuinely must run in unconfigured repositories sets `DF_ALLOW_UNCONFIGURED=1` before `df_read_input`, writes nothing there, and needs a stated reason here; today only `session-start.sh` does, to print the `/devflow.setup` hint. `df_gitignore` and `df_metrics_dir` are no-ops in a hook outside a project, even with `DF_ALLOW_UNCONFIGURED=1` (`df_may_write`); skill scripts that source `payload.sh` without calling `df_read_input` are run by skills on purpose and are not gated. `hooks/tests/test-project-gate.sh` runs every registered hook in an unconfigured repository and fails on any write, `.gitignore` change, block or output. Users opt back in to global hooks with `DEVFLOW_HOOK_SCOPE=global`.

`DF_TOOL` is host-neutral: `shell`, `write`, `edit`, `read`, `fetch`, `subagent`, `other`. `df_read_input` also `cd`s into the workspace (payload `cwd` on Claude Code, `workspacePaths[0]` on Antigravity, whose hooks start in the plugin dir).

**Events DevFlow uses or may use (Claude Code)** — a subset; the host has more (e.g. `SubagentStart`, `PostCompact`, `PermissionRequest`), see the Claude Code hooks reference before adding one:

| Event | Antigravity | Output contract |
| --- | --- | --- |
| `SessionStart` | yes | `df_context` → `hookSpecificOutput.additionalContext` (model context). Also fires after compaction (`source: "compact"`) |
| `PreToolUse` | yes (tool names mapped) | `df_deny` → `hookSpecificOutput.permissionDecision: "deny"` (host also accepts `allow` / `ask` / `defer`; DevFlow only denies); soft warning → `df_context` |
| `PostToolUse` | yes (tool names mapped) | `df_context` → `additionalContext`; Bash output rewrite → `updatedToolOutput` as a Bash-shaped object `{stdout, stderr, interrupted, isImage}` (a string is ignored) |
| `PostToolUseFailure` | no | Failed tool calls (PostToolUse fires on success only) |
| `PreModelSwitch` | no | `{"decision":"block","reason":"..."}` — high-confidence, narrowly-scoped rules only (see `pre-model-switch.sh`); errors fail open, but a hook that exceeds its `timeout` **blocks** the switch — keep it fast |
| `PostModelSwitch` | no | Audit/log only — async |
| `PreCompact` | no | Output never reaches the model — `df_notify` for the user; post-compaction context goes through `SessionStart` |
| `UserPromptSubmit` | no | Telemetry only (`metrics-collect.sh prompt`) — async, never store the prompt text |
| `SubagentStop` | no | Telemetry only — `agent_type`, `agent_transcript_path` |
| `SessionEnd` | no | Telemetry only — `reason` |
| `Stop` | yes | `df_notify` → `systemMessage` (the only visible channel). Never echo stdin back |

Antigravity also has `PreInvocation` / `PostInvocation` (per model call). Payload fixtures for both hosts: `hooks/tests/fixtures/`.

**Script conventions:**

- No `set -e` — hooks must never crash the session; guard fallible commands with `|| true`
- Read stdin only through `df_read_input` — it always consumes it; exit on any non-zero return (missing `jq`, or the ADR 0043 project gate)
- Never write to stdout except through `hooks/lib/emit.sh`; stderr with exit 0 reaches nobody (debug log only)
- Shared files (`.devflow-state.json`, counters, JSONL logs) only through `df_json_update` / `df_append` (locked + atomic — async hooks and parallel tool calls run concurrently); cap logs with `df_rotate`
- Hook-owned counters/timing live in `.devflow-observe-state.json`; `.devflow-state.json` belongs to the pipeline (schema: `references/state-machine.md`)
- Async hooks: `"async": true` in hooks.json (Claude Code does not enforce `timeout` on async hooks)
- Optional tools (`yq`, `timeout`/`gtimeout`, `curl`): check with `command -v` and degrade silently; add them to `skills/devflow-doctor/scripts/doctor.sh`
- Runtime artefacts: `df_gitignore <entry...>`
- Telemetry: `df_metric <name> <json-row>` appends to `.devflow-metrics/<name>.jsonl` (gitignored folder, rotation, `DEVFLOW_METRICS_DIR=off` included) — never a new root-level `.devflow-*.jsonl`. Sizes and names only, never prompt text, file content or tool output. Document new fields in `skills/devflow-metrics/references/telemetry-schema.md`

**Naming convention:** `<event>-<purpose>.sh` — e.g. `pre-config-protect.sh`, `stop-format-typecheck.sh`

## Managed-Section Discipline (writes into consumer files)

Any skill writing DevFlow content into consumer-owned files (`AGENTS.md`, `devflow/context/constitution.md`, settings):

- Wrap owned content in `<!-- devflow-managed:start:<section-id> -->` / `<!-- devflow-managed:end:<section-id> -->`
- Re-run replaces exactly the fenced region; user head/tail content preserved byte-for-byte; never append second copy
- Markers absent but DevFlow-looking content present → surface conflict to user; never guess, never duplicate
- Removal deletes fenced region only; delete file only if empty after removal
- Add/remove exactly what you own — never clobber neighbouring user/tool sections; clean up empty parent keys only

**Behavioral tests (required):** every hook manipulating consumer state gets a suite in `hooks/tests/test-<purpose>.sh` (plain bash asserts, temp-dir fixtures — copy structure from `test-pre-compact.sh`). Feed real host payloads (`hooks/tests/fixtures/`), never the legacy `{tool_use:{...}}` shape. Run all suites: `bash scripts/run-hook-tests.sh`. `bash -n` alone is not coverage.

## What Not to Do

- No duplicate content between skills — reference other skills
- No vague advice skills — actionable workflows only
- No reference material in `SKILL.md` over 100 lines — use `references/`
- No adapter skills contradicting `ADAPTER.md` + `steps/*.md` — the adapter contract (core + step files) is SSOT for stack behavior

## Marketplace Metadata

`.claude-plugin/marketplace.json` is build output: `build-claude.sh` writes `$schema`, and the `devflow` entry's `source`, `version`, `description`, `author`, `homepage`, plus `displayName`, `category` and `tags` from `manifest.json` → `marketplace`. The entry `name` is the install slug (`/plugin install devflow@…`) and never changes; a rename goes through a top-level `renames` map (`{"old": "new"}`) so existing installs keep resolving. `owner` is maintained by hand; a contact email there is optional and public, so add one only on purpose.

## Architecture Decisions (Plugin ADRs)

Contract changes to the plugin itself require an ADR (`NNNN-slug.md`) in `docs/adr/` (following [template.md](../../docs/adr/template.md) and indexed in [README.md](../../docs/adr/README.md)).

Trigger list (ADR required when changing):
- state machine (`references/state-machine.md`, `scripts/devflow-state.sh`)
- consumer file layout (new artifacts, renames, deletions)
- `hooks.json` events or sync/async nature
- adapter interface (`ADAPTER.md`, `steps/*.md`)
- host support or the builder (`scripts/builders/`)
- public `devflow.*` commands added or removed (every `feat!` commit)
- telemetry schema

Not required for: rules inside a single skill, bugfixes, adapter technology skills, or documentation-only edits. Validate with `bash templates/devflow/scripts/validate-adrs.sh` (sections only from the template, in its order). When an approach was actually built or run and then abandoned, record it in the optional `## Alternatives tried` section (tried → result → why dropped), so nobody re-runs a dead end; options weighed only on paper stay in `## Options considered`.

## Keeping Documentation Current

The repo docs (`README.md`, `templates/devflow/README.md`, `docs/architecture.md`, `docs/flows/*.md`) describe the plugin source. Four checks keep them honest, all in CI (`build-verify.yml`):

| Check | Catches | Command |
| --- | --- | --- |
| Doc → source | A doc cites a path, script or `devflow.*` command that no longer exists | `bash templates/devflow/scripts/validate-doc-links.sh` |
| Source → doc | A skill, agent, hook, reference or script exists but no inventory doc names it; hardcoded test-result snapshots | `bash templates/devflow/scripts/validate-doc-coverage.sh` |
| Change impact | A PR changes files a doc declares in its `covers:` frontmatter without updating that doc | `bash templates/devflow/scripts/check-doc-impact.sh [--base origin/main] [--strict]` |
| Generated inventories | Counts and the `hooks.json` table are stale | `bash templates/devflow/scripts/docs-inventory.sh --check` (drop `--check` to regenerate) |

Rules:

- **Update the covering doc in the same PR.** Each `docs/flows/*.md` lists the sources it describes in `covers:`. If a change does not alter documented behavior (pure refactor, test-only), add `Docs-Impact: none` to a commit message; CI then skips the impact check for that PR.
- **Never hand-write counts or inventories.** Put them in a `<!-- generated:<block> -->` … `<!-- /generated:<block> -->` block (`inventory-counts`, `hooks-table`) and run `docs-inventory.sh`. New block types are added to that script.
- **No snapshots in prose.** No pass counts, validation dates or "results as of" sections: name the command that produces them.
- **Inconsistencies go to GitHub issues, not into the docs.** A doc describes the current behavior; a mismatch you notice and cannot fix in the same PR becomes an issue, never a "Notes / inconsistencies" section (those rot).
- **New component → inventory docs.** A new skill, agent, hook, reference or shared script must be named where `validate-doc-coverage.sh` expects it (the script prints the exact file).
- **Semantic audit before each release.** The checks above prove presence, not accuracy. Before cutting a release, run a read-only audit of `docs/architecture.md` and `docs/flows/` against the source (one agent per 2–3 flow files, comparing each claim with the `SKILL.md` / script it describes) and fix what it finds.
