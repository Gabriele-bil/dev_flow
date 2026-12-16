# Run Mode Contract

Single source for unattended execution. Orchestrators: `devflow.run` (middle pipeline) and `devflow.auto` (idea → PR, = run with the `task → pr` preset). Step skills (`task`, `plan`, `implement`, `beautify`, `test`, `ship`) switch behavior on marker presence only.

## Marker

`.devflow-run.json` at project root — schema + lifecycle: `${DEVFLOW_PLUGIN_ROOT}/references/run-marker.md`. Presence = run mode. No marker = interactive rules, whatever the user said earlier.

- Armed only by an orchestrator's Step 0 — never by a step skill, never mid-conversation.
- `devflow.run`: armed after one explicit user confirmation.
- `devflow.auto`: armed immediately; every input needing the user (idea text, monorepo `--app`, stale-marker cleanup; for a `task.md` / `plan.md` entry also clarification markers, unrelated dirty files, feature-branch checkout) collected **before** arming.
- Stale marker found before arming → ask user: delete (`run disarm`), or route `devflow.resume`.
- Arm with `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" run arm …` (refuses a stale marker, appends `.devflow-run.json` to `.gitignore`); disarm with `run disarm`.

## Autonomy policy

| Action | `run` | `auto` |
| --- | --- | --- |
| Write/edit files in `plan.md` File List scope | ✅ | ✅ |
| Write `task.md` / `plan.md` (task, plan steps) | — | ✅ |
| Adapter format/analyze/codegen/test commands | ✅ | ✅ |
| `plan.md` Status, `[done]`, `## Deviations`, `## Decision flags`; `.checkpoint.json`; state snippet | ✅ | ✅ |
| `plan.md` `**Lessons:**` + ≤3 `auto:<feature>` instincts (`confidence: 0.5`) at `devflow.ship` Step 5 | `--until ship` | ✅ |
| Append ≤3 verified `candidate` entries/feature to `devflow/playbook.md` (`ship`/`backprop`/ladder); `promote`/`retire` active rules stay human | `--until ship` | ✅ (`candidate` only) |
| Update `sync`/`managed` docs declared in `devflow/config.md` `## Docs` (`doc-keeper`); modify ADRs or `propose`-only docs (`ARCHITECTURE.md`, `devflow/adr/`) | ✅ (`sync`/`managed`) · ❌ (`propose`) | ✅ (`sync`/`managed`) · ❌ (`propose`) |
| Modify `test-author`-owned tests (`.test-owned`) during `implement --fix` | ❌ (denied by hook; arbitrate) | ❌ (denied by hook; arbitrate) |
| Switch/create feature branch per `devflow-task` / `devflow-implement` | ✅ | ✅ |
| Beautify **certain** improvements (opinable → flag, never applied) | ✅ | ✅ |
| Ship fan-out + Required-only fix loop (`devflow-ship` Step 4b, bounded) | `--until ship` | ✅ |
| `git commit` / `push` to feature branch at step boundaries (`devflow.auto` orchestrator only, after step-runner `RESULT: ok`) | ❌ | ✅ |
| Open PR (commit-if-dirty, push-if-ahead, terminal status commit/push) via `devflow-pr` | ❌ | ✅ |
| PR risk score, comment, `risk:*` labels, and native `gh pr merge --auto` on eligible low-risk PRs — `docs` / `tests` / small `ui` by default, per `risk-policy` `automerge.allowed_types` (`devflow-pr` Step 5b) | — (no PR) | ✅ |
| Direct `gh pr merge` without `--auto` (blocked by `pre-bash-destructive-guard.sh`) | ❌ | ❌ |
| Edit `devflow/config.md`, CI/tooling configs | ❌ | ❌ |
| Install deps not in plan; delete files outside plan scope | ❌ | ❌ |

## Decision flags

Where a step would pause (ambiguity, conflict with code/registry, opinable improvement, open question): pick most defensible default, append to `plan.md` (create section on first flag), continue.

```markdown
## Decision flags

- **F1** — decision: [chosen]; alternatives: [rejected options]; rationale: [why defensible]; files: `path/a`, `path/b`
```

Precedence: repo precedent > `devflow/context/constitution.md` > adapter convention (`devflow.task`: repo precedent > `devflow/context/product.md` > conservative reading → `## Assumptions & Risks`; `devflow.discover` keeps new ADRs as `Proposed` + logs a decision flag). No precedent for product behavior → most conservative behavior (fail closed / no-op) + flag; never invent product rules. When a project instinct shaped the choice, cite `[instinct:<id>]` in `rationale`. Flags surface in `devflow.ship` **Open Decision Flags** (flags touching boundaries, contracts, or dependencies tagged `[adr-candidate]`) and the PR body (**Suggested ADRs**).

