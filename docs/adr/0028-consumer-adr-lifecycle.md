# 0028 — Lifecycle of the ADRs DevFlow writes in consumer projects

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** state
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/skills/devflow-discover/SKILL.md` Step 6 (no initial status stated); `assets/adr-template.md` (moved from `skills/devflow-discover/references/`); `devflow-init` roadmap tasks carry `**ADRs:**`, manual tasks do not; plan consistency check axis F (LLM only); `## Decision flags` reach the PR body but never an ADR
- **Enforced by:** `templates/devflow/scripts/test-devflow-state.sh` (`lint task`/`lint plan` ADR checks), `templates/devflow/skills/devflow-doctor/scripts/test-doctor.sh` (`Consumer ADRs` index + `--fix` checks), `templates/devflow/scripts/validate-skills.sh`, `templates/devflow/scripts/run-evals.sh`

## Context

`devflow.discover` and `devflow.init` write `docs/adr/ADR-NNN-*.md` in the consumer project, and task, plan and board read them. The ADR has no defined lifecycle: the initial status is unspecified, there is no way to supersede one, links from tasks exist only for roadmap tasks, ADR alignment is checked only by the model, and architectural choices made during autonomous runs stay in `## Decision flags`.

## Decision

1. **Status.** `discover` writes `Proposed`; it writes `Accepted` only after explicit user confirmation in Step 6. In run mode the ADR stays `Proposed` and a decision flag is raised.
2. **Supersede.** `devflow.discover --supersede ADR-NNN` writes the new ADR with `**Supersedes:**`, marks the old one `Superseded by ADR-MMM` and updates `docs/adr/README.md`. No separate ADR command (it would collide with `discover` in routing).
3. **Links.** `devflow.task` writes `**ADRs:**` in every task header (accepted ADRs relevant to the task, or `none`).
4. **Lint.** `devflow-state.sh lint` fails when task or plan cite an ADR that does not exist or is `Superseded`/`Deprecated`.
5. **From decision flags to ADRs.** `devflow.ship` tags decision flags that touch boundaries, contracts or dependencies as `adr-candidate`; `devflow.pr` lists them as suggested ADRs with the `/devflow.discover` command to run. `orientation.md` routes to `discover --supersede` when a plan contradicts an accepted ADR.
6. **Template and index.** `adr-template-lite.md` (Context, Options, Decision, Consequences) for `Scope: Feature`; the full template for greenfield and major refactors. `devflow.doctor` checks `docs/adr/README.md` against the files and numbering; `--fix` regenerates it.

## Consequences

- Description changes to `discover` and `orientation.md` affect routing: `run-evals.sh` must pass.
- Existing consumer ADRs without a status are reported by doctor, not rewritten.
