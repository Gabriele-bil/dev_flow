# 0024 — Hooks read stack commands from `devflow/config.md`

- **Status:** Accepted
- **Date:** 2026-12-04
- **Area:** hooks
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** `templates/devflow/hooks/stop-format-typecheck.sh` (adapter guessed from `config.md`, any non-Next `.ts` project treated as angular, `pnpm lint` + `tsc` hardcoded); `stop-debug-check.sh` and `pre-config-protect.sh` (flutter and angular only); `devflow-worktree` reading a base dev port no adapter declares; `templates/devflow/config.md` (today: adapter only); analysis F6, F7, F15
- **Enforced by:** `templates/devflow/hooks/tests/test-stop-format-typecheck.sh`, `templates/devflow/hooks/tests/test-stop-debug-check.sh`, `templates/devflow/hooks/tests/test-pre-config-protect.sh`, `templates/devflow/scripts/test-devflow-state.sh` (`config-cmd`), and `templates/devflow/scripts/validate-adapters.sh` (checks `adapters/<stack>/steps/setup.md` defines all 7 keys)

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