## Discrepancy classes

| Major — hard stop (both orchestrators) | Minor — flag + continue |
| --- | --- |
| Constitution Gate Critical/Required (`devflow-plan` Step 0b) | Ambiguity / unspecified behavior |
| `devflow-plan` Step 5b consistency check Critical | Step 5b Required / Nit (`auto`: waiver flag) |
| `escalation-ladder.md` Level 4 (decompose needs approval → Level 5) and Level 5 block | Beautify opinable proposal |
| `devflow.ship` confirmed Critical, or `Rework: plan \| spec` finding (budget: 1 `plan` rework/feature; 2nd blocks via `set plan blocked`) | Ship Required (`implement` target) at loop cap — `run`: surface report; `auto`: exceptions flag → PR body |
| Step input contract fails | Idea vs codebase mismatch → `## Deviations` + flag |
| Missing monorepo App; brainstorm-scale idea (`auto`) | |

## Step dispatch

While armed, single-responsibility steps with no subagent fan-out run inside a `step-runner` subagent (`${DEVFLOW_PLUGIN_ROOT}/agents/step-runner.md`), whereas steps that themselves dispatch subagents or manage parallel DAG waves execute directly in the **orchestrator context** (DevFlow keeps one delegation level: a step-runner never dispatches subagents, even on hosts that allow nesting — fan-out, cost and recovery stay in the orchestrator). `plan.md`, `.devflow-state.json`, `handoff.md`, verification stamps, and `SLICE:`/`RESULT:` summaries carry state across boundaries. Same mechanism on both hosts.

| Orchestrator | `step-runner` dispatches | Orchestrator-context execution |
| --- | --- | --- |
| `devflow.auto` | `task` · `plan` · (`beautify`, only with `--beautify`) · `test` (execution + Step 6b) | `task-reviewer` / `plan-reviewer` / `finding-validator` · `implement` (waves via `slice-implementer` + Step 7c `doc-keeper`) · `test-author` (+ arbitration) · `ship` · `pr` |
| `devflow.run` | `beautify` (skip on `quick`) · `test` (execution + Step 6b) | `implement` (waves via `slice-implementer` + Step 7c `doc-keeper`) · `test-author` (+ arbitration) · `ship` (only with `--until ship`, no `pr`) |
| `devflow.ship` Step 4b fix loop | `implement --fix → test --changed` | `code-reviewer` / `security-auditor` / `finding-validator` + `test-author` arbitration (max 2 rounds/test) |

- **Coordinated `implement` node (Doc 16 Fase 3/5 + Doc 17 Fase 3):** in `devflow.run`/`devflow.auto`, `devflow.implement` runs in the orchestrator (never reading full source bodies, only File List, Slice 1 contracts, `SLICE:`/`DOCS:` summaries). Slice 1 runs in orchestrator or a `strong` `slice-implementer` subagent; downstream slices schedule via `devflow-state.sh waves --json` (`.ready_slices` availability queue by default, or `wave` barrier when `## Parallelism` sets `scheduling: wave`) per `${DEVFLOW_PLUGIN_ROOT}/skills/devflow-implement/references/orchestration.md`; Step 7c dispatches `doc-keeper` (`docs-packet.sh`) as the closing node before final `format` stamp and `set plan implemented`. (`implement --fix → test --changed` in Step 4b stays in one `step-runner`.)
- **Coordinated `test-author` dispatch (ADR 0034):** before running the `devflow-test` `step-runner`, orchestrator builds `.devflow-test-brief.md` (`test-brief.sh`), dispatches `${DEVFLOW_PLUGIN_ROOT}/agents/test-author.md`, registers authored paths (`test-brief.sh register`), then dispatches `devflow-test` in `step-runner` (runs suite, `test-brief.sh audit`, Step 6b `verification.md`). Failed test disputes arbitrate in orchestrator / `finding-validator` `test` mode (verdict `CODE`/`TEST`/`SPEC`; `pre-scope-guard.sh` denies edits to `.test-owned` while armed).

| | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Tool | Agent, `subagent_type: "devflow:<agent>"` | `invoke_subagent`, subagent `<agent>` |
| Model | per-call `model` from `${DEVFLOW_PLUGIN_ROOT}/references/model-selection.md` | `Model` from `${DEVFLOW_PLUGIN_ROOT}/references/model-selection.md` mapped to agy tiers (`haiku` → `flash_lite`, `sonnet` → `inherit`, `opus` → `pro`) |
| Workspace | shared (default) | `Workspace: 'inherit'` — a branched worktree would keep edits out of the project |

