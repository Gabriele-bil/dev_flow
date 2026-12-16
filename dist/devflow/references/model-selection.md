# Model Selection Guide

Where each pipeline step runs, and with which model and effort. One table — skill and agent frontmatter must match it (`scripts/validate-skills.sh --strict` rejects `model:` on a core skill).

## Rules

- **Main context runs on the session model.** A `model:` on a skill is a model switch for that turn: the next request re-reads the whole conversation with no cache hits, which on a long session costs more than a smaller model saves. Core skills set only `effort` — on Opus 5.5, Sonnet 5.5, Haiku 5.5 and Fable 5.1+ an effort change keeps the cache via the Anthropic API (not on every provider — check before relying on it).
- **A different model means a subagent.** Subagents have their own context and cache, so their model never touches the main conversation's cache: ship's reviewers (`agents/*.md`), the pipeline agents (`slice-implementer`, `doc-keeper`, `test-author`, `pr-risk-assessor`, spec reviewers), and the `step-runner` that `devflow.run` / `devflow.auto` dispatch per step and `devflow-ship` Step 4b dispatches for the run-mode fix loop (`implement --fix → test --changed`).
- **Aliases only** (`opus`, `sonnet`, `haiku`, `fable`), never full model IDs — they follow the current model generation and the provider. The Agent tool's per-call `model` takes the same aliases.
- **Antigravity CLI:** the build strips `effort`, `maxTurns` and `experimental`, and translates `agents/*.md` `model:` tiers to Antigravity subagent tiers (`haiku` → `flash_lite`, `opus` → `pro`, `sonnet` / unset → `inherit`), with `mainAgent: false` on internal pipeline agents (`step-runner`, `finding-validator`, `brainstormer`, `task-reviewer`, `plan-reviewer`, `slice-implementer`, `doc-keeper`, `test-author`, `pr-risk-assessor`) and `mainAgent: true` on the user-invocable ship reviewers (`code-reviewer`, `security-auditor`), as set by `scripts/builders/build-antigravity.sh`. Calls to `invoke_subagent` can pass `Model: 'pro'` on `thorough` / `strong` slices and `'flash_lite'` on `light` slices.

## Decision Table

| Step | Interactive (main context) | `devflow.run` / `devflow.auto` | Effort |
| --- | --- | --- | --- |
| `devflow-task` | session model | step-runner, `sonnet` | medium |
| `devflow-plan` | session model | step-runner, `sonnet` (complexity not yet known) | high |
| `devflow-implement` | session model (+ `slice-implementer` waves ≥2 & `doc-keeper` Step 7c) | orchestrator context (slices via `slice-implementer` `[route:]` + `doc-keeper`; `--fix` in Step 4b step-runner, `sonnet`) | medium |
| `devflow-beautify` | session model | step-runner, `sonnet` | medium |
| `devflow-test` | session model (+ `test-author` subagent) | orchestrator dispatches `test-author` (`sonnet`; `thorough`: `opus`; `light`: `haiku`) → step-runner runs suite + Step 6b, `sonnet` | medium |
| `devflow-ship` | session model — orchestrates the fan-out (one delegation level: step-runners never dispatch subagents) | same, in the orchestrator's context | medium |
| `devflow-pr` | session model | orchestrator's context | low |
| `devflow-blueprint`, `devflow-init` | session model | — | high |

