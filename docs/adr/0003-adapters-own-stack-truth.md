# 0003 — Adapters own stack truth

- **Status:** Accepted (retroactive)
- **Date:** 2026-12-05
- **Area:** adapters
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/adapters/ADAPTER.schema.md`; `templates/devflow/references/adapter-resolution.md`; `templates/devflow/adapters/{angular,flutter,nestjs,nextjs}/`; `docs/adr/0024-hooks-read-stack-commands-from-config.md`
- **Enforced by:** `templates/devflow/scripts/validate-adapters.sh`; `templates/devflow/scripts/validate-skills.sh`

## Context

Core pipeline skills (`setup`, `plan`, `implement`, `beautify`, `test`, `pr`) used to inline framework-specific tool names, paths, and commands, duplicating knowledge across files and leaking stack assumptions into language-agnostic workflows.

## Options considered

1. **Stack adapters under `templates/devflow/adapters/<stack>/` conforming to `ADAPTER.schema.md`**, with lazy step files (`steps/<step>.md`), stack skills, and shared common skills resolved via `devflow/config.md` and `references/adapter-resolution.md`. Limitation: new stacks must implement the full step interface (`setup`, `plan`, `implement`, `beautify`, `test`, `pr`).
2. **Inline stack conditionals in core skills** — fast for two stacks, but scales poorly and bloats core skill context tokens. Rejected.
3. **Separate plugins per stack** — cleanly isolated, but fragments releases and core pipeline bugfixes across repositories. Rejected.

## Decision

All framework conventions, package checks, verification commands, technology skills, and banned-API lists live exclusively inside `templates/devflow/adapters/<stack>/` (governed by `ADAPTER.schema.md`); core pipeline skills remain stack-agnostic and load only `ADAPTER.md` plus the active step file (`adapters/<stack>/steps/<step>.md`).

## Consequences

- Core skills stay slim (~150–250 lines) and work uniformly across single-app and monorepo configurations (`## Apps`).
- Hooks never hardcode stack heuristics: runtime commands are declared in each adapter's setup step file and copied to `devflow/config.md` `## Commands` (ADR 0024).
- New adapters can be scaffolded with `scripts/create-adapter.sh` and must pass `validate-adapters.sh --strict`.
