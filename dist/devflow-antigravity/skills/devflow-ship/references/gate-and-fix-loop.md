# Gate Decision & Fix Loop (`devflow.ship` Steps 4–4b)

## Gate decision (Step 4)

Record synthesis telemetry (`bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" review-log --reviewers <r1,r2> --critical <C> --required <R> --optional <N> --discarded <D> --rework <spec|plan|implement|none> --iteration <iter> --by-reviewer "<agent>=<blocking reported>/<confirmed>,…" --discarded-categories "<axis>,…" --proven <P> --suspected <S>`; Suspected findings (Step 3c) never count as blocking here; one axis slug per validator discard — `correctness`, `readability`, `architecture`, `security`, `performance`, `scope`, `simplicity`, `tests`, `playbook` — so `devflow.metrics` can show reviewer precision and `devflow.learn review-noise` can propose rules), then route by highest confirmed `Rework:` target (`spec > plan > implement`):

| Confirmed target / findings | Action |
| --- | --- |
| Any **`spec`** | Stop, propose `devflow.backprop` (AC missing/wrong/untestable). Run mode: **Major discrepancy** → hard stop |
| Any **`plan`** (no `spec`) | Stop (never patch locally), propose `devflow.plan --revise <findings>` (user-confirmed reset → `ready`). Run mode: **Major discrepancy** → hard stop; if `plan.md` `**Plan reworks:**` ≥ 1, second `plan` rework runs `set plan blocked` + stuck-report |
| **`implement`** only — any **Critical** | Stop, present report — run mode never overrides. User asks fix → Step 4b (no cap) |
| **`implement`** only — **Required**, no Critical | Interactive: ask "Fix before PR or proceed with documented exceptions?" — fix → Step 4b; proceed → exceptions into `plan.md` `## Decision flags`, Step 5 · Run mode: Step 4b, bounded |
| Only Nit/FYI, or none | Step 5 |

## Fix loop (Step 4b)

Code edit after `devflow.test` invalidates `verification.md` — never patch inline and jump to Step 5.

- **Run mode** (Required-only; Critical never loops autonomously): `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" run bump` — exit 3 = cap reached → `devflow.run`: present report, return control; `devflow.auto`: remaining Required → `## Decision flags` as documented exceptions, Step 5.
- **Iteration steps** (run mode: steps 1–2 in **one** `step-runner` subagent — group `implement --fix` → `test --changed`, per `${DEVFLOW_PLUGIN_ROOT}/references/run-mode.md`; interactive: execute directly):
  1. `${DEVFLOW_PLUGIN_ROOT}/skills/devflow-implement/SKILL.md` `--fix <findings>` (confirmed findings only; **never modify `test-author`-owned test files** per ADR 0034 — disputed tests go to orchestrator/`finding-validator` arbitration, max 2 rounds per test → Escalation Ladder Level 5) — `tested` → `implementing` → `implemented`.
  2. `${DEVFLOW_PLUGIN_ROOT}/skills/devflow-test/SKILL.md` `--changed <touched files>` (`thorough`: no `--changed`) — `implemented` → `tested` only with zero FAIL; fail → escalate (`${DEVFLOW_PLUGIN_ROOT}/references/escalation-ladder.md`), never set `shipped`.
  3. Re-review delta — `review-packet.sh --since <previous tree>`, roster = `code-reviewer` + every agent whose confirmed findings were fixed (`thorough`: full packet, Step 1 roster); the dispatch passes the fixed findings in `<findings>` and says "No new findings is a valid answer; do not re-raise findings the validator discarded" → Steps 2–4 (Step 3b on new blocking findings). Critical on any iteration → hard stop.

## Inline comments (`--comment`, P2-12)

Only when `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/vcs.sh" number` returns an open PR/MR for this branch (a re-review after `devflow.pr`, a hotfix); otherwise say there is no PR yet and skip.

- One comment per **confirmed** Critical/Required finding (Step 3b, and proven when Step 3c ran), never Suspected, Nit or discarded ones: `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/vcs.sh" review-comment --pr <N> --file <path> --line <start> [--end-line <end>] --body-file <tmp>`. GitHub gets a review comment on the line at HEAD; GitLab gets an MR note with a `blob/<sha>/<path>#L<start>-<end>` permalink.
- Body: `**<Severity>** · <agent> · Rework: <target>`, the finding (input, expected, actual), the fix, and the proving test path when there is one.
- A ```` ```suggestion ```` block (GitHub) only when the fix is a complete replacement of exactly the commented lines; otherwise describe the fix in prose.
- Post once per finding per tree: re-reviews post only findings new in the delta. A posting error is reported and never blocks the gate.
