---
name: pr
description: Commits all changes, pushes the current DevFlow feature branch, and opens a pull request toward the repo's default branch. Use at the final step of the DevFlow pipeline or when the user asks to run devflow.pr.
argument-hint: "[optional notes for PR body]"
disable-model-invocation: true
effort: low
---

> **Plugin root:** `${CLAUDE_PLUGIN_ROOT}` — in files you read, `@devflow/<references|adapters|skills|agents|scripts|assets>/` and the CLAUDE_PLUGIN_ROOT variable resolve to this directory. `@devflow/config.md` and `devflow/features/` are project files.

# Skill: devflow.pr

**Arguments:** `$ARGUMENTS` — empty → derive PR title/body from `task.md` + `plan.md`.

## Purpose

Commit all changes, push feature branch, open PR to the repo's default branch. Final DevFlow step.

## Core Principles

- **Ethos** — spec-first · traceability · vertical slices · token-lean (caveman-compress); pipeline-wide, defined in the plugin's `ETHOS.md`

## Input contract

- [ ] `devflow/config.md` has `**Layout version:** 3` (checked via `adapter-resolution.md`; obsolete → stop, `/devflow:setup`)
- [ ] `plan.md` **Status** == `shipped` and `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" check-shipped` exits 0

## Step 0 - Resolve adapter and base branch

Resolve adapter, adapter root, and app working directory per `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md` (reads `plan.md`'s `**App:**` field in monorepo mode). Then read `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) plus `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/steps/pr.md`. Use the PR step file for pre-push verification commands, expected success output, and checklist items that must appear in the PR body (monorepo: run verification commands from the resolved app's working directory).

Resolve the base branch instead of assuming `main` — repos also use `master`, `develop`, or `next` as their default:

```bash
BASE_BRANCH="$(bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" base)"   # origin/HEAD, else main|master|develop|next, else main
```

Use `$BASE_BRANCH` in Step 5 and Step 6 below — never a hardcoded `main`.

---

## When NOT to Use

- Any unit or integration test is still failing — fix or document the failure before opening the PR
- The adapter’s analyze/typecheck command reports warnings or errors — resolve them first
- The branch has not been rebased on an up-to-date base branch — rebase before pushing to avoid merge conflicts in the PR
- The PR checklist items are not verifiable — do not open a PR with unresolved checklist items
- Code changed after the ship gate (`bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" check-shipped` exits 2) — re-run `devflow.test` + `devflow.ship` (`--since <shipped tree>` keeps it a delta review)

## Input

- Current feature branch `feat|fix|chore|doc|perf/[NNN]_[feature-name]`
- `devflow/features/[NNN]_[feature-name]/task.md`
- `devflow/features/[NNN]_[feature-name]/plan.md`

---

## Step 1 - Determine commit type

Commit type = `task.md` `**Branch:**` prefix (`doc/` → `docs`); title/commit rules in `references/commit-types.md`.

## Step 1b - Ephemeral UI screenshot capture (UI features only)

If `plan.md` or diff includes UI changes and a graphical runner is available, capture preview to `/tmp/devflow-ui-preview-[NNN]-[feature-name].png` per `references/ui-screenshots.md`; otherwise skip cleanly.

## Step 2 - Commit

Verify code unchanged since ship gate (hard stop, interactive and run mode alike): `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" check-shipped` (exit 2 → stop: "code changed after the ship gate — re-run `devflow.test` + `devflow.ship` (`--since <shipped tree>` keeps it a delta review)").

Delete session files and stage expected paths (`plan.md` File List, `devflow/features/[NNN]_[feature-name]/`, `devflow/context/registry.md`, lockfile/codegen if planned) via `scripts/open-pr.sh commit` (never `git add .` / `git add -A`). Working tree clean (e.g. `devflow.auto` step boundaries) skips commit cleanly; dirty expected files with nothing staged fails; unexpected paths (`.env*`, screenshots, build output) stay unstaged and are listed in the report:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh" commit \
  --feature "[NNN]_[feature-name]" \
  --message "[type]: [short description of the feature]"
```

Rules: lowercase, imperative mood, max 72 chars, no trailing period (e.g. `feat: add pet profile creation wizard`, `fix: resolve auth redirect loop on cold start`, `chore: add envied and build runner configuration`).

## Step 3 - Pre-push verification

Run **every command** in the adapter PR step file through the stamp — `bash "${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh" run lint -- …`, `run analyze -- …`, `run test -- <whole unit suite>`, `run build -- …` (monorepo: `--cwd <app dir>`, `@<app>` suffix). Checks already passed on this exact tree print `fresh … skipped`, so after `devflow.test`/`devflow.ship` usually only `build` runs. Independent checks run in parallel in one shell call — `bash vs run lint -- … & bash vs run analyze -- … & bash vs run build -- … & wait` (vs = the stamp script) — each prints its own result line. Any ✗ → stop, fix, re-run before Step 4. Keep the result lines: they are the evidence for the PR body checklist (Step 5).

## Step 4 - Push branch

Confirm `bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" check-shipped` still exits 0 (any Step 3 fix or late edit triggers the same hard stop), then push only if the branch has no remote or `HEAD` is ahead of `origin/[type]/[NNN]_[feature-name]`:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh" push --branch "[type]/[NNN]_[feature-name]"
```

Where `[type]/[number-of-task-is-present]_[feature-name]` is the branch set in `devflow.task` (recorded in `task.md` `**Branch:**` and active git branch).

## Step 5 - Open pull request

**If ~~vcs connected:** `scripts/open-pr.sh open` (`gh pr create` / `glab mr create` per `open-pr.sh host`; idempotent). **Standalone** (no `gh`/`glab`): push, print the compare URL, user opens it; skip 5b.

```bash
BODY_FILE="$(mktemp "${TMPDIR:-/tmp}/devflow-pr-body.XXXXXX")"
# write PR description to "$BODY_FILE"
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh" open \
  --base "$BASE_BRANCH" --title "[type]: [Feature Name]" --body-file "$BODY_FILE"