- **`step-runner` Prompt (`Handoff:` & `Playbook:` channels, Doc 21 §4.1 / Doc 20 §3.2)** — only: `Skills: <absolute path of skills/devflow-<step>/SKILL.md> [<args>] [→ <next path> [<args>]] · Feature: <NNN_name or "none yet"> · Orchestrator: <devflow.run | devflow.auto | devflow.ship fix loop>[ · Handoff: devflow/features/<NNN_name>/handoff.md][ · Playbook: <≤3 brief lines from playbook.sh query --max 3>]` (append `Handoff:` whenever `handoff.md` exists; append `Playbook:` whenever `devflow/playbook.md` exists and `playbook.sh query --paths <step/fix paths> --step <step> --max 3` returns matches). Wait for the subagent's final message before anything else. Free text that comes from the user or a ticket (the `devflow.auto` idea text) goes in `<raw_input>` after the `Skills:` line, never spliced into it (`${DEVFLOW_PLUGIN_ROOT}/references/untrusted-content.md`).
- **Orchestrator recovery lifebuoy (Doc 21 §4.2):** after every completed dispatch or wave, the orchestrator keeps `handoff.md` current: if the step-runner left an unconsumed handoff, `devflow-state.sh handoff refresh [NNN]` (State block only — the step-runner's `Read first` / `Carry forward` for the next step survive); otherwise `devflow-state.sh handoff write [NNN] --reason planned-boundary ...` recording `from`/`until`, completed steps, and grader count so crashes/compactions recover cleanly via `devflow.resume`. On context pressure, `devflow.auto` continues through host compaction (`pre-compact.sh` + last boundary handoff); single-context fallback writes a `context-pressure` handoff and stops.
- **Result** — its `RESULT:` line:
  - `ok` → confirm with `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" status` that `plan.md` reached the last step's exit status (otherwise treat as `stopped`).
  - `human` → stop, disarm, and surface its `Action required:` line; same exit path as `stopped`, reported as a pending human decision rather than a failure.
  - `stopped` / `failed` → stop the run, disarm, and carry its `REPORT:` block into the final report.
  - **No `RESULT:` line** (truncated, max-turns, crash) → run `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" status`. If `plan.md` reached the expected exit status, accept it as `ok`; otherwise treat it as `stopped`, and **never redispatch the same step automatically**.
- **No subagent support** on the host → run the step skills inline, in order (respecting `.devflow-test-brief.md` barrier + `Mode: single context`), and write `Mode: single context` in the final report (`verification.md` notes `Mode: single context — test author not separated`).

## Step behavior while armed

- Notify blocks emitted, never waited on — control returns to the orchestrator.
- Every check (format, lint, analyze, codegen, test, e2e, build) through `${DEVFLOW_PLUGIN_ROOT}/scripts/verify-stamp.sh` — a raw check command is denied by `hooks/pre-bash-stamp-guard.sh`; subsets use `test:<scope>`.
- Output written for a human reader (inventories, proposals, menus) goes to the feature files named by the skill, not the notify block.
- Input contracts never forced; failure → orchestrator stops.
- Context pressure inside a step → write a `context-pressure` handoff per `handoff-file.md` and return to the orchestrator. The orchestrator's own pressure handling is in **Orchestrator recovery lifebuoy** above (`devflow.auto` continues through host compaction; single-context fallback stops).

## Disarm

Owning orchestrator deletes `.devflow-run.json` on **every** exit path — complete, contract failure, major discrepancy, handoff. Stale marker next session → `devflow.resume` asks; never silently re-armed.

## Unattended shell (P3-8)

An armed run executes shell commands with nobody watching. Two optional layers, both off by default:

- **Bash allowlist** — `devflow/config.md` `## Commands` → `bash-allowlist` (comma-separated programs, globs allowed: `git, pnpm, node, npx*`), or `DEVFLOW_BASH_ALLOWLIST` (space-separated). While `.devflow-run.json` exists, `pre-bash-stamp-guard.sh` denies any command whose program is not listed, and anything it cannot read safely (`$(…)`, backticks, `eval`, `source`, `bash -c`). `verify-stamp.sh` wrappers stay allowed. Interactive sessions are never affected.
- **Claude Code sandbox** — `"sandbox": {"enabled": true}` in `.claude/settings.json` confines file and network access at the OS level for every command, allowlisted or not. Suggested by `devflow.setup` for teams that plan unattended runs; DevFlow never writes the setting itself.
