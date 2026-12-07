# 0042 — The Antigravity build does not register hooks that are inert on agy

- **Status:** Accepted
- **Date:** 2026-12-06
- **Area:** hosts
- **Deciders:** maintainers
- **Supersedes:** —
- **Evidence:** docs audit 2026-12-06 (`docs/flows/07-hooks.md`): `post-bash-output-filter.sh` exits when `DF_HOST != claude`, and `pre-fetch-cache.sh` / `post-fetch-cache.sh` need tool output that agy's PostToolUse payload does not carry, yet all three were registered in `dist/devflow-antigravity/hooks.json`; `scripts/builders/build-antigravity.sh` (`agy_inert`)
- **Enforced by:** `templates/devflow/hooks/tests/test-antigravity-build.sh` (asserts the inert hooks are absent from the Antigravity `hooks.json`)

## Context

ADR 0015 builds both hosts from one source and ADR 0025 emulates async hooks on Antigravity. Hooks that can never act on agy still cost a process spawn on every matching tool call there and made the Antigravity hook list misleading.

## Options considered

1. **Filter them in the builder** — `build-antigravity.sh` drops `post-bash-output-filter.sh`, `pre-fetch-cache.sh` and `post-fetch-cache.sh` when translating `hooks.json`. Limitation: the builder keeps a short list that must change if agy gains the missing payload fields.
2. **Keep registering them** — they exit early, so behavior is identical, but every call pays the spawn and the registered list claims features agy does not have. Rejected.

## Decision

`build-antigravity.sh` registers only hooks that can act on agy; the three inert hooks stay Claude Code only.

## Consequences

- `hooks/hooks.json` is unchanged; the filter lives in the builder (`agy_inert`) next to the event exclusions.
- When agy exposes Bash output or WebFetch output to hooks, remove the entry from `agy_inert` and from the test.
- The host matrix in `README.md` already lists Bash output filtering and the WebFetch cache as Claude Code only.
