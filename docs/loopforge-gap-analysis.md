# LoopForge Gap Analysis — Delivery-Loop Techniques for DevFlow

Analysis of [Tencent/LoopForge](https://github.com/Tencent/LoopForge) (shallow clone at commit `ed86688`, 2026-12-01). The document describes what LoopForge is, compares each relevant mechanism with what DevFlow already has, and gives concrete porting proposals with touchpoints and validation gates. Its format follows [`agent-toolkit-gap-analysis.md`](agent-toolkit-gap-analysis.md) and [`tokless-gap-analysis.md`](tokless-gap-analysis.md).

**Scope note:** LoopForge is a self-hosted **Go platform** with a server, MySQL, Docker sandboxes and a visual workflow designer. It orchestrates coding-agent CLIs (Claude Code, Codex, CodeBuddy and others) through **LOOPs**: DAG workflows made of Agent, Script, Human-gate and sub-LOOP nodes. DevFlow is markdown plus bash and jq, with no runtime engine (`docs/architecture.md` → Design constraints). Three kinds of things can move from LoopForge to DevFlow: gate and rework *rules*, artifact-freshness *mechanics* that fit in a bash script, and the *prompt text* of its improvement and knowledge loops. The engine, the sandboxes, the canary A/B statistics and the history replay cannot.

**Source note:** the repository also ships `local/`, a deprecated "LoopForge Local" kit that confusingly is *also* called "devflow". It comes in two editions:

- **Classic** (`local/.claude/`, generated and prompt-enforced). Its generated files contain copy errors.
- **Portable** (`local/skills/devflow/`). Its gates are enforced in code by a 1222-line Python state machine, `scripts/workflow_state.py`. This is the edition worth mining.

Most prompts in the repository are written in Chinese. Every quote below is a translation. Unless stated otherwise, paths are relative to the LoopForge root.

## Executive summary

| # | Proposal | LoopForge source | DevFlow status | Priority |
| --- | --- | --- | --- | --- |
| P1a | Tree-bound `verification.md` + freeze-at-ship / re-check-before-PR | `workflow_state.py:720-733` artifact baseline; `e2e/api/45-delivery-model.test.mjs` `sha256sum -c` after approval | ⚠️ "Code edit after test invalidates `verification.md`" is enforced by prompt only; `devflow-state.sh` checks only that the file exists and is not FAIL | **High** |
| P1b | Rework target on blocking findings (send back to plan/spec, not only implement) | `rejectTo` + `MaxReworks`; `rework` is never retried in place (`internal/engine/node_outcome.go:65-82,156`); `run_ops.go:309-405` | ❌ Ship fix loop always goes to `implement --fix`; there is no `→ ready` re-plan transition | **High** |
| P2a | Terminal-result discipline for step-runner and reviewers (`human` outcome, missing result ≠ ok, max-turns → human) | `submit_gate_result` contract (`internal/engine/gate_submit.go:122-130`, `internal/gatemcp/server.go`) | ⚠️ `RESULT: ok\|stopped\|failed`; a missing or truncated `RESULT:` line is unspecified | **Medium-high** |
| P2b | Knowledge decision at feature close (`run\|skip` + reason, explicit criteria) | `decide-knowledge` (`workflow_state.py:1063-1081`); knowledge-engineer quality and dedup rules | ⚠️ Learning is churn-based (`stop-learn-distill.sh`) or manual (`devflow.learn log`) | **Medium** |
| P2c | Deterministic per-feature retro: run-health score + trace detector | `internal/domain/run_eval.go:38-47` weights; `sop_detection.go:20-112`; loop-retro (`observability.go:176-257`) | ⚠️ `devflow.metrics` aggregates telemetry; no per-feature verdict and no candidate-instinct output | **Medium** |
| P2d | Deterministic `plan.md` structure lint | `local/skills/devflow/scripts/validate_plan.py` | ⚠️ Only the LLM `plan-reviewer` and the Step 5b consistency check | **Medium** |
| P2e | Guardrails for evidence-driven skill edits (plugin maintenance) | `internal/evolution/improver.go:121-131` prompt; `StaticCheck` (`:348-368`) | ⚠️ `validate-skills.sh` checks structure, not regressions against the previous version | **Medium-low** |
| P3a | Instinct usage accounting + stale pruning | Knowledge usage events / `cited_count` (migrations 048/049, `node_execute.go:1689-1705`) | ❌ Confidence only; no record of which instincts were injected or used | Low |
| P3b | Stall watchdog in `verify-stamp.sh` | `internal/procwatch/procwatch.go` | ⚠️ Total timeout only (900 s e2e / 1800 s) | Low |
| P3c | Three-way branch classification in `devflow.task` Step 4 | [`devflow-clarify-requirements`](https://github.com/Tencent/LoopForge/blob/main/local/skills/devflow-clarify-requirements/SKILL.md) | ⚠️ A high-stakes filter exists; the classification is not explicit | Low |
| P3d | Disjoint-file parallel slices with a post-hoc ⊆ check | Classic `sub-developer-prompt.md`, `devflow-developer.md:62-91` | ⚠️ Parallelization guidance only | Low |

P1a and P1b deserve the most attention. P1a turns a rule DevFlow already states but only enforces by prompt into a refusal in `devflow-state.sh`. P1b fills the one structural gap in DevFlow's state machine: findings that are design flaws, not code flaws, can currently only be "fixed" by patching code.

---

## What LoopForge is

### Platform (the actively developed part)

| Concept | What it does |
| --- | --- |
| **LOOP** | A versioned DAG of nodes. Rework goes through `rejectTo`, never through a back-edge (`internal/httpapi/assistant_sop_designer.go:68`). Built-in templates: backend, frontend, bug-fix, product (`migrations/seed/001_public_catalog.sql`). |
| **Agent node** | A role made of a prompt, executor CLI, model, rules, skills and MCP tools. It must finish by calling `submit_gate_result` exactly once. |
| **Script node** | A deterministic shell step (build, test, report): "no AI where AI is not needed". |
| **Human gate** | Pauses the run. A human can approve, add context and rerun, or send the work back to a chosen upstream step. |
| **Gates** | `command` / `manual` / `mr`, each with an `onFailure` of `loop \| reject \| fail \| human`. |
| **Run evaluation** | An LLM fills per-dimension scores and the server computes a weighted total (admission threshold 70). |
| **RSI workbench ("evolution")** | Per-LOOP self-improvement. Telemetry triggers an improver prompt, which produces a candidate role/rule edit. The candidate goes through a static check, then an isolated replay on historical runs, then a 50% canary (Beta-Binomial), then a release or rollback. Exponential sleep after 3 no-gain attempts. |
| **Knowledge** | Read-only MCP connectors, a "search before acting / cite `[[knowledge:<id>]]`" rule, and per-document usage counts. |

### Built-in role prompts (bug-fix / backend LOOP)

Every node's prompt is a domain line plus a brief plus `{{input}}`. One shared rule, `public-engineering`, applies to all of them: "read repo constraints first; touch only needed files; never fake test or delivery evidence; use the project's own build/test commands; review the diff before a PR; never merge main without authorization."

| Node | Key instruction |
| --- | --- |
| clarify | "Confirm goal, scope, users, boundaries and testable acceptance; do not code." The bug-fix variant adds: "obtain the code and reproduction material first; if missing, list blockers; never fabricate a reproduction or claim a fix." |
| design | "Minimal plan, interface impact, risks, verification plan; block if the source is missing." |
| implement | "Implement per requirement and design, keep scope minimal, run applicable verification, record it." |
| review (independent) | "Independently review the changes **and the test evidence**; defects by severity with location and impact; write REJECT for any blocker; never fake a pass." |
| test | "Run the project's real tests and build; record **commands, exit codes, results and the scope NOT verified**." |
| deliver | "Check the real artifacts and evidence; does not change code, push or merge." |
| mr | Six steps: never on main, never force-push, never merge. A push or PR failure must be submitted as `human`, never `pass`. The gate script fails when the tree is dirty, when HEAD is not the work branch, or when `ls-remote` ≠ HEAD. |

### LoopForge Local — Portable edition (deprecated, but the closest analogue)

- **Routes by blast radius, not line count:**
  - small: `SOLO → SUMMARY`
  - medium and large: `REQUIREMENT → DESIGN → IMPLEMENT → REVIEW → TEST → KNOWLEDGE → SUMMARY`
- **Gates enforced in code** (`workflow_state.py`): stage ordering, at most 2 retries per stage before `blocked`, a REVIEW failure resets IMPLEMENT, and the REQUIREMENT approval needs `--user-confirmed` even in auto mode.
- **Artifact hash baseline.** `prepare` records the sha256 of every required artifact. `finish` rejects any artifact that is still unchanged: "artifacts unchanged since stage prepare" (`:720-733`).
- **Read-only resume planner.** `resume` returns the exact next action as JSON.
- **Per-stage handoff allow-list.** `build_stage_prompt.py:16-131` passes on only the upstream headings each stage needs, and drops the raw request once validated artifacts exist.

---

## Gap analysis

### Already covered (no action)

| LoopForge mechanism | DevFlow equivalent |
| --- | --- |
| Command-gate output tail (last 2000 bytes) as retry feedback | `verify-stamp.sh` prints decisive lines; the full log goes to `.devflow-verify/<name>.log` |
| `targeted_fix` retry ("fix only the failed items") | Escalation ladder Level 1 ("each attempt must change something material") and `implement --fix <findings>` |
| Rework budget exhausted → park on a human gate instead of failing | `devflow-state.sh run bump` cap → report presented, control returned (`devflow.run`) or documented exceptions (`devflow.auto`) |
| Upstream artifacts passed as a manifest with sha256, not inlined | `review-packet.sh` with `tree <hash>`; step-runner hands state through `plan.md` and stamps |
| Verdict-token anchoring (`^\s*TOKEN\s*=\s*true\s*$`) | `_field` in `devflow-state.sh` matches `^\*\*Result:\*\*` only |
| Independent reviewer that never edits code | `code-reviewer` / `security-auditor` are read-only ("a report claiming edits is invalid") + `finding-validator` |
| P0/P1/P2 severity, unprovable issue → risk, not defect | Critical/Required/Nit + `finding-validator` discards unsupported findings |
| "Static reading cannot be recorded as executed-pass" | `verification-levels.md`: PARTIAL when L4 is N/A, "Marking PARTIAL as PASS" anti-pattern |
| Fix tickets need reproduction material, never fabricated | Fail-first regression test + Reproduction section (agent-toolkit P2b, shipped) |
| Evidence-matched rule profiles | Adapter technology skills triggered by path patterns |
| Per-stage cost and duration aggregated by task across sessions | `.devflow-metrics/` by feature/step/model (`devflow.metrics --feature`) |
| Compaction checkpoint after requirements | `pre-compact.sh` snapshot + fresh-context handoff recommendation |
| User-confirmed requirement approval | `devflow.task` → `devflow.plan` are separate user-invoked steps; `devflow.auto` collects inputs before arming |

### Gaps

1. **`verification.md` freshness is a promise, not a check.** `devflow-ship` says "Code edit after `devflow.test` invalidates `verification.md`" (Step 4b), and Step 5 requires a "fresh `verification.md`". But `devflow-state.sh set plan tested|shipped` (lines 287-288) only checks that the file exists and has no FAIL result. An edit made after testing passes unnoticed, and so does an edit made between ship and PR. DevFlow already computes the right fingerprint, `verify-stamp.sh tree` (working tree minus `devflow/` and `.devflow-*`); nothing binds it to the verification artifact.
2. **Every blocking finding is treated as a code defect.** The ship fix loop always routes to `implement --fix`, and the state machine has no transition from `implemented+` back to `ready`. A Required finding such as "this design leaks the domain layer into the controller" can only be patched locally, which is exactly the kind of shape-changing workaround the escalation ladder forbids during implement.
3. **No explicit outcome for "needs a human".** `RESULT: ok|stopped|failed` merges "cannot be decided automatically" with "stopped by a contract". Nothing states what the orchestrator does when the `RESULT:` line is missing, for example when `maxTurns` runs out or the subagent is cut off.
4. **Lessons are captured only from edit churn.** `stop-learn-distill.sh` sees files edited 4 times or more. A surprising failure mode, a diagnostic trick or a compatibility pitfall that did not cause churn is lost unless the user runs `devflow.learn log`.
5. **Telemetry with no verdict.** `devflow.metrics` reports pass@1, retry loops and re-reads globally, but it never says "feature 012 went badly, and here is why" or turns that into instinct candidates.
6. **`plan.md` structure is checked only by an LLM.** Placeholders, a File List entry without a path, or a slice without a runnable verification command reach implement unless `plan-reviewer` happens to flag them.
7. **Skill edits can regress silently.** `validate-skills.sh --strict` checks sections and style, not "this edit dropped two thirds of the body" or "a `@devflow/` reference disappeared".

---

## Porting proposals

### P1a — Tree-bound verification and freeze-at-ship

**Source.** The Portable state machine records sha256 baselines at `prepare` and rejects unchanged artifacts at `finish` (`local/skills/devflow/scripts/workflow_state.py:476,720-733`). The platform's delivery-model case (`e2e/api/45-delivery-model.test.mjs:30-48`) hashes the code after review, waits for human approval, then runs `sha256sum -c` before delivery, so that "the accepted code had not changed".

**Change.**

1. **`devflow.test` Step 6b** writes `**Tree:** <hash>` into the `verification.md` header, using `verify-stamp.sh tree`. Template in `references/verification-levels.md`.
2. **`devflow-state.sh set plan tested|shipped`** refuses (exit 2) when the `**Tree:**` field is missing or differs from the current `tree_hash`: "verification.md was produced on tree X, working tree is now Y — run `devflow.test` (or `--changed <files>`)". `tree_hash` already excludes `devflow/` and `.devflow-*`, so marking entries `[done]`, setting the status and writing `## Decision flags` never invalidate it.
3. **`devflow.ship` Step 5** records `**Shipped tree:** <hash>` next to `**Status:** shipped` in `plan.md`.
4. **`devflow.pr`**, before commit and push, compares the current tree with `Shipped tree`. A mismatch is a hard stop, interactive and run mode alike: "code changed after the ship gate — re-run test + ship (`--since <shipped tree>` keeps it a delta review)".
5. **`devflow.hotfix`** goes through the same `tested`/`shipped` transitions and inherits the check without further work.

**Edge cases.**

- The Stop hook `stop-format-typecheck.sh` can reformat files after `verification.md` is written. Test Step 6b must therefore run after the `format` stamp is fresh on the current tree. A formatter-only change that happens later surfaces as a mismatch, and that is the correct behaviour: the shipped code must be the verified code.
- Outside a git repository, `tree_hash` fails. In that case write `**Tree:** n/a` and skip the check, which mirrors `verify-stamp.sh`'s "never stamped" rule.

**Touchpoints:**

- `skills/devflow-test/SKILL.md`
- `references/verification-levels.md`
- `scripts/devflow-state.sh` and `scripts/test-devflow-state.sh`
- `skills/devflow-ship/SKILL.md`
- `skills/devflow-pr/SKILL.md`
- `references/state-machine.md` (transition guards and the anti-patterns table)

**Validation:**

- `bash templates/devflow/scripts/test-devflow-state.sh` (new cases: matching tree, mismatching tree, missing field, non-git)
- `validate-skills.sh --strict`
- `scripts/build-plugin.sh`

### P1b — Rework target on blocking findings

**Source.**

- Every gate verdict is one of `pass | rework | fail | human`.
- A `rework` names an upstream step (`rejectTo`), resets that step and its descendants, and feeds the reason back only to that step. A `rework` is never retried in place (`internal/engine/node_outcome.go:156`).
- Once the target's `MaxReworks` (default 1) is used up, the run parks on a human gate instead of failing (`:65-82`).
- Migration `044_product_delivery_review_rework.sql` exists so that a product-review REJECT goes back to *design*, not to implementation.
- In Local Portable, a REVIEW failure resets IMPLEMENT explicitly.

**Change.**

1. **`code-reviewer` / `security-auditor` output.** Each Critical/Required finding carries `Rework: implement | plan | spec`:
   - `implement`: a local code defect that the existing File List can fix.
   - `plan`: the fix needs files, contracts or slice order that the plan does not have. This is the same test as the ladder's "shape-changing" rule.
   - `spec`: an acceptance criterion is missing, wrong or untestable.

   `finding-validator` confirms the target together with the finding.
2. **`devflow.ship` Step 4** routes by the *highest* target among confirmed findings:
   - `implement` → the existing Step 4b.
   - `plan` → stop and propose `devflow.plan --revise <findings>`. This needs a new transition, `implemented | beautified | tested | shipped → ready`, which is user-confirmed. `[done]` entries whose files the revision touches go back to `[pending]`, and `verification.md` is invalidated, which P1a enforces mechanically.
   - `spec` → `devflow.backprop`, which already exists.
3. **Run mode.** `plan` and `spec` targets are a **Major discrepancy**, a hard stop in `references/run-mode.md`, because re-planning is a human decision. This matches escalation-ladder Level 4.
4. **Budget.** At most one `plan` rework per feature in run mode. The second one blocks with the stuck-report, which is the analogue of `MaxReworks=1`.

**Touchpoints:**

- `agents/code-reviewer.md`
- `agents/security-auditor.md`
- `agents/finding-validator.md`
- `skills/devflow-ship/SKILL.md`
- `skills/devflow-plan/SKILL.md` (new `--revise` re-entry: read the findings, amend the File List and Traceability, keep `## Deviations` history)
- `references/state-machine.md`
- `references/run-mode.md`
- `scripts/devflow-state.sh` (new legal transition) and its tests
- `evals/` if the `devflow.plan` description changes

**Validation:**

- `validate-skills.sh --strict`
- `run-evals.sh` (the plan trigger may now also match "revise the plan after review")
- `test-devflow-state.sh`
- rebuild

### P2a — Terminal-result discipline

**Source.** The `submit_gate_result` instruction appended to every agent prompt (`internal/engine/gate_submit.go:122-130`):

> "Choose according to the real situation. Do not use fail as rework. Do not use human to cover a clear failure. `reason` must state the factual basis. Do not substitute a report or a final reply for the tool call."

On a missing result, the engine resumes the same session once with a "submit now" prompt (`node_execute.go:1186-1220`), then hands the node to a human. A max-turns exit goes to a human and is never retried automatically (`:1386-1399`).

**Change.**

1. **`agents/step-runner.md`:**
   - Extend the result vocabulary to `RESULT: ok | stopped | failed | human`. Use `human` when the skill reached a decision only a person can take, with an `Action required:` line.
   - Add the three "do not" rules quoted above.
2. **`references/run-mode.md` → Result:**
   - **No `RESULT:` line** (truncated, max-turns, crash): run `devflow-state.sh status`. If `plan.md` reached the expected exit status, accept it as `ok`. Otherwise treat it as `stopped`, and **never redispatch the same step automatically**.
   - **`human`:** stop, disarm, and surface the `Action required:` line. This is the same exit path as `stopped`, but the final report names it as a decision rather than a failure.

**Touchpoints:**

- `agents/step-runner.md`
- `references/run-mode.md`
- `skills/devflow-run/SKILL.md`
- `skills/devflow-auto/SKILL.md` (consolidated report wording)

**Validation:** `validate-skills.sh --strict`, rebuild.

### P2b — Knowledge decision at feature close

**Source.** The Portable KNOWLEDGE stage is gated by `decide-knowledge --decision run|skip --reason`. The reason is mandatory, and the decision is "never by size" (`workflow_state.py:1063-1081`).

- **Run** when there is:
  - a new reusable module or interface constraint;
  - a surprising failure mode or diagnostic method;
  - a compatibility, data, security or ops pitfall;
  - a reusable verification, recovery or rollback technique.
- **Skip** when there is:
  - only a change list or a routine test result;
  - a one-off process detail;
  - something already documented.

Entry quality (Classic knowledge-engineer): "reusable, specific (module/function names), conclusion-first, 1–3 sentences". Dedup: merge into the existing entry when title-token overlap is ≥ 0.6.

**Change.** Add a **Lessons** step at `devflow.pr` exit (or at `devflow.ship` Step 5; pick one):

1. Decide `run | skip` against the criteria above. The inputs are `plan.md` `## Deviations`, `## Decision flags`, ladder history (stuck-reports), `[discarded]` approaches, and `finding-validator` discards. Write the decision as `**Lessons:** run|skip — <reason>` in `plan.md`.
2. On `run`, draft at most 3 instincts in `devflow.learn log` format. `devflow.learn` Step 0 (discoverability diagnosis) runs first, so existing rules are tightened rather than duplicated.
   - Interactive mode: the user approves each one.
   - Run mode: write them with `confidence: 0.5` and `evidence: auto:<feature>`, below the 0.4 injection floor + 0.1, so they need one boost to matter.
3. Promote durable patterns (new reusable components) to the existing `REGISTRY.md` path via `devflow.learn promote`.

**Touchpoints:**

- `skills/devflow-pr/SKILL.md` (or `skills/devflow-ship/SKILL.md`)
- `skills/devflow-learn/SKILL.md` (quality criteria and token-overlap dedup in `log`)
- `references/run-mode.md` autonomy table

**Validation:** `validate-skills.sh --strict`, `run-evals.sh` (`devflow.learn` description unchanged, but verify), rebuild.

### P2c — Deterministic per-feature retro

**Source.**

- **Run-evaluation weights** (`internal/domain/run_eval.go:38-47`):

  | Dimension | Weight | What it looks at |
  | --- | --- | --- |
  | control | 25 | loops, reworks, A→B→A send-backs |
  | latency | 20 | one step dominating |
  | tools | 20 | repeated failures; repeated Read/Grep with no progress |
  | tokens | 15 | concentration in one step; low cache hit |
  | recovery | 10 | same error repeated; no change after failure |
  | delivery | 10 | terminal success; artifacts present |

  The total is computed by the server, not by the model.
- **Trace detector** (`sop_detection.go:20-112`). It produces three candidate kinds only:
  - a step started more than once;
  - a tool with at least one failure;
  - the same tool called 3 or more times in one step.
- **Loop retro** (`observability.go:176-257`). Written when a node failed or needed more than one iteration. It separates "exited without a terminal result" from "max-turns".

**Change.** Add `devflow.metrics --retro <feature>`, a pure `metrics.sh` aggregation with no LLM call, built on data DevFlow already records:

| Dimension (weight) | DevFlow signal |
| --- | --- |
| control (25) | ship fix-loop iterations (`run bump` count), ladder levels reached, `blocked` episodes, backward transitions |
| tools (20) | `observe.sh` retry loops, re-reads of the same file, tool error % |
| latency (20) | p90 step duration vs the feature's own median |
| tokens (15) | context per turn, compactions, cache-read ratio |
| recovery (10) | identical-error rounds (ladder Level 5 trigger), checks run outside `verify-stamp.sh` |
| delivery (10) | `verification.md` PASS/PARTIAL/FAIL counts, PR opened |

Output:

- a 0–100 score with a per-dimension breakdown;
- the top 5 detector hits, each with step, tool and count;
- a **Candidate instincts** block that P2b's Lessons step can use as input.

**Touchpoints:**

- `scripts/metrics.sh` and `scripts/test-metrics.sh`
- `skills/devflow-metrics/SKILL.md`
- `skills/devflow-metrics/references/telemetry-schema.md`, if new fields are needed

**Validation:** `test-metrics.sh`, `validate-skills.sh --strict`, rebuild.

### P2d — Deterministic `plan.md` lint

**Source.** `local/skills/devflow/scripts/validate_plan.py` checks the following:

- the required sections are present;
- every task has a backticked target file and a status;
- at least one task is `pending`;
- Validation contains a runnable command (a fenced bash block or an allow-listed tool token).

The generic report validator also rejects leftover `{{…}}` slots, bodies under 40 substantive characters, and placeholder sections (`TBD|TODO`).

**Change.** Add `devflow-state.sh lint plan [F]`. It runs at `devflow.plan` Step 5 (after writing) and at the `devflow.implement` input contract. It checks:

- the required headings exist (`**Status:**`, Traceability, File List);
- every File List entry has a backticked path and a `[pending]` or `[done]` marker;
- every Traceability row maps to at least one File List path;
- there are no `TODO|TBD|placeholder|{{` in decision sections;
- each slice names a verification target that exists in the adapter's `adapters/<stack>/steps/test.md`.

Findings are printed as `file:line` lines. A failure blocks the `ready` status.

**Touchpoints:**

- `scripts/devflow-state.sh` and its tests
- `skills/devflow-plan/SKILL.md`
- `skills/devflow-implement/SKILL.md`
- `references/state-machine.md` (command table)

**Validation:** `test-devflow-state.sh`, rebuild.

### P2e — Guardrails for evidence-driven skill edits

**Source.**

- **Improver prompt** (`internal/evolution/improver.go:121-131`):
  1. Consider (A) a minimal invariant patch and (B) a domain rewrite.
  2. Output mostly A.
  3. Keep the structure, headings and placeholders.
  4. Never hard-code sample-specific file names or answers.
  5. Never loosen safety, permissions or gates.
  6. Target duplicate, failed and heavy tool calls first.
- **Candidate review.** It drops any claimed change whose `before` and `after` text is not literally present (`:242-280`).
- **`StaticCheck`** (`:348-368`) rejects a candidate that is:
  - empty or unchanged;
  - over 60 KB;
  - shorter than ⅓ of the old body (when the old body has ≥ 200 runes);
  - missing a placeholder the old body contained.
- **Auto-sleep.** After 3 consecutive no-gain attempts, the loop sleeps 1 → 3 → 7 → 14 days.

**Change.** This applies to DevFlow's *own* maintenance, where metrics are "the evidence base for improving the plugin".

1. **`templates/devflow/CONTRIBUTING.md`** gets a section, *Evidence-driven skill edits*, with three rules:
   - Cite the `devflow.metrics` or retro evidence (P2c) that motivates the change.
   - Prefer the minimal invariant patch.
   - Never generalise from one run, and never weaken a gate to make a metric look better.
2. **`validate-skills.sh --base <git-ref>`** (opt-in; CI uses the merge base) fails when a changed `SKILL.md` or agent:
   - shrinks below ⅓ of its previous body;
   - loses an `@devflow/…` reference or a `$ARGUMENTS` placeholder that is still valid elsewhere;
   - drops a required section.

**Touchpoints:** `templates/devflow/CONTRIBUTING.md`, `templates/devflow/scripts/validate-skills.sh`.

**Validation:** `validate-skills.sh --strict` (and `--base HEAD~1` on a synthetic shrink), then `validate-doc-links.sh`, since CONTRIBUTING changes.

### P3 — Lower priority / opt-in

- **P3a — Instinct usage accounting.**
  - Source: LoopForge counts calls, hits and `cited_count` per knowledge document (`[[knowledge:<id>]]` markers scanned after each node).
  - DevFlow side:
    - `post-edit-instinct-context.sh` and `session-start-learnings.sh` append the injected instinct ids to `.devflow-metrics/`.
    - Skills cite `[instinct:<id>]` in `## Deviations` and `## Decision flags` when an instinct changed a decision.
    - `devflow.learn prune --stale` proposes, without deleting, local instincts injected 20 times or more and never cited.
  - Value depends on the agents citing consistently, so measure the citation rate before investing further.
- **P3b — Stall watchdog.**
  - Source: `procwatch` kills a command after N minutes with no output and keeps the last 20 lines.
  - DevFlow side: `verify-stamp.sh run --stall <secs>` (default 300 for `e2e*`) watches log growth and exits 124 "stalled". This catches a hung device or browser run in 5 minutes instead of 15.
  - Touchpoints: `scripts/verify-stamp.sh` and `scripts/test-verify-stamp.sh`.
- **P3c — Three-way branch classification.**
  - Source: `devflow-clarify-requirements` sorts every behaviour-changing branch into `evidence-resolved` (search the repo, "never make the user re-investigate repository facts"), `safe-default` (write the default) or `user-decision` (at most 3 independent questions per round, each with a recommended answer).
  - DevFlow side: `devflow.task` Step 4 already has the high-stakes filter. Making the three buckets explicit in `## Assumptions & Risks` would make the skipped questions auditable.
- **P3d — Disjoint-file parallel slices.**
  - Source: Classic sub-developers get mutually exclusive `files_whitelist` sets (max 6). The developer then checks that the actual changes ⊆ the whitelist union and reverts out-of-bounds edits.
  - DevFlow side: if `devflow.implement` ever dispatches parallel slices, adopt the same ⊆ check (`pre-scope-guard.sh` already knows the File List).
  - Not worth building on its own.

---

## Non-goals

| LoopForge feature | Why not |
| --- | --- |
| Docker sandboxes, workers, runners, idle reclaim, workspace checkpoints | DevFlow runs in the user's own session and repository. Isolation is `devflow.worktree`. |
| Visual LOOP designer, conditional routing, join rules, sub-LOOPs | DevFlow's pipeline is fixed by design. Adapters own variability (`docs/architecture.md` → Design constraints). |
| History replay, 50% canary, Beta-Binomial early stop, triage half-life | These need many comparable runs of the same workflow on a server. One developer's feature stream gives too few samples. P2e keeps the static part. |
| Automatic prompt rewriting in production | Consumer projects must not see skills that rewrite themselves. Skill changes go through this repository, with evals. |
| Integrate/align branches, merge-conflict repair node | Platform-level multi-requirement integration. DevFlow ships one feature branch per PR. |
| `approve-safe-commands.py` auto-allow hook | Permissions belong to Claude Code settings (`/fewer-permission-prompts`), not to a workflow plugin. |
| `devflow-auto-dispatch.py` (rewrites the SendMessage recipient) | DevFlow's orchestrators dispatch step-runners directly. There is no team-messaging hop to skip. |
| IM bots, OAuth, MCP knowledge connectors, token pricing tables | Out of scope for a local plugin. Pricing already lives in `metrics.sh`. |

## Suggested implementation order

1. **P1a.** It is self-contained (`devflow-state.sh` plus four skills), mechanically testable, and closes an existing prompt-only rule.
2. **P2a.** A text-only change. Do it before P1b, because P1b's run-mode stops use the `human` result.
3. **P1b.** A state-machine change plus a reviewer schema change. Run the evals.
4. **P2d.** A script-only change that strengthens the `ready` gate P1b re-enters.
5. **P2c**, then **P2b.** The retro feeds the Lessons step.
6. **P2e**, then the P3 items as needed.

Per CLAUDE.md, after each step run:

- `bash templates/devflow/scripts/validate-skills.sh --strict`
- `bash templates/devflow/scripts/run-evals.sh` (when descriptions change)
- `bash templates/devflow/scripts/run-hook-tests.sh` (P3a only)
- `bash templates/devflow/scripts/validate-doc-links.sh` (when docs change)
- `bash scripts/build-plugin.sh`
