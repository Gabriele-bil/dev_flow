# 0041 — Adapters declare their UI capability in ADAPTER.md

- **Status:** Accepted
- **Date:** 2026-12-06
- **Area:** adapters
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** docs audit 2026-12-06 (`docs/flows/08-adapter.md`): the UI-adapter list `angular`/`nextjs`/`flutter` was hardcoded in `validate-adapters.sh`, `skills/devflow-setup/SKILL.md`, `skills/devflow-init/SKILL.md` and `references/design-skill.md`; `templates/devflow/adapters/*/ADAPTER.md` line `**UI adapter:**`; `scripts/create-adapter.sh --ui`
- **Enforced by:** `templates/devflow/scripts/validate-adapters.sh` (requires the `**UI adapter:** yes|no` line and `adapters/<name>/templates/UI-GUIDELINES.template.md` when `yes`)

## Context

Whether a stack has a UI decides if `devflow.setup` / `devflow.init` write the design context (`DESIGN.md`, `PRODUCT.md`, `devflow/design/ui-guidelines.md`) and if the adapter must ship `UI-GUIDELINES.template.md`. The answer lived in four hardcoded lists, so a new UI adapter silently got no design context unless all four were edited, and `create-adapter.sh` could not express it.

## Options considered

1. **Declare it in `ADAPTER.md`** — a required `**UI adapter:** yes|no` line under the title; validator, skills and references read it. Limitation: one more required line per adapter.
2. **Keep a central list in a script** — one place, but still a list a new adapter has to remember to join, outside the adapter contract (ADR 0003). Rejected.

## Decision

Every adapter declares `**UI adapter:** yes|no` in `ADAPTER.md`; nothing else hardcodes which stacks are UI stacks.

## Consequences

- New adapters: `bash scripts/create-adapter.sh <name> [--ui]` writes the line (and the UI-guidelines template with `--ui`).
- `validate-adapters.sh` fails on a missing line, or on `yes` without `adapters/<name>/templates/UI-GUIDELINES.template.md`.
- Skills and `references/design-skill.md` refer to "adapters whose `ADAPTER.md` says `**UI adapter:** yes`"; naming stacks there is an example only.