rm -f "$BODY_FILE"
```

Extract decision flags and discrepancies from `plan.md` (`## Decision flags`, `## Deviations`, `## Open questions`), `task.md` (`## Assumptions & Risks`, `## Notes`), `docs-proposals.md` (into `## Documentation` alongside `doc-keeper` updates), and added/incremented `devflow/playbook.md` entries (summarize `candidate` rules under `## Decisions worth knowing` so reviewers inspect them before merge). Under `devflow.auto` or whenever autonomous decisions/flags exist, populate `## Autonomous Decisions & Discrepancies` in the PR body (including `### Suggested ADRs` for any `[adr-candidate]` flag with `/devflow:discover`).

**PR prose fidelity:** Write concrete mechanisms, touched layers, and verified command outputs. Never use AI-slop boosters (`seamless`, `robust`, `comprehensive`, `transformative`, `in conclusion`) or claim checks passed unless they were executed in Step 3.
- **Plan↔diff two-way match:** compare `plan.md` **File List** against `git diff --name-only "$BASE_BRANCH"...HEAD` both ways — explain planned files absent from diff and diff files absent from **File List** in **Decisions worth knowing** or **Autonomous Decisions & Discrepancies**.
- **Repo PR template precedence:** if `.github/pull_request_template.md`, `.github/PULL_REQUEST_TEMPLATE.md`, `docs/pull_request_template.md`, or `pull_request_template.md` exists, map sections below into its matching headings, keep fixed footers, and tick checkboxes only with Step 3 stamp or Ship Gate evidence.
- **Source every claim:** never infer rationale from silence — ask once (interactive) or flag `"nothing records why — worth confirming"`; cite only files the reviewer can open on the branch.

PR title format: `assets/pr-title.txt`; PR body format: `assets/pr-body-template.md`.

## Step 5b - PR risk scoring, labels, and native automerge (ADR 0037)

After `open-pr.sh open`, before Step 6:

1. Resolve PR/MR number (`PR_NUM=$(bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh" number)`) and compute deterministic score (writes `.devflow-risk.json` and appends one Telemetry v2 row to `.devflow-metrics/risk.jsonl`):
   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/pr-risk.sh" "[NNN]_[feature-name]" ${PR_NUM:+--pr "$PR_NUM"} --json > .devflow-risk.json
   ```
2. Dispatch `${CLAUDE_PLUGIN_ROOT}/agents/pr-risk-assessor.md` (`haiku` when `primary_type` is `docs` or `tests` only, `sonnet` otherwise; host without subagents → evaluate inline from `.devflow-risk.json`). Assessor may raise (never lower) risk class with `path:line` citation; raising above `low` disqualifies automerge.
3. Post or update one PR comment containing `<!-- devflow-risk -->` with `RISK`, `TYPE`, `CORE`, `WHY`, `REVIEW FOCUS`, and `AUTOMERGE` via `open-pr.sh comment --pr "$PR_NUM" --body-file <file>` (`gh pr comment` / `glab mr note`; on failure warn and continue — never block PR creation).
4. **Labels (`labels_enabled: true` default):** GitHub: create missing labels idempotently (colors and command: `${CLAUDE_PLUGIN_ROOT}/references/connector-call-shapes.md`; warn on permission errors), remove stale `risk:*` / `automerge-candidate` labels, then `open-pr.sh labels --pr "$PR_NUM" --add <labels> --remove <stale>` matching final risk class (`+ automerge-candidate` when eligible). GitLab creates labels on first use.
5. **Native automerge (`automerge_mode: native` default on `docs`/`tests`/small `ui`):** ONLY when final class is `low` (not raised by assessor), `automerge_eligible == true` (`score <= max_score` [`15` default], `types` ⊆ `allowed_types` [`["docs", "tests", "ui"]` default, keeping `ui` limited to `<= 50` non-core lines with `plan.md` and zero vetoes; overridable in `devflow/risk-policy.json`], zero vetoes), and checks are not failing, run `open-pr.sh automerge --pr "$PR_NUM" --method <method>` (`squash` default → `gh pr merge --auto` / `glab mr merge --auto-merge`). A direct merge without auto-merge is forbidden and blocked by `pre-bash-destructive-guard.sh` on both hosts.

## Step 6 - Finalize status, commit, push, and notify user

After the PR/MR is open:

1. Deferred registry promotions — `plan.md` `## Registry promotions` lists entries (written by `devflow.ship` Step 5, which cannot touch `devflow/context/registry.md` without invalidating the verified tree): for each `- <instinct id>: <pattern name>`, append the pattern entry to `devflow/context/registry.md` under `## Conventions & Patterns` using the template of `${CLAUDE_PLUGIN_ROOT}/skills/devflow-learn/SKILL.md` → `promote` (fields from `.devflow-instincts.shared.yaml`). Safe only here: the PR is pushed and no tree check runs after this point. No section or no entries → skip.