Skills not listed run on the session model with the effort in their frontmatter (or the session's).

**Ship reviewers** (`agents/*.md`, `maxTurns: 40`, `experimental.cacheTtl: 1h` so Step 4b re-runs hit the cache). The cheap path is the roster, not the model: `review-packet.sh --precheck` stops on an empty diff, skips a tree already shipped, and sends a docs-only diff (no agent instruction file) to `code-reviewer` alone — still on `sonnet`. `pr-risk-assessor` is the only review-side agent that drops to `haiku`, and only for docs/tests-only PRs:

| Agent | Model | Effort | `thorough` profile |
| --- | --- | --- | --- |
| `code-reviewer` | `sonnet` | high | per-call `model: opus` |
| `security-auditor` | `sonnet` | high | per-call `model: opus` |
| `finding-validator` (Step 3b, blocking findings only) | `sonnet` | medium | `sonnet` |
| `silent-failure-hunter`, `test-analyzer` (`thorough` lenses, only when the diff calls for them) | `sonnet` | medium | `sonnet` |

**Pipeline & Spec agents** (dispatched by skill in interactive mode, or by `devflow.run`/`devflow.auto` orchestrator — a step-runner never dispatches subagents, by design). Every agent sets `experimental.cacheTtl: 1h`: the same system prompt is dispatched again and again (one `step-runner` per step, one `slice-implementer` per slice, a `test-author` per test step), often more than 5 minutes apart, so the default 5-minute cache would expire between calls. Check the effect in `devflow.metrics` (cache read vs creation tokens per agent):

| Agent | Model | Effort | `thorough` / notes |
| --- | --- | --- | --- |
| `brainstormer` (brainstorm Step 3) | `sonnet` | high | `sonnet` |
| `task-reviewer` (task Step 5b / `devflow.auto`, ≥ 3 use cases or file/ticket input) | `sonnet` | medium | `sonnet` |
| `plan-reviewer` (plan Step 4f / `devflow.auto`, `standard`+; blueprint Step 6) | `sonnet` | high | per-call `model: opus`; blueprint always `opus` |
| `slice-implementer` (`devflow.implement` Step 4 / run mode waves) | `sonnet` (`mid`) | medium | `[route: light]` → `haiku`, `[route: strong]` → `opus` |
| `doc-keeper` (`devflow.implement` Step 7c / run mode closing node) | `sonnet` | medium | `haiku` when `quick` / status-only |
| `test-author` (`devflow.test`, `devflow.hotfix` / run mode before test suite) | `sonnet` | medium | per-call `model: opus` on `thorough`; `haiku` for `light` unit subsets |
| `pr-risk-assessor` (`devflow.pr` Step 5b shadow assessment) | `sonnet` | medium | `haiku` when `primary_type` is `docs` or `tests` only |

Never below `sonnet` for ship reviewers — `hooks/pre-model-switch.sh` blocks the switch.

## Subtask & Slice Routing Tiers (`[route: light | mid | strong]`)

In `plan.md` and `devflow.blueprint`, individual slices or File List entries can declare a routing tier so expensive models only build what requires judgment. A tier applies when the slice runs in a subagent (step-runner, or a slice dispatched by `devflow.implement`), as that call's `model`; in the main context it is a hint only.

| Tier | Subagent model | When to Use | Mandatory Brief Gate |
| --- | --- | --- | --- |
| `light` | `haiku` | Mechanical work: wiring a field across 2–3 files, adding a CLI/switch case next to an existing one, writing a test for a stated case, renaming | Must have all 4 brief parts (`Change`, `Contract`, `Test`, `Out of scope`) + exact test command; refuse `light` routing if brief requires design judgment. Enforced by `skills/devflow-plan/scripts/check-plan.sh` (also on every `plan.md` edit via `post-check-artifacts.sh`): an incomplete light brief is a violation, `--fix` promotes the entry to `[route: mid]` |
| `mid` | `sonnet` | Standard feature slice, UI component with state, bug fix with known cause | Standard `plan.md` File List entry + mapped AC |
| `strong` | `opus` | Shared contracts (`Slice 1`), DB migrations, auth/security boundaries, subtle concurrency or edge trade-offs | Full architectural context + ADR alignment |

**Auto-escalation rule:** When a subagent or slice running on `light` or `mid` hits Level 1 retry exhaustion (`escalation-ladder.md`), escalate the slice one tier up (`light → mid → strong`) before entering Level 3/4 re-planning.

## Depth profile hints

`plan.md` `**Complexity:**` (see `references/complexity-scoring.md`) only changes the subagent models marked `thorough` above and the ship fan-out size. `quick` never lowers ship reviewers below `sonnet`; security-touching features stay at `standard`+ (profile floor in `complexity-scoring.md`).

## Anti-Patterns

| Anti-Pattern | Problem |
| --- | --- |
| `model:` on a core skill | Model switch on every invocation → full cache miss on the main conversation |
| Opus for every step | 5–10× cost with no quality gain on mechanical tasks |
| Haiku for devflow.ship agents | Security misses on cost optimization = false confidence |
| Full model IDs in frontmatter | Break on the next model generation and on other providers |
| Upgrading model to "fix" logic errors | Model is rarely the problem; debug prompt/context first |

## Setting it in frontmatter

```yaml
# skills/devflow-plan/SKILL.md — main context: effort only
effort: high

# agents/code-reviewer.md — subagent: model, effort, turn cap, 1h cache
model: sonnet
effort: high
maxTurns: 40
experimental:
  cacheTtl: 1h
```
