# Run Mode Contract

Single source for unattended execution. Orchestrators: `devflow.run` (middle pipeline) and `devflow.auto` (idea → PR, = run with the `task → pr` preset). Step skills (`task`, `clarify`, `plan`, `analyze`, `implement`, `beautify`, `test`, `ship`) switch behavior on marker presence only.

## Marker

`.devflow-run.json` at project root — schema + lifecycle: `$HOME/.gemini/config/plugins/devflow/references/state-machine.md` → **Run marker**. Presence = run mode. No marker = interactive rules, whatever the user said earlier.

- Armed only by an orchestrator's Step 0 — never by a step skill, never mid-conversation.
- `devflow.run`: armed after one explicit user confirmation.
- `devflow.auto`: armed immediately; every input needing the user (idea text, monorepo `--app`, stale-marker cleanup) collected **before** arming.
- Stale marker found before arming → ask user: delete (`run disarm`), or route `devflow.resume`.
- Arm with `bash "$HOME/.gemini/config/plugins/devflow/scripts/devflow-state.sh" run arm …` (refuses a stale marker, appends `.devflow-run.json` to `.gitignore`); disarm with `run disarm`.

## Autonomy policy

| Action | `run` | `auto` |
| --- | --- | --- |
| Write/edit files in `plan.md` File List scope | ✅ | ✅ |
| Write `task.md` / `plan.md` (task, clarify, plan steps) | — | ✅ |
| Adapter format/analyze/codegen/test commands | ✅ | ✅ |
| `plan.md` Status, `[done]`, `## Deviations`, `## Decision flags`; `.checkpoint.json`; state snippet | ✅ | ✅ |
| `plan.md` `**Lessons:**` + ≤3 `auto:<feature>` instincts (`confidence: 0.5`) at `devflow.ship` Step 5 | `--until ship` | ✅ |
| Switch/create feature branch per `devflow-task` / `devflow-implement` | ✅ | ✅ |
| Beautify **certain** improvements (opinable → flag, never applied) | ✅ | ✅ |
| Ship fan-out + Required-only fix loop (`devflow-ship` Step 4b, bounded) | `--until ship` | ✅ |
| `git commit` / `push` / open PR — only via `devflow-pr` (incl. terminal status commit/push) | ❌ | ✅ |
| Edit `devflow/config.md`, CI/tooling configs | ❌ | ❌ |
| Install deps not in plan; delete files outside plan scope | ❌ | ❌ |

## Decision flags

Where a step would pause (ambiguity, conflict with code/registry, opinable improvement, open question): pick most defensible default, append to `plan.md` (create section on first flag), continue.

```markdown
## Decision flags

- **F1** — decision: [chosen]; alternatives: [rejected options]; rationale: [why defensible]; files: `path/a`, `path/b`
```

Precedence: repo precedent > `constitution.md` > adapter convention (`devflow.task`: repo precedent > `docs/product.md` > conservative reading → `## Assumptions & Risks`). No precedent for product behavior → most conservative behavior (fail closed / no-op) + flag; never invent product rules. When a project instinct shaped the choice, cite `[instinct:<id>]` in `rationale`. Flags surface in `devflow.ship` **Open Decision Flags** and the PR body.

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

While armed, the orchestrator runs each pipeline step in a `step-runner` subagent (`$HOME/.gemini/config/plugins/devflow/agents/step-runner.md`), one per step or step group: the skill bodies and tool output stay in that subagent, and `plan.md`, `.devflow-state.json`, the stamps and the reports carry everything to the next dispatch. Same mechanism on both hosts.

**Step groups** — consecutive steps with no human gate between them share one step-runner, so constitution, registry, adapter files and explored code are read once:

| Orchestrator | Dispatches |
| --- | --- |
| `devflow.auto` | `task → plan` · `implement` · (`beautify`, only with `--beautify`) · `test` |
| `devflow.run` | `implement` · `beautify` · `test` (one each) |
| `devflow.ship` Step 4b fix loop | `implement --fix → test --changed` |

Group model = the highest of its steps' models in the Decision Table (`task → plan`: `sonnet` — complexity is unknown until plan writes it).

| | Claude Code | Antigravity CLI |
| --- | --- | --- |
| Tool | Agent, `subagent_type: "devflow:step-runner"` | `invoke_subagent`, subagent `step-runner` |
| Model | per-call `model` from `$HOME/.gemini/config/plugins/devflow/references/model-selection.md` → Decision Table (run/auto column) | `Model` from Decision Table mapped to agy tiers (`haiku` → `flash_lite`, `sonnet` → `inherit`, `opus` → `pro`) |
| Workspace | shared (default) | `Workspace: 'inherit'` — a branched worktree would keep the step's edits out of the project |

- **Prompt** — only: `Skills: <absolute path of skills/devflow-<step>/SKILL.md> [<args>] [→ <next path> [<args>]] · Feature: <NNN_name or "none yet"> · Orchestrator: <devflow.run | devflow.auto | devflow.ship fix loop>`. Wait for the subagent's final message before anything else.
- **Result** — its `RESULT:` line:
  - `ok` → confirm with `bash "$HOME/.gemini/config/plugins/devflow/scripts/devflow-state.sh" status` that `plan.md` reached the last step's exit status (otherwise treat as `stopped`).
  - `human` → stop, disarm, and surface its `Action required:` line; same exit path as `stopped`, reported as a pending human decision rather than a failure.
  - `stopped` / `failed` → stop the run, disarm, and carry its `REPORT:` block into the final report.
  - **No `RESULT:` line** (truncated, max-turns, crash) → run `bash "$HOME/.gemini/config/plugins/devflow/scripts/devflow-state.sh" status`. If `plan.md` reached the expected exit status, accept it as `ok`; otherwise treat it as `stopped`, and **never redispatch the same step automatically**.
- **Stay in the orchestrator's context**: `devflow.ship` (it dispatches the reviewer subagents, and subagents cannot dispatch subagents) and `devflow.pr`.
- **No subagent support** on the host → run the step skills inline, in order, and write `Mode: single context` in the final report.

## Step behavior while armed

- Notify blocks emitted, never waited on — control returns to the orchestrator.
- Every check (format, lint, analyze, codegen, test, e2e, build) through `$HOME/.gemini/config/plugins/devflow/scripts/verify-stamp.sh` — a raw check command is denied by `hooks/pre-bash-stamp-guard.sh`; subsets use `test:<scope>`.
- Output written for a human reader (inventories, proposals, menus) goes to the feature files named by the skill, not the notify block.
- Input contracts never forced; failure → orchestrator stops.
- Context pressure → handoff per `state-machine.md` → **Handoff file**, stop.

## Disarm

Owning orchestrator deletes `.devflow-run.json` on **every** exit path — complete, contract failure, major discrepancy, handoff. Stale marker next session → `devflow.resume` asks; never silently re-armed.