2. Update terminal statuses (`plan` `pr-opened`, `task` `done`), update `devflow/context/product.md` feature status to `implemented` via `devflow-state.sh product-status`, commit updated status files (plus `devflow/context/registry.md`, `devflow/context/product.md`, and `devflow/board/board-data.*` if modified), and push:

```bash
bash "${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh" finalize "[NNN]_[feature-name]"
```

3b. Ticket (`task.md` `**Ticket:**` present; `${CLAUDE_PLUGIN_ROOT}/references/connectors.md`):
   - **Standalone:** print the PR URL next to the ticket reference so the user can link them.
   - **If ~~tracker connected:** comment the PR URL on the ticket and move it to the tracker's review/in-progress status (call shapes: `${CLAUDE_PLUGIN_ROOT}/references/connector-call-shapes.md`); a tracker error is reported, never blocking.

4. Announce completion:
   ```text
   ✅ Pull request opened: [type]/[NNN]_[feature-name] -> $BASE_BRANCH

   Title: [PR title]
   Link: [PR/MR URL returned by open-pr.sh open]
   Risk: [low|normal|high] ([score]/100) · [automerge enabled | label applied | shadow]
   [UI preview: /tmp/devflow-ui-preview-[NNN]-[feature-name].png — drag into the PR to attach]   ← only if captured
   [Left unstaged: <paths>]                                                                      ← only if any

   DevFlow pipeline complete for TASK-[NNN].
   ```

5. Optional workflow feedback prompt (interactive mode only — skip under `.devflow-run.json`):
   Ask the user:
   ```text
   Did this feature workflow go smoothly? (yes / no / notes)
   ```
   If the user replies with feedback, record it:
   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh" feedback [NNN]_[feature-name] "<feedback text>"
   ```

## Anti-Patterns

| Anti-Pattern | Fix |
| --- | --- |
| Skipping `devflow.ship` | Ship gate prevents broken code reaching main |
| Force-pushing an open PR | Creates follow-up commit instead |
| Leaving `plan.md` and `task.md` uncommitted after status update | Follow up with commit and push so PR includes final status and worktree is clean |

Full catalog — read when unsure, or before retrying after a failed contract: `references/anti-patterns.md`.

## I/O Reference

| | |
| --- | --- |
| Reads | `devflow/features/[NNN]_[feature-name]/task.md`, `devflow/features/[NNN]_[feature-name]/plan.md`, `references/commit-types.md`, `references/ui-screenshots.md`, `assets/pr-title.txt`, `assets/pr-body-template.md`, `${CLAUDE_PLUGIN_ROOT}/references/adapter-resolution.md`, `${CLAUDE_PLUGIN_ROOT}/adapters/<adapter>/ADAPTER.md` (core) + `steps/pr.md` |
| Reads (conditional) | `references/anti-patterns.md` (when unsure / retry); `devflow/playbook.md` (Step 5 candidate summary); `docs-proposals.md` (Step 5 `## Documentation`); `devflow/risk-policy.json`, `${CLAUDE_PLUGIN_ROOT}/references/risk-policy.default.json`, `.devflow-risk.json` (Step 5b) |
| Runs | `${CLAUDE_PLUGIN_ROOT}/skills/devflow-pr/scripts/open-pr.sh` (`commit`, `push`, `open`, `finalize`), `${CLAUDE_PLUGIN_ROOT}/scripts/devflow-state.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/verify-stamp.sh`, `${CLAUDE_PLUGIN_ROOT}/scripts/pr-risk.sh` |
| Dispatches (conditional) | `${CLAUDE_PLUGIN_ROOT}/agents/pr-risk-assessor.md` (Step 5b) |
| Deletes | `devflow/features/[NNN]_[feature-name]/.checkpoint.json`, `devflow/features/[NNN]_[feature-name]/handoff.md`, `.devflow-docs-packet.md`, PR body temp file |
| Writes | `plan.md` `**Status:** pr-opened`, `task.md` `**Status:** done`, `devflow/context/registry.md` (Step 6 — deferred entries from `plan.md` `## Registry promotions`), `devflow/context/product.md` (Step 6 — `implemented` via `product-status`), `.devflow-risk.json`, `.devflow-metrics/risk.jsonl` |
| Next step | - (end of pipeline) |
