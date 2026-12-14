# Skill Evals

How this repo checks that core pipeline skills **trigger** correctly and
**stay distinct** from each other, on top of the structural checks in
`scripts/validate-skills.sh`.

## Tiers

| Tier | What it checks | Runs | Cost |
| --- | --- | --- | --- |
| 1. Structural | Frontmatter, required sections, style | `bash templates/devflow/scripts/validate-skills.sh [--strict]` | Free |
| 2. Trigger & routing | Positive prompts rank their skill in top-k; negative prompts rank the correct owner skill above the skill under test; no two descriptions collide | `bash templates/devflow/scripts/run-evals.sh` | Free |
| 2b. Live trigger | The real model picks the skill: each prompt runs N times (default 3) through `claude -p --plugin-dir dist/devflow`, and counts as triggered when the first action is a `Skill` call naming it; positives need ≥ 0.5, negatives < 0.5 | `bash templates/devflow/scripts/run-live-trigger-evals.sh` (not in CI) | Tokens (one turn per run) |
| 3. Behavioral | An agent following the skill actually does what it promises: finds a seeded bug, stays quiet on a clean patch, writes the artifact the expectations describe | `bash scripts/eval-tier3.sh` (repo root, dev only) | Tokens |

Tier 2 is a **lexical approximation**: it scores prompts against skill
descriptions by keyword overlap (bag-of-words, stopwords removed), not
semantic understanding. It catches the two failure modes that dominate real
routing bugs:

- a description missing the vocabulary a user would actually say (positive
  prompt fails to rank), and
- an over-broad or near-duplicate description that collides with another
  skill (collision check, or a negative prompt outranking the true owner).

A Tier-2 failure usually means "fix the description," not "fix the eval."

## Running

```bash
bash templates/devflow/scripts/run-evals.sh
```

Requires `jq`. Deterministic — no LLM calls, safe to run in CI.

## Eval case format

One file per core skill: `evals/cases/<skill-name>.json`.

```json
{
  "skill_name": "devflow-task",
  "trigger": {
    "positive": [
      { "prompt": "I have an idea for a new feature, help me turn it into a proper task spec", "top_k": 3 }
    ],
    "negative": [
      { "prompt": "What should I run next in the pipeline?", "owner": "devflow-status" }
    ]
  }
}
```

- `positive[]`: realistic user prompts that should route to this skill.
  `top_k` (default 3) is how far down the ranked list is still acceptable.
- `negative[]`: prompts that belong to a different skill (`owner`). The
  runner asserts the owner outranks the skill under test — a real pairwise
  routing check, not one that passes vacuously when the prompt matches
  nothing.

**Writing good trigger prompts:** paraphrase how a user would actually ask;
don't copy words straight out of the skill's `description:` — that gates the
eval instead of testing it. `run-evals.sh` warns when a positive prompt
contains more than 60% of the description's words.

**Held-out prompts.** A positive prompt with `"split": "holdout"` is never used
to tune a description: when a description changes to fix a failing prompt,
only `train` prompts guide the edit, and the held-out rate (reported apart by
`run-evals.sh` and `run-live-trigger-evals.sh`) shows whether the change
generalises or just fits the eval. Each NL-invocable skill keeps at least one.

## Tier 2b — live trigger evals

```bash
bash scripts/build-plugin.sh
bash templates/devflow/scripts/run-live-trigger-evals.sh [--skill devflow-task] [--runs 3] [--split holdout]
```

Same case files, real model. Skills with `disable-model-invocation: true` are
skipped. The stream is cut at the model's first action, so a run costs one
turn (`--budget-usd`, default 0.10, caps each call); file-writing and shell
tools are disallowed. Run it after a description change, before merging; it is
not in CI because it spends tokens. `test-live-trigger-evals.sh` checks the
harness offline with a stub `claude`.

## Tier 3 — behavioral evals

Development-only, never shipped: everything lives in the repo's `scripts/` folder (`eval-tier3.sh`, `benchmarks/tier3-cases.json`, `benchmarks/fixtures/`, `benchmarks/golden/`, `benchmarks/grader.md`, `benchmarks/comparator.md`).

- **Cases.** `review` cases copy a fixture, apply a patch uncommitted and dispatch `code-reviewer`: a seeded-bug patch (the reviewer must find it) and a clean patch as negative control (any Critical/Required is a false positive). `skill` cases run a `/devflow:<step>` command in a fixture and grade the artifact it writes against a golden reference.
- **Grading.** Deterministic checks first (known bug cited by file + keyword, blocking findings counted), then `grader.md` writes `{text, passed, evidence}` per expectation — surface compliance fails — and lists the expectations that would pass a careless output too (`non_discriminating`), so the cases get sharper.
- **Baseline.** `--base-ref <ref>` builds `dist/devflow` at that ref in a throwaway worktree and runs the same cases on it; `--compare-blind` adds a blind, order-randomised A/B verdict per case (`comparator.md`).
- **Report.** Pass rate mean ± sd, known bugs found, blocking false positives, tokens, cost and seconds per side → `tier3-report.json`. `--runs N` (3 or more for a decision) reduces noise.

```bash
bash scripts/eval-tier3.sh --base-ref origin/main --runs 3 --compare-blind
```

`scripts/test-eval-tier3.sh` tests the harness offline with a stub `claude` (CI).

## Adding a skill

New core skill under `skills/devflow-<name>/` → add
`evals/cases/devflow-<name>.json` with at least 3 positive and 2 negative
prompts, and add prompts belonging to it as `owner` in whichever sibling
skills it's most likely to be confused with.

## Metrics

`run-evals.sh` prints a **top-k pass rate** for positive prompts. It isn't
gated on a specific threshold yet — watch it over time; a falling rate means
descriptions are drifting toward each other or losing real-world vocabulary.
The collision check errors at >=75% pairwise description similarity and
warns at >=50%.

## Scope

This intentionally covers core pipeline skills only (`skills/`), not
adapter skills (`adapters/*/skills/`) — adapter skills are scoped by file
path triggers documented in each `ADAPTER.md`, not by natural-language
routing, so lexical trigger evals don't apply the same way.

**`disable-model-invocation: true` skills are excluded from trigger checks.**
About half of devflow's core skills (`devflow-ship`, `devflow-implement`,
`devflow-status`, etc.) set this flag — they're reachable only via an
explicit slash command (`/devflow.ship`), never by the model matching a
natural-language prompt against the description. Running a trigger-routing
eval against them tests a mechanism that doesn't exist for that skill, so
`run-evals.sh` prints `SKIP` for:

- a case whose own `skill_name` is not NL-invocable (its positive/negative
  prompts are skipped entirely), and
- an individual negative prompt whose `owner` is not NL-invocable (the
  "owner should outrank" comparison is meaningless if the owner can't be
  auto-selected in the first place).

The description collision check still runs across every skill regardless of
this flag — a confusing near-duplicate description is still a discovery/
readability problem even for a command-only skill.
