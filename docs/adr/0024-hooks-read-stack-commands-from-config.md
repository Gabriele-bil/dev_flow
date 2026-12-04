# 0024 — Hooks read stack commands from `devflow/config.md`

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/hooks/stop-format-typecheck.sh` (adapter guessed from `config.md`, any non-Next `.ts` project treated as angular, `pnpm lint` + `tsc` hardcoded); `stop-debug-check.sh` and `pre-config-protect.sh` (flutter and angular only); `devflow-worktree` reading a base dev port no adapter declares; `templates/devflow/config.md` (today: adapter only); analysis F6, F7, F15
- **Enforced by:** pending: hook tests with a NestJS and a Next.js fixture `config.md`; `validate-adapters.sh` check that each `adapters/<stack>/steps/setup.md` defines every command key

## Context

"Adapters own stack truth" is a founding constraint, but three hooks carry their own stack logic: they hardcode `pnpm` and `tsc` (NestJS prescribes `npm`) and cover only two of four stacks. The commands already exist per adapter (`ADAPTER.md`, `steps/*.md`) and setup collects `format-cmd`, `analyze-cmd`, `test-cmd` — but writes them into `AGENTS.md`/`REGISTRY.md`, where a hook cannot read them reliably.

## Options considered

1. **`devflow/config.md` gains a machine-readable commands section** written by `devflow.setup` from the adapter; hooks read it and contain no stack logic.
2. **Each adapter ships a `commands.sh`** the hooks call — executable code per adapter, duplicated across stacks and hosts. Rejected.
3. **Extend the heuristics** to NestJS and Next — keeps stack logic in hooks; every new adapter needs hook changes. Rejected.

## Decision

`devflow.setup` writes a `## Commands` section in `devflow/config.md` with fixed keys (`format`, `lint`, `analyze`, `test`, `debug-pattern`, `protected-configs`, `dev-port`), one set per app in monorepo mode. Stack-aware hooks read only that section; a missing key means "skip", never a guess.

## Consequences

- Adding a stack needs no hook change: the adapter's `adapters/<stack>/steps/setup.md` provides the values.
- Existing consumer projects without the section get no format/typecheck from the Stop hook until `devflow.setup` is re-run or `devflow.doctor --fix` adds it; doctor reports the gap.
- `config.md` becomes a contract read by shell: its format needs a parser test.

## Implementation

- `templates/devflow/skills/devflow-setup/references/config-template.md` and `SKILL.md`: `## Commands` section, single-app and monorepo.
- Each `templates/devflow/adapters/<stack>/steps/setup.md`: values for every key.
- `hooks/lib/`: one helper `df_config_cmd <key> [app]`; `stop-format-typecheck.sh`, `stop-debug-check.sh`, `pre-config-protect.sh` use it; `devflow-worktree` reads `dev-port`.
- `scripts/doctor.sh`: check and `--fix` for the section.
- `run-hook-tests.sh`, `validate-adapters.sh`, `validate-skills.sh --strict`, `build-plugin.sh`.
