# 0000 — Record plugin architecture decisions as ADRs

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** foundation
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** contradictions between skills, references and scripts collected in the 2026-12-04 analysis (`clarified` state, commit rules in `devflow.auto`, stack-specific hooks); `feat!` commits of 2026-11-05 whose rationale lives only in commit messages
- **Enforced by:** pending: new script validate-adrs.sh in templates/devflow/scripts

## Context

DevFlow's decisions are spread across `docs/architecture.md` (what, rarely why), `templates/devflow/references/*.md` (normative rules, no history) and commit messages. Without a record of the decision and its alternatives, skills and scripts drift apart and the drift is found months later.

## Options considered

1. **ADRs in `docs/adr/`, outside the distributed plugin** — versioned with the code, never shipped to `dist/` or read by skills at runtime.
2. **ADRs inside `templates/devflow/`** — visible to installers, but they reach `dist/` and can be loaded into consumer context. Rejected.
3. **ADRs outside the repo** (tracker, docs tool) — not versioned with the code they describe. Rejected.

## Decision

Plugin architecture decisions live in docs/adr/NNNN-slug.md (4 digits, distinct from consumer `ADR-NNN`), follow `docs/adr/template.md` and are listed in `docs/adr/README.md`.

- An ADR is **required** when a change touches a contract: the state machine, the consumer file layout, `hooks.json` events or sync/async nature, the adapter interface, host support or the builder, the set of public `devflow.*` commands (every `feat!`), the telemetry schema.
- The requirement is enforced by checklist (CONTRIBUTING and the PR template), not by CI.
- `validate-adrs.sh` is **blocking** (non-zero exit) on: missing header fields, status outside the enum, one-way supersede links, index out of sync with the files, `Enforced by` paths that do not exist.
- Decisions already in force are recorded as `Accepted (retroactive)`: all 19 listed in the analysis, numbers 0001–0019.

## Consequences

- Every `Accepted` ADR names the check that protects it; `pending:` is allowed only with an `## Implementation` section.
- `docs/architecture.md` links each constraint to its ADR.
- Writing an ADR adds 20–40 minutes to a contract change; changes that are not contracts (rules inside a skill, fixes, adapter technology skills, docs) need none.

## Implementation

- New validate-adrs.sh in templates/devflow/scripts + entry in `CLAUDE.md` → Useful commands.
- `templates/devflow/CONTRIBUTING.md`: section "Architecture decisions" with the trigger list.
- New PR template (.github/pull_request_template.md): checkbox "Changes a contract? → ADR in docs/adr/".
- Write ADRs 0001–0019 (backlog in `README.md`).
