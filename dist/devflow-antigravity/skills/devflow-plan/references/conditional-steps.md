# Conditional steps (`devflow.plan`)

Read the section whose trigger matches. Each is skipped when its trigger does not fire.

## Monorepo / app handling (Step 0, Step 1, Step 5)

- Step 0: note `task.md` `**App:**` field (monorepo only). Resolve adapter, adapter root, app working directory per `${DEVFLOW_PLUGIN_ROOT}/references/adapter-resolution.md`. `task.md` monorepo but missing `**App:**` → hard stop, ask user.
- Step 1: also read `<app>/ARCHITECTURE.md` when present.
- Step 4e: also `<app>/DESIGN.md`; guidelines at `devflow/design/apps/<app>.md`.
- Step 5 header: copy `**App:**` from `task.md` verbatim when present; omit the entire line in single-app repos — never invent.

## Session handoff entry (Step 1, ADR 0031)

Trigger: `devflow/features/[NNN]_[feature-name]/handoff.md` exists with `**Consumed:** —`.

Read it first, load `## Read first` before other reads, honor `## Carry forward`, then `bash "${DEVFLOW_PLUGIN_ROOT}/scripts/devflow-state.sh" handoff consume [NNN] --via step`. On chat pause mid-step, follow `${DEVFLOW_PLUGIN_ROOT}/references/handoff-file.md` → **Boundary & user-pause protocol**.

## Step 4c — Data model extraction

**Trigger:** File List contains any of: migration file, DTO, domain model, schema file, new entity type.

1. Extract technology-agnostic entity definitions from `task.md`, architecture analysis, and any DB or schema notes accumulated in earlier steps.
2. Write `devflow/features/[NNN]_[feature-name]/data-model.md` per `assets/data-model-template.md` (format + rules: technology-agnostic, one row per domain concept).

## Step 4d+ — Alternative drafts (profile `thorough`)

One decomposition hides its own trade-offs. On `thorough`, before Step 4e/4f, draft the File List and slices twice with opposite constraints:

- **A — minimal diff:** fewest files touched and lines changed; extend existing code in place; new abstractions only where an AC needs them.
- **B — maximal reuse:** route every need through `devflow/context/registry.md` patterns and shared components, accepting more files for a cleaner shape.

Both keep the same ACs, Traceability and Contracts First rule; only the File List, slices and `[route:]` tags differ. Present a comparison of at most 10 lines:

| | A — minimal diff | B — maximal reuse |
| --- | --- | --- |
| Files (create / modify) | … | … |
| Slices · parallel waves | … | … |
| Riskiest change | … | … |
| Registry patterns used | … | … |
| Rework if the next feature needs X | … | … |

The user picks (`ask_question`), or asks for a mix. The chosen draft becomes the plan; record the other in `## Architecture decisions` as one line ("Considered B — maximal reuse: rejected because …"). Run mode (`.devflow-run.json`): take A, add a `## Decision flags` entry naming B and why it lost. `plan-reviewer` (Step 4f) reviews only the chosen draft.

## Step 4e — Design system detection

**Trigger:** feature has UI files (`angular`, `nextjs`, `flutter`, `threejs` app). Backend-only (`nestjs`) → skip.

1. Verify `DESIGN.md` (+ `<app>/DESIGN.md` in monorepo) and `devflow/design/ui-guidelines.md` (monorepo: `devflow/design/apps/<app>.md`) exist — if missing, **stop** (`Incomplete design layout — run /devflow-setup to generate DESIGN.md and ui-guidelines.md`, ADR 0030).
2. Read `devflow/design/ui-guidelines.md` (`apps/<app>.md` in monorepo) and `DESIGN.md` (index-first) to align planned shared components, states, and a11y constraints. Design source per `${DEVFLOW_PLUGIN_ROOT}/references/design-skill.md`. `devflow/design/pages.md` exists (written by `devflow.init`) → read only the `P-NN` sections cited in `task.md` UCs: their information, states, actions and permissions constrain the `[ui]` entries; contradiction with `task.md` → `task.md` wins, note it under **Architecture decisions:**.
3. Tag each UI **File List** entry `[ui]` and note under **Architecture decisions:** `- **Design system:** [DESIGN.md (+ <app>/DESIGN.md) | impeccable + DESIGN.md] + ui-guidelines.md — [ui] entries constrained by it`.

Read by `devflow.implement` and `devflow.beautify`. Not triggered → no tags, zero behavior change.

## Step 4f — Lead review

**Trigger:** Step 4d profile `standard` or `thorough`, not run mode. `quick` → skip. Run mode → skip (`references/revise-and-run-mode.md`).

1. Dispatch `${DEVFLOW_PLUGIN_ROOT}/agents/plan-reviewer.md` once (Claude Code: Agent, `subagent_type: "devflow:plan-reviewer"`, `model: opus` on `thorough`; Antigravity: `invoke_subagent`, subagent `plan-reviewer`) with the full draft in `<draft_plan>` (`${DEVFLOW_PLUGIN_ROOT}/references/untrusted-content.md`), material first, then mode `plan`, `task.md` path, and Complexity profile.
2. Follow `${DEVFLOW_PLUGIN_ROOT}/references/lead-review.md` (challenge `critical`/`major` via `${DEVFLOW_PLUGIN_ROOT}/agents/finding-validator.md`; log via `devflow-state.sh gate [NNN] --gate plan-review`; max 2 rounds; unresolved critical/major → **Open questions**, ask user before Step 5).
